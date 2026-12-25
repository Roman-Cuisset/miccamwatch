"use strict";

(() => {
  const languageKey = "mcw-site-language";
  const codes = new Set(["en", "fr", "de", "es", "ru", "ja", "zh"]);
  for (const link of document.querySelectorAll("a[data-language]")) {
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
    } catch { /* English root stays a normal static page. */ }
  }

  // Accessible dropdown pickers (language & mobile menu)
  const pickers = [...document.querySelectorAll(".picker")];
  for (const picker of pickers) {
    picker.addEventListener("toggle", () => {
      if (picker.open) for (const other of pickers) if (other !== picker) other.open = false;
    });
    picker.addEventListener("keydown", (event) => {
      if (event.key === "Escape" && picker.open) {
        picker.open = false;
        picker.querySelector("summary")?.focus();
      }
    });
  }
  document.addEventListener("click", (event) => {
    for (const picker of pickers) if (picker.open && !picker.contains(event.target)) picker.open = false;
  });

  // Preserve historical home fragment anchors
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

  // Progressive copy button for code blocks
  const copyLabel = document.body.dataset.copyLabel || "Copy";
  const copiedLabel = document.body.dataset.copiedLabel || "Copied";
  for (const block of document.querySelectorAll(".code-block")) {
    const code = block.querySelector("code");
    if (!code) continue;
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "copy-btn";
    btn.textContent = copyLabel;
    btn.setAttribute("aria-label", copyLabel);
    btn.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(code.textContent);
        btn.textContent = copiedLabel;
        btn.classList.add("copied");
        setTimeout(() => {
          btn.textContent = copyLabel;
          btn.classList.remove("copied");
        }, 1600);
      } catch {
        const range = document.createRange();
        range.selectNodeContents(code);
        const sel = window.getSelection();
        sel.removeAllRanges();
        sel.addRange(range);
      }
    });
    block.appendChild(btn);
  }

  // Local documentation search (loads /assets/search-<lang>.js with zero fetch / zero CSP relaxation)
  const searchTriggers = [...document.querySelectorAll("[data-search-open]")];
  const modal = document.getElementById("mcw-search-modal");
  if (!searchTriggers.length || !modal) return;

  const input = modal.querySelector("input[type='search']");
  const resultsEl = modal.querySelector("[data-search-results]");
  const emptyEl = modal.querySelector("[data-search-empty]");
  const closeBtn = modal.querySelector("[data-search-close]");
  const lang = document.body.dataset.docLang || "en";
  let loaded = false;
  let activeIndex = -1;
  let lastTrigger = null;

  const loadIndex = () => new Promise((resolve) => {
    if (loaded || Array.isArray(window.mcwSearchIndex)) { loaded = true; resolve(); return; }
    const script = document.createElement("script");
    script.src = `/assets/search-${lang}.js`;
    script.onload = () => { loaded = true; resolve(); };
    script.onerror = () => resolve();
    document.head.appendChild(script);
  });

  const scoreItem = (item, terms) => {
    const title = item.title.toLowerCase();
    const section = (item.section || "").toLowerCase();
    const text = item.text.toLowerCase();
    let score = 0;
    for (const term of terms) {
      let hit = false;
      if (title.includes(term)) { score += 10; hit = true; }
      if (section.includes(term)) { score += 6; hit = true; }
      if (text.includes(term)) { score += 2; hit = true; }
      if (!hit) return 0;
    }
    return score;
  };

  const renderResults = (query) => {
    resultsEl.textContent = "";
    activeIndex = -1;
    const index = Array.isArray(window.mcwSearchIndex) ? window.mcwSearchIndex : [];
    const q = query.trim().toLowerCase();
    const terms = q ? q.split(/\s+/).filter(Boolean) : [];
    const matches = terms.length
      ? index.map((item) => ({ item, score: scoreItem(item, terms) })).filter((e) => e.score > 0).sort((a, b) => b.score - a.score).slice(0, 14)
      : index.filter((item) => item.kind === "page").slice(0, 10).map((item) => ({ item, score: 1 }));

    emptyEl.hidden = matches.length > 0;
    for (const { item } of matches) {
      const li = document.createElement("li");
      const a = document.createElement("a");
      a.href = item.url;
      a.setAttribute("role", "option");
      const meta = document.createElement("span");
      meta.className = "search-meta";
      meta.textContent = item.group + (item.section ? ` · ${item.title}` : "");
      const title = document.createElement("strong");
      title.textContent = item.section || item.title;
      const snippet = document.createElement("span");
      snippet.className = "search-snippet";
      snippet.textContent = item.text.length > 120 ? `${item.text.slice(0, 120)}…` : item.text;
      a.append(meta, title, snippet);
      a.addEventListener("click", () => close());
      li.appendChild(a);
      resultsEl.appendChild(li);
    }
  };

  const updateActive = () => {
    const links = [...resultsEl.querySelectorAll("a")];
    links.forEach((a, i) => a.setAttribute("aria-selected", i === activeIndex ? "true" : "false"));
    if (links[activeIndex]) links[activeIndex].scrollIntoView({ block: "nearest" });
  };

  const open = async (trigger) => {
    lastTrigger = trigger || document.activeElement;
    modal.hidden = false;
    document.body.style.overflow = "hidden";
    input.focus();
    await loadIndex();
    renderResults(input.value);
  };

  const close = () => {
    if (modal.hidden) return;
    modal.hidden = true;
    document.body.style.overflow = "";
    lastTrigger?.focus?.();
  };

  for (const trigger of searchTriggers) {
    trigger.addEventListener("click", () => open(trigger));
  }
  closeBtn?.addEventListener("click", close);
  modal.addEventListener("click", (event) => { if (event.target === modal) close(); });
  input.addEventListener("input", () => renderResults(input.value));
  input.addEventListener("keydown", (event) => {
    const links = [...resultsEl.querySelectorAll("a")];
    if (event.key === "Escape") { event.preventDefault(); close(); }
    else if (event.key === "ArrowDown" && links.length) { event.preventDefault(); activeIndex = (activeIndex + 1) % links.length; updateActive(); }
    else if (event.key === "ArrowUp" && links.length) { event.preventDefault(); activeIndex = (activeIndex - 1 + links.length) % links.length; updateActive(); }
    else if (event.key === "Enter" && activeIndex >= 0 && links[activeIndex]) { event.preventDefault(); location.href = links[activeIndex].href; close(); }
  });
  document.addEventListener("keydown", (event) => {
    const isCmdK = (event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k";
    const isSlash = event.key === "/" && !/INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName || "");
    if (isCmdK || isSlash) {
      event.preventDefault();
      open(document.activeElement);
    } else if (event.key === "Escape" && !modal.hidden) {
      close();
    }
  });
})();
