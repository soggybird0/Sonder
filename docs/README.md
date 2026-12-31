# Sonder Docs

Astro + [Starlight](https://starlight.astro.build/) documentation site.

## Live preview

```bash
cd sonder-docs
npm install
npm run dev
```

Open the URL Astro prints (usually `http://localhost:4321`).

## Build

```bash
npm run build
npm run preview
```

## Layout

- `src/content/docs/index.mdx` — splash hero
- `src/content/docs/modules/*` — one page per module (stubs)
- `src/content/docs/reference/*` — types, options, errors
- `src/content/docs/guides/*` — reserved (empty for now)
- `src/styles/custom.css` — dark + mint theme
- `astro.config.mjs` — sidebar + Starlight config

Guides are intentionally empty; module routes and theme are ready to fill.
