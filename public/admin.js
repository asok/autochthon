// Autochthon's admin page: opens the shared translation dialog (dialog.js)
// for a row's Edit button and, once saved, shows the new value in that row.
// The header's button turns edit mode on or off for this browser.
// The page itself is server-rendered; search and the locale filter are a
// plain GET form. Values are written with textContent, never as HTML.
(function () {
  "use strict";

  var mountPoint = document.body.getAttribute("data-mount-point") || "";

  document.addEventListener("click", function (event) {
    var button = event.target.closest("button[data-key][data-locale]");
    if (!button) return;

    var row = button.closest("tr");
    window.AutochthonDialog.open({
      key: button.getAttribute("data-key"),
      locale: button.getAttribute("data-locale"),
      mountPoint: mountPoint,
      onSave: function (translation) {
        row.querySelector("td.value").textContent = translation.value;
        row.classList.add("saved");
        button.focus();
      }
    });
  });

  // Sets the edit-mode cookie, then reloads so the header shows the state
  // the server now sees.
  document.addEventListener("click", function (event) {
    var button = event.target.closest("button[data-autochthon-edit-mode]");
    if (!button) return;

    var error = document.querySelector('[data-autochthon="edit-mode-error"]');
    button.disabled = true;
    error.hidden = true;

    fetch(mountPoint + "/edit_mode", {
      method: "POST",
      credentials: "same-origin",
      headers: {"Content-Type": "application/json", Accept: "application/json"},
      body: JSON.stringify({enabled: button.getAttribute("data-autochthon-edit-mode") === "true"})
    }).then(function (response) {
      if (response.ok) return window.location.reload();
      return response.json().then(function (body) { return body.error; }, function () { return null; })
        .then(function (message) { fail(message || "Request failed (" + response.status + ")"); });
    }, function () {
      fail("Could not change edit mode.");
    });

    function fail(message) {
      error.textContent = message;
      error.hidden = false;
      button.disabled = false;
    }
  });

  // Picking a locale applies the filter straight away.
  document.addEventListener("change", function (event) {
    var select = event.target.closest("select[data-autochthon-submit]");
    if (select && select.form) select.form.requestSubmit();
  });
})();
