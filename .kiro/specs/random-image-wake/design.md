# Design Document

## Overview

RandomImage is a KOReader plugin (`randomimage.koplugin`) that adds a "Random image from folder (timed)" choice to Settings > Screen > Sleep screen > Wallpaper. While that choice is active, the plugin sets an RTC alarm. When the alarm fires, the Kindle wakes, the plugin swaps the Sleep_Screen for a new random image from the user's folder, and the Kindle goes back to sleep. No network is used.

The design follows the structure of the WeatherLockscreen plugin, studied from its public source:

- It patches the screensaver menu file when KOReader loads it, to insert its own `screensaver_type` value.
- It wraps `Screensaver.show` and takes over only when `screensaver_type` has its value.
- It registers a task with the device `WakeupMgr`. On Kindle the callback "simulates" a resume by calling `toggleSuspend()`, does its work in `onResume`, then calls `toggleSuspend()` again to sleep.
- It stops scheduling when the battery is low, and uses a UI timer while charging because the Kindle does not deep-suspend on power.

Key decisions:

1. **New, independent code.** Only the pattern is reused. WeatherLockscreen is AGPL-3.0. If any code is copied rather than rewritten, this plugin must also be licensed AGPL-3.0. The plan is to write the code fresh and still publish under AGPL-3.0 to stay safe.
2. **Pure core, thin KOReader shell.** Selection, validation, scheduling decisions, the wake-cycle sequence, and translation lookup live in modules that do not require KOReader. They are unit and property tested on a PC. The shell (menu, `Screensaver` patch, `WakeupMgr`, widgets) is tested on the emulator and on the Kindle.
3. **Own image widget.** The plugin draws the image with a `ScreenSaverWidget` containing an `ImageWidget`, and reads KOReader's existing sleep screen image options (stretch, rotate to fit, background) so Requirement 5.3 holds. The exact option names must be checked against the KOReader build on the device.
4. **Own translation loader.** A small module reads `l10n/pt_BR/koreader.po` directly and falls back to the English key. This works regardless of how a given KOReader build loads plugin translations.
5. **Presets in hours.** Presets are 1, 3, 6, 12, 24 h, with 12 h and 24 h marked recommended (battery) and 12 h as the default.

## Architecture

```mermaid
flowchart TD
    subgraph KOReader shell
        M[main.lua<br/>plugin entry, events] --> MENU[ri_menu.lua<br/>Tools menu + Wallpaper item]
        M --> SS[ri_screensaver.lua<br/>Screensaver.show patch, widget]
        M --> SCH[ri_scheduler.lua<br/>WakeupMgr + charging timer]
    end
    subgraph Pure core
        CORE[ri_core.lua<br/>list, pick, validate, decide]
        CYC[ri_cycle.lua<br/>wake cycle runner]
        I18N[ri_i18n.lua<br/>.po loader, translate]
        SET[ri_settings.lua<br/>load, save, defaults]
    end
    MENU --> SET
    MENU --> I18N
    SS --> CORE
    SCH --> CORE
    M --> CYC
    CYC --> CORE
    SET --> LS[(G_reader_settings)]
    SS --> IMG[(Image_Folder)]
    SCH --> WM[Device.wakeup_mgr / RTC]
```

### Wake cycle (Kindle)

```mermaid
sequenceDiagram
    participant RTC
    participant S as ri_scheduler
    participant M as main.lua
    participant C as ri_cycle
    participant SS as ri_screensaver
    participant D as Device power
    RTC->>S: alarm fires (callback)
    S->>M: set cycle_pending, toggleSuspend (simulated resume)
    D->>M: onResume
    M->>C: run(deps)
    C->>C: check battery / charging / enabled
    C->>SS: show new random image
    C->>S: register next alarm
    C->>D: wait for e-ink refresh, then toggleSuspend
    Note over C,D: Skip suspend if the user woke the device<br/>or changed the wallpaper type
```

### Behavior when the user does not change anything

`Screensaver.show` is wrapped. If `screensaver_type` is not `randomimage`, the original function runs unchanged (Requirement 10.7).

## Components and Interfaces

### Plugin layout

```
randomimage.koplugin/
  _meta.lua              fullname, description, version (translated)
  main.lua               plugin class, lifecycle events (onSuspend, onResume, onCharging, onNotCharging, onCloseWidget)
  ri_settings.lua        typed access to settings
  ri_core.lua            pure logic (see below)
  ri_cycle.lua           pure wake-cycle sequence with injected dependencies
  ri_i18n.lua            .po parser and translate()
  ri_menu.lua            Tools menu and Wallpaper_Menu patch
  ri_screensaver.lua     Screensaver.show wrapper and image widget
  ri_scheduler.lua       RTC and charging timer
  l10n/pt_BR/koreader.po Brazilian Portuguese translations
  l10n/templates/koreader.pot  English source strings
  spec/                  busted tests
  LICENSE                AGPL-3.0
  README.md              English documentation (default)
  README.pt-BR.md        Brazilian Portuguese documentation
  .kiro/steering/        product.md, tech.md, structure.md, reference.md (project context for every session)
```

The README files and the steering files are created first, before any code, so the goals, constraints, layout and decisions in this document stay available to every later session and cannot drift.

### ri_core.lua (pure)

```lua
-- Supported extensions: png jpg jpeg bmp gif webp, case-insensitive.
Core.isSupportedImage(filename) -> boolean

-- fs = { list(dir) -> { {name=, is_dir=}, ... } }  (injected)
Core.listCandidates(fs, folder, include_subfolders) -> { path, ... }

-- rng(n) -> integer in 1..n (injected). Returns nil when there are no candidates.
-- With more than one candidate the result is never equal to last_image.
Core.pickImage(candidates, last_image, rng) -> path | nil

-- Tries pickImage repeatedly, removing paths that fail load(path) -> boolean.
-- Returns the first path that loads, or nil when all fail.
Core.pickLoadable(candidates, last_image, rng, load) -> path | nil

-- Interval in minutes. Returns { ok = bool, minutes = n, warn_short = bool }.
Core.validateInterval(value) -> result

-- State = { supported, enabled, folder, wallpaper_selected, battery, threshold, charging }
-- Returns true when an RTC alarm must be pending.
Core.shouldSchedule(state) -> boolean
```

### ri_cycle.lua (pure)

```lua
-- deps = { state(), pick(), show(path), schedule(minutes), suspend(), user_woke(), log(msg) }
-- Runs one Wake_Cycle. Every failure is caught.
Cycle.run(deps) -> { shown = path|nil, suspended = bool, rescheduled = bool }
```

Order of operations: read state; if the battery is below the threshold and not charging, suspend without scheduling (Requirement 7.2); otherwise pick and show inside `pcall`; register the next alarm; suspend unless `user_woke()` is true.

### ri_settings.lua

Keys stored in `G_reader_settings` with the prefix `randomimage_`:

| Key | Type | Default |
|---|---|---|
| `randomimage_folder` | string | none |
| `randomimage_subfolders` | boolean | false |
| `randomimage_enabled` | boolean | true |
| `randomimage_interval_minutes` | integer | 720 (12 h) |
| `randomimage_min_battery` | integer 0..100 | 20 |
| `randomimage_last_image` | string | none |

The wallpaper choice itself is the existing KOReader key `screensaver_type` with the value `randomimage`.

### ri_scheduler.lua (shell)

- `schedule(minutes)`: removes this plugin's tasks with `wakeup_mgr:removeTasks(nil, callback)`, then `wakeup_mgr:addTask(minutes * 60, callback)`. Keeps at most one pending task.
- `cancel()`: removes the task.
- `callback`: sets `cycle_pending = true` and calls `Powerd:toggleSuspend()`, as WeatherLockscreen does on Kindle.
- Charging: while charging, the Kindle does not deep-suspend, so the RTC never fires. In that case the scheduler uses `UIManager:scheduleIn` and sets `PluginShare.pause_auto_suspend`, then restores both when the charger is removed.
- RTC support check: `Device:isKindle()` and `Device.wakeup_mgr` present. Otherwise the menu shows "Scheduled wake-ups are not available on this device" and no alarm is registered (Requirement 9.3).

### ri_screensaver.lua (shell)

- Wraps `Screensaver.show`. For `randomimage`: marks `Device.screen_saver_mode = true`, calls `scheduler.scheduleFor(state)`, picks an image with `Core.pickLoadable`, and builds a `ScreenSaverWidget` with an `ImageWidget`.
- When a screensaver widget is already on screen (in-cycle refresh), it swaps the content in place instead of closing the widget. WeatherLockscreen documents that closing a `ScreenSaverWidget` resets rotation and `Device.screen_saver_mode`, so the same rule applies here.
- If nothing can be shown (no folder, no images, all fail to decode), it calls the original `Screensaver.show` with the type temporarily set to the user's previous fallback (`disable`, meaning "leave screen as is"), so the screen is never blank.

### ri_menu.lua (shell)

- **Wallpaper item:** same technique as WeatherLockscreen. `dofile` is wrapped once and the wrapper stays installed, because KOReader reloads `screensaver_menu.lua` for each new menu. Each time the path ends with `screensaver_menu.lua`, a radio item "Random image from folder (timed)" is inserted into the Wallpaper submenu (idempotent), with `checked_func` comparing `screensaver_type` to `randomimage`. See the `menu-patch-persist` spec.
- **Tools menu, entry "Random image":**
  - Image folder (path chooser) and "Include subfolders" check item.
  - Refresh interval: radio items "1 hour", "3 hours", "6 hours", "12 hours (recommended, saves battery)", "24 hours (recommended, saves battery)", and "Custom (minutes)...".
  - Enable timed refresh (toggle).
  - Stop below battery level (number).
  - "Change image now".
- Menu actions that change a setting call `scheduler.refresh()` so the pending alarm always matches the settings.

### ri_i18n.lua

```lua
I18N.parsePo(text) -> { [msgid] = msgstr }   -- skips empty msgstr
I18N.translate(dict, key) -> dict[key] or key
I18N.load(lang) -> dict  -- reads l10n/<lang>/koreader.po; empty dict when missing
```

The language comes from `G_reader_settings:readSetting("language")`. Values starting with `pt_BR` load the Brazilian Portuguese file; everything else uses the English keys. All code calls a local `_()` bound to `translate`.

## Data Models

```lua
Candidate   = string                        -- absolute image path
State       = { supported=bool, enabled=bool, folder=string|nil,
                wallpaper_selected=bool, battery=int|nil,
                threshold=int, charging=bool }
IntervalRes = { ok=bool, minutes=int|nil, warn_short=bool }
CycleResult = { shown=string|nil, suspended=bool, rescheduled=bool }
```

`shouldSchedule` returns true exactly when all of these hold: `supported`, `enabled`, `folder` is set, `wallpaper_selected`, and (`charging` or `battery` is unknown or `battery >= threshold`).

## Error Handling

| Situation | Behavior |
|---|---|
| No folder configured (selected as wallpaper) | Message "Choose an image folder first" in the menu; original screensaver behavior at suspend; no alarm (1.5, 10.8) |
| Folder empty or unreadable | Sleep screen left as is; cycle completes, next alarm registered (5.6) |
| Image fails to decode | Try other candidates; if all fail leave as is (5.7) |
| Any error inside a cycle | Caught with `pcall`, logged with `logger.warn`; still suspends and re-registers (6.2, 9.5) |
| Battery below threshold on a cycle | Skip image change, suspend, no new alarm; the next user wake re-registers it (7.2, 7.4) |
| User presses power button during a cycle | `user_woke()` is true (screensaver gone or wallpaper type changed), so no suspend (6.3) |
| Custom interval below 1, empty, or not a number | Rejected, previous value kept (2.7) |
| Custom interval 1 to 59 minutes | Accepted with a battery warning (2.6) |
| Device without RTC support | Menu note, no alarm (9.3) |
| Source images | Opened read-only; never written (9.4) |

## Testing Strategy

- **Property tests (busted, plus a small seeded generator helper, at least 100 iterations each).** Lua has no widely used property testing library, so the helper generates random inputs from a printed seed to make failures reproducible. Each test is tagged `Feature: random-image-wake, Property N`.
- **Unit and example tests (busted).** Presets list, default 12 h, default threshold 20, menu item shape and `checked_func`, `screensaver_type` value, "no images" message, manual refresh not suspending, delegation to the original `Screensaver.show` for other types.
- **Smoke tests.** Plugin folder name and required files exist; `l10n/pt_BR/koreader.po` exists; every `_("...")` string in the source appears in the `.pot` and has a pt_BR translation (11.7).
- **Integration tests on the emulator.** Run the KOReader desktop emulator with the plugin: menu entries appear in both languages, wallpaper selection works, "Change image now" works. The emulator does not reproduce the RTC or suspend.
- **Device tests (Kindle 10th generation).** With a 1-minute custom interval: lock the Kindle, observe the image changing without waking the display, check the device returns to sleep, test power button during a cycle, test unplugged and charging, then set 12 h and check battery drain over a day. The Kindle needs "Action when Wi-Fi is off" left alone because no network is used.

## Correctness Properties

### Property 1: Settings round trip

*For any* valid settings values (folder path, include-subfolders flag, enabled flag, interval in minutes, battery threshold), saving them and then loading them from a freshly constructed settings store returns the same values.

**Validates: Requirements 1.2, 1.3, 2.8, 3.4**

### Property 2: Candidate listing

*For any* generated directory tree, `listCandidates` returns only files whose extension is supported (case-insensitive); with subfolders off it returns only files directly in the folder; with subfolders on, the result is a superset of the flat result and contains every supported file in the tree.

**Validates: Requirements 1.4**

### Property 3: Interval validation

*For any* input value, `validateInterval` accepts it if and only if it is a whole number of minutes that is at least 1; it sets `warn_short` if and only if the accepted value is below 60; and a rejected value never changes the stored interval.

**Validates: Requirements 2.5, 2.6, 2.7**

### Property 4: Scheduling decision

*For any* `State`, `shouldSchedule` is true if and only if the device supports RTC, scheduling is enabled, an image folder is set, RandomImage is the selected wallpaper, and the device is charging or the battery level is unknown or at least the threshold.

**Validates: Requirements 1.5, 3.2, 3.3, 7.2, 7.3, 7.4, 9.3, 10.5, 10.6**

### Property 5: Single pending alarm with the configured delay

*For any* sequence of settings changes and completed cycles, with a mock wakeup manager, after the scheduler runs there is at most one pending task of this plugin, and when `shouldSchedule` is true that task's delay equals the current interval in seconds measured from the current time.

**Validates: Requirements 2.9, 4.4**

### Property 6: Pick membership and non-repetition

*For any* non-empty candidate list and any previous image, `pickImage` returns a member of the list; and when the list has more than one entry the result differs from the previous image. For an empty list it returns nothing, and for a single-entry list it returns that entry.

**Validates: Requirements 5.1, 5.2, 5.4, 5.5, 5.6**

### Property 7: Loadable pick under decode failures

*For any* candidate list and any subset of paths that fail to load, `pickLoadable` returns a path that loads when one exists, never returns a failing path, and returns nothing only when every candidate fails; it always terminates.

**Validates: Requirements 5.7**

### Property 8: Wake cycle always ends safely

*For any* combination of injected failures (pick, show, scheduling) and user wake state, `Cycle.run` does not raise an error; it registers the next alarm unless the battery rule forbids it; and it suspends unless the user woke the device.

**Validates: Requirements 6.2, 6.3, 7.2**

### Property 9: Source images are not modified

*For any* sequence of listing, picking and displaying operations over a generated image folder, the folder contents (names and bytes) are identical before and after.

**Validates: Requirements 9.4**

### Property 10: Translation lookup with English fallback

*For any* dictionary parsed from a `.po` file and any string key, `translate` returns the translated text when the dictionary has a non-empty entry for the key, and returns the English key otherwise; an empty or missing dictionary always yields the key itself.

**Validates: Requirements 11.1, 11.3, 11.4, 11.5, 11.6**

## Requirement Coverage Notes

Criteria not covered by a property are covered as follows: 1.1, 2.1, 3.1 and 10.1 to 10.3 by menu example tests; 2.2 to 2.4, 7.1 by example tests on constants; 4.1 to 4.3, 5.3, 6.1, 6.4, 9.2 and 10.4 by device tests; 8.1 to 8.3, 10.2, 10.7, 10.8 by example tests with mocks; 9.1, 11.2 by smoke tests; 11.7 by the translation completeness check.
