# [stat.ilin.app](https://stat.ilin.app/)

The page is plain HTML, CSS, JavaScript and inline SVG. Its CPU and RAM readings are examples. The music box plays a recording from the app using ten ranked processes. The page uses the browser language unless the visitor chooses another one or follows a `?lang=en`, `?lang=zh-Hant` or `?lang=zh-Hans` link.

The download button opens the latest GitHub release so visitors can choose a file. The old `/download` address redirects to the same page. Cloudflare serves static files only.

From the repository root, use Node.js 22+ and Wrangler 4.

- Run the site checks with `node --test website/site.test.mjs`.
- Preview with `npx wrangler@4 dev --config website/wrangler.jsonc`.
- Publish with `npx wrangler@4 deploy --config website/wrangler.jsonc`. The macOS release runs separately.

Keep the words in `public/language.mjs` aligned with [ThermalPersonality.swift](../Sources/ilinstat/ThermalPersonality.swift). The three dashboard previews come from [Assets](../Assets). DM Sans and Pixelify Sans are served locally, with their SIL Open Font Licenses in [public/fonts](public/fonts).
