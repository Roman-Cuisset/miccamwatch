# MicCamWatch Website Maintenance Guide

All website source files live under `site/` and compile to `site-dist/` using pure Node.js (zero npm dependencies, strict CSP with `connect-src 'none'`).

## Commands

```sh
node --test site/localization.test.mjs
node site/build.mjs
node site/preview.mjs
```

## Centralized release metadata

Update `site/release.json` once per release (version, commits, SHA-256 digests, byte sizes, published date, history entry, and confirmed `wingetVersion`). Never set `wingetVersion` to a version whose WinGet PR is still open.

## Adding a new documentation page

1. Add the slug to `docGroups` in `site/docs-manifest.mjs`.
2. Add the page object under `pages.<slug>` in all seven `site/docs/{en,fr,de,es,ja,zh,ru}.json` files with matching section `id`s and block types.
3. Run `node --test site/localization.test.mjs && node site/build.mjs` — the build validates schema parity across all seven languages and automatically adds the page to the sidebar, pagination, search indexes (`/assets/search-<lang>.js`), `hreflang`, and `sitemap.xml`.

## Adding a translation

1. Add the language entry to `languages` in `site/localization.mjs`.
2. Add matching files `site/locales/<code>.json`, `site/copy/<code>.json`, and `site/docs/<code>.json`.
3. Add `<code>` to the `codes` set in `site/navigation.js`.

## Adding a screenshot or diagram

1. Place optimized WebP (or theme-paired SVG) files under `site/assets/`. Never expose personal data, usernames, private paths, or real network details.
2. Record provenance, version, and scope in `site/assets/captures.json`.
3. Register theme pairs in `docFigures` inside `site/docs-manifest.mjs` (or `gallerySpecs` inside `site/presentation.mjs`).

## Adding a feature or release note

- Main pages: edit the matching key in all seven `site/copy/*.json` files (`|` separates structured fields).
- News: prepend the new entry in `news` across all seven `site/copy/*.json` files and add the previous version/date to `details.history` in `site/release.json`.
- Search index: automatically rebuilt from `site/docs/*.json` at compile time.
