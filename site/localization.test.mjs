import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { languageLinks, languages, localizedPage, pageMetadata, sitemap, validateCatalog } from './localization.mjs';

const french = {
  language: 'fr', name: 'Français', ogLocale: 'fr_FR',
  messages: {
    link: '<a href="https://example.org/v__MCW_VERSION__/mcw.zip">Télécharger</a>',
    command: '<code>mcw status --lang fr</code>',
    provenance: '__MCW_SOURCE__ / __MCW_INSTALLER_SHA256__',
  },
};
function english() {
  return {
    language: 'en', name: 'English', ogLocale: 'en_US',
    messages: { ...french.messages, link: french.messages.link.replace('Télécharger', 'Download') },
  };
}
const en = languages.find(({ code }) => code === 'en');

test('metadata keys containing a colon render with safe attribute escaping', () => {
  const template = '<html lang="__MCW_LANG__"><meta content="{{@ meta:description }}"><p>{{ body }}</p></html>';
  const catalog = { language: 'ja', messages: { 'meta:description': '"<&', body: '日本語' } };
  const output = localizedPage(template, catalog, 'index.html');
  assert.match(output, /lang="ja"/);
  assert.match(output, /content="&quot;&lt;&amp;"/);
  assert.match(output, /<p>日本語<\/p>/);
  assert.doesNotMatch(output, /\{\{/);
});

test('a missing translation cannot silently use another language', () => {
  for (const mutate of [
    (value) => { delete value.messages.command; },
    (value) => { value.messages.extra = 'Unexpected'; },
    (value) => { value.messages.command = ' '; },
  ]) {
    const value = english(); mutate(value);
    assert.throws(() => validateCatalog(value, en, french), Error);
  }
  assert.throws(() => localizedPage('<p>{{ absent }}</p>', english(), 'index.html'), Error);
});

test('translation cannot change executable URLs, commands or provenance tokens', () => {
  for (const mutate of [
    (value) => { value.messages.link = value.messages.link.replace('example.org', 'unrelated.invalid'); },
    (value) => { value.messages.command = '<code>mcw unmute</code>'; },
    (value) => { value.messages.provenance = '__MCW_SOURCE__'; },
  ]) {
    const value = english(); mutate(value);
    assert.throws(() => validateCatalog(value, en, french), Error);
  }
});

test('translation cannot break the markup nesting of a safety warning', () => {
  const master = { ...french, messages: { notice: '<strong><span>Attention</span></strong>' } };
  const value = { ...english(), messages: { notice: '<strong><span>Warning</strong></span>' } };
  assert.throws(() => validateCatalog(value, en, master), Error);
});

test('homepage metadata uses canonical localized URLs and includes WebSite structured data', () => {
  const origin = 'https://miccamwatch.pages.dev';
  const enMeta = pageMetadata(origin, 'en', 'index.html');
  assert.ok(enMeta.includes(`<link rel="canonical" href="${origin}/en/">`));
  assert.ok(enMeta.includes(`"alternateName":"MCW","url":"${origin}/en/"`));

  const frMeta = pageMetadata(origin, 'fr', 'index.html');
  assert.match(frMeta, /<link rel="canonical" href="https:\/\/miccamwatch\.pages\.dev\/fr\/">/);
  assert.ok(frMeta.includes(`"alternateName":"MCW","url":"${origin}/fr/"`));

  const privacyMeta = pageMetadata(origin, 'en', 'privacy.html');
  assert.match(privacyMeta, /<link rel="canonical" href="https:\/\/miccamwatch\.pages\.dev\/en\/privacy">/);
  assert.doesNotMatch(privacyMeta, /WebSite/);
});

test("theme and platform versions are present in all seven catalogs", () => {
  const catalog = (code) => JSON.parse(readFileSync(new URL("./locales/" + code + ".json", import.meta.url), "utf8"));
  const master = catalog("fr");
  const template = readFileSync(new URL("./templates/index.html", import.meta.url), "utf8");
  for (const lang of languages) {
    const current = validateCatalog(catalog(lang.code), lang, master);
    for (const key of ["theme.system", "theme.light", "theme.dark",
      "home.upcoming.title", "home.upcoming.lead", "home.upcoming.status", "home.upcoming.stable"]) {
      assert.ok(current.messages[key]?.trim(), lang.code + ": " + key);
    }
    const page = localizedPage(template, current, "index.html");
    const announcement = page.split('class="upcoming shell"')[1].split("</section>")[0];
    assert.match(announcement, /v__MCW_VERSION__.*Windows.*Linux.*macOS/);
    assert.match(announcement, /Flutter.*|.*Flutter/);
    assert.deepEqual([...announcement.matchAll(/href="([^"]*)"/g)].map((match) => match[1]), ["#installer"]);
    const downloads = [...page.matchAll(/href="[^"]*\/download\/v([^/]+)\/(miccamwatch-hybrid-[^"]+)"/g)];
    assert.equal(downloads.length, 8);
    for (const [, version, asset] of downloads) {
      assert.equal(version, asset.startsWith('miccamwatch-hybrid-windows-')
        ? '__MCW_WINDOWS_VERSION__' : '__MCW_VERSION__');
    }
  }
});

test("language switching and search metadata keep the equivalent inner page", () => {
  const origin = 'https://miccamwatch.pages.dev';
  const xml = sitemap(origin);
  const locations = [...xml.matchAll(/<loc>(.*?)<\/loc>/g)].map(([, url]) => url);
  assert.equal(locations.length, 112);
  assert.equal(new Set(locations).size, locations.length);
  assert.ok(locations.every(url => /^\/(en|fr|de|es|ru|ja|zh)\//.test(new URL(url).pathname)));
  for (const page of ['features', 'download', 'documentation', 'news', 'privacy', 'reference', 'docs/getting-started', 'docs/installation', 'docs/protections', 'docs/cli', 'docs/architecture']) {
    const target = `/zh/${page}`;
    assert.ok(languageLinks('fr', `${page}.html`).includes(`href="${target}" lang="zh-Hans"`));
    assert.ok(pageMetadata(origin, 'zh', `${page}.html`).includes(`rel="canonical" href="${origin}${target}"`));
    assert.ok(xml.includes(`<loc>${origin}${target}</loc>`));
    assert.ok(xml.includes(`hreflang="x-default" href="${origin}/en/${page}"`));
  }
});

function launchTheme(storage) {
  const root = { dataset: {} };
  const icons = ["system", "light", "dark"].map((themeIcon) => ({
    dataset: { themeIcon, label: themeIcon }, hidden: true,
  }));
  let click;
  let ready;
  const control = {
    hidden: true,
    querySelectorAll: () => icons,
    setAttribute(name, value) { this[name] = value; },
    addEventListener(_event, listener) { click = listener; },
  };
  const document = { documentElement: root, querySelector: () => control,
    addEventListener(_event, listener) { ready = listener; } };
  runInNewContext(readFileSync(new URL("./theme.js", import.meta.url), "utf8"), { document, localStorage: storage });
  return { root, control, icons, ready, click: () => click() };
}

test("the theme button cycles system, dark, light and back with a single visible icon", () => {
  let saved = null;
  const storage = { getItem: () => saved, setItem(_key, value) { saved = value; }, removeItem() { saved = null; } };
  const page = launchTheme(storage);
  assert.equal(page.control.hidden, true);
  page.ready();
  assert.equal(page.control.hidden, false);
  for (const mode of ["system", "dark", "light", "system"]) {
    assert.equal(page.control.title, mode);
    assert.equal(page.control["aria-label"], mode);
    assert.deepEqual(page.icons.filter((icon) => !icon.hidden).map((icon) => icon.dataset.themeIcon), [mode]);
    assert.equal(page.root.dataset.theme, mode === "system" ? undefined : mode);
    assert.equal(saved, mode === "system" ? null : mode);
    const reloaded = launchTheme(storage);
    assert.equal(reloaded.root.dataset.theme, page.root.dataset.theme);
    page.click();
  }
  saved = "unknown";
  assert.equal(launchTheme(storage).root.dataset.theme, undefined);
});

test("the theme button remains usable if storage is unavailable", () => {
  const denied = () => { throw new Error("Storage denied"); };
  const page = launchTheme({ getItem: denied, setItem: denied, removeItem: denied });
  page.ready();
  for (const mode of ["system", "dark", "light", "system"]) {
    assert.equal(page.control["aria-label"], mode);
    page.click();
  }
});

test("all seven documentation catalogs share identical schema, slugs, and section ids", async () => {
  const { validateDocCatalog } = await import('./docs-render.mjs');
  const en = JSON.parse(readFileSync(new URL('./docs/en.json', import.meta.url), 'utf8'));
  for (const lang of languages) {
    const doc = JSON.parse(readFileSync(new URL(`./docs/${lang.code}.json`, import.meta.url), 'utf8'));
    assert.doesNotThrow(() => validateDocCatalog(doc, lang.code, en));
  }
});
