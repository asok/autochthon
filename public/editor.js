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
  var menu;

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

  // Returns the text without its markers, calling found(id) for each visible
  // character inside a translation with the innermost one's id. `open` is
  // the stack of open translations, shared across the strings of one walk
  // so a translation can span several of them.
  function decode(text, open, found) {
    var visible = "";
    var i = 0;

    while (i < text.length) {
      var char = text.charAt(i);

      if (char === OPEN) {
        var separator = text.indexOf(SEPARATOR, i);
        if (separator === -1) { i += 1; continue; }
        open.push(decodeId(text.slice(i + 1, separator)));
        i = separator + 1;
      } else if (char === CLOSE) {
        open.pop();
        i += 1;
      } else {
        if (open.length && char.trim()) found(open[open.length - 1]);
        visible += char;
        i += 1;
      }
    }
    return visible;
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
  function annotateText(root, found) {
    var open = [];

    textNodes(root).forEach(function (node) {
      var text = node.nodeValue;
      var visible = decode(text, open, function (id) { found(node.parentElement, id); });
      if (visible !== text) node.nodeValue = visible;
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
        element.setAttribute(name, decode(attribute.value, [], function (id) {
          if (inHead) return record(null, id, element.tagName.toLowerCase() + " " + name);
          record(element, id, name);
          if (translated.indexOf(name) === -1) translated.push(name);
        }));
      });

      if (translated.length) element.setAttribute("data-autochthon-attributes", translated.join(" "));
    });
  }

  function openDialog(show) {
    window.AutochthonDialog.open({key: show.key, locale: show.locale, mountPoint: mountPoint});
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
