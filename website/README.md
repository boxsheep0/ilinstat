# [stat.ilin.app](https://stat.ilin.app/)

The page is plain HTML, CSS, JavaScript and inline SVG. Its CPU and RAM readings are examples. The music box plays a recording from the app using ten ranked processes. The page uses the browser language unless the visitor chooses another one or follows a `?lang=en`, `?lang=zh-Hant` or `?lang=zh-Hans` link.

The Worker handles `/download`. It checks the latest public GitHub release for its matching universal ZIP, with a five-minute cache. If GitHub is unavailable or the upload is still in progress, the visitor goes to the release page.

From the repository root, use Node.js 22+ and Wrangler 4.

- Run the redirect tests with `node --test website/download.test.mjs`.
- Preview with `npx wrangler@4 dev --config website/wrangler.jsonc`.
- Publish with `npx wrangler@4 deploy --config website/wrangler.jsonc`. Only the site assets and download handler are deployed. The macOS release runs separately.

Keep the words in `public/app.js` aligned with [ThermalPersonality.swift](../Sources/ilinstat/ThermalPersonality.swift). The three dashboard previews come from [Assets](../Assets). DM Sans and Pixelify Sans are served locally, with their SIL Open Font Licenses in [public/fonts](public/fonts).
