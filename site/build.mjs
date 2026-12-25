import { createHash } from 'node:crypto';
import { constants, promises as fs } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { escapeMarkup, indexablePages, languages, languageLinks, localizedPage, pageMetadata, sitemap, validateCatalog } from './localization.mjs';
import { mainPages, presentation } from './presentation.mjs';
import { docSlugs } from './docs-manifest.mjs';
import { buildSearchIndex, validateDocCatalog } from './docs-render.mjs';

// Run from any working directory. Node is needed only for this local export.
const root = await fs.realpath(path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..'));
const sourceDirectory = path.join(root, 'site');
const outputDirectory = path.join(root, 'site-dist');
const markerName = '.mcw-site-export.json';
const owner = 'miccamwatch-static-site';
const originMarker = '<!-- MCW_ORIGIN_META -->';
const textExtensions = new Set(['.html', '.css', '.js', '.json', '.svg', '.txt', '.xml']);
const entryFiles = ['design.css', 'navigation.js', 'main.css', 'main.js', 'theme.js', '_headers', '_redirects', 'robots.txt', 'googlee33354524297c2d0.html'];


// The privacy notice remains the audited 0.20.0 policy, not a new release review.
// Keep its version, source links and footer in that immutable audit context.
const privacyRelease = Object.freeze({
  version: '0.20.0',
  source: 'a26522028eafe02591f58c03ceb5c367f2d5d60b',
  installerSha256: 'b7348c9a6f37a3d4f89faa2b767fd4880162d90c8f5d7c151185e0823384d1bb',
});
async function statIfPresent(filename) {
  try {
    return await fs.lstat(filename);
  } catch (error) {
    if (error.code === 'ENOENT') return null;
    throw error;
  }
}

async function requireDirectory(directory) {
  const stat = await fs.lstat(directory);
  if (!stat.isDirectory() || stat.isSymbolicLink()) {
    throw new Error(`Expected a real directory, not a symlink: ${directory}`);
  }
}

async function readRegularFile(filename) {
  const stat = await fs.lstat(filename);
  if (!stat.isFile() || stat.isSymbolicLink()) {
    throw new Error(`Expected a regular file, not a symlink: ${filename}`);
  }
  return fs.readFile(filename);
}

function validateRelease(value) {
  if (!value || Array.isArray(value) || typeof value !== 'object') {
    throw new Error('site/release.json must be an object.');
  }
  const fields = ['version', 'source', 'installerSource', 'installerSha256', 'assembly', 'sourceArchiveSha256', 'manifestSha256'];
  if (Object.keys(value).length !== fields.length + 3 || fields.some((field) => typeof value[field] !== 'string')) {
    throw new Error('site/release.json must contain the release and legacy installer pins plus the asset map.');
  }
  if (!/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*)?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$/.test(value.version)) {
    throw new Error('Release version must be a semantic version without a v prefix.');
  }
  for (const field of ['source', 'installerSource', 'assembly']) {
    if (!/^[a-f0-9]{40}$/.test(value[field])) throw new Error(`Invalid release commit: ${field}.`);
  }
  for (const field of ['installerSha256', 'sourceArchiveSha256', 'manifestSha256']) {
    if (!/^[a-f0-9]{64}$/.test(value[field])) throw new Error(`Invalid release digest: ${field}.`);
  }
  const expectedAssets = [
    'miccamwatch-hybrid-linux-aarch64.tar.gz', 'miccamwatch-hybrid-linux-x86_64.tar.gz',
    'miccamwatch-hybrid-macos-aarch64.dmg', 'miccamwatch-hybrid-macos-aarch64.tar.gz',
    'miccamwatch-hybrid-macos-x86_64.dmg', 'miccamwatch-hybrid-macos-x86_64.tar.gz',
    'miccamwatch-hybrid-windows-x86_64.msi', 'miccamwatch-hybrid-windows-x86_64.zip',
    'miccamwatch-sbom.spdx.json',
  ];
  if (!value.assets || typeof value.assets !== 'object' || Array.isArray(value.assets) ||
      Object.keys(value.assets).length !== expectedAssets.length ||
      expectedAssets.some(name => !Object.hasOwn(value.assets, name) || !/^[a-f0-9]{64}$/.test(value.assets[name]))) {
    throw new Error('site/release.json must pin all nine release subjects.');
  }
  const windows = value.windows;
  const windowsAssets = expectedAssets.filter(name => name.startsWith('miccamwatch-hybrid-windows-'));
  if (!windows || typeof windows !== 'object' || Object.keys(windows).length !== 2 ||
      typeof windows.version !== 'string' || !/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/.test(windows.version) ||
      !windows.assets || typeof windows.assets !== 'object' ||
      Object.keys(windows.assets).length !== windowsAssets.length ||
      windowsAssets.some(name => !Object.hasOwn(windows.assets, name) || !/^[a-f0-9]{64}$/.test(windows.assets[name]))) {
    throw new Error('site/release.json must pin the Windows version and both Windows assets.');
  }
  const { details } = value;
  const date = (stamp) => typeof stamp === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(stamp) && Number.isFinite(Date.parse(stamp));
  if (!details || !date(details.published) || !Array.isArray(details.history) ||
      details.history.some(({ version, date: stamp }) => !/^\d+\.\d+\.\d+$/.test(version) || !date(stamp)) ||
      !details.sizes || expectedAssets.some((name) => !Number.isSafeInteger(details.sizes[name]) || details.sizes[name] < 1) ||
      (details.wingetVersion !== null && !/^\d+\.\d+\.\d+$/.test(details.wingetVersion))) {
    throw new Error('Missing publication dates, verified download sizes or WinGet version.');
  }
  return value;
}
function validatePrivacy(value) {
  if (!value || Array.isArray(value) || typeof value !== 'object' ||
      Object.keys(value).length !== 2 || !Object.hasOwn(value, 'lastUpdated') || !Object.hasOwn(value, 'contactEmail') ||
      typeof value.lastUpdated !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value.lastUpdated) ||
      typeof value.contactEmail !== 'string' ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.contactEmail)) {
    throw new Error('site/privacy.json must contain an ISO lastUpdated date and a valid contactEmail string.');
  }
  return value;
}


function configuredOrigin(productionOrigin) {
  const name = process.env.MCW_SITE_URL !== undefined ? 'MCW_SITE_URL' : 'site/origin.json productionOrigin';
  const value = process.env.MCW_SITE_URL !== undefined ? process.env.MCW_SITE_URL : productionOrigin;
  let url;
  try {
    url = new URL(value);
  } catch {
    throw new Error(`${name} must be an HTTPS root origin, such as https://mcw.example.org.`);
  }
  if (url.protocol !== 'https:' || url.username || url.password || url.pathname !== '/' || url.search || url.hash ||
      (value !== url.origin && value !== `${url.origin}/`)) {
    throw new Error(`${name} must be an HTTPS root origin without credentials, a path, a query or a fragment.`);
  }
  return url.origin;
}

function themeControl(catalog) {
  const icons = {
    system: "<rect x=\"3\" y=\"4\" width=\"18\" height=\"13\" rx=\"2\"/><path d=\"M8 21h8m-4-4v4\"/>",
    light: "<circle cx=\"12\" cy=\"12\" r=\"4\"/><path d=\"M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.4 1.4m11.2 11.2L19 19M5 19l1.4-1.4m11.2-11.2L19 5\"/>",
    dark: "<path d=\"M20.7 15.8A9 9 0 0 1 8.2 3.3 9 9 0 1 0 20.7 15.8Z\"/>",
  };
  const states = Object.entries(icons).map(([mode, graphic]) =>
    `<span data-theme-icon="${mode}" data-label="${escapeMarkup(catalog.messages[`theme.${mode}`])}" aria-hidden="true" hidden><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" focusable="false">${graphic}</svg></span>`).join("");
  return `<button type="button" class="theme-control" data-theme-control hidden>${states}</button>`;
}

function renderText(content, filename, release, origin, catalog = null, privacy = null) {
  const tokens = {
    __MCW_VERSION__: release.version,
    __MCW_WINDOWS_VERSION__: release.windows?.version,
    __MCW_WINDOWS_SHA256SUMS__: release.windows && Object.entries(release.windows.assets)
      .map(([name, sum]) => `${sum}  ${name}`).join("\n"),
    __MCW_SOURCE__: release.source,
    __MCW_INSTALLER_SHA256__: release.installerSha256,
    __MCW_ASSEMBLY__: release.assembly,
    __MCW_SOURCE_ARCHIVE_SHA256__: release.sourceArchiveSha256,
    __MCW_MANIFEST_SHA256__: release.manifestSha256,
    __MCW_SHA256SUMS__: release.assets && Object.entries(release.assets)
      .sort(([left], [right]) => left.localeCompare(right))
      .map(([name, sum]) => `${sum}  ${name}`).join("\n"),
  };
  if (catalog) Object.assign(tokens, {
    __MCW_LANG__: catalog.language,
    __MCW_OG_LOCALE__: catalog.ogLocale,
    __MCW_THEME_CONTROL__: themeControl(catalog),
    __MCW_LANGUAGE_LINKS__: languageLinks(catalog.language, filename),
    __MCW_PRIVACY_URL__: catalog.language === 'en' ? '/privacy' : `/${catalog.language}/privacy`,
    __MCW_PRIVACY_UPDATED__: privacy.lastUpdated,
    __MCW_PRIVACY_CONTACT__: `<a href="mailto:${encodeURIComponent(privacy.contactEmail).replaceAll('%40', '@')}">${escapeMarkup(privacy.contactEmail)}</a>`,
  });
  let rendered = content.replace(/__MCW_[A-Z0-9_]+__/g, (token) => {
    if (!Object.hasOwn(tokens, token)) throw new Error(`Unknown template token ${token} in ${filename}.`);
    return tokens[token];
  });
  if (indexablePages.includes(filename)) {
    if (rendered.split(originMarker).length !== 2) throw new Error(`${filename} must have exactly one MCW_ORIGIN_META comment.`);
    rendered = rendered.replace(originMarker, pageMetadata(origin, catalog.language, filename));
  } else if (filename === '404.html') {
    rendered = rendered.replaceAll(originMarker, '');
  }
  if (rendered.includes(originMarker) || /__MCW_[A-Z0-9_]+__/.test(rendered)) {
    throw new Error(`Unresolved template marker in ${filename}.`);
  }
  if (filename === 'robots.txt' && origin) rendered = `${rendered.trimEnd()}\n\nSitemap: ${origin}/sitemap.xml\n`;
  return rendered;
}

async function readCatalogs() {
  await requireDirectory(path.join(sourceDirectory, 'locales'));
  const french = JSON.parse((await readRegularFile(path.join(sourceDirectory, 'locales', 'fr.json'))).toString('utf8'));
  validateCatalog(french, languages.find(({ code }) => code === 'fr'), french);
  return Promise.all(languages.map(async (language) => {
    const catalog = language.code === 'fr' ? french :
      JSON.parse((await readRegularFile(path.join(sourceDirectory, 'locales', `${language.code}.json`))).toString('utf8'));
    return validateCatalog(catalog, language, french);
  }));
}

async function readPresentationCopy() {
  const result = await Promise.all(languages.map(async ({ code }) => {
    const filename = path.join(sourceDirectory, 'copy', `${code}.json`);
    return [code, JSON.parse((await readRegularFile(filename)).toString('utf8'))];
  }));
  const [ , master ] = result[0];
  for (const [code, copy] of result) {
    if (JSON.stringify(Object.keys(copy).sort()) !== JSON.stringify(Object.keys(master).sort())) {
      throw new Error(`Missing or extra page copy keys in ${code}.`);
    }
    for (const [key, reference] of Object.entries(master)) {
      const localized = copy[key];
      const expected = Array.isArray(reference) ? reference : [reference];
      const entries = Array.isArray(localized) ? localized : [localized];
      if (Array.isArray(reference) !== Array.isArray(localized) || entries.length !== expected.length ||
          entries.some((entry, index) => typeof entry !== 'string' || entry.split('|').some(part => !part.trim()) ||
            entry.split('|').length !== expected[index].split('|').length)) {
        throw new Error(`Invalid page copy: ${code}/${key}.`);
      }
    }
  }
  return new Map(result);
}

async function readDocsCatalogs() {
  await requireDirectory(path.join(sourceDirectory, 'docs'));
  const english = JSON.parse((await readRegularFile(path.join(sourceDirectory, 'docs', 'en.json'))).toString('utf8'));
  validateDocCatalog(english, 'en', english);
  const result = await Promise.all(languages.map(async ({ code }) => {
    const doc = code === 'en' ? english
      : JSON.parse((await readRegularFile(path.join(sourceDirectory, 'docs', `${code}.json`))).toString('utf8'));
    return [code, validateDocCatalog(doc, code, english)];
  }));
  return new Map(result);
}

function safeRelative(filename) {
  return typeof filename === 'string' && filename.length > 0 &&
    filename.split('/').every((part) => part.length > 0 && part !== '.' && part !== '..' && !/[\\:\x00-\x1f]/.test(part));
}

async function walk(directory, prefix = '') {
  const entries = [];
  const children = await fs.readdir(directory, { withFileTypes: true });
  children.sort((a, b) => a.name.localeCompare(b.name, 'en'));
  for (const child of children) {
    const relative = prefix ? `${prefix}/${child.name}` : child.name;
    if (!safeRelative(relative)) throw new Error(`Unsafe file name: ${relative}`);
    const filename = path.join(directory, child.name);
    const stat = await fs.lstat(filename);
    if (stat.isSymbolicLink() || (!stat.isFile() && !stat.isDirectory())) {
      throw new Error(`Symlinks and special files cannot be exported or replaced: ${filename}`);
    }
    entries.push({ relative, directory: stat.isDirectory() });
    if (stat.isDirectory()) entries.push(...await walk(filename, relative));
  }
  return entries;
}

async function inspectOutput() {
  const stat = await statIfPresent(outputDirectory);
  if (!stat) return null;
  if (!stat.isDirectory() || stat.isSymbolicLink()) throw new Error('site-dist is not a real directory; refusing to replace it.');
  const markerPath = path.join(outputDirectory, markerName);
  const markerStat = await statIfPresent(markerPath);
  if (!markerStat || !markerStat.isFile() || markerStat.isSymbolicLink()) {
    throw new Error('site-dist has no export ownership marker; refusing to replace it.');
  }
  const markerBytes = await readRegularFile(markerPath);
  let marker;
  try {
    marker = JSON.parse(markerBytes.toString('utf8'));
  } catch {
    throw new Error('site-dist ownership marker is invalid; refusing to replace it.');
  }
  if (marker.owner !== owner || marker.schema !== 1 || !Array.isArray(marker.files) ||
      !marker.files.includes('en/index.html') || marker.files.some((filename) => !safeRelative(filename) || filename === markerName) ||
      new Set(marker.files).size !== marker.files.length) {
    throw new Error('site-dist ownership marker is unrecognized or unsafe; refusing to replace it.');
  }
  return { stat, markerBytes, files: new Set(marker.files), entries: await walk(outputDirectory) };
}

async function writeGenerated(stage, filename, bytes, generated) {
  if (!safeRelative(filename)) throw new Error(`Unsafe export path: ${filename}`);
  const destination = path.join(stage, filename);
  await fs.mkdir(path.dirname(destination), { recursive: true });
  await fs.writeFile(destination, bytes, { flag: 'wx' });
  generated.push(filename);
}

async function preserveUnrelated(stage, previous) {
  if (!previous) return;
  for (const entry of previous.entries) {
    if (entry.relative === markerName || previous.files.has(entry.relative)) continue;
    const destination = path.join(stage, entry.relative);
    const destinationStat = await statIfPresent(destination);
    if (entry.directory) {
      if (destinationStat && !destinationStat.isDirectory()) throw new Error(`Unrelated directory collides with new export: ${entry.relative}`);
      await fs.mkdir(destination, { recursive: true });
    } else {
      if (destinationStat) throw new Error(`Unrelated file collides with new export: ${entry.relative}`);
      await fs.mkdir(path.dirname(destination), { recursive: true });
      await fs.copyFile(path.join(outputDirectory, entry.relative), destination, constants.COPYFILE_EXCL);
    }
  }
}

async function assertOutputUnchanged(previous) {
  const current = await statIfPresent(outputDirectory);
  if (!previous) {
    if (current) throw new Error('site-dist appeared during export; refusing to replace it.');
    return;
  }
  if (!current || !current.isDirectory() || current.isSymbolicLink() || current.dev !== previous.stat.dev || current.ino !== previous.stat.ino) {
    throw new Error('site-dist changed during export; refusing to replace it.');
  }
  const marker = await readRegularFile(path.join(outputDirectory, markerName));
  if (!marker.equals(previous.markerBytes)) throw new Error('site-dist ownership changed during export; refusing to replace it.');
}

async function publishedInstaller(release) {
  let installer = await readRegularFile(path.join(root, 'installer', 'install.sh'));
  let actualDigest = createHash('sha256').update(installer).digest('hex');
  if (actualDigest !== release.installerSha256) {
    const url = `https://raw.githubusercontent.com/Roman-Cuisset/miccamwatch/${release.installerSource}/installer/install.sh`;
    const response = await fetch(url, { redirect: 'error', signal: AbortSignal.timeout(30_000) });
    if (!response.ok) throw new Error(`Published installer request failed: HTTP ${response.status}. Output was not modified.`);
    installer = Buffer.from(await response.arrayBuffer());
    actualDigest = createHash('sha256').update(installer).digest('hex');
    if (actualDigest === release.installerSha256) {
      console.log(`Using verified legacy installer from ${release.installerSource}; development installer differs.`);
    }
  }
  if (actualDigest !== release.installerSha256) {
    throw new Error(`Canonical installer SHA256 mismatch: expected ${release.installerSha256}, found ${actualDigest}. Output was not modified.`);
  }
  if (/__MCW_[A-Z0-9_]+__/.test(installer.toString('utf8'))) throw new Error('Canonical installer contains unresolved template tokens.');
  return installer;
}

async function build() {
  await requireDirectory(sourceDirectory);
  await requireDirectory(path.join(root, 'installer'));
  const release = validateRelease(JSON.parse((await readRegularFile(path.join(sourceDirectory, 'release.json'))).toString('utf8')));
  const privacy = validatePrivacy(JSON.parse((await readRegularFile(path.join(sourceDirectory, 'privacy.json'))).toString('utf8')));
  const publication = JSON.parse((await readRegularFile(path.join(sourceDirectory, 'origin.json'))).toString('utf8'));
  if (!publication || Array.isArray(publication) || Object.keys(publication).length !== 1 || typeof publication.productionOrigin !== 'string') {
    throw new Error('site/origin.json must contain only a productionOrigin HTTPS string.');
  }
  const origin = configuredOrigin(publication.productionOrigin);
  const installer = await publishedInstaller(release);
  const catalogs = await readCatalogs();
  const copy = await readPresentationCopy();
  const docsCatalogs = await readDocsCatalogs();
  await requireDirectory(path.join(sourceDirectory, 'templates'));
  const templates = new Map();
  for (const filename of ['index.html', '404.html', 'privacy.html']) {
    templates.set(filename, (await readRegularFile(path.join(sourceDirectory, 'templates', filename))).toString('utf8'));
  }
  const reference = templates.get('index.html');
  const legacyIds = [...reference.matchAll(/\bid="([^"]+)"/g)].map(([, id]) => id);
  const privacyMain = templates.get('privacy.html').match(/<main\b[\s\S]*?<\/main>/)?.[0];
  if (!privacyMain) throw new Error('Could not locate the audited privacy article.');
  await requireDirectory(path.join(sourceDirectory, 'assets'));
  const assets = await walk(path.join(sourceDirectory, 'assets'));
  for (const required of ['tray-windows.png', 'top-windows.png', 'share-v024.png',
    'architecture-light.svg', 'architecture-dark.svg',
    'v024-overview-light.webp', 'v024-overview-dark.webp',
    'v024-controls-light.webp', 'v024-controls-dark.webp',
    'v024-history-light.webp', 'v024-history-dark.webp',
    'v024-settings-light.webp', 'v024-settings-dark.webp']) {
    if (!assets.some((entry) => entry.relative === required && !entry.directory)) throw new Error(`Missing required real site asset: assets/${required}`);
  }

  const lockPath = path.join(root, '.mcw-site-export-lock');
  let lock;
  try {
    lock = await fs.open(lockPath, 'wx');
  } catch (error) {
    if (error.code === 'EEXIST') throw new Error('Another export owns .mcw-site-export-lock. If a previous process was interrupted, remove that stale lock only after checking it is no longer running.');
    throw error;
  }
  let workspace;
  let keepWorkspace = false;
  try {
    await lock.writeFile(`${process.pid}\n`);
    const previous = await inspectOutput();
    workspace = await fs.mkdtemp(path.join(root, '.mcw-site-export-'));
    const stage = path.join(workspace, 'next');
    const backup = path.join(workspace, 'previous');
    await fs.mkdir(stage);
    const generated = [];
    for (const filename of entryFiles) {
      const bytes = await readRegularFile(path.join(sourceDirectory, filename));
      await writeGenerated(stage, filename, renderText(bytes.toString('utf8'), filename, release, origin), generated);
    }
    for (const catalog of catalogs) {
      const doc = docsCatalogs.get(catalog.language);
      await writeGenerated(stage, `assets/search-${catalog.language}.js`, buildSearchIndex(doc, catalog.language, release), generated);
      for (const filename of [...mainPages, 'privacy.html', 'reference.html', '404.html']) {
        const localized = filename === '404.html' || filename === 'reference.html'
          ? localizedPage(filename === '404.html' ? templates.get(filename) : reference, catalog, filename)
          : presentation({ file: filename, catalog, t: copy.get(catalog.language), release, legacyIds, doc,
            privacyBody: filename === 'privacy.html' ? localizedPage(privacyMain, catalog, filename) : undefined });
        const rendered = renderText(localized, filename, filename === 'privacy.html' ? privacyRelease : release, origin, catalog, privacy);
        await writeGenerated(stage, `${catalog.language}/${filename}`, rendered, generated);
        if (catalog.language === 'en' && filename === '404.html') await writeGenerated(stage, filename, rendered, generated);
      }
      for (const slug of docSlugs) {
        const filename = `docs/${slug}.html`;
        const html = presentation({ file: filename, catalog, t: copy.get(catalog.language), release, legacyIds: [], doc, docSlug: slug });
        const rendered = renderText(html, filename, release, origin, catalog, privacy);
        await writeGenerated(stage, `${catalog.language}/${filename}`, rendered, generated);
      }
    }
    for (const asset of assets) {
      if (asset.directory) continue;
      const filename = `assets/${asset.relative}`;
      const bytes = await readRegularFile(path.join(sourceDirectory, filename));
      const rendered = textExtensions.has(path.extname(filename).toLowerCase())
        ? renderText(bytes.toString('utf8'), filename, release, origin)
        : bytes;
      await writeGenerated(stage, filename, rendered, generated);
    }
    await writeGenerated(stage, 'install.sh', installer, generated);
    if (origin) {
      await writeGenerated(stage, 'sitemap.xml', sitemap(origin), generated);
    }
    await writeGenerated(stage, markerName, `${JSON.stringify({ owner, schema: 1, files: [...generated].sort() }, null, 2)}\n`, []);
    await preserveUnrelated(stage, previous);
    await assertOutputUnchanged(previous);
    if (previous) await fs.rename(outputDirectory, backup);
    try {
      await fs.rename(stage, outputDirectory);
    } catch (publishError) {
      if (previous) {
        try {
          await fs.rename(backup, outputDirectory);
        } catch (restoreError) {
          keepWorkspace = true;
          throw new Error(`Publish failed (${publishError.message}); restoring the previous export also failed (${restoreError.message}). Previous files remain at ${backup}.`);
        }
      }
      throw publishError;
    }
    console.log(`Exported MCW ${release.version} to ${outputDirectory}`);
    console.log(origin ? `Canonical origin: ${origin}` : 'No site origin configured: canonical/social URLs and sitemap are omitted.');
    console.log('Upload the contents of site-dist to Cloudflare Pages; no account or API token is needed to build.');
  } finally {
    try {
      if (workspace && !keepWorkspace) await fs.rm(workspace, { recursive: true, force: true });
    } finally {
      try {
        await lock.close();
      } finally {
        await fs.unlink(lockPath);
      }
    }
  }
}

try {
  await build();
} catch (error) {
  console.error(`MCW site export failed: ${error.message}`);
  process.exitCode = 1;
}
