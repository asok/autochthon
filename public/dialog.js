// Autochthon's translation dialog: a native <dialog> showing one key, its
// locale and its raw stored value (placeholders such as %{name} included),
// for the current locale only, and the interpolation variables it uses. Plain
// JS with no dependencies; every value is written to the DOM with textContent
// or .value, never as HTML.
//
//   AutochthonDialog.open({key: "shop.title", locale: "en", mountPoint: "/autochthon"})
//
// "Save & reload" stores the value and reloads the page. Passing onSave adds a
// plain "Save" that stores the value, closes the dialog and calls
// onSave({key, locale, value}), leaving the page to show the change itself.
(function () {
  "use strict";

  var dialog, keyField, localeField, textarea, variables, error, adminLink, saveButton, reloadButton, current;

  // I18n's placeholders: %{name} and the formatted %<name>.2f style, with
  // its format (editor.js also treats these as interpolations).
  var VARIABLE = /%\{[^}]*\}|%<[^>]*>[-+ 0#]*\d*(?:\.\d+)?[a-zA-Z]?/g;

  function element(tag, attributes, text) {
    var node = document.createElement(tag);
    Object.keys(attributes || {}).forEach(function (name) { node.setAttribute(name, attributes[name]); });
    if (text) node.textContent = text;
    return node;
  }

  function build() {
    dialog = element("dialog", {"data-autochthon": "dialog", "aria-label": "Edit translation"});
    dialog.style.cssText = "max-width: 36rem; width: 90%; font: 14px/1.4 system-ui, sans-serif; color: #222; background: #fff;";

    var heading = element("p");
    keyField = element("code", {"data-autochthon": "key"});
    localeField = element("span", {"data-autochthon": "locale"});
    heading.append(keyField, " (", localeField, ")");

    textarea = element("textarea", {rows: "4", "aria-label": "Value"});
    textarea.style.cssText = "box-sizing: border-box; width: 100%; font: inherit;";

    variables = element("p", {"data-autochthon": "variables"});
    variables.hidden = true;

    error = element("p", {"data-autochthon": "error", role: "alert"});
    error.style.color = "#b00020";
    error.hidden = true;

    adminLink = element("a", {}, "Other locales");

    var cancelButton = element("button", {type: "button"}, "Cancel");
    saveButton = element("button", {type: "button"}, "Save");
    reloadButton = element("button", {type: "button"}, "Save & reload");
    cancelButton.addEventListener("click", function () { dialog.close(); });
    saveButton.addEventListener("click", function () { save(closeAndNotify); });
    reloadButton.addEventListener("click", function () { save(function () { window.location.reload(); }); });

    var actions = element("p");
    actions.style.cssText = "display: flex; gap: 0.5rem; align-items: center;";
    adminLink.style.marginRight = "auto";
    actions.append(adminLink, cancelButton, saveButton, reloadButton);

    dialog.append(heading, textarea, variables, error, actions);
    document.body.appendChild(dialog);
  }

  function showError(message) {
    error.textContent = message;
    error.hidden = false;
  }

  // Lists each distinct placeholder of the value, as written, so editors
  // keep them.
  function showVariables(value) {
    var found = [];
    (value.match(VARIABLE) || []).forEach(function (match) {
      if (found.indexOf(match) === -1) found.push(match);
    });

    var items = [];
    found.forEach(function (match, index) {
      if (index) items.push(" ");
      items.push(element("code", {}, match));
    });
    variables.replaceChildren.apply(variables, found.length ? ["Variables: "].concat(items) : []);
    variables.hidden = !found.length;
  }

  function setBusy(busy) {
    textarea.disabled = saveButton.disabled = reloadButton.disabled = busy;
  }

  function errorMessage(response) {
    return response.json()
      .then(function (body) { return body.error; }, function () { return null; })
      .then(function (message) { return message || "Request failed (" + response.status + ")"; });
  }

  function load() {
    var request = current;
    var url = current.mountPoint + "/translations/lookup?locale=" + encodeURIComponent(current.locale) +
      "&key=" + encodeURIComponent(current.key);

    return fetch(url, {headers: {Accept: "application/json"}, credentials: "same-origin"})
      .then(function (response) {
        if (request !== current) return;
        if (!response.ok) return errorMessage(response).then(showError);

        return response.json().then(function (translation) {
          if (request !== current) return;
          textarea.value = translation.value;
          showVariables(translation.value);
          setBusy(false);
          textarea.focus();
        });
      }, function () {
        if (request === current) showError("Could not load the translation.");
      });
  }

  // Stores the value, then calls afterSave({key, locale, value}).
  function save(afterSave) {
    var request = current;
    var translation = {key: current.key, locale: current.locale, value: textarea.value};
    setBusy(true);

    fetch(current.mountPoint + "/translations", {
      method: "POST",
      credentials: "same-origin",
      headers: {"Content-Type": "application/json", Accept: "application/json"},
      body: JSON.stringify(translation)
    }).then(function (response) {
      if (request !== current) return;
      if (response.ok) return afterSave(translation);
      setBusy(false);
      return errorMessage(response).then(showError);
    }, function () {
      if (request !== current) return;
      setBusy(false);
      showError("Could not save the translation.");
    });
  }

  function closeAndNotify(translation) {
    var onSave = current.onSave;
    dialog.close();
    onSave(translation);
  }

  function open(translation) {
    if (!dialog) build();
    current = translation;

    keyField.textContent = translation.key;
    localeField.textContent = translation.locale;
    adminLink.href = translation.mountPoint + "/";
    textarea.value = "";
    setBusy(true);
    saveButton.hidden = typeof translation.onSave !== "function";
    showVariables("");
    error.hidden = true;

    if (!dialog.open) dialog.showModal();
    return load();
  }

  window.AutochthonDialog = {open: open};
})();
