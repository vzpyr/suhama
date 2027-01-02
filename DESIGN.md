# Suhama Design System & Agent Contract

This specification is the authoritative design ruleset for every screen, sheet, widget, and player in Suhama. Any engineer or AI agent must be able to read these rules and produce the same visual and motion result without inventing local styling. Where this document and an existing call site disagree, the call site is wrong.

## 1. Identity

Suhama is a custom Flutter design language. It is not Material 3 Expressive mimicry, not stock Flutter defaults, and not a native/Kotlin rewrite. Material widgets are used as primitives under Suhama styling.

The look is:
- rounded, soft, and dark-scrimmed on media surfaces
- driven by harmonized dynamic color (`dynamic_color` + `ColorScheme`)
- set in Google Sans Flex, bundled offline
- springy in interaction feedback and fluid in screen transitions
- ripple-based on every tappable surface
- shared-element animated between posters and detail view

Single sources of truth:
- Tokens: `lib/theme/suhama_tokens.dart`
- Theme assembly and typography roles: `lib/theme/app_theme.dart`
- Enforcement: `dart tool/check_design.dart`

## 2. Hard rules

### 2.1 Color

Colors come only from:
- `Theme.of(context).colorScheme` for all normal surfaces, content, containers, outlines, errors, and interactive states
- `SuhamaColors` for app-level media/scrim chrome: `scrim`, `canvas`, `onMedia`, `rating`
- `SuhamaLogoColors` for the app logo mark: `background`, `foreground`, `blush`
- `SuhamaPaletteSwatch` for the circular palette color swatches (red, pink, purple, deep purple, indigo, blue, light blue, cyan, teal, green, light green, lime, yellow, amber, orange, deep orange, brown, grey, blue grey) used as palette seeds when dynamic color is off
- `SuhamaPlayerColors` for video player panels and subtitles
- `SuhamaReaderColors` for text reader and manga reader palettes

MUST:
- Use `ColorScheme` roles before reaching for a fixed token.
- Use `SuhamaColors.scrim` / `SuhamaColors.canvas` / `SuhamaColors.onMedia` with `.withValues(alpha: ...)` for media overlays and gradient scrims.
- Use `SuhamaPlayerColors` and `SuhamaReaderColors` inside player/reader code only.

FORBIDDEN outside `lib/theme/suhama_tokens.dart`:
- `Color(0x...)` or `ui.Color(0x...)`
- `Colors.white`, `Colors.black`, `Colors.white70`, `Colors.white60`, `Colors.white54`, `Colors.white38`, `Colors.white24`, `Colors.black87`, or any `Colors.*` except `Colors.transparent`
- adding a new raw palette constant anywhere outside the tokens file

`Colors.transparent` is permitted only for neutral elevation/tint/divider/shadow clearing.

Dynamic color MUST go through `SuhamaDynamicColorBuilder` (`lib/theme/suhama_dynamic_color.dart`), which builds every `ColorScheme` role directly from the OS tonal palettes, including `surfaceContainer*` and fixed roles. Do not use `dynamic_color`'s `DynamicColorBuilder`/`toColorScheme()`, because it regenerates modern roles from `ColorScheme.fromSeed()` and reintroduces hue (teal-tinted surfaces) when the OS palette is monochrome. When the OS accent palettes have chroma below 4, the builder uses the monochrome variant so the scheme stays truly grayscale.

When dynamic color is off, the scheme is generated with `ColorScheme.fromSeed` using `ThemeSettings.seedColor` (selected palette swatch color or user custom color) and `ThemeSettings.paletteVariant` (`tonalSpot`, `fidelity`, `monochrome`, `neutral`, `vibrant`, `expressive`, `content`, `rainbow`, `fruitSalad`). There is no hardcoded blue fallback seed. When dynamic color is on, palette color and palette style controls are disabled because the OS supplies the palette and scheme style.

When `ThemeSettings.useAmoledDark` is enabled, the dark scheme is post-processed by `AppTheme.amoledScheme`: `surface`/`surfaceDim`/`surfaceContainerLowest` become `SuhamaColors.canvas` (pure black), and elevated container roles step up from black with low-alpha `onMedia` overlays. Light theme is unaffected.

### 2.2 Shape and radii

Only `SuhamaRadii` values are legal: `xs` (8), `sm` (12), `md` (16), `lg` (20), `xl` (24), `xxl` (28), `pill` (999), and `sheet` (top 28). Painters use `SuhamaRadii.rXs` through `rPill`.

FORBIDDEN outside `lib/theme/suhama_tokens.dart`:
- `BorderRadius.circular(...)`
- `Radius.circular(...)`
- `ui.Radius.circular(...)`
- arbitrary rounded-rect radii

Recipe:
| Surface | Radius |
| --- | --- |
| Poster / media card / list tile / image frame | `lg` (20) |
| Standard card / large container / video HUD | `xl` (24) |
| Hero banner / dialog / floating player panel | `xxl` (28) |
| Bottom sheet | `sheet` |
| Search field / pill / badge / nav pill / chips | `pill` |
| Segmented/compact badge | `sm` or `md` |
| Tiny inset badge / 8px inset | `xs` |

### 2.3 Motion

Only `SuhamaMotion` durations and curves are legal for UI animation.

| Token | Value | Use |
| --- | --- | --- |
| `fast` | 140 ms | direct interaction feedback, border/focus changes, press release |
| `label` | 180 ms | icon swaps, small animated switchers, image fade-out |
| `medium` | 220 ms | image fade-in, reader panels, control overlay fades, layout changes |
| `nav` | 280 ms | bottom navigation indicator movement |
| `slide` | 320 ms | page/tab slide changes |
| `loader` | 1100 ms | looping expressive loaders |
| `blush` | 3000 ms | logo blush reaction: quick fade in, long hold, fade out |

Curves:
- `enter` = `Curves.easeOutCubic` for entrances, movement, focus, expansion
- `exit` = `Curves.easeInCubic` for exits and fading out
- `press` = `Curves.easeOutBack` for springy press/release feel

FORBIDDEN outside `lib/theme/suhama_tokens.dart`:
- `Curves.*`
- literal `Duration(milliseconds: ...)` or `Duration(seconds: ...)` for animations/transitions
- new bespoke animation constants in widgets

Behavioral timers (auto-hide controls, seek HUD, debounce) and network timeouts are not motion tokens and stay next to their behavior with `Timer(...)`.

Interaction recipe:
- Tappable cards/surfaces use `Material` + `InkWell` with the same `borderRadius`, clipped to the surface, so the ripple stays inside the shape.
- Pressable posters/cards use `AnimatedScale` toward `0.96` with `SuhamaMotion.fast` and `SuhamaMotion.enter`/`SuhamaMotion.press`.
- Shared-element posters use `Hero` with `transitionOnUserGestures: true`. The `Hero` child itself MUST carry the rounded clip (`MediaImage(borderRadius: ...)` or `ClipRRect`), never rely on an ancestor clipper: the flight shuttle renders the child outside the source/target ancestors, and the default shuttle uses the destination `Hero` child in both directions.
- Switchers and nav indicators animate position/width with `SuhamaMotion.enter`.
- Never use bare `GestureDetector` for a simple tap when an ink surface is possible.

### 2.4 Typography

- Default family: bundled `GoogleSansFlex` (`assets/fonts/GoogleSansFlex.ttf`). Users may pick a Bunny Fonts family from `FontPickerScreen`; the screen shows the built-in font and current selection, and only runs a search-backed list after a query. Visible result rows load their regular weight lazily for an in-font preview, while selecting a font loads/caches full weights as `.ttf` and registers them with `FontLoader`. WOFF2 decoding uses the local `packages/woff2_local` fork backed by pure-Dart Brotli so Android works. Keep all text on `Theme.of(context).textTheme` roles so `AppTheme.build(fontFamily: ...)` applies the chosen family globally. Never add another bundled font family.
- All Flutter text uses `Theme.of(context).textTheme` roles. `AppTheme.build` owns the tuned text theme (weights, tracking, line heights, display/hero sizes).
- `copyWith` on a text role may adjust color and emphasis weight/line height for a specific component; it must never introduce a new `fontSize` literal.

FORBIDDEN:
- literal `fontSize:` in widgets outside the custom painter in `lib/players/image/image_page_model.dart` and the video subtitle overlay in `lib/players/video/video_player_screen.dart`
- non-empty `TextStyle(...)` in widgets outside those two rendering-specific files
- raw colors inside any `TextStyle`

### 2.5 Spacing and component sizes

Spacing scale (`SuhamaSpacing`): `xxs` 2, `xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 20, `xxl` 24, `xxxl` 32.

- Structural spacing (page gutters, section gaps, card/sheet padding, list row padding, control gaps) uses `SuhamaSpacing` tokens and `SuhamaSizes` constants.
- `SuhamaSpacing` is the canonical 4-point rhythm; when a scale entry fits, use it.
- Literal dimensions are allowed only for content geometry: poster widths/aspect ratios, custom painter coordinates, slider min/max, image cache widths, and one-off micro insets inside a component.
- Repeated component dimensions belong in `SuhamaSizes`: search height 56, nav height 74, nav pill 64×32, rail width 120, rail item 76, rail pill 104×68, icon sizes 12/18/22/24, badges 40/36, hero height 360, settings row padding 14, player action 42, content widths 1280/960/880, sheet max width 560, desktop initial size 1280×800, and desktop minimum size 720×560.
- Responsive layout switches at `SuhamaBreakpoints.wide` (720 logical pixels). Content caps live in `SuhamaAdaptiveContent` (`lib/widgets/suhama_adaptive.dart`) with `SuhamaSizes.goodContentMaxWidth` (1280), `narrowContentMaxWidth` (960), and `settingsContentMaxWidth` (880).
- Desktop windows are titled `Suhama`, start at 1280×800, center on launch, and never shrink below 720×560. Mobile uses edge-to-edge system UI.

### 2.6 Copy

All user-facing strings follow `STRINGS.md` without exception.

## 3. Component recipes

### Chrome and navigation
- User-facing copy always calls installed JavaScript modules `Extensions`; `Source` is reserved for selectable playback streams and reader chapter choices.
- All five tab screens use `SuhamaTabHeader` (`lib/widgets/suhama_tab_header.dart`): a floating/snapping `SliverAppBar` with a `SuhamaLogoPill` brand mark at left (the kanji glyph at 72×32 using `onSurface` with no pill background) and the `History`, `Extensions`, and `Settings` icon buttons at right. Tapping the brand mark plays a `SuhamaMotion.blush` blush overlay using `SuhamaLogoColors.blush` with a quick fade in, long hold, and fade out, no ink splash, and shows a rotating tsundere kaomoji snackbar for `SuhamaMotion.blush` so its slide and fade share the blush timeline and disappear with the blush. Do not put tab names or catalog attribution in the header; tab identity lives in the bottom nav and in-content tabs.
- Compact shell uses the custom animated bottom bar (`lib/screens/shell/app_shell.dart`), not `NavigationBar`.
- Wide shell replaces the bottom bar with the custom animated side rail on the left (`SuhamaSizes.railWidth` 120), with the same destinations, icon/label recipe, `secondaryContainer` selected pill wrapping the icon and label animated with `SuhamaMotion.nav` + `enter` using `railPillWidth` × `railPillHeight`, and `InkWell` tabs with `SuhamaRadii.xl`. The rail is not `NavigationRail`.
- Selected indicator: `SuhamaSizes.navPillWidth` × `navPillHeight` pill filled with `secondaryContainer`, animated with `SuhamaMotion.nav` + `enter`.
- Tab icon swaps with `AnimatedSwitcher` using `label` + `enter`/`exit`.
- Inactive tabs still carry ink (`Material` + `InkWell` with `SuhamaRadii.xl`).
- Tab content is a non-scrollable `PageView` animated with `slide` + `enter`.

### Search
- Use `SuhamaSearchField` (`lib/widgets/suhama_search_field.dart`), not stock `SearchBar`.
- Pill radius, `searchHeight` 56, `surfaceContainerHigh` fill, focus border from `primary`, subtle unfocused `outlineVariant`, animated with `fast` + `enter`.
- Catalog search pagination appends pages in place with a centered `Load more` outlined button, an in-place `ExpressiveLoader` while loading, and inline retry copy when a page fails.

### Media surfaces
- Browse and library content is capped with `goodContentMaxWidth` (1280), and poster grids derive columns from the actual content width (3/4/5/6 columns at 640/900/1200) rather than the window width.
- History and extensions content is centered with `narrowContentMaxWidth` (960).
- `MediaCard` (`lib/widgets/media_card.dart`): poster radius `lg`, `Hero` sharing, scrim gradient at bottom, rank badge radius `sm`, score pill, bottom count badge radius `xs`, press scale 0.96.
- `HeroBannerCarousel` (`lib/widgets/hero_banner.dart`): height 360, card radius `xxl`, scrim gradient from top to bottom, meta pills radius `pill`, ink overlay filling the card, indicator dots animated with `medium` + `enter`.
- Image fade transitions use `SuhamaMotion.fast`/`medium` and `enter` (`lib/widgets/media_image.dart`).

### Settings
- Grouped cards: `Material` with `surfaceContainerLow`, radius `xl`, clipped anti-alias, no elevation.
- Rows: horizontal 16, vertical 14 (`SuhamaSizes.rowVerticalPadding`), leading badge 40 with radius `md` and `SuhamaSizes.icon`, title `titleMedium`, subtitle `bodySmall` with `onSurfaceVariant`, trailing icon with `IconTheme` size from tokens, tap via `InkWell`. All settings rows use the default neutral badge (`surfaceContainerHigh`/`onSurfaceVariant`); never tint individual row badges differently.
- Dividers: indent 70, end indent 16, standard `Divider`.
- Segmented controls full width inside the group with matching token padding.
- Shared settings components live in `lib/screens/settings/settings_widgets.dart` (`SettingsSectionHeader`, `SettingsGroup`, `SettingsRow`, `SettingsIconBadge`) and must be reused instead of duplicating rows.
- Wide screens use a two-pane layout from `SuhamaBreakpoints.wide`: a left destination list grouped by section (`SuhamaSizes.settingsListWidth` 320, selected row filled with `secondaryContainer`/`onSecondaryContainer` while keeping the neutral row badge) and the selected destination content on the right under its pane title. Embedded destination content keeps the compact screen recipes and omits the duplicate `AppBar`; compact screens keep the existing pushed routes. Both layouts cap content with `settingsContentMaxWidth`.
- Main `SettingsScreen` has an `Appearance` section with `Color and theme` (pushes `ColorAndThemeScreen`) and `Font` (pushes `FontPickerScreen`) rows; theme mode, AMOLED dark mode, dynamic color, palette color, custom color, and palette style live on `ColorAndThemeScreen`.
- The `About` section has a `Suhama` row that pushes `AboutScreen`, which shows the centered `SuhamaLogo` above the centered app name and version. Tapping the logo spins it once with `SuhamaMotion.loader` + `enter` through an ink surface with a `Spin logo` tooltip. Tapping again while it spins adds another turn and restarts the eased spin from the current angle, accelerating it.
- Palette color shows a wrap of circular color swatches with tooltips/semantics only (no visible text labels) plus a custom-color swatch that opens an HSV color dialog. Palette color/custom and palette style controls are disabled with reduced opacity while dynamic color is on.

### History
- The header `History` button pushes `HistoryScreen`. It has pill tabs `All`, `Anime`, `TV and movies`, `Manga`, and `Books`, shows unique opened titles newest first with opened timestamps, and has a confirmed clear-all action.

### Detail
- Compact detail uses the pinned pill tab bar with a `TabBarView` for Details and the domain action tab.
- Wide detail keeps the full-width cover header and full-width action row at the top, then shows Details on the left and the media pane on the right with independent scroll controllers and pane headers. The panes are separated only by a vertical divider, with no horizontal rules below the pane headers. The header scales with viewport height between `detailWideHeaderMinHeight` (192) and `detailWideHeaderHeight` (240).
- Detail cover lives in a `Hero` (gesture transitions enabled) with radius `lg`, shadow, and an ink overlay to open the cover sheet.
- Meta chips and tags use `pill`; info cards use `xl`; relation/character cards use `xl` or `lg`; sheets use `sheet` radius and drag handle.
- All radius values come from the table in 2.2 only.

### Sheets, dialogs, bars
- Bottom sheets: `showDragHandle: true`, radius `sheet`, background `surfaceContainerLow`, no surface tint, constrained to `SuhamaSizes.sheetMaxWidth` (560) and centered at the bottom edge on wider viewports. On desktop this keeps sheets as centered compact panels instead of full-width strips.
- Dialogs: radius `xxl`, background `surfaceContainerHigh`, centered.
- Snackbars: floating, radius `lg`, `inverseSurface`/`onInverseSurface`. `SuhamaScaffoldMessenger` wraps every snackbar content in `SuhamaSnackBarContent`, which slides and fades the surface in with `SuhamaMotion.enter`, holds, and slides and fades it out with `SuhamaMotion.exit` over the snackbar duration; the outer `SnackBar` animation is disabled so only the content surface animates.
- Search/segmented/chips: `pill` or `md`, no default M3 chrome.
- Chip selection state switches immediately with no select/enable animation, so the previous tag never lingers dark after a filter change.
- Keep-alive tabs stop tickers and hero story progress while inactive or covered by another route; carousels never auto-advance offscreen.

### Platform behavior and input
- Global scroll behavior is `SuhamaScrollBehavior` (`lib/theme/suhama_scroll.dart`): iOS and macOS use `BouncingScrollPhysics`, all other platforms use `ClampingScrollPhysics`. Vertical scrollables show desktop scrollbars automatically. Horizontal rails, carousels, tabs, and chip strips use `SuhamaHorizontalScroll`, which maps vertical mouse-wheel input to horizontal scrolling and renders a desktop horizontal scrollbar; native horizontal gestures and trackpad motion stay intact.
- Hover effects are pointer-only and never trigger for touch. Theme `hoverColor` is `onSurface` at 6% alpha, and `focusColor` is `primary` at 12% alpha. Pressable cards lift subtly on hover with `SuhamaMotion.fast` and `SuhamaMotion.press`/`enter` (`MediaCard` 1.02, PIN keypad 1.03) while press remains the stronger contraction. Clickable ink surfaces use the adaptive click cursor; custom tap surfaces (reader pages and the video canvas) declare `SystemMouseCursors.click` or hide the cursor while video controls are idle.
- Fullscreen goes through `SuhamaFullscreen` (`lib/core/fullscreen.dart`): desktop toggles native window fullscreen, mobile toggles immersive mode and only locks landscape when explicitly requested. Video enters fullscreen on open and restores the previous desktop fullscreen state or mobile system UI and orientation on close.
- Keyboard shortcuts:
  - Shell: Ctrl/Cmd+1 through 5 select the five tabs, Ctrl/Cmd+, opens Settings, Ctrl/Cmd+F focuses the active Browse search field, and Escape unfocuses an active text field or pops the current route unless the app lock is engaged.
  - Video: Space or K toggles play/pause, Left/Right seek, Up/Down change volume in 5% steps, M toggles mute, F or F11 toggles fullscreen, N/P or Shift+Left/Right switch episodes, and Escape closes the active panel or exits the player. Mouse movement reveals controls and schedules hiding; the cursor hides once controls time out while playing. Desktop primary click toggles play/pause; touch tap toggles the control chrome.
  - Image reader: arrows, PageUp/PageDown, and Space turn pages in reading order (Shift+Space goes back), Home/End jump to the first/last page, + and - zoom, 0 resets zoom, F/F11 toggles fullscreen, and Escape closes a sheet or back out. Text reader uses the same page, edge, fullscreen, and Escape shortcuts.
  - PIN: top-row and numpad digits enter digits, Backspace/Delete removes a digit, Enter triggers biometrics when available, and Escape backs out of setup/verify flows but does nothing on the unlock gate.
  - Icon buttons, sheets, and dialogs keep Flutter focus traversal enabled, and desktop focus rings use the theme focus color.
- Image saving uses the `com.vzpyr.suhama/gallery` channel: iOS writes to Photos through PhotoKit, Android writes through MediaStore into `Pictures/Suhama`, and Linux/Windows write into the user Pictures folder under `Suhama`.
- App icons use `SuhamaLogoColors`: Android has one adaptive launcher icon with a monochrome layer plus mdpi–xxxhdpi legacy PNG fallbacks, Linux embeds the 512px PNG round icon as a GResource for the GTK window icon, Windows uses a 16–256px ICO, and iOS uses the single opaque 1024×1024 universal `AppIcon.png` asset catalog layout compatible with xcross instead of an Icon Composer bundle.
- Manga upscaling uses the `com.vzpyr.suhama/upscaler` channel with bundled ncnn Waifu2x models on Android, iOS, and desktop. Models are extracted from bundled assets, caches stay in the app temporary directory, and unsupported models fall back to `Off`. Anime4K uses bundled mpv GLSL shaders with copy-back hardware decoding (`mediacodec-copy` on Android, `videotoolbox-copy` on Apple platforms, `auto-copy` on desktop), offers `Off`, `Medium`, `Large`, and `Very large` presets selected via a slider that adapt to the source resolution, and remains plug-and-play.

### Players and readers
- Video player canvas is `SuhamaColors.canvas`; media controls use `SuhamaColors.onMedia` and alpha variants from token bases only.
- Buffering loader is centered inside `SafeArea` and the center play/pause button is hidden while buffering; never show both in the same spot.
- Player chrome is intentionally always dark in both app themes so overlays stay legible over arbitrary video; app shell screens follow the active light/dark theme.
- Floating player panels: radius `xxl`, background `SuhamaPlayerColors.panelScrim`, border `onMedia` 10% alpha, and a self-contained dark theme from `SuhamaPlayerColors.panelScheme` + `AppTheme.build`, never the outer app light/dark scheme. Player sliders everywhere use `SuhamaPlayerColors.sliderTheme` so tracks and thumbs stay readable on video and dark panels. Player panels animate in and out with an `AnimatedSwitcher` fade plus right-side slide using `SuhamaMotion.medium` + `enter`/`exit`; panel contents must be built below the player theme (`Builder` in `playerPanelTheme` scope), never with the outer app theme.
- Subtitles use `SuhamaPlayerColors.subtitleWhite/Yellow/Cyan`; subtitle font scaling stays inline in `video_player_screen.dart` because it is rendering geometry.
- Text reader palettes use only `SuhamaReaderColors` and `ColorScheme.surface/onSurface` for `auto`. Book text font is reader-specific: `Reader font` in text reader settings opens `FontPickerScreen` in reader mode, offering the global app font or a Bunny Fonts family persisted under `text_reader_font_id`/`text_reader_font_name`; only the reading canvas applies the reader font.
- Manga reader painter output uses only `SuhamaReaderColors` and `SuhamaRadii.rXxl`/`rPill`.
- Keyboard focus for players and readers uses an autofocused `Focus` with `onKeyEvent`; icon-only controls stay focusable through default Flutter focus traversal and carry tooltips from `STRINGS.md`.

## 4. Enforcement workflow

Before finishing any UI change:
1. `dart format lib`
2. `flutter analyze`
3. `dart tool/check_design.dart`

`tool/check_design.dart` fails on raw colors, raw radii, raw curves, animation Duration literals, raw widget `TextStyle`, raw `fontSize` literals in widget code, and forbidden UI string characters (` & `, `!`, ellipses) in string-checked UI files, with only the documented rendering exceptions. All user-facing copy must follow `STRINGS.md` (sentence case, spelled-out `and`, no exclamation marks or ellipses, punctuation rules, tooltip rules). No comments policy still applies (`AGENTS.md`).
