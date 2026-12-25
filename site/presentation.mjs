import { escapeMarkup as e, htmlLanguage, languages } from './localization.mjs';
import { docGroups, docRoute, repoUrl, wingetPrUrl } from './docs-manifest.mjs';
import { renderDocPage, renderDocsHub } from './docs-render.mjs';

export const mainPages = ['index.html', 'features.html', 'download.html', 'documentation.html', 'news.html'];
const repo = repoUrl;
const iconPaths = {
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5"/>',
  wave: '<path d="M2 12h4l3-7 5 14 3-7h5"/>',
  mic: '<rect x="9" y="2" width="6" height="13" rx="3"/><path d="M5 10v2a7 7 0 0 0 14 0v-2m-7 9v3m-3 0h6"/>',
  camera: '<rect x="3" y="6" width="13" height="12" rx="2"/><path d="m16 10 5-3v10l-5-3"/>',
  shield: '<path d="M12 22c5-2.5 8-5.8 8-10V5l-8-3-8 3v7c0 4.2 3 7.5 8 10Z"/><path d="m8 12 3 3 5-6"/>',
  bell: '<path d="M18 8a6 6 0 0 0-12 0c0 7-2 7-2 9h16c0-2-2-2-2-9m-8 12a2 2 0 0 0 4 0"/>',
  history: '<path d="M4 12a8 8 0 1 1 2.34 5.66M1 9l3 3 3-3m5-2v5l3 2"/>',
  window: '<rect x="3" y="4" width="18" height="15" rx="2"/><path d="M3 8h18m-14-2h1m2 0h1m1 13v3m-4 0h8"/>',
  terminal: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="m7 9 3 3-3 3m6 0h4"/>',
  layers: '<path d="m12 3 9 5-9 5-9-5 9-5Zm-9 9 9 5 9-5M3 16l9 5 9-5"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18m-9-9a18 18 0 0 1 0 18m0-18a18 18 0 0 0 0 18"/>',
  book: '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2Z"/>',
  ext: '<path d="M7 17 17 7M9 7h8v8"/>',
  chevron: '<path d="m7 10 5 5 5-5"/>',
  menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
};
const icon = (name, cls = 'icon') => `<svg class="${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${iconPaths[name]}</svg>`;

const featureIds = ['microphone', 'camera', 'controls', 'notifications', 'history', 'desktop', 'observation', 'attribution', 'profiles', 'resident', 'cli'];
const featureIcons = ['mic', 'camera', 'shield', 'bell', 'history', 'window', 'wave', 'layers', 'layers', 'window', 'terminal'];
const platformIds = ['windows', 'linux', 'macos'];
const platformNames = ['Windows', 'Linux', 'macOS'];

const gallerySpecs = [
  { file: 'v024-overview-light.webp', w: 835, h: 524, photoIdx: 0 },
  { file: 'v024-overview-dark.webp', w: 836, h: 524, photoIdx: 1 },
  { file: 'v024-controls-dark.webp', w: 1136, h: 712, photoIdx: 2 },
  { file: 'v024-history-dark.webp', w: 836, h: 524, photoIdx: 3 },
  { file: 'v024-settings-dark.webp', w: 835, h: 524, photoIdx: 4 },
  { file: 'flutter-tray.webp', w: 367, h: 282, photoIdx: 5 },
];

const route = (lang, page = '') => `/${lang}/${page}`;
const releaseLink = (version) => `${repo}/releases/tag/v${version}`;
const assetLink = (version, name) => `${repo}/releases/download/v${version}/${name}`;
const button = (href, label, kind = 'primary', graphic = '') =>
  `<a class="action action-${kind}" href="${e(href)}">${graphic ? icon(graphic) : ''}${e(label)}</a>`;
const split = (row) => row.split('|');

const byKind = {
  windows: [['windows-x86_64.msi', 'x64', 'MSI'], ['windows-x86_64.zip', 'x64', 'ZIP']],
  linux: [['linux-x86_64.tar.gz', 'x64', 'TAR.GZ'], ['linux-aarch64.tar.gz', 'ARM64', 'TAR.GZ']],
  macos: [['macos-aarch64.dmg', 'Apple Silicon', 'DMG'], ['macos-x86_64.dmg', 'Intel', 'DMG'],
    ['macos-aarch64.tar.gz', 'Apple Silicon', 'TAR.GZ'], ['macos-x86_64.tar.gz', 'Intel', 'TAR.GZ']],
};

function sectionIntro(label, title, lead) {
  return `<section class="page-intro"><div class="wrap"><p class="kicker">${e(label)}</p><h1>${e(title)}</h1><p class="lead">${e(lead)}</p></div></section>`;
}

function heading(title, link = '', subtitle = '') {
  return `<div class="section-head"><div><h2>${e(title)}</h2>${subtitle ? `<p>${e(subtitle)}</p>` : ''}</div>${link}</div>`;
}

function brand(lang) {
  return `<a class="brand" href="${route(lang)}"><img src="/assets/mark.svg" width="28" height="28" alt=""><span>MicCamWatch</span></a>`;
}

function stableChip(t, release, asLink = false) {
  const inner = `<span class="status-dot"></span>v${e(release.version)} · ${e(t.stable)}`;
  return asLink
    ? `<a class="release-chip" href="${releaseLink(release.version)}">${inner}</a>`
    : `<span class="release-chip">${inner}</span>`;
}

function shell({ lang, file, title, description, body, t, catalog, doc, legacyIds = [] }) {
  const isDocPage = file.startsWith('docs/');
  const currentSection = isDocPage ? 'documentation' : file.slice(0, -5);
  const navEntries = [
    ['', t.nav[0], 'index'],
    ['features', t.nav[1], 'features'],
    ['download', t.nav[2], 'download'],
    ['documentation', t.nav[3], 'documentation'],
    ['privacy', t.nav[5], 'privacy'],
    ['news', t.nav[4], 'news'],
  ];
  const links = navEntries.map(([slug, label, key]) =>
    `<a href="${route(lang, slug)}"${currentSection === key ? ' aria-current="page"' : ''}>${e(label)}</a>`).join('');
  const desktopLinks = `${links}<a href="${repo}" rel="noopener noreferrer">GitHub${icon('ext', 'ext-icon')}</a>`;
  const mobileLinks = `${links}<a href="${repo}" rel="noopener noreferrer">GitHub</a>`;

  const language = languages.find((item) => item.code === lang);
  const currentLanguage = `<span class="sr-only">${e(catalog.messages['ui.language-navigation'])} </span><span lang="${htmlLanguage(lang)}">${e(language.code.toUpperCase())}</span>`;
  const titleText = file === 'index.html' ? `MicCamWatch — ${title}` : `${title} · MicCamWatch`;
  const docAttrs = doc
    ? ` data-doc-lang="${lang}" data-copy-label="${e(doc.ui.copy)}" data-copied-label="${e(doc.ui.copied)}"`
    : '';
  const legacyAttr = legacyIds.length
    ? ` data-legacy-anchors="${e(legacyIds.join(' '))}" data-reference="${route(lang, 'reference')}"`
    : '';

  const footerDocLinks = doc
    ? docGroups[0].pages.concat(docGroups[1].pages.slice(0, 1)).map((slug) =>
      `<li><a href="${docRoute(lang, slug)}">${e(doc.pages[slug].navTitle || doc.pages[slug].title)}</a></li>`).join('')
    : `<li><a href="${route(lang, 'documentation')}">${e(t.nav[3])}</a></li>`;

  const footerRefLinks = doc
    ? docGroups[2].pages.map((slug) =>
      `<li><a href="${docRoute(lang, slug)}">${e(doc.pages[slug].navTitle || doc.pages[slug].title)}</a></li>`).join('')
    : `<li><a href="${route(lang, 'reference')}">${e(t.technical)}</a></li>`;

  return `<!doctype html>
<html lang="${htmlLanguage(lang)}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <title>${e(titleText)}</title>
  <meta name="description" content="${e(description)}">
  <meta property="og:type" content="${file === 'index.html' ? 'website' : 'article'}">
  <meta property="og:title" content="${e(titleText)}">
  <meta property="og:description" content="${e(description)}">
  <meta property="og:site_name" content="MicCamWatch">
  <meta property="og:locale" content="${e(catalog.ogLocale)}">
  <meta name="twitter:card" content="summary_large_image">
  <meta property="og:image:alt" content="${e(split(t.photos[0])[1])}">
  <!-- MCW_ORIGIN_META -->
  <link rel="icon" href="/assets/favicon.png" type="image/png" sizes="96x96">
  <link rel="icon" href="/assets/mark.svg" type="image/svg+xml">
  <script src="/theme.js"></script>
  <link rel="stylesheet" href="/design.css">
  <script src="/navigation.js" defer></script>
</head>
<body${legacyAttr}${docAttrs}>
  <a class="skip-link" href="#contenu">${e(catalog.messages['home.a.skip-link'])}</a>
  <header class="masthead">
    <div class="wrap masthead-inner">
      ${brand(lang)}
      <nav class="desktop-nav" aria-label="${e(t.menu)}">${desktopLinks}</nav>
      <div class="head-tools">
        <details class="picker language-picker">
          <summary>${icon('globe')}${currentLanguage}${icon('chevron', 'icon chevron')}</summary>
          <nav aria-label="${e(catalog.messages['ui.language-navigation'])}">__MCW_LANGUAGE_LINKS__</nav>
        </details>
        __MCW_THEME_CONTROL__
        <details class="picker mobile-menu">
          <summary aria-label="${e(t.menu)}">${icon('menu')}</summary>
          <nav aria-label="${e(t.menu)}">${mobileLinks}</nav>
        </details>
      </div>
    </div>
  </header>
  ${body}
  <footer class="footer"><div class="wrap">
    <div class="footer-main">
      <div class="footer-brand">${brand(lang)}<p>${e(t.footer)}</p></div>
      <div class="footer-col"><h2>MicCamWatch</h2><ul>${navEntries.map(([slug, label]) => `<li><a href="${route(lang, slug)}">${e(label)}</a></li>`).join('')}</ul></div>
      <div class="footer-col"><h2>${e(t.nav[3])}</h2><ul><li><a href="${route(lang, 'documentation')}">${e(doc ? doc.hub.navTitle : t.nav[3])}</a></li>${footerDocLinks}</ul></div>
      <div class="footer-col"><h2>${e(t.technical)}</h2><ul>${footerRefLinks}<li><a href="${route(lang, 'reference')}">${e(t.technical)}</a></li></ul></div>
    </div>
    <div class="footer-bottom">
      <span>© 2026 Roman Cuisset</span>
      <div><a href="${repo}">GitHub</a><a href="${repo}/blob/main/LICENSE">MIT</a><a href="${repo}/issues">${e(t.issue)}</a><a href="${route(lang, 'privacy')}">${e(t.nav[5])}</a></div>
    </div>
  </div></footer>
</body></html>
`;
}

function featureCard(t, lang, row, index, linked) {
  const [title, description] = split(row);
  return `<article class="card" id="${featureIds[index]}"><span class="icon-box">${icon(featureIcons[index])}</span>
    <${linked ? 'h3' : 'h2'}>${linked ? `<a href="${route(lang, 'features')}#${featureIds[index]}">${e(title)}</a>` : e(title)}</${linked ? 'h3' : 'h2'}><p>${e(description)}</p></article>`;
}

function finalDownload(t, lang, release) {
  return `<section class="wrap section"><div class="cta-panel">
    <div>${stableChip(t, release)}<h2>${e(t.ready)}</h2><p>${e(t.platformLine)} · ${e(t.openSource)}</p></div>
    <div class="actions">${button(route(lang, 'download'), t.downloadApp, 'primary', 'download')}${button(route(lang, 'documentation'), t.nav[3], 'secondary', 'book')}</div>
  </div></section>`;
}

function home(t, lang, release) {
  const cards = t.benefits.map((row, i) => {
    const [title, description] = split(row);
    return `<article>${icon(['wave', 'shield', 'bell', 'globe'][i])}<h3>${e(title)}</h3><p>${e(description)}</p></article>`;
  }).join('');

  const gallery = gallerySpecs.map((spec) => {
    const [label, desc] = split(t.photos[spec.photoIdx]);
    return `<figure class="gallery-card">
      <a href="/assets/${spec.file}"><img src="/assets/${spec.file}" alt="${e(desc)}" width="${spec.w}" height="${spec.h}" loading="lazy" decoding="async"></a>
      <figcaption><strong>${e(label)}</strong>${e(desc)}</figcaption></figure>`;
  }).join('');

  const heroTitle = t.hero.map((line, i) =>
    i === t.hero.length - 1 ? `<span class="accent-word">${e(line)}</span>` : `<span>${e(line)}</span>`).join(' ');

  return `<main id="contenu">
    <section class="hero" aria-labelledby="hero-title"><div class="wrap hero-inner">
      <img class="hero-logo" src="/assets/mark.svg" width="52" height="52" alt="">
      ${stableChip(t, release, true)}
      <h1 id="hero-title">${heroTitle}</h1>
      <p class="lead">${e(t.lead)}</p>
      <div class="actions">
        ${button(route(lang, 'download'), t.downloadApp, 'primary', 'download')}
        ${button(route(lang, 'documentation'), t.nav[3], 'secondary', 'book')}
      </div>
      <div class="hero-meta">
        <span>${e(t.platformLine)}</span>
        <span aria-hidden="true">·</span>
        <span>${e(t.openSource)}</span>
        <span aria-hidden="true">·</span>
        <a href="${route(lang, 'news')}">${e(t.nav[4])} (v${e(release.version)})</a>
      </div>
      <figure class="hero-showcase" id="apercu">
        <div class="app-frame">
          <img class="theme-media-light" src="/assets/v024-overview-light.webp" alt="${e(split(t.photos[0])[1])}" width="835" height="524" fetchpriority="high">
          <img class="theme-media-dark" src="/assets/v024-overview-dark.webp" alt="${e(split(t.photos[1])[1])}" width="836" height="524" fetchpriority="high">
        </div>
        <figcaption>${e(t.caption)}</figcaption>
      </figure>
    </div></section>

    <section class="wrap section" id="why">${heading(t.why)}<div class="value-strip">${cards}</div></section>

    <section class="section band" id="fonctions"><div class="wrap">
      ${heading(t.nav[1], `<a href="${route(lang, 'features')}">${e(t.explore)} →</a>`)}
      <div class="grid cols-3">${t.features.slice(0, 6).map((row, i) => featureCard(t, lang, row, i, true)).join('')}</div>
    </div></section>

    <section class="wrap section" id="gallery">${heading(t.gallery, `<a href="${docRoute(lang, 'using')}">${e(t.nav[3])} →</a>`)}<div class="grid cols-3">${gallery}</div></section>

    <section class="section band" id="compatibilite"><div class="wrap">
      ${heading(t.platforms, `<a href="${docRoute(lang, 'compatibility')}">${e(t.matrix)} →</a>`)}
      <div class="grid cols-3">${platformIds.map((id, i) => `<article class="card" id="${id}">
        <span class="icon-box">${icon(['window', 'terminal', 'layers'][i])}</span>
        <h3>${platformNames[i]}</h3>
        <p>${['x64 · MSI & ZIP', 'x64 · ARM64 · TAR.GZ', 'Apple Silicon · Intel · DMG'][i]}</p>
        <a class="card-foot" href="${route(lang, 'download')}#${id}">${e(t.nav[2])} →</a></article>`).join('')}</div>
    </div></section>

    <section class="wrap section" id="confidentialite">
      <div class="privacy-band">
        <div>
          <h2>${e(t.privacyTitle)}</h2>
          <p class="mt-md measure-56">${e(t.privacyText)}</p>
          <div class="text-links">
            <a href="${route(lang, 'privacy')}">${e(t.nav[5])} →</a>
            <a href="${docRoute(lang, 'notifications-privacy')}">${e(t.nav[3])} →</a>
          </div>
        </div>
        <div class="privacy-facts">
          <div class="privacy-fact">${icon('shield')}<div><strong>MIT · 100% Open Source</strong><span>${e(t.openSource)}</span></div></div>
          <div class="privacy-fact">${icon('wave')}<div><strong>v${e(release.version)} · ${e(release.details.published)}</strong><span>${e(t.notes)}</span></div></div>
        </div>
      </div>
    </section>

    <div class="wrap legacy-anchors-hidden" aria-hidden="true">
      <a id="guide" href="${route(lang, 'documentation')}"></a>
      <a id="faq" href="${docRoute(lang, 'troubleshooting')}#faq"></a>
      <a id="maintenance" href="${docRoute(lang, 'installation')}"></a>
      <a id="signing" href="${route(lang, 'download')}#signing"></a>
    </div>
    <div id="installer">${finalDownload(t, lang, release)}</div>
  </main>`;
}

function features(t, lang, release) {
  const rows = t.compatibility.map((row) => {
    const [title, ...cells] = split(row);
    return `<tr><th scope="row">${e(title)}</th>${cells.map((cell) => `<td>${e(cell)}</td>`).join('')}</tr>`;
  }).join('');
  return `<main id="contenu">${sectionIntro('MicCamWatch', t.nav[1], t.intros[0])}
    <section class="wrap section"><div class="grid cols-3">${t.features.map((row, i) => featureCard(t, lang, row, i, false)).join('')}</div></section>
    <section class="section band" id="compatibilite"><div class="wrap">${heading(t.matrix, `<a href="${docRoute(lang, 'compatibility')}">${e(t.nav[3])} →</a>`)}
      <div class="table-wrap" tabindex="0" role="region" aria-label="${e(t.matrix)}"><table>
        <thead><tr><th scope="col">${e(t.nav[1])}</th>${platformNames.map((p) => `<th scope="col">${p}</th>`).join('')}</tr></thead><tbody>${rows}</tbody>
      </table></div>
      <p class="text-muted-sm mt-md">${e(t.limits)}</p>
      <div class="text-links"><a href="${docRoute(lang, 'protections')}">${e(t.nav[3])}</a><a href="${route(lang, 'reference')}#compatibilite">${e(t.technical)}</a></div>
    </div></section>
    ${finalDownload(t, lang, release)}
  </main>`;
}

function download(t, lang, release, message) {
  const fmt = new Intl.NumberFormat(lang, { maximumFractionDigits: 1 });
  const wingetIndexed = release.details.wingetVersion;
  const panels = platformIds.map((id, i) => {
    const version = id === 'windows' ? release.windows.version : release.version;
    const hashes = id === 'windows' ? release.windows.assets : release.assets;
    const wingetBlock = id === 'windows'
      ? (wingetIndexed === version
        ? `<div class="install-line"><span>WinGet · v${e(version)}</span><div class="code-block"><pre><code>winget install --id RomanCuisset.MicCamWatch -e</code></pre></div></div>`
        : `<div class="install-line"><span>WinGet · v${e(wingetIndexed || '—')} <span class="badge badge-partial">v${e(version)} PR #517433</span></span><div class="code-block"><pre><code>winget install --id RomanCuisset.MicCamWatch -e</code></pre></div><p class="text-muted-sm mt-sm"><a href="${wingetPrUrl}" rel="noopener noreferrer">microsoft/winget-pkgs#517433</a></p></div>`)
      : '';
    return `<section class="download-card" id="${id}">
      <div class="platform-heading"><span class="icon-box">${icon(['window', 'terminal', 'layers'][i])}</span>
      <div><h2>${platformNames[i]}</h2><p class="tabular">v${e(version)}</p></div></div>
      <p class="text-body-sm">${e(t.platformSetup[i])}</p>
      <ul class="asset-list">${byKind[id].map(([tail, arch, format], j) => {
        const name = `miccamwatch-hybrid-${tail}`;
        const size = release.details.sizes[name];
        const hash = hashes[name];
        const recommended = id === 'windows' ? j === 0 : j < 2;
        return `<li>
          <div class="asset-row"><div><strong>${arch} · ${format}</strong>
          <span class="asset-meta tabular">${size ? `${fmt.format(size / 1e6)} MB` : ''}${recommended ? ` · ${e(t.recommended)}` : ''}</span></div>
          ${button(assetLink(version, name), t.nav[2], recommended ? 'primary action-sm' : 'secondary action-sm', 'download')}</div>
          <details class="checksum"><summary>SHA-256</summary><code>${e(hash)}</code></details>
        </li>`;
      }).join('')}</ul>
      ${wingetBlock}
      <div class="text-links"><a href="${docRoute(lang, 'installation')}#${id}">${e(t.installGuide)} →</a></div>
    </section>`;
  }).join('');

  return `<main id="contenu">${sectionIntro(`v${release.version} · ${t.stable}`, t.nav[2], t.intros[1])}
    <div class="wrap section download-layout">
      <nav class="jump-links" id="installer" aria-label="${e(t.platforms)}">${platformNames.map((name, i) => `<a href="#${platformIds[i]}">${name}</a>`).join('')}<a href="#signing">${e(t.security)}</a><a href="#sha256">SHA-256</a></nav>
      ${panels}
      <section class="info-panel warning" id="signing"><h2>${icon('shield')} ${e(t.security)}</h2><p>${e(t.signatures)}</p><p>${e(t.limits)}</p>
      <div class="text-links"><a href="${repo}/blob/main/docs/SIGNING.md">${e(t.technical)}</a></div></section>
      <section class="info-panel" id="sha256"><h2>${e(t.verify)}</h2><p>${e(t.verifyText)}</p>
      <div class="text-links"><a href="${assetLink(release.version, 'SHA256SUMS')}">SHA256SUMS</a>
      <a href="${assetLink(release.version, 'miccamwatch-sbom.spdx.json')}">SBOM (SPDX)</a><a href="${releaseLink(release.version)}">${e(t.notes)}</a></div>
      <div class="code-block"><pre><code>gh attestation verify ./miccamwatch-hybrid-linux-x86_64.tar.gz \\
  --repo Roman-Cuisset/miccamwatch \\
  --signer-workflow Roman-Cuisset/miccamwatch/.github/workflows/ci.yml \\
  --source-digest ${e(release.assembly)} \\
  --signer-digest ${e(release.assembly)} \\
  --deny-self-hosted-runners</code></pre></div>
      <div class="text-links"><a href="${route(lang, 'reference')}#release-checksums">${e(t.technical)}</a></div></section>
      <p class="text-muted-sm">${message('home.p.linux-aarch64-qualification')}</p>
    </div>
  </main>`;
}

function news(t, lang, release) {
  const date = new Intl.DateTimeFormat(lang, { dateStyle: 'long', timeZone: 'UTC' });
  const versions = [{ version: release.version, date: release.details.published }, ...release.details.history];
  return `<main id="contenu">${sectionIntro('MicCamWatch', t.nav[4], t.intros[3])}
    <div class="wrap section news-list">${versions.map(({ version, date: stamp }, i) => {
      const [headline, summary] = split(t.news[i] || t.news.at(-1));
      return `<article class="release-entry"><div class="release-date"><time datetime="${e(stamp)}">${date.format(new Date(stamp))}</time>
        ${i === 0 ? stableChip(t, release) : `<span class="past-version">v${e(version)}</span>`}</div>
        <div><h2>${e(headline)}</h2><p>${e(summary)}</p><a href="${releaseLink(version)}">${e(t.notes)} · v${e(version)} →</a></div></article>`;
    }).join('')}
    <aside class="info-panel credits"><h2>${e(t.thanks)}</h2><p><a href="https://github.com/repentandliveholy">@repentandliveholy</a> ${e(t.credit)}</p></aside>
    <div class="text-links"><a href="${repo}/releases">${e(t.allReleases)} →</a></div>
    </div>
  </main>`;
}

export function presentation({ file, catalog, t, release, privacyBody, legacyIds, doc, docSlug }) {
  const lang = catalog.language;
  const message = (key) => catalog.messages[key];
  if (file === 'documentation.html') {
    return shell({
      lang, file,
      title: doc.hub.title,
      description: doc.hub.lead,
      body: renderDocsHub({ doc, lang, release }),
      t, catalog, doc,
    });
  }
  if (docSlug) {
    const page = doc.pages[docSlug];
    return shell({
      lang, file,
      title: page.title,
      description: page.description.replaceAll('{{VERSION}}', release.version),
      body: renderDocPage({ doc, lang, slug: docSlug, release }),
      t, catalog, doc,
    });
  }
  const pages = {
    'index.html': () => [t.hero.join(' '), t.lead, home(t, lang, release)],
    'features.html': () => [t.nav[1], t.intros[0], features(t, lang, release)],
    'download.html': () => [t.nav[2], t.intros[1], download(t, lang, release, message)],
    'news.html': () => [t.nav[4], t.intros[3], news(t, lang, release)],
    'privacy.html': () => [message('privacy.title'), message('privacy.meta-description'),
      privacyBody.replace('</header>', `<p class="privacy-update">${e(t.privacyUpdate)}</p></header>`)],
  };
  const [title, description, body] = pages[file]();
  return shell({ lang, file, title, description, body, t, catalog, doc, legacyIds: file === 'index.html' ? legacyIds : [] });
}
