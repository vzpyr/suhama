# Suhama Storage, Backup, and Sync Specification

This specification is the authoritative storage contract for Suhama. Local data, backup archives, and Nostr sync share the exact same directory tree, filenames, schemas, envelopes, key formats, timestamps, and conflict rules. Any engineer or AI agent must be able to read this document and produce the exact same layout without inventing local conventions.

Where this document and older code disagree, the older code is wrong. No migration code is written for legacy layouts.

## 1. Directory layout

Application support directory (`getApplicationSupportDirectory()`):

```text
<support>/
├── data/
│   ├── manifest.json
│   ├── collections/
│   │   ├── library.json
│   │   ├── history.json
│   │   ├── progress.json
│   │   ├── extension_repos.json
│   │   └── extensions.json
│   ├── blobs/
│   │   └── extensions/
│   │       └── <sha256>.js
│   ├── settings/
│   │   ├── color_and_theme.json
│   │   ├── font.json
│   │   ├── trackers.json
│   │   ├── discord.json
│   │   ├── network.json
│   │   ├── player.json
│   │   ├── image_reader.json
│   │   └── text_reader.json
│   └── ui/
│       ├── library.json
│       └── browse.json
├── device/
│   ├── sync_state.json
│   └── cookies/
│       └── <sha256>.json
└── cache/
    ├── fonts/
    │   └── <id>/
    └── models/
```

Temporary scratch files (upscaler inputs/outputs, extracted shaders) live under `getTemporaryDirectory()`, never under `data/`.

Secrets live only in OS secure storage (`FlutterSecureStorage`) and never appear under `data/`, backup archives, or sync payloads:
- `anilist_access_token`
- `hardcover_access_token`
- `simkl_oauth_session`
- `yamtrack_credentials`
- `discord_user_token`
- `ai_reader_settings`
- `app_lock_pin_hash`
- `nostr_sync_key`

Device-only preferences never appear under `data/`, backup archives, or sync payloads:
- `app_lock_enabled`
- `app_lock_biometrics_enabled`
- `upscaler_cache_chapter`
- `upscaler_cache_model`
- `text_ai_cache`

## 2. Universal invariants

1. **Path format:** Relative paths inside `data/` always use forward slashes (`/`) and `snake_case` filenames.
2. **Media key format:** Library, history, and playback progress all use `domain|provider|catalogId` (`libraryEntryKey`).
3. **Timestamps:** Always UTC ISO-8601 strings (`toUtc().toIso8601String()`).
4. **Hashes:** Always 64-character lowercase hexadecimal SHA-256 digests.
5. **Blob names:** Immutable content-addressed filenames `<sha256>.js` computed from the raw UTF-8 bytes of the file.
6. **Cookie names:** `device/cookies/<sha256(utf8(extensionId))>.json`.
7. **Schema version:** `format` is `"suhama-data"` and `schemaVersion` is `2`.
8. **1:1 parity:** Local `data/`, backup `.zip` archives, and Nostr sync payloads use the exact same relative paths, JSON schemas, and scopes. No field stripping or special-case caps exist for sync or backup.

## 3. File schemas

### 3.1 Manifest (`data/manifest.json`)

```json
{
  "format": "suhama-data",
  "schemaVersion": 2,
  "updatedAt": "2027-01-02T00:00:00.000Z",
  "slices": {
    "collections/library.json": {
      "sha256": "<hex>",
      "bytes": 1234,
      "updatedAt": "2027-01-02T00:00:00.000Z"
    }
  }
}
```

Every file inside `data/` except `manifest.json` itself is recorded in `slices` by its relative path.

### 3.2 Collections (`data/collections/*.json`)

Every collection file uses one uniform envelope:

```json
{
  "entries": [],
  "tombstones": [
    {
      "key": "<item-key>",
      "deletedAt": "2027-01-02T00:00:00.000Z"
    }
  ]
}
```

| File | Key | LWW timestamp | Notes |
| --- | --- | --- | --- |
| `collections/library.json` | `domain\|provider\|catalogId` | `updatedAt` | Full `LibraryEntry` including catalog snapshot |
| `collections/history.json` | `domain\|provider\|catalogId` | `openedAt` | Full `HistoryEntry` including catalog snapshot, uncapped, sorted newest first |
| `collections/progress.json` | `mediaKey` (`domain\|provider\|catalogId`) | `updatedAt` | `PlaybackProgress` |
| `collections/extension_repos.json` | `url` | `updatedAt` | `ExtensionRepoRecord` |
| `collections/extensions.json` | `metadata.id` | `updatedAt` | `ExtensionRecord` including `blobSha256` pointing to `blobs/extensions/<sha256>.js` |

Tombstones older than 90 days are pruned on write/sync compaction.

### 3.3 Blobs (`data/blobs/extensions/<sha256>.js`)

Each installed extension's JavaScript source is stored once at `data/blobs/extensions/<sha256>.js` and referenced by `blobSha256` in `data/collections/extensions.json`. Unreferenced blobs are pruned when writing or syncing.

### 3.4 Settings (`data/settings/*.json`) and screen view state (`data/ui/*.json`)

Every settings and UI file uses one uniform envelope:

```json
{
  "values": {
    "<prefKey>": "<bool | int | double | String | List<String>>"
  },
  "meta": {
    "<prefKey>": {
      "updatedAt": "2027-01-02T00:00:00.000Z",
      "deviceId": "<device-id>"
    }
  }
}
```

Settings files follow the Settings UI rows (plus each player/reader's own settings panel). Screen view state lives under `data/ui/` so it stays separate from Settings rows while still being backed up and synced:

| Scope ID | File | Preference keys |
| --- | --- | --- |
| `settings.color_and_theme` | `settings/color_and_theme.json` | `theme_mode`, `theme_dynamic_color`, `theme_palette_color`, `theme_use_custom_color`, `theme_custom_color`, `theme_palette_variant`, `theme_amoled_dark` |
| `settings.font` | `settings/font.json` | `theme_font_id`, `theme_font_name` |
| `settings.trackers` | `settings/trackers.json` | `primary_tracker` |
| `settings.discord` | `settings/discord.json` | `discord_enabled`, `discord_mode`, `discord_gateway_warning_accepted`, `discord_show_timestamps`, `discord_show_cover_art`, `discord_hide_titles` |
| `settings.network` | `settings/network.json` | `network_doh_preset`, `network_custom_doh_url`, `network_ua_preset`, `network_custom_ua` |
| `settings.player` | `settings/player.json` | `player_fit_mode`, `player_speed`, `player_anime4k`, `player_sub_scale`, `player_sub_offset`, `player_sub_color`, `player_seek_seconds`, `player_volume_brightness_gestures`, `player_ignore_cursor_movement`, `player_keep_cursor_visible`, `player_aniskip_auto_skip`, `player_aniskip_once_per_session` |
| `settings.image_reader` | `settings/image_reader.json` | `image_reader_direction`, `image_reader_layout_mode`, `image_reader_background`, `image_reader_fit_mode`, `image_reader_invert_colors`, `image_reader_upscale_model`, `image_reader_double_page`, `image_reader_preload_count`, `image_reader_page_gap`, `image_reader_show_page_counter`, `image_reader_keep_screen_on` |
| `settings.text_reader` | `settings/text_reader.json` | `text_reader_theme`, `text_reader_direction`, `text_reader_layout_mode`, `text_reader_text_align`, `text_reader_font_size`, `text_reader_line_height`, `text_reader_text_padding`, `text_reader_two_columns`, `text_reader_show_page_counter`, `text_reader_keep_screen_on`, `text_reader_font_id`, `text_reader_font_name` |
| `ui.library` | `ui/library.json` | `library_source`, `library_domain`, `library_status_filter`, `library_sort`, `library_view_mode` |
| `ui.browse` | `ui/browse.json` | `books_catalog` |

No preference key may belong to more than one slice.

## 4. Backup archives

Backup exports a `.zip` archive containing `manifest.json` and every file inside `data/` belonging to the selected scopes (including referenced `blobs/extensions/<sha256>.js` when `extensions` is selected). Backup import supports `merge` (uses the exact same conflict rules as sync) and `replace` (replaces only the selected scopes).

## 5. Conflict resolution

- **Collections:** Per-key last-write-wins comparing UTC timestamp against existing entry and tombstone. If an entry timestamp is strictly newer than a tombstone's `deletedAt`, the entry wins; otherwise the tombstone wins.
- **Settings and UI:** Per-key last-write-wins comparing `(updatedAt, deviceId)` lexicographically as tie-breaker.
- **Blobs:** Content-addressed and immutable; they never conflict.
- **Disabled scopes:** On sync pull, disabled scopes are ignored locally. On sync push, disabled scopes are never uploaded or deleted remotely.

## 6. Nostr sync transport (`NIP-78`)

- **Event kind:** `30078` (replaceable addressable events).
- **Single secret:** One 32-byte random `syncKey` stored in OS secure storage (`nostr_sync_key`), exported/imported as a 64-character lowercase hex string (and QR code).
- **Key derivation (HKDF-SHA256, salt `"suhama-sync-v1"`):**
  - `nostrPrivKey` with info `"nostr-privkey"` (32 bytes, secp256k1 signing key; only its derived x-only pubkey is public on relays).
  - `encKey` with info `"payload-aead"` (32 bytes, AES-256-GCM encryption key; quantum-resistant confidentiality).
- **Always encrypted:** Every file under `data/` (including `manifest.json`) is gzip-compressed and encrypted with AES-256-GCM using a random 12-byte nonce and AAD = UTF-8 logical path.
- **Envelope binary layout:** `[12-byte nonce][16-byte tag][ciphertext]`.
- **Addressing (`d` tag):** `suhama/v2/<relative-path>` (for example `suhama/v2/manifest.json`, `suhama/v2/collections/library.json`, `suhama/v2/blobs/extensions/<sha256>.js`).
- **Universal chunking:** Applied identically to every file under `data/` when the base64-encoded envelope exceeds 42,668 characters (32,000 raw bytes):
  - Raw envelope bytes are split into 32,000-byte chunks.
  - Each chunk is stored at `d = suhama/v2/<relative-path>#c/<index>` with base64 content.
  - `d = suhama/v2/<relative-path>` stores JSON `{"v":1,"chunks":<count>,"sha256":"<hex-of-raw-envelope>"}`.
- **Single-event payload:** When raw envelope bytes are `<= 32,000`, `d = suhama/v2/<relative-path>` stores JSON `{"v":1,"data":"<base64>","sha256":"<hex-of-raw-envelope>"}`.
- **Default relays:** Hardcoded in `lib/sync/nostr_client.dart` (`wss://relay.damus.io`, `wss://nos.lol`, `wss://relay.primal.net`, `wss://relay.snort.social`). Not exposed in the UI.

## 7. Automatic sync triggers

- **Cold start:** Non-blocking sync after the first frame when sync is enabled with a key.
- **Resume:** Syncs on `AppLifecycleState.resumed` if at least 60 seconds have passed since the last successful sync.
- **Background:** Flushes immediately on `AppLifecycleState.paused` only if local changes are pending.
- **Setup and imports:** Syncs immediately after creating/importing a sync key, toggling a scope from off to on, or importing a backup containing an enabled scope.
- **Local edits:** Debounced 5 seconds for collections, settings, and UI view state; 45 seconds for active playback progress (flushed 2 seconds after exiting a player or reader). Disabled scopes and error-only repo refreshes never trigger sync.
- **Safety:** Single-flight with a rerun flag, silent errors with exponential backoff (`30s`, `2m`, `10m`) for automatic sync, and loop suppression while applying pulled changes.
