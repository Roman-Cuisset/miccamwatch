// Single source of truth for the Documentation Center navigation and page order.
export const docGroups = Object.freeze([
  { id: 'start', pages: ['getting-started', 'installation', 'using'] },
  { id: 'control', pages: ['protections', 'notifications-privacy'] },
  { id: 'reference', pages: ['cli', 'compatibility', 'troubleshooting', 'architecture'] },
]);

export const docSlugs = Object.freeze(docGroups.flatMap((g) => g.pages));

export const docPageFiles = Object.freeze(docSlugs.map((slug) => `docs/${slug}.html`));

export const docHubFile = 'documentation.html';

export const repoUrl = 'https://github.com/Roman-Cuisset/miccamwatch';

export const wingetPrUrl = 'https://github.com/microsoft/winget-pkgs/pull/517433';

// Theme-paired verified assets used in documentation figures.
export const docFigures = Object.freeze({
  overview: {
    light: '/assets/v024-overview-light.webp',
    dark: '/assets/v024-overview-dark.webp',
    w: 836, h: 524,
  },
  controls: {
    light: '/assets/v024-controls-light.webp',
    dark: '/assets/v024-controls-dark.webp',
    w: 1136, h: 712,
  },
  history: {
    light: '/assets/v024-history-light.webp',
    dark: '/assets/v024-history-dark.webp',
    w: 836, h: 524,
  },
  settings: {
    light: '/assets/v024-settings-light.webp',
    dark: '/assets/v024-settings-dark.webp',
    w: 835, h: 524,
  },
  architecture: {
    light: '/assets/architecture-light.svg',
    dark: '/assets/architecture-dark.svg',
    w: 920, h: 430,
  },
  tray: {
    single: '/assets/flutter-tray.webp',
    w: 367, h: 282,
  },
  top: {
    single: '/assets/top-windows.png',
    w: 1200, h: 720,
  },
});

export function docRoute(lang, slug = '') {
  return slug ? `/${lang}/docs/${slug}` : `/${lang}/documentation`;
}
