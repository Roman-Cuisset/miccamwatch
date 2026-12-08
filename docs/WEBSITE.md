# Website maintenance

[Documentation index](README.md) · [Project overview](../README.md)

The official site is <https://miccamwatch.pages.dev/>, hosted on Cloudflare
Pages. GitHub Releases hosts downloads; the static site is not an executable mirror.
This guide describes maintenance, **not authorization to deploy**. A documentation
change must not silently publish an application candidate or change production.

## Source and release facts

`site/` builds a static website in English, French, German, Spanish, Russian,
Japanese and Simplified Chinese. Node runs the exporter and the local preview.
The browser receives HTML, CSS and two small scripts for the theme and navigation.

- `site/release.json` describes the published version. It pins the source and
  assembly commits, package and manifest hashes, official byte sizes, publication
  dates and the verified WinGet version.
- `site/origin.json` records `https://miccamwatch.pages.dev`.
- [`captures.json`](../site/assets/captures.json) records the source release,
  scope and processing for each screenshot. The Flutter gallery uses the public
  Windows v0.22.2 package with an isolated read-only session. The historical tray
  screenshot carries its version in every locale. Preserve original bytes in
  private evidence and export cropped, metadata-free WebP files for the web.
- Privacy content and hosting/download processing are described in the
  [official policy](https://miccamwatch.pages.dev/privacy). Do not infer the
  Cloudflare account's live analytics settings from an old source comment.
- The `privacyRelease` context in `site/build.mjs` retains the audited
  **0.20.0 / a265220…** version and source. The redesigned page places a short
  description of language, theme, hosting and explicit update checks above the
  full audited article.

## Build and check locally

Run from the repository root with Node.js 24. The site has no npm dependencies.

```sh
node --test site/localization.test.mjs
node site/build.mjs
node site/preview.mjs
```

Open [the local French preview](http://127.0.0.1:8767/fr/). The server binds to
loopback and accepts an optional port argument. Rebuild and reload after edits.
`site-dist/` contains the six public pages per locale, the technical reference,
localized 404 pages, canonical and alternate metadata, sitemap, assets and
`install.sh`. The exporter checks both translation catalogs and verifies the
installer digest before replacing the output.

The exported installer must match the SHA-256 in `site/release.json`, even when
the application checkout is newer. A matching local `installer/install.sh` is
reused; otherwise the builder fetches that file from the exact published
40-character source commit on GitHub over HTTPS, without redirects, and verifies
the same digest before writing output. That build requires network access.
An unavailable source or mismatched digest stops the export without replacing
existing output. Never update the public release pin just to build a candidate.

The root is English by default. An explicit language selection follows the
equivalent page and is remembered when returning to the root. All seven locale
paths and the original `/privacy` and `/install.sh` remain available. Common
home fragments retain visible destinations. Other historical home fragments
open the matching anchor of the localized technical reference when JavaScript
is available.

## Components and content

- `presentation.mjs` renders the shared header, footer, page layouts, panels,
  feature cards, screenshots and links. Add a route there and in
  `localization.mjs` so it receives canonical and alternate links, language
  switching and sitemap coverage.
- `copy/{locale}.json` holds the new page content. Edit the same keys across all
  seven files. A vertical bar separates the fields of a structured row such as
  a title and description. The build rejects missing fields and empty locales.
- `templates/index.html` retains the technical reference and its anchors.
  `templates/privacy.html` supplies the audited notice. Their translations
  remain in `locales/{locale}.json`, with validation of executable URLs and
  command markup.
- `design.css` defines the visual tokens and layout. `theme.js` starts before
  the stylesheet and applies the saved mode. The header cycles system, dark,
  light and back to system. In system mode CSS watches `prefers-color-scheme`.

For a new release, compare the official GitHub assets against `SHA256SUMS`,
verify the public installer and catalog version, then update `release.json`
and the seven news entries. Preserve the legacy installer pins for
`/install.sh`. Before exporting, check the equivalent pages, package sizes and
hashes, signature and hardware disclosures, and the attestation command against
the new release. Keep capture captions tied to the version actually shown.

The exporter refuses unowned or symlinked output and preserves unrelated files.
If Windows returns EPERM or an ownership check fails, inspect the existing output;
do not force deletion, alter ACLs, or bypass antivirus to make a build pass.
The output directory is generated content and should not be committed.

## Cloudflare Git integration

Use the repository root, not `site`, as the build root:

| Setting | Value |
| --- | --- |
| Framework | None |
| Repository root | Empty/default |
| Build command | `node site/build.mjs` |
| Output directory | `site-dist` |
| Node major | `NODE_VERSION=24` reproduces the qualified setup |

Publishing raw `site/` can expose unresolved templates and omit the generated
installer. Keep production pointed at the deliberately approved branch; pushing a
GUI or documentation branch is not approval for a production deployment.

Canonical/hreflang/sitemap and localized social images use the stable production
origin, **not** an ephemeral `CF_PAGES_URL` preview hostname. `MCW_SITE_URL` can
explicitly select another real HTTPS root origin for a separate deployment.
A paid/custom domain is not required; keep the official `pages.dev` address.

## Rollback

After visual approval, merge the site branch through the repository's normal
review and deploy to the existing Pages project from its production branch.
Record the current successful deployment first. If the new production site
needs rollback, select the last good deployment from the existing project's
deployment history. Then revert the website commits through Git and verify
the actual production response. This keeps the production branch and site
in sync for the next build.

## After an authorized deployment

Check the HTML actually served, not just the local build:

- Root English and all seven language routes, without JavaScript or authentication.
- Privacy routes, contact links, language selectors, and footer links.
- Release/download versions, checksum instructions, and the exact exported installer.
- Canonical, `hreflang`, sitemap/robots, structured data, favicon, and localized 404s.
- Desktop/mobile layout, keyboard navigation, the theme cycle, and secure headers.

Do not relax CSP to permit an unexpected injected beacon. Confirm live hosting
settings separately. Earlier Cloudflare repairs, browser/clipboard limitations,
and deployment hashes remain version-scoped in the
[release history](RELEASE_HISTORY.md), not claims about today's production state.
