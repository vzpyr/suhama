# Extension contract

## Runtime

Extensions are plain JavaScript ES modules executed by QuickJS.

TypeScript is not an extension format. It may be used as an optional authoring or build step outside Suhama, but the app imports `.js` files only. This keeps imports self-contained and avoids shipping a transpiler inside the app.

One extension is one file:

- UTF-8 text
- `.js` extension
- exactly one `export default` object
- no imports
- no manifest JSON, archive, or package directory
- one media domain per extension

The file is self-contained. Metadata, helper functions, and the domain methods all live inside the exported object or its module scope.

## Metadata

| Field | Required | Type | Notes |
| --- | --- | --- | --- |
| `apiVersion` | yes | integer | `1` for this contract |
| `id` | yes | string | Globally unique and stable. Use a reverse-domain or site-specific value, not the display title |
| `title` | yes | string | Display name |
| `version` | yes | string | Human-readable version such as `0.1.0` |
| `versionCode` | yes | integer | Positive monotonic update counter |
| `domain` | yes | string | `anime`, `tv`, `manga`, or `books` |
| `iconUrl` | no | string | Remote icon URL, cached by the host |
| `language` | no | string | BCP 47 language tag such as `en` or `de` |
| `description` | no | string | Short extension description |
| `nsfw` | no | boolean | Defaults to `false` |
| `lists` | no | array | Dynamic discovery lists |

`id` is the extension identity. Importing another file with the same `id` updates that extension. `versionCode` is used for update comparisons; `version` is for display.

Unknown metadata fields are ignored so future additions remain backward compatible.

## Required methods

| Domain | Required methods |
| --- | --- |
| `anime`, `tv` | `search`, `details`, `streams` |
| `manga` | `search`, `details`, `pages` |
| `books` | `search`, `details`, `chapter` |

All functions are called with a host context as their final argument. They may be async or return directly; the host awaits the result. Pages start at `1`. The host only calls `search` with a non-empty trimmed query.

Functions should throw a normal `Error` with a short, readable message when a request or parse fails. The host shows that message in the UI.

## Host context

Every function receives `ctx`.

### `ctx.http`

```js
ctx.http.request({
  url,
  method: 'GET',
  headers: {},
  body: '',
})
```

Returns:

```js
{
  status: 200,
  headers: {},
  body: '...',
  url: 'https://final-url-after-redirects.example/',
}
```

- `url` is required.
- `method` defaults to `GET`.
- `headers` and `body` are optional.
- Response header keys are lower-case.
- The host handles redirects, compression, cookies, and timeouts.
- `ctx.http.get(url, options)` and `ctx.http.post(url, options)` are shorthands.
- There is no binary response mode in v1.

### `ctx.html`

```js
const doc = ctx.html.parse(html);
```

`doc` and every selected element expose:

```js
doc.select(selector)        // element array
doc.selectFirst(selector)   // element or null
element.select(selector)    // element array
element.selectFirst(selector)
element.text()              // text content
element.attr(name)          // attribute string or null
element.html()              // inner HTML
```

CSS selectors are supported. `ctx.html.toText(html)` converts HTML to plain text with readable paragraph breaks.

### Runtime globals

The runtime provides `URL`, `URLSearchParams`, `TextEncoder`, `TextDecoder`, `atob`, `btoa`, and `console`.

There is no browser DOM, filesystem, process API, or Node API.

## Shared data shapes

### Media item

Returned by `search` and by each list's `fetch`.

```js
{
  id: 'opaque-item-id',
  title: 'Display title',
  coverUrl: 'https://example.com/cover.jpg',
  bannerUrl: 'https://example.com/banner.jpg',
  description: 'Short description',
}
```

Only `id` and `title` are required. `id` is opaque to the host and is passed back to `details`.

### Paged result

```js
{
  items: [],
  hasMore: false,
}
```

`items` is required. `hasMore` defaults to `false`.

### Entry

Entries represent episodes or chapters.

```js
{
  id: 'opaque-entry-id',
  title: 'Episode 1',
  number: 1,
  season: 1,
  description: '...',
  thumbnailUrl: 'https://example.com/thumb.jpg',
  airDate: '2024-01-01',
  isAired: true,
}
```

`id` and `title` are required. `id` is opaque to the host and is passed back to the content method. Entries are displayed in the order returned; sort them in the extension if needed.

## `search(query, page, ctx)`

Returns a paged result.

```js
async search(query, page, ctx) {
  const res = await ctx.http.get(
    'https://example.com/search?q=' + encodeURIComponent(query) + '&page=' + page,
  );
  const doc = ctx.html.parse(res.body);
  return {
    items: doc.select('.result').map((item) => ({
      id: item.selectFirst('a').attr('href'),
      title: item.selectFirst('.title').text(),
      coverUrl: item.selectFirst('img').attr('src'),
    })),
    hasMore: doc.selectFirst('.next') !== null,
  };
}
```

## `details(id, ctx)`

Returns the item metadata and its entries.

```js
{
  id: 'opaque-item-id',
  title: 'Display title',
  coverUrl: 'https://example.com/cover.jpg',
  bannerUrl: 'https://example.com/banner.jpg',
  description: 'Plain-text synopsis',
  genres: ['Action', 'Drama'],
  status: 'Ongoing',
  year: 2024,
  score: 8.2,
  entries: [],
}
```

`id`, `title`, and `entries` are required. `coverUrl`, `bannerUrl`, `description`, `genres`, `status`, `year`, and `score` are optional.

## Dynamic lists

`lists` is an optional array of discovery lists. The app renders whatever the extension defines.

```js
lists: [
  {
    id: 'trending',
    title: 'Trending',
    async fetch(page, ctx) {
      return { items: [], hasMore: false };
    },
  },
]
```

`id` must be unique within the extension. `title` is displayed. `fetch` returns a paged result. Lists are optional and may be omitted entirely.

## Video content

```js
async streams(entryId, ctx) {
  return {
    sources: [
      {
        url: 'https://example.com/stream.m3u8',
        label: 'Main server 1080p',
        hoster: 'Main server',
        quality: '1080p',
        headers: { Referer: 'https://example.com/' },
      },
    ],
    subtitles: [
      {
        url: 'https://example.com/subtitles.vtt',
        label: 'English',
        language: 'en',
      },
    ],
  };
}
```

- `sources` is required.
- `url` must be an absolute `http` or `https` URL.
- `label`, `hoster`, `quality`, and `headers` are optional.
- `subtitles` is optional.
- Hoster extraction is the extension's responsibility in v1, but common hosters are available through built-in explicit extractors.

### `ctx.extractors`

Each method takes an embed URL and optional options and returns `{ sources, subtitles }` in the same shape as `streams`:

```js
const result = await ctx.extractors.streamwish(url, {
  headers: { Referer: 'https://source.example/' },
  prefix: 'Server 1',
});
```

Available extractors:

`abyss`, `blogger`, `burstcloud`, `dailymotion`, `doodstream`, `embed4me`, `fastream`, `filemoon`

`fourshared`, `gdriveplayer`, `goodstream`, `googledrive`, `lulu`, `maxstream`, `mediafire`, `mixdrop`

`mp4upload`, `okru`, `pixeldrain`, `rumble`, `sendvid`, `sibnet`, `solidfiles`, `streamlare`

`streamtape`, `streamwish`, `streamz`, `upstream`, `uqload`, `vidara`, `vidbom`, `vidguard`

`vidhide`, `vidmoly`, `vido`, `vidoza`, `vimeos`, `vk`, `voe`, `vudeo`

`yourupload`, `youtube`

Supported options:

- `headers`: extra request headers.
- `prefix`: prefix added to every source label.
- `quality`: quality override for `fourshared`, `mixdrop`, `mp4upload`, `streamtape`, `streamz`, `vidoza`, and `yourupload`.
- `redirect`: follow Doodstream's redirect before extracting (default `true`).
- `fixQualities`: map Okru quality names such as `full` and `hd` to `1080p` and `720p` (default `true`).
- `referer`: override the referer for `fastream`, `filemoon`, `mixdrop`, `rumble`, `streamlare`, `upstream`, `vimeos`, and `vudeo`.
- `name`: display name for `burstcloud`, `gdriveplayer`, `goodstream`, `googledrive`, and `yourupload`.
- `suffix`: title suffix for `blogger`, `mp4upload`, and `streamlare`.
- `baseUrl`: Dailymotion base URL override.
- `password`: Dailymotion password for protected videos.
- `lang`: optional language suffix for MixDrop labels.
- `needsSleep`: keep Fastream's 5.1 second preflight wait (default `true`).

Each extractor returns empty sources when it cannot resolve a URL.

## Manga content

```js
async pages(entryId, ctx) {
  return {
    pages: [
      {
        url: 'https://example.com/page-01.jpg',
        headers: { Referer: 'https://example.com/' },
      },
    ],
  };
}
```

- `pages` is required.
- `url` must be an absolute `http` or `https` URL.
- `headers` is optional.

## Book content

```js
async chapter(entryId, ctx) {
  const res = await ctx.http.get(entryId);
  return {
    title: 'Chapter 1',
    content: ctx.html.toText(res.body),
  };
}
```

- `content` is required and must be plain text.
- Paragraphs should be separated by blank lines.
- `title` is optional.
- Use `ctx.html.toText` when the fetched response contains HTML.

## Import behavior

The host validates the API version, metadata, and required methods before installing a file.

Imported extensions appear under their declared domain in the Extensions screen. The host caches icons, keeps cookies per extension, and surfaces extension errors without crashing the app.

## Future additions

New optional metadata fields, optional methods, and host context helpers are additive within API version `1`. Breaking contract changes require a new `apiVersion`.

New explicit hoster extractors can be added under `ctx.extractors` without changing existing extensions.

## Extension repositories

Repositories are hosted raw JSON files added from the Extensions screen. Individual extension files remain self-contained `.js` modules.

### Suhama repository manifest

A Suhama repository is a JSON object with `schemaVersion: 1`. Every field is required except `sha256`. String fields marked as allowing empty values must still be present (`""`). All four domain arrays must be present (and may be `[]`).

```json
{
  "schemaVersion": 1,
  "name": "Example extensions",
  "description": "",
  "iconUrl": "",
  "extensions": {
    "anime": [
      {
        "apiVersion": 1,
        "id": "com.example.site",
        "title": "Example site",
        "version": "1.2.0",
        "versionCode": 4,
        "format": "suhama",
        "url": "anime/example.js",
        "iconUrl": "icons/example.png",
        "language": "en",
        "description": "",
        "nsfw": false,
        "sha256": "optional 64-character hex digest"
      }
    ],
    "tv": [],
    "manga": [],
    "books": []
  }
}
```

- `url` and `iconUrl` accept absolute `http` or `https` URLs or relative paths resolved against the manifest URL.
- `format` must be `suhama` or `mangayomi`.
- `apiVersion` lives on each entry. Entries with an unsupported `apiVersion` appear disabled in the UI.
- `versionCode` is a positive integer used for deduplication and update checks; `version` is for display.
- `sha256` is the only optional field. When provided, downloaded script bytes must match the digest before installation.
- Unknown extra fields are ignored.

### Mangayomi repositories

A raw Mangayomi `index.json` array URL can also be added directly. The host auto-detects arrays as Mangayomi repositories and derives the display name as `user/repo` from GitHub URLs (or the host when unavailable).

- Only JavaScript entries (`sourceCodeLanguage == 1`, or `.js` `sourceCodeUrl` when `sourceCodeLanguage` is omitted) are imported.
- Domains map from `itemType` (`0` = `manga`, `1` = `anime`, `2` = `books`, or `isManga == true` = `manga`).
- Video sources that map to `anime` can be imported as either `anime` or `tv`; manual imports and new repository installs prompt for the type, and updates keep the installed domain.
- Entry IDs are prefixed with `mangayomi.` and `versionCode` is computed using the same version mapping as manual Mangayomi imports.
- Entries are translated through the built-in Mangayomi translator on install and update.
- Across all repositories, entries are deduplicated by `id` using the highest `versionCode` (preferring `suhama` on ties).
