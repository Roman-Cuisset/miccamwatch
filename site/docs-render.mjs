import { escapeMarkup as e } from './localization.mjs';
import { docFigures, docGroups, docRoute, docSlugs, repoUrl, wingetPrUrl } from './docs-manifest.mjs';

const searchIcon = '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>';
const chevIcon = '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m7 10 5 5 5-5"/></svg>';

const badgeMap = {
  ok: 'badge-ok',
  partial: 'badge-partial',
  info: 'badge-info',
  no: 'badge-no',
  active: 'badge-active',
};

function interpolate(text, release) {
  return String(text)
    .replaceAll('{{VERSION}}', release.version)
    .replaceAll('{{WINDOWS_VERSION}}', release.windows.version)
    .replaceAll('{{WINGET_VERSION}}', release.details.wingetVersion || '—')
    .replaceAll('{{PUBLISHED}}', release.details.published)
    .replaceAll('{{SOURCE}}', release.source.slice(0, 12))
    .replaceAll('{{ASSEMBLY}}', release.assembly);
}

// Safe inline formatter: escapes HTML first, then converts `code`, **bold**, and [label](href)
function formatInline(raw, lang, release) {
  const escaped = e(interpolate(raw, release));
  // Preserve inline code segments first using placeholder tokens
  const codes = [];
  let out = escaped.replace(/`([^`]+)`/g, (_, code) => {
    const idx = codes.push(`<code>${code}</code>`) - 1;
    return `\u0000CODE${idx}\u0000`;
  });
  // Status badges [[ok:Available]]
  out = out.replace(/\[\[(ok|partial|info|no|active):([^\]]+)\]\]/g, (_, kind, label) =>
    `<span class="badge ${badgeMap[kind]}">${label}</span>`);
  // Links [label](url) — allow only https://, /, or #
  out = out.replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, label, rawHref) => {
    const href = rawHref
      .replaceAll('{lang}', lang)
      .replaceAll('{repo}', repoUrl)
      .replaceAll('{wingetPr}', wingetPrUrl);
    if (!/^(https:\/\/|\/|#)/.test(href)) return label;
    const isExt = href.startsWith('https://');
    return `<a href="${href}"${isExt ? ' rel="noopener noreferrer"' : ''}>${label}</a>`;
  });
  // Bold **text**
  out = out.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  // Restore code segments
  out = out.replace(/\u0000CODE(\d+)\u0000/g, (_, idx) => codes[Number(idx)]);
  return out;
}

function renderBlock(block, lang, release) {
  switch (block.type) {
    case 'p':
      return `<p>${formatInline(block.text, lang, release)}</p>`;
    case 'h3':
      return `<h3>${formatInline(block.text, lang, release)}</h3>`;
    case 'ul':
      return `<ul>${block.items.map((item) => `<li>${formatInline(item, lang, release)}</li>`).join('')}</ul>`;
    case 'ol':
      return `<ol>${block.items.map((item) => `<li>${formatInline(item, lang, release)}</li>`).join('')}</ol>`;
    case 'callout': {
      const tone = block.tone === 'warn' ? ' callout-warn' : block.tone === 'tip' ? ' callout-tip' : '';
      return `<aside class="callout${tone}"><strong>${formatInline(block.title, lang, release)}</strong><p>${formatInline(block.text, lang, release)}</p></aside>`;
    }
    case 'code': {
      const code = interpolate(block.content, release);
      return `<div class="code-block"><pre><code${block.lang ? ` data-lang="${e(block.lang)}"` : ''}>${e(code)}</code></pre></div>`;
    }
    case 'table':
      return `<div class="table-wrap" tabindex="0" role="region"><table><thead><tr>${
        block.headers.map((h) => `<th scope="col">${formatInline(h, lang, release)}</th>`).join('')
      }</tr></thead><tbody>${
        block.rows.map((row) => `<tr>${
          row.map((cell, ci) => ci === 0
            ? `<th scope="row">${formatInline(cell, lang, release)}</th>`
            : `<td>${formatInline(cell, lang, release)}</td>`).join('')
        }</tr>`).join('')
      }</tbody></table></div>`;
    case 'figure': {
      const spec = docFigures[block.image];
      if (!spec) throw new Error(`Unknown doc figure: ${block.image}`);
      const alt = e(interpolate(block.alt, release));
      const media = spec.single
        ? `<img src="${spec.single}" alt="${alt}" width="${spec.w}" height="${spec.h}" loading="lazy" decoding="async">`
        : `<img class="theme-media-light" src="${spec.light}" alt="${alt}" width="${spec.w}" height="${spec.h}" loading="lazy" decoding="async">` +
          `<img class="theme-media-dark" src="${spec.dark}" alt="${alt}" width="${spec.w}" height="${spec.h}" loading="lazy" decoding="async">`;
      return `<figure class="docs-figure"><div class="app-frame">${media}</div><figcaption>${formatInline(block.caption, lang, release)}</figcaption></figure>`;
    }
    case 'faq':
      return `<div class="faq-list">${
        block.items.map((item) => `<details><summary>${formatInline(item.q, lang, release)}</summary><p>${formatInline(item.a, lang, release)}</p></details>`).join('')
      }</div>`;
    case 'links':
      return `<div class="text-links">${
        block.items.map((item) => {
          const href = item.href.replaceAll('{lang}', lang).replaceAll('{repo}', repoUrl).replaceAll('{wingetPr}', wingetPrUrl);
          return `<a href="${e(href)}">${e(interpolate(item.label, release))}</a>`;
        }).join('')
      }</div>`;
    default:
      throw new Error(`Unknown doc block type: ${block.type}`);
  }
}

export function validateDocCatalog(doc, code, master) {
  if (!doc || typeof doc !== 'object') throw new Error(`Invalid doc catalog: ${code}`);
  const requiredTop = ['ui', 'groups', 'hub', 'pages'];
  for (const key of requiredTop) {
    if (!Object.hasOwn(doc, key)) throw new Error(`Missing docs key "${key}" in ${code}`);
  }
  for (const slug of docSlugs) {
    const page = doc.pages[slug];
    const refPage = master.pages[slug];
    if (!page) throw new Error(`Missing doc page "${slug}" in ${code}`);
    if (!page.title?.trim() || !page.description?.trim() || !Array.isArray(page.sections)) {
      throw new Error(`Invalid doc page "${slug}" in ${code}`);
    }
    if (page.sections.length !== refPage.sections.length) {
      throw new Error(`Section count mismatch for "${slug}" in ${code}: expected ${refPage.sections.length}, got ${page.sections.length}`);
    }
    for (let i = 0; i < page.sections.length; i++) {
      if (page.sections[i].id !== refPage.sections[i].id) {
        throw new Error(`Section id mismatch for "${slug}"[${i}] in ${code}`);
      }
      if (!page.sections[i].title?.trim() || !Array.isArray(page.sections[i].blocks)) {
        throw new Error(`Invalid section "${page.sections[i].id}" in ${code}/${slug}`);
      }
    }
  }
  for (const key of Object.keys(master.ui)) {
    if (typeof doc.ui[key] !== 'string' || !doc.ui[key].trim()) {
      throw new Error(`Missing docs UI key "${key}" in ${code}`);
    }
  }
  return doc;
}

function renderSidebarNav(doc, lang, activeSlug) {
  return docGroups.map((group) => `<div class="docs-nav-group">
    <h2>${e(doc.groups[group.id])}</h2>
    <ul>${group.pages.map((slug) => `<li><a href="${docRoute(lang, slug)}"${slug === activeSlug ? ' aria-current="page"' : ''}>${e(doc.pages[slug].navTitle || doc.pages[slug].title)}</a></li>`).join('')}</ul>
  </div>`).join('');
}

export function renderSearchModal(doc) {
  return `<div class="search-backdrop" id="mcw-search-modal" role="dialog" aria-modal="true" aria-label="${e(doc.ui.searchLabel)}" hidden>
    <div class="search-dialog">
      <div class="search-input-row">
        ${searchIcon}
        <input type="search" placeholder="${e(doc.ui.searchPlaceholder)}" aria-label="${e(doc.ui.searchLabel)}" autocomplete="off" spellcheck="false">
        <button type="button" class="search-close" data-search-close>Esc</button>
      </div>
      <ul class="search-results" role="listbox" data-search-results></ul>
      <p class="search-empty" data-search-empty hidden>${e(doc.ui.searchEmpty)}</p>
    </div>
  </div>`;
}

function renderMobileNav(doc, lang, activeSlug) {
  return `<details class="docs-mobile-nav">
    <summary><span>${e(doc.ui.menuLabel)}</span>${chevIcon}</summary>
    <div class="docs-mobile-body">
      <button type="button" class="docs-search-btn" data-search-open><span class="left">${searchIcon}<span>${e(doc.ui.searchPlaceholder)}</span></span><kbd>/</kbd></button>
      <div class="docs-nav-group"><ul><li><a href="${docRoute(lang)}"${!activeSlug ? ' aria-current="page"' : ''}>${e(doc.hub.navTitle)}</a></li></ul></div>
      ${renderSidebarNav(doc, lang, activeSlug)}
    </div>
  </details>`;
}

export function renderDocsHub({ doc, lang, release }) {
  const sidebar = `<aside class="docs-sidebar" aria-label="${e(doc.ui.menuLabel)}">
    <button type="button" class="docs-search-btn" data-search-open><span class="left">${searchIcon}<span>${e(doc.ui.searchPlaceholder)}</span></span><kbd>Ctrl+K</kbd></button>
    <div class="docs-nav-group"><ul><li><a href="${docRoute(lang)}" aria-current="page">${e(doc.hub.navTitle)}</a></li></ul></div>
    ${renderSidebarNav(doc, lang, '')}
  </aside>`;

  const groupCards = docGroups.map((group) => `<section class="docs-section">
    <h2>${e(doc.groups[group.id])}</h2>
    <div class="grid docs-grid">${group.pages.map((slug) => {
      const page = doc.pages[slug];
      return `<a class="card card-link" href="${docRoute(lang, slug)}">
        <h3>${e(page.title)}</h3>
        <p>${e(interpolate(page.summary || page.description, release))}</p>
        <span class="card-foot">${e(doc.ui.readGuide)} →</span>
      </a>`;
    }).join('')}</div>
  </section>`).join('');

  return `<main id="contenu">
    <section class="page-intro"><div class="wrap">
      <p class="kicker">${e(doc.hub.kicker)} · v${e(release.version)}</p>
      <h1>${e(doc.hub.title)}</h1>
      <p class="lead">${e(interpolate(doc.hub.lead, release))}</p>
      <div class="actions actions-start mt-lg">
        <button type="button" class="action action-secondary" data-search-open>${searchIcon}${e(doc.ui.searchPlaceholder)}</button>
        <a class="action action-primary" href="${docRoute(lang, 'getting-started')}">${e(doc.ui.startHere)} →</a>
      </div>
    </div></section>
    <div class="docs-shell docs-shell-hub">
      ${renderMobileNav(doc, lang, '')}
      ${sidebar}
      <div class="docs-hub-content">
        ${groupCards}
        <aside class="callout callout-tip">
          <strong>${e(doc.hub.techTitle)}</strong>
          <p>${formatInline(doc.hub.techText, lang, release)}</p>
        </aside>
      </div>
    </div>
    ${renderSearchModal(doc)}
  </main>`;
}

export function renderDocPage({ doc, lang, slug, release }) {
  const page = doc.pages[slug];
  const idx = docSlugs.indexOf(slug);
  const prevSlug = idx > 0 ? docSlugs[idx - 1] : null;
  const nextSlug = idx < docSlugs.length - 1 ? docSlugs[idx + 1] : null;
  const group = docGroups.find((g) => g.pages.includes(slug));

  const sidebar = `<aside class="docs-sidebar" aria-label="${e(doc.ui.menuLabel)}">
    <button type="button" class="docs-search-btn" data-search-open><span class="left">${searchIcon}<span>${e(doc.ui.searchPlaceholder)}</span></span><kbd>Ctrl+K</kbd></button>
    <div class="docs-nav-group"><ul><li><a href="${docRoute(lang)}">${e(doc.hub.navTitle)}</a></li></ul></div>
    ${renderSidebarNav(doc, lang, slug)}
  </aside>`;

  const toc = `<aside class="docs-toc" aria-label="${e(doc.ui.onThisPage)}">
    <h2>${e(doc.ui.onThisPage)}</h2>
    <ul>${page.sections.map((s) => `<li><a href="#${e(s.id)}">${e(s.title)}</a></li>`).join('')}</ul>
  </aside>`;

  const sections = page.sections.map((s) => `<section class="docs-section" id="${e(s.id)}">
    <h2>${e(s.title)}</h2>
    ${s.blocks.map((b) => renderBlock(b, lang, release)).join('')}
  </section>`).join('');

  const pager = `<nav class="docs-pager" aria-label="${e(doc.ui.pagination)}">
    ${prevSlug ? `<a class="pager-card" href="${docRoute(lang, prevSlug)}"><span>← ${e(doc.ui.previous)}</span><strong>${e(doc.pages[prevSlug].navTitle || doc.pages[prevSlug].title)}</strong></a>` : '<div></div>'}
    ${nextSlug ? `<a class="pager-card pager-next" href="${docRoute(lang, nextSlug)}"><span>${e(doc.ui.next)} →</span><strong>${e(doc.pages[nextSlug].navTitle || doc.pages[nextSlug].title)}</strong></a>` : ''}
  </nav>`;

  return `<main id="contenu">
    <div class="docs-shell">
      ${renderMobileNav(doc, lang, slug)}
      ${sidebar}
      <article class="docs-article">
        <nav class="docs-breadcrumb" aria-label="Breadcrumb">
          <a href="${docRoute(lang)}">${e(doc.hub.navTitle)}</a>
          <span aria-hidden="true">/</span>
          <span>${e(doc.groups[group.id])}</span>
        </nav>
        <header>
          <h1>${e(page.title)}</h1>
          <p class="lead">${e(interpolate(page.description, release))}</p>
        </header>
        ${sections}
        ${pager}
      </article>
      ${toc}
    </div>
    ${renderSearchModal(doc)}
  </main>`;
}

function stripInline(raw, release) {
  return interpolate(raw, release)
    .replace(/\[\[(?:ok|partial|info|no|active):([^\]]+)\]\]/g, '$1')
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
}

export function buildSearchIndex(doc, lang, release) {
  const entries = [];
  for (const group of docGroups) {
    const groupLabel = doc.groups[group.id];
    for (const slug of group.pages) {
      const page = doc.pages[slug];
      entries.push({
        kind: 'page',
        group: groupLabel,
        title: page.title,
        section: '',
        url: docRoute(lang, slug),
        text: stripInline(page.description, release),
      });
      for (const section of page.sections) {
        const parts = [];
        for (const block of section.blocks) {
          if (block.type === 'p' || block.type === 'h3') parts.push(stripInline(block.text, release));
          else if (block.type === 'ul' || block.type === 'ol') parts.push(block.items.map((x) => stripInline(x, release)).join(' '));
          else if (block.type === 'callout') parts.push(stripInline(`${block.title} ${block.text}`, release));
          else if (block.type === 'faq') parts.push(block.items.map((x) => stripInline(`${x.q} ${x.a}`, release)).join(' '));
          else if (block.type === 'code') parts.push(interpolate(block.content, release).replace(/\s+/g, ' '));
          else if (block.type === 'table') parts.push(block.rows.flat().map((x) => stripInline(x, release)).join(' '));
        }
        const joined = parts.join(' ').replace(/\s+/g, ' ').trim();
        entries.push({
          kind: 'section',
          group: groupLabel,
          title: page.title,
          section: section.title,
          url: `${docRoute(lang, slug)}#${section.id}`,
          text: joined.slice(0, 1200),
        });
      }
    }
  }
  // Safe JS payload loaded via <script src="/assets/search-<lang>.js">
  const safeJson = JSON.stringify(entries).replace(/</g, '\\u003c');
  return `window.mcwSearchIndex=${safeJson};\n`;
}
