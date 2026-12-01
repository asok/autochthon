// Autochthon's admin page: opens the shared translation dialog (dialog.js)
// for a row's Edit button and, once saved, shows the new value in that row.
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

  // Picking a locale applies the filter straight away.
  document.addEventListener("change", function (event) {
    var select = event.target.closest("select[data-autochthon-submit]");
    if (select && select.form) select.form.requestSubmit();
  });
})();
