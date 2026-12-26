# Suhama

A cross-platform entertainment media client, built with Flutter

<p align="center">
  <img src="screenshots/ipad.png" height="400" alt="Suhama detail screen on iPad" />
  <img src="screenshots/mobile.png" height="400" alt="Suhama browse screen on mobile" />
</p>

# Features

### Catalogs

- Anime (via AniList)
- TV and movies (via Simkl)
- Manga (via AniList)
- Books (via AniList and Hardcover)

**Note:** Simkl requires login for full search. Hardcover requires login for general catalog access.

### Extension system

- Standalone JavaScript ES modules executed with QuickJS (see [EXTENSIONS.md](EXTENSIONS.md))
- Install and update extensions from JSON repositories or local `.js` files
- Built-in automatic translation for Mangayomi repositories and extensions
- Built-in stream extractors for 42 video hosts

**Note:** Suhama does not ship any extensions. You must develop or add your own.

### Players/Readers

- Extensive video player with customizable subtitles, speed controls, gestures, AniSkip, upscaling (Anime4K), and native picture-in-picture on mobile
- Extensive image viewer with display options (Continuous/Paged, LTR/RTL/TTB/BTT, double-page spread), color inversion, and upscaling (waifu2x)
- Extensive text reader with display options (Continuous/Paged, LTR/RTL/TTB, double-page spread), custom fonts via Bunny Fonts, size/padding options, and AI modifications (OpenAI-compatible, e.g. for translations)

### Tracking and library

- Built-in local library (with status, rating, progress, dates, repeat counts, and notes) and history
- Orthogonal support for remote trackers (AniList, Hardcover, Simkl and Yamtrack)
- JSON backup export and import for library, history, settings, and extensions, with merge or replace mode

### Integrations

- Discord Rich Presence for watching and reading activity

### Appearance

- Custom Material 3-leaning design system with adaptive layouts
- System, light and dark mode (+ optional AMOLED toggle)
- Dynamic color (Material You) or custom palette
- Custom app fonts via Bunny Fonts

### Network and security

- Support for custom DoH server (Cloudflare/Google/Quad9/AdGuard/Custom) and UA (Suhama/Chrome/Firefox/Safari/Custom)
- App lock with 6-digit PIN and optional biometrics

# License

[AGPL-3.0](LICENSE)
