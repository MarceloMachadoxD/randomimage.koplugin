# Implementation Plan

## Overview

The plugin is written in Lua for KOReader. Documentation and steering files come first so the product goals, constraints, file layout and design decisions are available in every later session. Pure logic (settings, selection, validation, scheduling decision, wake cycle, translations) is built and tested before the KOReader shell (menu, screensaver patch, scheduler, main entry), which is wired last. Tests use busted with a small seeded generator helper and at least 100 iterations per property.

## Tasks

- [x] 1. Project foundation: documentation and steering
  - [x] 1.1 Create `README.md` in English
    - Describe what the plugin does, the Kindle 10th generation target, install path `/mnt/us/koreader/plugins/randomimage.koplugin`, how to select it in Settings > Screen > Sleep screen > Wallpaper, the interval presets (12 h and 24 h recommended for battery), and that no network is used
    - Add a link to `README.pt-BR.md` and the AGPL-3.0 license note
    - _Requirements: 9.1, 10.1, 2.2, 2.3_
  - [x] 1.2 Create `README.pt-BR.md` in Brazilian Portuguese
    - Same content and structure as `README.md`, with a link back to the English version
    - _Requirements: 11.2, 11.3_
  - [x] 1.3 Create steering files in `.kiro/steering/`
    - `product.md`: goal, user (Kindle 10th generation owner), the two supported languages (English default, pt-BR), battery-first rule, no network
    - `tech.md`: Lua and KOReader plugin API, busted tests with the seeded generator helper (at least 100 iterations), AGPL-3.0, write original code and use WeatherLockscreen only as a pattern reference
    - `structure.md`: the plugin layout from the design, pure modules versus shell modules, `randomimage_` settings prefix, `screensaver_type` value `randomimage`
    - `reference.md`: how WeatherLockscreen patches the screensaver menu and `Screensaver.show`, uses `WakeupMgr`, simulates resume with `toggleSuspend`, stops on low battery, and uses a timer while charging; link to the spec files with `#[[file:...]]`
    - _Requirements: 9.1, 11.1_

- [x] 2. Plugin skeleton and settings
  - [x] 2.1 Create the plugin skeleton
    - Add `_meta.lua` (translated full name and description, version), `LICENSE` (AGPL-3.0), and a minimal `main.lua` that loads without errors
    - Create `spec/` with a busted configuration and the seeded generator helper
    - _Requirements: 9.1_
  - [x] 2.2 Implement `ri_settings.lua`
    - Typed get and set for `randomimage_folder`, `randomimage_subfolders`, `randomimage_enabled`, `randomimage_interval_minutes` (default 720), `randomimage_min_battery` (default 20), `randomimage_last_image`
    - Accept an injected store so it can be tested outside KOReader
    - _Requirements: 1.2, 1.3, 2.4, 2.8, 3.4, 7.1_
  - [ ]* 2.3 Write property test for settings round trip
    - **Property 1: Settings round trip**
    - **Validates: Requirements 1.2, 1.3, 2.8, 3.4**

- [x] 3. Core logic
  - [x] 3.1 Implement image listing and picking in `ri_core.lua`
    - `isSupportedImage`, `listCandidates(fs, folder, include_subfolders)`, `pickImage(candidates, last_image, rng)`, `pickLoadable(candidates, last_image, rng, load)`
    - Read-only access to the image folder
    - _Requirements: 1.4, 5.1, 5.2, 5.4, 5.5, 5.6, 5.7, 9.4_
  - [ ]* 3.2 Write property test for candidate listing
    - **Property 2: Candidate listing**
    - **Validates: Requirements 1.4**
  - [ ]* 3.3 Write property test for pick membership and non-repetition
    - **Property 6: Pick membership and non-repetition**
    - **Validates: Requirements 5.1, 5.2, 5.4, 5.5, 5.6**
  - [ ]* 3.4 Write property test for loadable pick under decode failures
    - **Property 7: Loadable pick under decode failures**
    - **Validates: Requirements 5.7**
  - [x] 3.5 Implement `validateInterval` and `shouldSchedule` in `ri_core.lua`
    - Whole minutes at least 1 accepted; `warn_short` below 60; everything else rejected
    - `shouldSchedule(state)` per the design data model
    - _Requirements: 1.5, 2.5, 2.6, 2.7, 3.2, 3.3, 7.2, 7.3, 7.4, 9.3, 10.5, 10.6_
  - [ ]* 3.6 Write property test for interval validation
    - **Property 3: Interval validation**
    - **Validates: Requirements 2.5, 2.6, 2.7**
  - [ ]* 3.7 Write property test for the scheduling decision
    - **Property 4: Scheduling decision**
    - **Validates: Requirements 1.5, 3.2, 3.3, 7.2, 7.3, 7.4, 9.3, 10.5, 10.6**
  - [ ]* 3.8 Write property test that source images are not modified
    - **Property 9: Source images are not modified**
    - **Validates: Requirements 9.4**

- [x] 4. Checkpoint - core logic
  - Run all busted tests and confirm they pass; ask the user if questions arise.

- [x] 5. Localization
  - [x] 5.1 Implement `ri_i18n.lua`
    - `parsePo`, `translate` with English fallback, `load(lang)` reading `l10n/<lang>/koreader.po`, with empty dictionary when the file is missing
    - Read the language from KOReader settings; use the pt-BR dictionary for `pt_BR`
    - _Requirements: 11.1, 11.3, 11.4, 11.5, 11.6_
  - [ ]* 5.2 Write property test for translation lookup
    - **Property 10: Translation lookup with English fallback**
    - **Validates: Requirements 11.1, 11.3, 11.4, 11.5, 11.6**
  - [x] 5.3 Create translation files
    - `l10n/templates/koreader.pot` with every English string and `l10n/pt_BR/koreader.po` with its Brazilian Portuguese translation, including the Wallpaper_Menu label
    - _Requirements: 11.2, 11.7_

- [x] 6. Wake cycle and scheduler
  - [x] 6.1 Implement `ri_cycle.lua`
    - `Cycle.run(deps)`: battery check, pick and show inside `pcall`, register next alarm, suspend unless the user woke the device
    - _Requirements: 4.4, 6.1, 6.2, 6.3, 7.2, 9.5_
  - [ ]* 6.2 Write property test for the wake cycle
    - **Property 8: Wake cycle always ends safely**
    - **Validates: Requirements 6.2, 6.3, 7.2**
  - [x] 6.3 Implement `ri_scheduler.lua`
    - Single pending `WakeupMgr` task, `schedule`, `cancel`, `refresh`, callback that sets `cycle_pending` and calls `toggleSuspend`
    - Charging timer with `PluginShare.pause_auto_suspend`, RTC support check with a user-visible note when unsupported
    - _Requirements: 2.9, 3.2, 3.3, 4.1, 4.2, 4.3, 4.4, 7.3, 9.2, 9.3_
  - [ ]* 6.4 Write property test for single pending alarm
    - **Property 5: Single pending alarm with the configured delay**
    - **Validates: Requirements 2.9, 4.4**

- [x] 7. KOReader shell
  - [x] 7.1 Implement `ri_screensaver.lua`
    - Wrap `Screensaver.show` for `screensaver_type` `randomimage` and delegate to the original for other types
    - Draw the image with `ScreenSaverWidget` and `ImageWidget`, honoring KOReader stretch, rotate and background options, and refresh in place when a widget is already on screen
    - Fall back to the original screensaver when no folder, no images, or all images fail
    - _Requirements: 5.3, 5.6, 5.7, 10.4, 10.7, 10.8_
  - [x] 7.2 Implement `ri_menu.lua`
    - Wallpaper_Menu radio item via the permanent `dofile` wrap (installed once, injects on every load), with `checked_func` and the "choose a folder first" message
    - Tools menu: folder chooser, include subfolders, interval presets with 12 h and 24 h marked recommended and 12 h preselected, custom minutes with short-interval warning, enable toggle, battery threshold, "Change image now"
    - Every setting change calls `scheduler.refresh()`
    - _Requirements: 1.1, 1.2, 1.4, 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 3.1, 7.1, 8.1, 8.2, 8.3, 10.1, 10.2, 10.3, 10.5, 10.6, 10.8_
  - [x] 7.3 Wire `main.lua`
    - Register menus, patch the screensaver, handle `onSuspend`, `onResume` (run the wake cycle when `cycle_pending`), `onCharging`, `onNotCharging`, `onCloseWidget` (remove tasks), and catch and log errors so KOReader keeps running
    - _Requirements: 4.2, 6.1, 6.3, 6.4, 7.4, 9.5, 10.5_
  - [ ]* 7.4 Write example tests for the shell
    - Wallpaper item injected exactly once per menu, `checked_func` matches `screensaver_type`, selecting sets `randomimage`, other types call the original `Screensaver.show`, manual refresh does not suspend, empty folder shows the message, presets and defaults are correct
    - _Requirements: 2.2, 2.3, 2.4, 7.1, 8.1, 8.2, 8.3, 10.1, 10.2, 10.3, 10.7, 10.8_
  - [ ]* 7.5 Write the translation completeness smoke test
    - Every `_("...")` string in the source is in the `.pot` and has a non-empty pt-BR translation; required plugin files exist
    - _Requirements: 9.1, 11.2, 11.7_

- [x] 8. Documentation update
  - [x] 8.1 Update `README.md` and `README.pt-BR.md` with final usage and test notes
    - Menu walkthrough, interval advice, the emulator limitation (no RTC), and a Kindle 10th generation test checklist: 1-minute test, power button during a cycle, charging, 12 h battery check
    - _Requirements: 2.3, 2.6, 9.2, 10.1_
  - [x] 8.2 Add a Credits section to `README.md` and `README.pt-BR.md`
    - Credit WeatherLockscreen (Andreas Lösel, AGPL-3.0) with a link as the inspiration for the RTC wake and sleep cycle, and state that no code was copied
    - _Requirements: 9.1, 11.2_

- [x] 9. Final checkpoint
  - Run all busted tests and confirm they pass; ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster first version.
- Property tests use a seeded generator helper, at least 100 iterations, and print the seed on failure.
- Emulator and Kindle device checks are manual and are described in the README test checklist.
- Make one commit per completed task (or per logical change inside a task), following the format in the `commits.md` steering file. Every commit must leave the busted tests passing.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.2", "1.3", "2.1"] },
    { "id": 1, "tasks": ["2.2", "3.1", "3.5", "5.1"] },
    { "id": 2, "tasks": ["2.3", "3.2", "3.3", "3.4", "3.6", "3.7", "3.8", "5.2", "5.3", "6.1"] },
    { "id": 3, "tasks": ["4", "6.2", "6.3"] },
    { "id": 4, "tasks": ["6.4", "7.1", "7.2"] },
    { "id": 5, "tasks": ["7.3"] },
    { "id": 6, "tasks": ["7.4", "7.5", "8.1", "8.2"] },
    { "id": 7, "tasks": ["9"] }
  ]
}
```
