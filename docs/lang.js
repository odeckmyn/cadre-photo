// Shows the page in French or English: the visitor's choice, else the browser's language.
(function () {
  var root = document.documentElement;
  var saved = null;
  try { saved = localStorage.getItem("lang"); } catch (e) {}
  var lang = saved || ((navigator.language || "fr").toLowerCase().indexOf("fr") === 0 ? "fr" : "en");

  function apply(next) {
    lang = next;
    root.setAttribute("data-lang", lang);
    root.setAttribute("lang", lang);
    var title = root.getAttribute("data-title-" + lang);
    if (title) document.title = title;
  }
  apply(lang);

  document.addEventListener("DOMContentLoaded", function () {
    var button = document.querySelector(".lang");
    if (!button) return;
    button.addEventListener("click", function () {
      apply(lang === "fr" ? "en" : "fr");
      try { localStorage.setItem("lang", lang); } catch (e) {}
    });
  });
})();
