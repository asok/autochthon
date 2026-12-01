// Autochthon's translation dialog: a native <dialog> showing one key, its
// locale and its raw stored value (placeholders such as %{name} included),
// for the current locale only. Plain JS with no dependencies; every value is
// written to the DOM with textContent or .value, never as HTML.
//
//   AutochthonDialog.open({key: "shop.title", locale: "en", mountPoint: "/autochthon"})
(function () {
  "use strict";

  var dialog, keyField, localeField, textarea, error, adminLink, saveButton, current;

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

    error = element("p", {"data-autochthon": "error", role: "alert"});
    error.style.color = "#b00020";
    error.hidden = true;

    adminLink = element("a", {}, "Other locales");

    var cancelButton = element("button", {type: "button"}, "Cancel");
    saveButton = element("button", {type: "button"}, "Save & reload");
    cancelButton.addEventListener("click", function () { dialog.close(); });
    saveButton.addEventListener("click", save);

    var actions = element("p");
    actions.style.cssText = "display: flex; gap: 0.5rem; align-items: center;";
    adminLink.style.marginRight = "auto";
    actions.append(adminLink, cancelButton, saveButton);

    dialog.append(heading, textarea, error, actions);
    document.body.appendChild(dialog);
  }

  function showError(message) {
    error.textContent = message;
    error.hidden = false;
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
          textarea.disabled = saveButton.disabled = false;
          textarea.focus();
        });
      }, function () {
        if (request === current) showError("Could not load the translation.");
      });
  }

  function save() {
    saveButton.disabled = true;
    fetch(current.mountPoint + "/translations", {
      method: "POST",
      credentials: "same-origin",
      headers: {"Content-Type": "application/json", Accept: "application/json"},
      body: JSON.stringify({locale: current.locale, key: current.key, value: textarea.value})
    }).then(function (response) {
      if (response.ok) return window.location.reload();
      saveButton.disabled = false;
      return errorMessage(response).then(showError);
    }, function () {
      saveButton.disabled = false;
      showError("Could not save the translation.");
    });
  }

  function open(translation) {
    if (!dialog) build();
    current = translation;

    keyField.textContent = translation.key;
    localeField.textContent = translation.locale;
    adminLink.href = translation.mountPoint + "/";
    textarea.value = "";
    textarea.disabled = saveButton.disabled = true;
    error.hidden = true;

    if (!dialog.open) dialog.showModal();
    return load();
  }

  window.AutochthonDialog = {open: open};
})();
