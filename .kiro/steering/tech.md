---
inclusion: always
---

# Tech

## Stack

- Lua, using the KOReader plugin API (`WidgetContainer`, `UIManager`, `Device`, `WakeupMgr`, `Screensaver`, `G_reader_settings`).
- The plugin directory is `randomimage.koplugin`, installed at `/mnt/us/koreader/plugins/randomimage.koplugin` on the Kindle.
- Target device: Kindle 10th generation running KOReader. Code must run on the Kindle's Lua runtime (LuaJIT, Lua 5.1 semantics).
  - Use `table.unpack or unpack`.
  - Avoid Lua 5.3-only features: integer division `//`, bitwise operators, `utf8`, `goto`-dependent patterns, `math.tointeger`.
- Settings are accessed only through `ri_settings`, never through `G_reader_settings` directly elsewhere.

## Portability

- Use KOReader APIs (`lfs`, `Device`, `Powerd`, `UIManager`, `WakeupMgr`) for files, battery and scheduling. Do not shell out (`os.execute`, `io.popen`).
- A wake cycle never requires or enables Wi-Fi.
- Source images are read-only. Never write to or modify them.
- Wrap work that can fail in `pcall`, log the error, and still reach suspend. KOReader must keep running.
- Prefer low memory use and few screen refreshes (e-ink, limited RAM). Do not add work that raises wake frequency or battery use without explicit user approval.

## Code style

- Follow the existing style of neighboring files (indentation, naming, `local M = {}` module pattern). Do not reformat unrelated code.
- Use `local` for everything; no new globals.
- Pure modules take dependencies as arguments (filesystem, rng, store, clock, wakeup manager) and never `require` KOReader.
- Wrap user-visible English strings for translation and keep `l10n` files in sync.

## Testing

- Framework: busted. Run `busted` from the repo root. Config is in `.busted` (specs in `spec/`, files named `*_spec.lua`, shared fakes in `spec/helpers`).
- Pure modules (`ri_core`, `ri_cycle`, `ri_i18n`, `ri_pet`, `ri_settings`, `ri_strip`) must not require KOReader, so they run on a PC.
- Every new pure module gets a matching `spec/<module>_spec.lua`.
- Property tests use the seeded generator helper in `spec/`. Each property runs at least 100 iterations and prints the seed on failure so it can be reproduced. Consecutive seeds are used per iteration; read the `busted-gen-property-consecutive-seeds` memory before writing one.
- Tag each property test with `Feature: random-image-wake, Property N` and `**Validates: Requirements X.Y**`.
- Shell modules (`main`, `ri_menu`, `ri_screensaver`, `ri_scheduler`, `ri_strip_widget`) are covered by example tests with mocks, then the KOReader emulator (no RTC or suspend), then manual tests on the Kindle. Do not claim emulator or device behavior was verified from busted alone.
- Keep the suite green: all tests must pass before a commit.

## License and originality

- The plugin is licensed AGPL-3.0 (`LICENSE`).
- Write original code. WeatherLockscreen (AGPL-3.0) is only a pattern reference. Do not copy its code.
- Code borrowed from any project needs its copyright notice kept and the README Credits section updated.
