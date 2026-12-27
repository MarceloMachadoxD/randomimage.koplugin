# Tech

## Stack

- Lua, using the KOReader plugin API (`WidgetContainer`, `UIManager`, `Device`, `WakeupMgr`, `Screensaver`, `G_reader_settings`).
- The plugin directory is `randomimage.koplugin`, installed at `/mnt/us/koreader/plugins/randomimage.koplugin` on the Kindle.

## Testing

- Framework: busted.
- Pure modules (`ri_core`, `ri_cycle`, `ri_i18n`, `ri_settings`) must not require KOReader. Inject dependencies (filesystem, rng, store, wakeup manager) so they run on a PC.
- Property tests use a small seeded generator helper in `spec/`. Each property runs at least 100 iterations and prints the seed on failure so it can be reproduced.
- Tag each property test with `Feature: random-image-wake, Property N` and `**Validates: Requirements X.Y**`.
- Shell modules are covered by example tests with mocks, the KOReader emulator (no RTC or suspend), and manual tests on the Kindle.

## License and originality

- The plugin is licensed AGPL-3.0 (`LICENSE`).
- Write original code. WeatherLockscreen (AGPL-3.0) is only a pattern reference. Do not copy its code.
