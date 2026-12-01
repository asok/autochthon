// Autochthon's in-context editor. The server wraps each translation rendered
// in edit mode in invisible markers (see Autochthon::Annotator):
//
//   OPEN, the id in binary (ZERO WIDTH SPACE = 0, ZERO WIDTH NON-JOINER = 1),
//   SEPARATOR, the text, CLOSE
//
// and maps each id to {key, locale} in the #autochthon-keys JSON block. This
// script strips the markers from the page's text, its attributes and its
// <title>, and remembers which translations each element shows:
//
// - an element holding translated text gets data-autochthon-key/-locale and
//   opens AutochthonDialog (dialog.js) when clicked (form controls excepted:
//   clicking them keeps working as normal),
// - an element with translated attributes (placeholder, title, alt, value, or
//   any other) gets data-autochthon-attributes listing them,
// - right-clicking an element showing translations opens a menu of every
//   translation it shows, its ancestors show, its <option>s show (for a
//   <select>) and the page shows in <head> (its <title>, a <meta>
//   description), each opening the dialog. Elsewhere, and on
//   Shift+right-click, the browser's own menu opens.
//
// It also remembers where each occurrence of a translation sits: its text
// gets text nodes of its own, and each translated attribute keeps its value
// split into parts. The dialog's plain "Save" then shows a value without
// interpolations or HTML in place in every occurrence of its key, written as
// text. Any other value would render differently from what the page can show
// without the server, so its elements are only marked stale until a reload.
(function () {
  "use strict";

  var OPEN = String.fromCharCode(0x2063);
  var SEPARATOR = String.fromCharCode(0x2062);
  var CLOSE = String.fromCharCode(0x2064);
  var ZERO = String.fromCharCode(0x200B);
  var ONE = String.fromCharCode(0x200C);
  var SKIPPED = {SCRIPT: true, STYLE: true, NOSCRIPT: true, TEMPLATE: true};
  var FORM_CONTROLS = "input, textarea, select, option, optgroup";

  var mountPoint = document.currentScript.getAttribute("data-mount-point");
  var table = JSON.parse(document.getElementById("autochthon-keys").textContent);

  // element => [{key, locale, source}], source naming where it shows
  // ("text", "option", "placeholder", ...). The page's own go in pageShows.
  var shows = new Map();
  var pageShows = [];
  var menu, staleNotice;

  // Where translations show, for updating them in place. A part is a run of
  // text with the stack of occurrences ({id, serial}, serial unique per
  // occurrence) open around it, innermost last. segments: [{node, open}], the text nodes
  // inside translations in document order; attributeParts: element =>
  // {name: [{text, open}]}.
  var segments = [];
  var attributeParts = new Map();
  var lastSerial = 0;
  var STALE_COLOR = "#c2410c";

  function textNodes(root) {
    var walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
      acceptNode: function (node) {
        var parent = node.parentElement;
        return parent && !SKIPPED[parent.tagName] ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      }
    });
    var nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    return nodes;
  }

  function decodeId(digits) {
    return parseInt(digits.split(ZERO).join("0").split(ONE).join("1"), 2);
  }

  // Splits the text at its markers into parts [{text, open}], calling
  // found(id) for each part with visible characters inside a translation
  // with the innermost one's id. `open` is the stack of open occurrences,
  // shared across the strings of one walk so a translation can span several
  // of them. Each occurrence starts with an empty part, its anchor, where
  // its OPEN marker was, so an empty one is still found and one whose text
  // sits in elements of its own (an _html value) is told apart.
  function decode(text, open, found) {
    var parts = [];
    var buffer = "";
    var i = 0;

    function flush() {
      if (!buffer) return;
      parts.push({text: buffer, open: open.slice()});
      if (open.length && buffer.trim()) found(open[open.length - 1].id);
      buffer = "";
    }

    while (i < text.length) {
      var char = text.charAt(i);

      if (char === OPEN) {
        var separator = text.indexOf(SEPARATOR, i);
        if (separator === -1) { i += 1; continue; }
        flush();
        lastSerial += 1;
        open.push({id: decodeId(text.slice(i + 1, separator)), serial: lastSerial});
        parts.push({text: "", open: open.slice()});
        i = separator + 1;
      } else if (char === CLOSE) {
        flush();
        open.pop();
        i += 1;
      } else {
        buffer += char;
        i += 1;
      }
    }
    flush();
    return parts;
  }

  function joined(parts) {
    return parts.map(function (part) { return part.text; }).join("");
  }

  function sameShow(a, b) {
    return a.key === b.key && a.locale === b.locale && a.source === b.source;
  }

  function addShow(list, show) {
    if (!list.some(function (other) { return sameShow(other, show); })) list.push(show);
  }

  // Records that the element (or the page, without one) shows translation id.
  function record(element, id, source) {
    var translation = table[id];
    if (!translation) return;

    var show = {key: translation.key, locale: translation.locale, source: source};
    if (!element) return addShow(pageShows, show);
    if (!shows.has(element)) shows.set(element, []);
    addShow(shows.get(element), show);
  }

  function markText(element, id) {
    var translation = table[id];
    if (!translation) return;

    record(element, id, element.tagName === "OPTION" ? "option" : "text");
    if (element.hasAttribute("data-autochthon-key")) return;
    element.setAttribute("data-autochthon-key", translation.key);
    element.setAttribute("data-autochthon-locale", translation.locale);
  }

  // Walks the text in document order with one stack of open translations,
  // so a translation spanning several elements (an _html value) or nested
  // in another (an interpolated translation) marks every element it shows in.
  // Text inside a translation gets a text node of its own, remembered in
  // segments.
  function annotateText(root, found) {
    var open = [];

    textNodes(root).forEach(function (node) {
      var text = node.nodeValue;
      var parts = decode(text, open, function (id) { found(node.parentElement, id); });
      if (parts.length === 1 && parts[0].text === text) {
        if (open.length) segments.push({node: node, open: parts[0].open});
        return;
      }

      parts.forEach(function (part) {
        var partNode = document.createTextNode(part.text);
        node.parentNode.insertBefore(partNode, node);
        if (part.open.length) segments.push({node: partNode, open: part.open});
      });
      node.parentNode.removeChild(node);
    });
  }

  function hasMarkers(value) {
    return value.indexOf(OPEN) !== -1 || value.indexOf(CLOSE) !== -1;
  }

  // Strips the markers from every attribute. Setting value also updates the
  // field's current value, as the user has not typed into it yet.
  function annotateAttributes() {
    Array.prototype.forEach.call(document.querySelectorAll("*"), function (element) {
      var inHead = document.head.contains(element);
      var translated = [];

      Array.prototype.slice.call(element.attributes).forEach(function (attribute) {
        if (!hasMarkers(attribute.value)) return;

        var name = attribute.name;
        var parts = decode(attribute.value, [], function (id) {
          if (inHead) return record(null, id, element.tagName.toLowerCase() + " " + name);
          record(element, id, name);
          if (translated.indexOf(name) === -1) translated.push(name);
        });
        element.setAttribute(name, joined(parts));
        if (!attributeParts.has(element)) attributeParts.set(element, {});
        attributeParts.get(element)[name] = parts;
      });

      if (translated.length) element.setAttribute("data-autochthon-attributes", translated.join(" "));
    });
  }

  function openDialog(show) {
    window.AutochthonDialog.open({key: show.key, locale: show.locale, mountPoint: mountPoint, onSave: showSaved});
  }

  // A value renders as itself only without I18n placeholders (%{name},
  // %<name>s, or an escaped %%; dialog.js lists them) and without anything HTML could parse.
  function plain(value) {
    return !/%[{<%]/.test(value) && !/<[a-zA-Z\/!?]|&#?[a-zA-Z0-9]+;/.test(value);
  }

  function matches(occurrence, translation) {
    var shown = table[occurrence.id];
    return shown && shown.key === translation.key && shown.locale === translation.locale;
  }

  // The occurrences of the translation among the parts ([{open}]) as runs
  // [{start, end, depth}] of consecutive parts, depth being its place in
  // their stacks. A run takes in the translations nested in it.
  function runs(parts, translation) {
    var found = [];
    var last;

    parts.forEach(function (part, index) {
      var depth = -1;
      for (var i = 0; i < part.open.length; i++) {
        if (matches(part.open[i], translation)) { depth = i; break; }
      }
      if (depth === -1) { last = null; return; }

      var serial = part.open[depth].serial;
      if (last && last.serial === serial) { last.end = index; return; }
      last = {serial: serial, start: index, end: index, depth: depth};
      found.push(last);
    });
    return found;
  }

  // Replaces each run with one part holding the value (nested translations
  // go, as the plain value interpolates none), last run first so indices
  // hold. replace(run, kept, removed) does the DOM side.
  function rewrite(parts, list, value, replace) {
    list.slice().reverse().forEach(function (run) {
      var first = parts[run.start];
      var kept = {node: first.node, text: value, open: first.open.slice(0, run.depth + 1)};
      var removed = parts.slice(run.start + 1, run.end + 1);
      parts.splice(run.start, run.end - run.start + 1, kept);
      if (replace) replace(kept, removed);
    });
  }

  // A text run can be rewritten only when it is nothing but text: its nodes
  // follow each other as siblings from its anchor on. Any element on the
  // way, or text in an element of its own, came from HTML (an _html value,
  // an interpolated link) that a plain value would not render.
  function textOnly(list) {
    return list.every(function (run) {
      var node = segments[run.start].node;
      for (var i = run.start + 1; i <= run.end; i++) {
        node = node.nextSibling;
        if (node !== segments[i].node) return false;
      }
      return true;
    });
  }

  // Called by the dialog once a value is stored: shows it in place in every
  // occurrence of the translation, or marks those stale.
  function showSaved(translation) {
    var textRuns = runs(segments, translation);
    var attributeRuns = [];
    attributeParts.forEach(function (byName, element) {
      Object.keys(byName).forEach(function (name) {
        var list = runs(byName[name], translation);
        if (list.length) attributeRuns.push({element: element, name: name, runs: list});
      });
    });

    if (!plain(translation.value) || !textOnly(textRuns)) {
      var elements = attributeRuns.map(function (found) { return found.element; });
      textRuns.forEach(function (run) {
        segments.slice(run.start, run.end + 1).forEach(function (segment) {
          var parent = segment.node.parentElement;
          if (elements.indexOf(parent) === -1) elements.push(parent);
        });
      });
      return markStale(elements);
    }

    rewrite(segments, textRuns, translation.value, function (kept, removed) {
      kept.node.nodeValue = kept.text;
      removed.forEach(function (segment) { segment.node.parentNode.removeChild(segment.node); });
    });
    attributeRuns.forEach(function (found) {
      var parts = attributeParts.get(found.element)[found.name];
      rewrite(parts, found.runs, translation.value);
      found.element.setAttribute(found.name, joined(parts));
    });
  }

  // Outlines the elements in the page (an option's select, as options draw
  // no outline) and shows a notice: their content changed but cannot be
  // shown without a reload. Those in <head> only get the notice.
  function markStale(elements) {
    elements.forEach(function (element) {
      if (!element || !document.body.contains(element)) return;
      element = element.closest("select") || element;
      element.setAttribute("data-autochthon-stale", "");
      element.style.setProperty("outline", "2px dashed " + STALE_COLOR);
      element.style.setProperty("outline-offset", "2px");
    });
    showStaleNotice();
  }

  function showStaleNotice() {
    if (staleNotice) return;
    staleNotice = build("div", {"data-autochthon": "stale-notice", role: "status"});
    staleNotice.style.cssText = "position: fixed; z-index: 2147483646; right: 16px; bottom: 16px; padding: 8px 12px;" +
      " display: flex; gap: 8px; align-items: center; font: 13px/1.4 system-ui, sans-serif; color: #222;" +
      " background: #fff7ed; border: 2px dashed " + STALE_COLOR + "; border-radius: 4px;";
    var reload = build("button", {type: "button"}, "Reload");
    reload.addEventListener("click", function () { window.location.reload(); });
    staleNotice.append(build("span", {}, "Reload to see changes"), reload);
    document.body.appendChild(staleNotice);
  }

  // What a right-click on the element can edit: nearest first, the page last.
  // The page's own only come with the element's, so a right-click on
  // untranslated content (a link, an image) keeps the browser's menu.
  function showsAt(target) {
    var found = [];
    var add = function (element) { (shows.get(element) || []).forEach(function (show) { addShow(found, show); }); };

    for (var element = target; element; element = element.parentElement) {
      add(element);
      if (element.tagName === "SELECT") Array.prototype.forEach.call(element.options, add);
    }
    if (!found.length) return found;
    pageShows.forEach(function (show) { addShow(found, show); });
    return found;
  }

  function build(tag, attributes, text) {
    var node = document.createElement(tag);
    Object.keys(attributes || {}).forEach(function (name) { node.setAttribute(name, attributes[name]); });
    if (text) node.textContent = text;
    return node;
  }

  function buildMenu() {
    menu = build("div", {"data-autochthon": "menu", role: "menu", "aria-label": "Edit translation"});
    menu.style.cssText = "position: fixed; z-index: 2147483647; min-width: 12rem; max-width: 28rem; padding: 4px;" +
      " font: 13px/1.4 system-ui, sans-serif; color: #222; background: #fff; border: 1px solid #bbb;" +
      " border-radius: 4px; box-shadow: 0 4px 12px rgba(0, 0, 0, 0.2);";
    menu.hidden = true;
    document.body.appendChild(menu);
  }

  function menuItem(show) {
    var item = build("button", {type: "button", role: "menuitem"});
    item.style.cssText = "display: block; width: 100%; padding: 4px 8px; text-align: left; font: inherit;" +
      " color: inherit; background: none; border: 0; cursor: pointer;";
    var key = build("code", {}, show.key);
    item.append(build("span", {}, show.source + " "), key);
    item.addEventListener("click", function () {
      hideMenu();
      openDialog(show);
    });
    return item;
  }

  function showMenu(list, x, y) {
    if (!menu) buildMenu();
    menu.replaceChildren.apply(menu, list.map(menuItem));
    menu.hidden = false;

    var width = menu.offsetWidth;
    var height = menu.offsetHeight;
    menu.style.left = Math.max(0, Math.min(x, window.innerWidth - width)) + "px";
    menu.style.top = Math.max(0, Math.min(y, window.innerHeight - height)) + "px";
    menu.firstChild.focus();
  }

  function hideMenu() {
    if (menu) menu.hidden = true;
  }

  function insideAutochthon(target) {
    return target.closest && target.closest("[data-autochthon]");
  }

  function onClick(event) {
    if (!event.target.closest || insideAutochthon(event.target) || event.target.closest(FORM_CONTROLS)) return;
    var element = event.target.closest("[data-autochthon-key]");
    if (!element) return;

    event.preventDefault();
    event.stopPropagation();
    openDialog({key: element.getAttribute("data-autochthon-key"),
                locale: element.getAttribute("data-autochthon-locale")});
  }

  function onContextMenu(event) {
    if (event.shiftKey || insideAutochthon(event.target)) return;
    var list = showsAt(event.target);
    if (!list.length) return;

    event.preventDefault();
    showMenu(list, event.clientX, event.clientY);
  }

  function onPointerDown(event) {
    if (!menu || menu.hidden || menu.contains(event.target)) return;
    hideMenu();
  }

  function onKeyDown(event) {
    if (event.key === "Escape") hideMenu();
  }

  annotateText(document.head, function (parent, id) {
    record(null, id, parent.tagName === "TITLE" ? "page title" : "page text");
  });
  annotateText(document.body, markText);
  annotateAttributes();

  document.addEventListener("click", onClick, true);
  document.addEventListener("contextmenu", onContextMenu, true);
  document.addEventListener("pointerdown", onPointerDown, true);
  document.addEventListener("keydown", onKeyDown, true);
  window.addEventListener("blur", hideMenu);
  window.addEventListener("resize", hideMenu);
  window.addEventListener("scroll", hideMenu, true);
})();
