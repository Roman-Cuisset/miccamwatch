import { escapeMarkup as e, htmlLanguage, languages } from './localization.mjs';

export const mainPages = ['index.html', 'features.html', 'download.html', 'documentation.html', 'news.html'];
const repo = 'https://github.com/Roman-Cuisset/miccamwatch';
const iconPaths = {
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5"/>',
  wave: '<path d="M2 12h4l3-7 5 14 3-7h5"/>',
  mic: '<rect x="9" y="2" width="6" height="13" rx="3"/><path d="M5 10v2a7 7 0 0 0 14 0v-2m-7 9v3m-3 0h6"/>',
  camera: '<rect x="3" y="6" width="13" height="12" rx="2"/><path d="m16 10 5-3v10l-5-3"/>',
  shield: '<path d="M12 22c5-2.5 8-5.8 8-10V5l-8-3-8 3v7c0 4.2 3 7.5 8 10Z"/><path d="m8 12 3 3 5-6"/>',
  bell: '<path d="M18 8a6 6 0 0 0-12 0c0 7-2 7-2 9h16c0-2-2-2-2-9m-8 12a2 2 0 0 0 4 0"/>',
  history: '<path d="M3 11a9 9 0 1 1 2.5 7m-2.5-2v-5h5m4-4v5l3 2"/>',
  window: '<rect x="3" y="4" width="18" height="15" rx="2"/><path d="M3 8h18m-14-2h1m2 0h1m1 13v3m-4 0h8"/>',
  terminal: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="m7 9 3 3-3 3m6 0h4"/>',
  layers: '<path d="m12 3 9 5-9 5-9-5 9-5Zm-9 9 9 5 9-5M3 16l9 5 9-5"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18m-9-9a18 18 0 0 1 0 18m0-18a18 18 0 0 0 0 18"/>',
  chevron: '<path d="m7 10 5 5 5-5"/>',
  menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
};
const icon = (name) => `<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${iconPaths[name]}</svg>`;
const featureIds = ['microphone', 'camera', 'controls', 'notifications', 'history', 'desktop', 'observation', 'attribution', 'profiles', 'resident', 'cli'];
const featureIcons = ['mic', 'camera', 'shield', 'bell', 'history', 'window', 'wave', 'layers', 'layers', 'window', 'terminal'];
const guideIds = ['first', 'daily', 'systems', 'advanced', 'maintenance', 'faq'];
const platformIds = ['windows', 'linux', 'macos'];
const platformNames = ['Windows', 'Linux', 'macOS'];
const screenshotIds = ['light', 'dark', 'controls', 'history', 'settings', 'tray'];
const screenshotSizes = {
  light: [1302, 750], dark: [1302, 750], controls: [1302, 914],
  history: [1302, 690], settings: [1302, 914], tray: [367, 282],
};
const route = (lang, page = '') => page ? `/${lang}/${page}` : lang === 'en' ? '/' : `/${lang}/`;
const releaseLink = (version) => `${repo}/releases/tag/v${version}`;
const assetLink = (version, name) => `${repo}/releases/download/v${version}/${name}`;
const button = (href, label, kind = 'primary', graphic = '') =>
  `<a class="action action-${kind}" href="${e(href)}">${graphic ? icon(graphic) : ''}${e(label)}</a>`;
const split = (row) => row.split('|');
const imagePath = (name) => `/assets/flutter-${name}.webp`;
const byKind = {
  windows: [['windows-x86_64.msi', 'x64', 'MSI'], ['windows-x86_64.zip', 'x64', 'ZIP']],
  linux: [['linux-x86_64.tar.gz', 'x64', 'TAR.GZ'], ['linux-aarch64.tar.gz', 'ARM64', 'TAR.GZ']],
  macos: [['macos-aarch64.dmg', 'Apple Silicon', 'DMG'], ['macos-x86_64.dmg', 'Intel', 'DMG'],
    ['macos-aarch64.tar.gz', 'Apple Silicon', 'TAR.GZ'], ['macos-x86_64.tar.gz', 'Intel', 'TAR.GZ']],
};

function sectionIntro(label, title, lead) {
  return `<section class="page-intro"><div class="wrap"><p class="kicker">${e(label)}</p><h1>${e(title)}</h1><p class="lead">${e(lead)}</p></div></section>`;
}

function heading(title, link = '') {
  return `<div class="section-heading"><h2>${e(title)}</h2>${link}</div>`;
}

function brand(lang) {
  return `<a class="brand" href="${route(lang)}"><img src="/assets/mark.svg" width="37" height="37" alt=""><span>MicCamWatch</span></a>`;
}

function shell({ lang, file, title, description, body, t, catalog, legacyIds = [] }) {
  const page = file.slice(0, -5);
  const links = ['', 'features', 'download', 'documentation', 'news'].map((slug, index) =>
    `<a href="${route(lang, slug)}"${(slug || 'index') === page ? ' aria-current="page"' : ''}>${e(t.nav[index])}</a>`).join('');
  const language = languages.find(item => item.code === lang);
  const currentLanguage = `<span class="sr-only">${e(catalog.messages['ui.language-navigation'])} </span><span lang="${htmlLanguage(lang)}">${e(language.code.toUpperCase())}</span>`;
  const titleText = `${title} · MicCamWatch`;
  return `<!doctype html>
<html lang="${htmlLanguage(lang)}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <title>${e(titleText)}</title>
  <meta name="description" content="${e(description)}">
  <meta property="og:type" content="${page === 'index' ? 'website' : 'article'}">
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
<body${legacyIds.length ? ` data-legacy-anchors="${e(legacyIds.join(' '))}" data-reference="${route(lang, 'reference')}"` : ''}>
  <a class="skip-link" href="#contenu">${e(catalog.messages['home.a.skip-link'])}</a>
  <header class="masthead">
    <div class="wrap masthead-inner">
      ${brand(lang)}
      <nav class="desktop-nav" aria-label="${e(t.menu)}">${links}</nav>
      <div class="head-tools">
        <a class="header-github" href="${repo}">GitHub</a>
        <details class="picker language-picker">
          <summary>${icon('globe')}${currentLanguage}${icon('chevron')}</summary>
          <nav aria-label="${e(catalog.messages['ui.language-navigation'])}">__MCW_LANGUAGE_LINKS__</nav>
        </details>
        __MCW_THEME_CONTROL__
        ${button(route(lang, 'download'), t.nav[2], 'primary header-download', 'download')}
        <details class="picker mobile-menu">
          <summary aria-label="${e(t.menu)}">${icon('menu')}</summary>
          <nav aria-label="${e(t.menu)}">${links}<a href="${repo}">GitHub</a></nav>
        </details>
      </div>
    </div>
  </header>
  ${body}
  <footer class="footer"><div class="wrap">
    <div class="footer-main">
      <div>${brand(lang)}<p>${e(t.footer)}</p></div>
      <nav aria-label="${e(t.menu)}">${links}<a href="${route(lang, 'privacy')}">${e(t.nav[5])}</a></nav>
    </div>
    <div class="footer-bottom">
      <span>© 2026 Roman Cuisset</span>
      <div><a href="${repo}">GitHub</a><a href="${repo}/blob/main/LICENSE">MIT</a><a href="${repo}/issues">${e(t.issue)}</a></div>
    </div>
  </div></footer>
</body></html>
`;
}

function shot(t, name, hero = false) {
  const [, alt] = split(t.photos[screenshotIds.indexOf(name)]);
  const [width, height] = screenshotSizes[name];
  return `<img src="${imagePath(name)}" alt="${e(alt)}" width="${width}" height="${height}" ${hero ? 'fetchpriority="high"' : 'loading="lazy" decoding="async"'}>`;
}

function featureCard(t, lang, row, index, linked) {
  const [title, description] = split(row);
  return `<article class="feature-card" id="${featureIds[index]}"><span class="feature-icon">${icon(featureIcons[index])}</span>
    <${linked ? 'h3' : 'h2'}>${linked ? `<a href="${route(lang, 'features')}#${featureIds[index]}">${e(title)}</a>` : e(title)}</${linked ? 'h3' : 'h2'}><p>${e(description)}</p></article>`;
}

function stableChip(t, release) {
  return `<span class="release-chip"><span class="status-dot"></span>v${e(release.version)} <span>·</span> ${e(t.stable)}</span>`;
}

function finalDownload(t, lang, release) {
  return `<section class="wrap section final-section"><div class="finish">
    <div>${stableChip(t, release)}<h2>${e(t.ready)}</h2><p>${e(t.platformLine)} · ${e(t.openSource)}</p></div>
    <div class="finish-actions">${button(route(lang, 'download'), t.downloadApp, 'primary', 'download')}
      <div class="text-links"><a href="${releaseLink(release.version)}">${e(t.notes)}</a><a href="${repo}">GitHub</a></div></div>
  </div></section>`;
}

function home(t, lang, release) {
  const cards = t.benefits.map((row, i) => {
    const [title, description] = split(row);
    return `<article>${icon(['wave', 'shield', 'bell', 'globe'][i])}<h3>${e(title)}</h3><p>${e(description)}</p></article>`;
  }).join('');
  const gallery = screenshotIds.map((name, i) => `<figure class="gallery-card">
    <a href="${imagePath(name)}">${shot(t, name)}</a><figcaption>${e(split(t.photos[i])[0])}</figcaption></figure>`).join('');
  return `<main id="contenu">
    <section class="hero" aria-labelledby="hero-title"><div class="wrap hero-grid">
      <div class="hero-copy">
        ${stableChip(t, release)}
        <h1 id="hero-title">${t.hero.map(line => `<span>${e(line)}</span>`).join('')}</h1>
        <p class="lead">${e(t.lead)}</p>
        <div class="actions">${button(route(lang, 'download'), t.downloadApp, 'primary', 'download')}${button(route(lang, 'features'), t.explore, 'secondary')}</div>
        <p class="hero-meta">${e(t.platformLine)}<span aria-hidden="true">·</span>${e(t.openSource)}</p>
      </div>
      <figure class="hero-figure" id="apercu">
        <div class="capture-stack"><div class="screen screen-back">${shot(t, 'dark', true)}</div>
          <div class="screen screen-front">${shot(t, 'light', true)}</div></div>
        <figcaption>${e(t.caption)}</figcaption>
      </figure>
    </div></section>
    <section class="wrap section" id="why">${heading(t.why)}<div class="benefits">${cards}</div></section>
    <section class="section band" id="fonctions"><div class="wrap">
      ${heading(t.nav[1], `<a href="${route(lang, 'features')}">${e(t.explore)}</a>`)}
      <div class="grid features-grid">${t.features.slice(0, 6).map((row, i) => featureCard(t, lang, row, i, true)).join('')}</div>
    </div></section>
    <section class="wrap section" id="gallery">${heading(t.gallery)}<div class="grid gallery-grid">${gallery}</div></section>
    <section class="section band" id="compatibilite"><div class="wrap">
      ${heading(t.platforms)}<div class="grid platforms">${platformIds.map((id, i) => `<article class="platform-card" id="${id}">
        ${icon(['window', 'terminal', 'layers'][i])}<h3>${platformNames[i]}</h3><p>${['x64', 'x64 · ARM64', 'Apple Silicon · Intel'][i]}</p>
        <a href="${route(lang, 'download')}#${id}">${e(t.nav[2])}</a></article>`).join('')}</div>
      <p class="support-link"><a href="${route(lang, 'features')}#compatibilite">${e(t.matrix)}</a></p>
    </div></section>
    <section class="wrap section privacy-band" id="confidentialite">
      <div class="privacy-art">${icon('shield')}</div>
      <div><h2>${e(t.privacyTitle)}</h2><p>${e(t.privacyText)}</p><a href="${route(lang, 'privacy')}">${e(t.nav[5])}</a></div>
    </section>
    <section class="wrap legacy-links" id="guide" aria-label="${e(t.nav[3])}">
      <a href="${route(lang, 'documentation')}">${e(t.nav[3])}</a><a id="faq" href="${route(lang, 'documentation')}#faq">FAQ</a>
      <a id="maintenance" href="${route(lang, 'documentation')}#maintenance">${e(split(t.guides[4])[0])}</a>
      <a id="signing" href="${route(lang, 'download')}#signing">${e(t.security)}</a>
    </section>
    <div id="installer">${finalDownload(t, lang, release)}</div>
  </main>`;
}

function features(t, lang, release) {
  const rows = t.compatibility.map(row => {
    const [title, ...cells] = split(row);
    return `<tr><th scope="row">${e(title)}</th>${cells.map(cell => `<td>${e(cell)}</td>`).join('')}</tr>`;
  }).join('');
  return `<main id="contenu">${sectionIntro('MicCamWatch', t.nav[1], t.intros[0])}
    <section class="wrap section"><div class="grid features-grid full-features">${t.features.map((row, i) => featureCard(t, lang, row, i, false)).join('')}</div></section>
    <section class="section band" id="compatibilite"><div class="wrap">${heading(t.matrix)}
      <div class="table-wrap" tabindex="0" role="region" aria-label="${e(t.matrix)}"><table>
        <thead><tr><th scope="col">${e(t.nav[1])}</th>${platformNames.map(p => `<th scope="col">${p}</th>`).join('')}</tr></thead><tbody>${rows}</tbody>
      </table></div><p class="section-note">${e(t.limits)}</p>
      <a href="${route(lang, 'reference')}#compatibilite">${e(t.technical)}</a>
    </div></section>
    ${finalDownload(t, lang, release)}
  </main>`;
}

function download(t, lang, release, message) {
  const fmt = new Intl.NumberFormat(lang, { maximumFractionDigits: 1 });
  const panels = platformIds.map((id, i) => {
    const version = id === 'windows' ? release.windows.version : release.version;
    const hashes = id === 'windows' ? release.windows.assets : release.assets;
    return `<section class="download-card" id="${id}">
      <div class="platform-heading"><span class="feature-icon">${icon(['window','terminal','layers'][i])}</span>
      <div><h2>${platformNames[i]}</h2><p>v${e(version)}</p></div></div><p>${e(t.platformSetup[i])}</p>
      <ul class="asset-list">${byKind[id].map(([tail, arch, format], j) => {
        const name = `miccamwatch-hybrid-${tail}`;
        const size = release.details.sizes[name];
        const hash = hashes[name];
        const recommended = id === 'windows' ? j === 0 : j < 2;
        return `<li>
          <div class="asset-row"><div><strong>${arch} · ${format}</strong>
          <span class="asset-meta">${size ? `${fmt.format(size / 1e6)} MB` : ''}${recommended ? ` · ${e(t.recommended)}` : ''}</span></div>
          ${button(assetLink(version, name), t.nav[2], recommended ? 'primary' : 'secondary', 'download')}</div>
          <details class="checksum"><summary>SHA-256</summary><code>${e(hash)}</code></details>
        </li>`;
      }).join('')}</ul>
      ${id === 'windows' && release.details.wingetVersion === version ? `<div class="install-line"><span>WinGet · v${e(version)}</span><pre><code>winget install --id RomanCuisset.MicCamWatch -e</code></pre></div>` : ''}
      <a href="${route(lang, 'reference')}#${id === 'linux' ? 'review-first' : id}">${e(t.installGuide)}</a>
    </section>`;
  }).join('');
  return `<main id="contenu">${sectionIntro(`v${release.version} · ${t.stable}`, t.nav[2], t.intros[1])}
    <div class="wrap section download-layout">
      <nav class="jump-links" id="installer" aria-label="${e(t.platforms)}">${platformNames.map((name,i) => `<a href="#${platformIds[i]}">${name}</a>`).join('')}<a href="#signing">${e(t.security)}</a></nav>
      ${panels}
      <section class="info-panel warning" id="signing"><h2>${icon('shield')} ${e(t.security)}</h2><p>${e(t.signatures)}</p><p>${e(t.limits)}</p>
      <a href="${repo}/blob/main/docs/SIGNING.md">${e(t.technical)}</a></section>
      <section class="info-panel" id="sha256"><h2>${e(t.verify)}</h2><p>${e(t.verifyText)}</p>
      <div class="text-links"><a href="${assetLink(release.version, 'SHA256SUMS')}">SHA256SUMS</a>
      <a href="${assetLink(release.version, 'miccamwatch-sbom.spdx.json')}">SBOM (SPDX)</a><a href="${releaseLink(release.version)}">${e(t.notes)}</a></div>
      <pre><code>gh attestation verify ./miccamwatch-hybrid-linux-x86_64.tar.gz \\
  --repo Roman-Cuisset/miccamwatch \\
  --predicate-type https://github.com/Roman-Cuisset/miccamwatch/release-assembly/v1 \\
  --signer-workflow Roman-Cuisset/miccamwatch/.github/workflows/publish-0222.yml \\
  --source-digest ${e(release.assembly)} \\
  --signer-digest ${e(release.assembly)} \\
  --deny-self-hosted-runners</code></pre>
      <a href="${route(lang, 'reference')}#release-checksums">${e(t.technical)}</a></section>
      <p class="section-note">${message('home.p.linux-aarch64-qualification')}</p>
    </div>
  </main>`;
}

function documentation(t, lang) {
  const refs = [
    [['download', t.nav[2]], ['reference#review-first', t.installGuide]],
    [['features', t.nav[1]], ['reference#guide', t.technical]],
    ...[platformIds.map((id, i) => [`download#${id}`, platformNames[i]])],
    [['reference#guide', t.technical]],
    [['reference#maintenance', t.technical], ['download#sha256', t.verify]]
  ];
  const chapters = t.guides.map((row, i) => {
    const [title, description] = split(row);
    if (i === 5) return `<section id="faq"><h2>${e(title)}</h2>
      <div class="faq-list">${t.faq.map(row => { const [q, a] = split(row); return `<details><summary>${e(q)}</summary><p>${e(a)}</p></details>`; }).join('')}</div>
      <p><a href="${route(lang, 'reference')}#faq">${e(t.technical)}</a></p></section>`;
    return `<section id="${guideIds[i]}"><h2>${e(title)}</h2><p>${e(description)}</p>
      ${i === 3 ? `<pre><code>mcw status --json
mcw doctor
mcw watch --json
mcw tray open</code></pre>` : ''}
      <div class="text-links">${refs[i].map(([href, label]) => `<a href="${route(lang, href)}">${e(label)}</a>`).join('')}</div></section>`;
  }).join('');
  return `<main id="contenu">${sectionIntro('MicCamWatch', t.nav[3], t.intros[2])}
    <div class="wrap section docs-layout"><nav class="doc-toc" aria-label="${e(t.contents)}">
      <h2>${e(t.contents)}</h2>${t.guides.map((row,i) => `<a href="#${guideIds[i]}">${e(split(row)[0])}</a>`).join('')}
    </nav><div class="chapters">${chapters}<p><a href="${repo}/issues">${e(t.issue)}</a></p></div></div>
  </main>`;
}

function news(t, lang, release) {
  const date = new Intl.DateTimeFormat(lang, { dateStyle: 'long', timeZone: 'UTC' });
  const versions = [{ version: release.version, date: release.details.published }, ...release.details.history];
  return `<main id="contenu">${sectionIntro('MicCamWatch', t.nav[4], t.intros[3])}
    <div class="wrap section news-list">${versions.map(({version,date: stamp}, i) => {
      const [headline, summary] = split(t.news[i] || t.news.at(-1));
      return `<article class="release-entry"><div class="release-date"><time datetime="${e(stamp)}">${date.format(new Date(stamp))}</time>
        ${i === 0 ? stableChip(t, release) : `<span class="past-version">v${e(version)}</span>`}</div>
        <div><h2>${e(headline)}</h2><p>${e(summary)}</p><a href="${releaseLink(version)}">${e(t.notes)} · v${e(version)}</a></div></article>`;
    }).join('')}
    <aside class="info-panel credits"><h2>${e(t.thanks)}</h2><p><a href="https://github.com/repentandliveholy">@repentandliveholy</a> ${e(t.credit)}</p></aside>
    <p><a href="${repo}/releases">${e(t.allReleases)}</a></p>
    </div>
  </main>`;
}

export function presentation({ file, catalog, t, release, privacyBody, legacyIds }) {
  const lang = catalog.language;
  const message = (key) => catalog.messages[key];
  const pages = {
    'index.html': () => [t.hero.join(' '), t.lead, home(t, lang, release)],
    'features.html': () => [t.nav[1], t.intros[0], features(t, lang, release)],
    'download.html': () => [t.nav[2], t.intros[1], download(t, lang, release, message)],
    'documentation.html': () => [t.nav[3], t.intros[2], documentation(t, lang)],
    'news.html': () => [t.nav[4], t.intros[3], news(t, lang, release)],
    'privacy.html': () => [message('privacy.title'), message('privacy.meta-description'),
      privacyBody.replace('</header>', `<p class="privacy-update">${e(t.privacyUpdate)}</p></header>`)],
  };
  const [title, description, body] = pages[file]();
  return shell({ lang, file, title, description, body, t, catalog, legacyIds: file === 'index.html' ? legacyIds : [] });
}
