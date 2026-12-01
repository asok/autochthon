// Autochthon's in-context editor. The server wraps each translation rendered
// in edit mode in invisible markers (see Autochthon::Annotator):
//
//   OPEN, the id in binary (ZERO WIDTH SPACE = 0, ZERO WIDTH NON-JOINER = 1),
//   SEPARATOR, the text, CLOSE
//
// and maps each id to {key, locale} in the #autochthon-keys JSON block. This
// script strips the markers from the page's text, marks every element holding
// translated text with data-autochthon-key/-locale, and opens AutochthonDialog
// (dialog.js) when such an element is clicked.
(function () {
  "use strict";

  var OPEN = String.fromCharCode(0x2063);
  var SEPARATOR = String.fromCharCode(0x2062);
  var CLOSE = String.fromCharCode(0x2064);
  var ZERO = String.fromCharCode(0x200B);
  var ONE = String.fromCharCode(0x200C);
  var SKIPPED = {SCRIPT: true, STYLE: true, NOSCRIPT: true, TEMPLATE: true};

  var mountPoint = document.currentScript.getAttribute("data-mount-point");
  var table = JSON.parse(document.getElementById("autochthon-keys").textContent);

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

  function mark(element, id) {
    var translation = table[id];
    if (!translation || element.hasAttribute("data-autochthon-key")) return;

    element.setAttribute("data-autochthon-key", translation.key);
    element.setAttribute("data-autochthon-locale", translation.locale);
  }

  // Walks the text in document order with a stack of open translations, so a
  // translation spanning several elements (an _html value) or nested in
  // another (an interpolated translation) marks every element it shows in.
  function annotate(root) {
    var open = [];

    textNodes(root).forEach(function (node) {
      var text = node.nodeValue;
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
          if (open.length && char.trim()) mark(node.parentElement, open[open.length - 1]);
          visible += char;
          i += 1;
        }
      }

      if (visible !== text) node.nodeValue = visible;
    });
  }

  function onClick(event) {
    var element = event.target.closest && event.target.closest("[data-autochthon-key]");
    if (!element || element.closest("[data-autochthon=dialog]")) return;

    event.preventDefault();
    event.stopPropagation();
    window.AutochthonDialog.open({
      key: element.getAttribute("data-autochthon-key"),
      locale: element.getAttribute("data-autochthon-locale"),
      mountPoint: mountPoint
    });
  }

  annotate(document.body);
  document.addEventListener("click", onClick, true);
})();
