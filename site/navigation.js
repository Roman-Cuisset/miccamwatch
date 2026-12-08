"use strict";

(() => {
  const languageKey = "mcw-site-language";
  const codes = new Set(["en", "fr", "de", "es", "ru", "ja", "zh"]);
  const links = document.querySelectorAll("a[data-language]");
  for (const link of links) {
    link.addEventListener("click", () => {
      try { localStorage.setItem(languageKey, link.dataset.language); } catch { /* Links remain usable. */ }
    });
  }
  if (location.pathname === "/") {
    try {
      const saved = localStorage.getItem(languageKey);
      if (codes.has(saved) && saved !== "en") {
        location.replace(`/${saved}/${location.search}${location.hash}`);
        return;
      }
    } catch { /* The English root remains an ordinary static page. */ }
  }

  const pickers = [...document.querySelectorAll(".picker")];
  for (const picker of pickers) {
    picker.addEventListener("toggle", () => {
      if (picker.open) for (const other of pickers) if (other !== picker) other.open = false;
    });
    picker.addEventListener("keydown", (event) => {
      if (event.key === "Escape" && picker.open) {
        picker.open = false;
        picker.querySelector("summary").focus();
      }
    });
  }
  document.addEventListener("click", (event) => {
    for (const picker of pickers) if (picker.open && !picker.contains(event.target)) picker.open = false;
  });

  const { legacyAnchors, reference } = document.body.dataset;
  if (legacyAnchors && reference) {
    const anchors = new Set(legacyAnchors.split(" "));
    const continueToReference = () => {
      const id = location.hash.slice(1);
      if (anchors.has(id) && !document.getElementById(id)) location.replace(reference + location.hash);
    };
    continueToReference();
    window.addEventListener("hashchange", continueToReference);
  }
})();
