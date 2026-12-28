# Design Document

## Overview

Three defects in the screen handling of RandomImage, found by comparing it with MyFriend.PET and the KOReader sources, are fixed with the smallest change that keeps the RTC cycle as it is:

1. The charging timer cycle draws only when a RandomImage widget is already on screen.
2. A failed widget build frees the decoded image and restores the screen state.
3. The in-place swap only touches widgets the plugin created.

All logic stays in `ri_screensaver.lua`, which already takes every KOReader dependency by injection, so it can be tested with busted on a PC. `main.lua` only gets one `if`.

## Glossary

- **Bug_Condition (C)**: The input state that triggers a defect (see Bug Details).
- **Property (P)**: The expected behavior for inputs where C holds.
- **Preservation**: Behavior for inputs where C does not hold, which must not change.
- **Owned widget**: A `ScreenSaverWidget` created by `Saver:showRandom`, marked with `randomimage_owned = true`.
- **Timer cycle**: `runCycle(false)`, run by the charging timer while the device is awake.
- **RTC cycle**: `runCycle(true)`, run after an RTC alarm, followed by a suspend.
- **Decoded image**: The blitbuffer owned by an `ImageWidget` (`image_disposable = true`), freed by `ImageWidget:free()`.

## Bug Details

### Bug Condition

```
FUNCTION isBugCondition(input)
  RETURN (input.kind = "timer_cycle" AND NOT ownedWidgetShown(input.screensaver))
      OR (input.kind = "show" AND input.imageDecoded AND input.widgetBuildOrShowRaises)
      OR (input.kind = "pick" AND input.renderImageRaises AND input.decodedBefore > 0)
      OR (input.kind = "show" AND foreignWidgetShown(input.screensaver))
END FUNCTION
```

`ownedWidgetShown` means `ss.screensaver_widget` is set, was created by the plugin and `UIManager:isWidgetShown` is true. `foreignWidgetShown` means a shown widget is set that the plugin did not create.

### Examples

- The user reads a book while charging. The timer fires. A new modal widget covers the book. Expected: nothing is drawn.
- `ScreenSaverWidget:new` raises on a low-memory device. The decoded image stays allocated and `screen_saver_mode` stays true. Expected: image freed, flag restored, fallback runs.
- The wallpaper was changed to "cover" and the cover widget is on screen. A RandomImage show replaces the content of the cover widget. Expected: the widget is untouched and `showRandom` returns false.

## Expected Behavior

See Requirements 2.1 to 2.5 in `bugfix.md`. Unchanged behavior is listed in 3.1 to 3.7.

## Hypothesized Root Cause

1. `showRandom` has no mode for "only when something is on screen". The timer cycle calls the same path as the first sleep screen, and `Cycle.run` does not check the wallpaper.
2. `showRandom` sets `Device.screen_saver_mode` and builds the widget outside any `pcall`.
3. `_widgetOnScreen` checks only that `ss.screensaver_widget` is set and shown. KOReader sets the same field for every screensaver type.

## Correctness Properties

### Property 1: Timer cycle never draws without an owned widget

_For any_ screensaver state where no owned widget is shown (none, closed, or foreign), `showRandom` called with `only_if_shown` (as the timer cycle does) SHALL NOT decode an image, build or show a widget, or change `Device.screen_saver_mode` or `ss.screensaver_widget`, and SHALL return `false, "skipped"`. The cycle still calls `schedule` (Property 8).

**Validates: Requirements 2.1**

### Property 2: Timer cycle swaps an owned widget in place

_For any_ set of valid images and an owned widget shown, the timer cycle SHALL replace the image of that widget, keep a single widget and free the old image.

**Validates: Requirements 2.2, 3.3**

### Property 3: Failed widget build releases everything

_For any_ failure point in `saver_widget:new` or `ui_manager:show` and any previous values of `screen_saver_mode` and `screensaver_widget`, `showRandom` SHALL return false without raising, free the decoded image exactly once and restore both previous values.

**Validates: Requirements 2.3**

### Property 4: Failed decoding releases every decoded image (defense in depth)

Requirement 2.4 is withdrawn: `Core.pickLoadable` calls `render_image` in `pcall` and `decoded` only keeps the winner, so the leak is unreachable. This is an example test that passes on the unfixed code and pins that behavior.

_For any_ candidate list where `render_image` raises at some position, every image decoded before the failure SHALL be freed exactly once and `showRandom` SHALL return false without raising.

**Validates: Requirements 2.4**

### Property 5: Foreign widgets are never touched

_For any_ foreign widget shown, `showRandom` SHALL leave its content and the `ss.screensaver_widget` reference unchanged and return false.

**Validates: Requirements 2.5**

### Property 6: Other wallpaper types pass through

_For any_ `screensaver_type` different from `randomimage`, the wrapped `Screensaver.show` SHALL call the original once with the same arguments and change nothing else.

**Validates: Requirements 3.2**

### Property 7: Fallback restores the screensaver type

_For any_ previous `screensaver_type` and any folder with no usable image, `Screensaver.show` SHALL run the original with `disable` and then restore the previous value.

**Validates: Requirements 3.4**

### Property 8: Cycle resilience

_For any_ combination of failing `pick`, `show` and `schedule`, `Cycle.run` SHALL NOT raise, SHALL still attempt `schedule` and `suspend` unless the battery is low without charging or the user woke the device, and SHALL keep the call order state, pick, show, schedule, user_woke, suspend.

**Validates: Requirements 3.7**

## Fix Implementation

### Changes in `ri_screensaver.lua`

- **Ownership mark.** `showRandom` sets `sw.randomimage_owned = true` on the widget it creates.
- **`Saver:isOnScreen(ss)`** (new, public). True only when `ss.screensaver_widget` is owned and `isWidgetShown` is true. `_widgetOnScreen` calls it, so the swap path uses the same rule.
- **`showRandom(ss, opts)`.** With `opts.only_if_shown` and no owned widget on screen, it logs the skip and returns `false, "skipped"` before refreshing the scheduler or decoding anything. Without the option it behaves as today.
- **Foreign widget.** When `ss.screensaver_widget` is set, shown and not owned, `showRandom` logs "foreign screensaver widget on screen" and returns false before decoding.
- **Guarded build.** The creation of the widget and `ui_manager:show` run in `pcall`. On failure: `widget:free()` (guarded), restore the previous `screen_saver_mode` and `ss.screensaver_widget`, log the error, return false.

### Changes in `main.lua`

- In the `show` callback of `runCycle`, call `s.saver:showRandom(nil, { only_if_shown = not suspend })`. A `false, "skipped"` result is not an error (only an info line), any other `false` still raises "no image could be shown". `schedule` still runs, so the next timer is registered. The manual "change image now" action calls `showRandom` without the option and is not affected.

### Not changed

The poll of `Device.screen_saver_mode`, the 5 s settle delay, `Scheduler:onAlarm` and the cycle order stay as they are.

## Testing Strategy

- **Library:** busted. Property tests use `spec/helpers/gen.lua` (seeded, at least 100 iterations, the seed is printed on failure). Each property test is tagged `Feature: cycle-parity-fixes, Property N` with `**Validates: Requirements X.Y**`.
- **Fakes:** a new `spec/helpers/saver_fakes.lua` provides fake `screensaver`, `reader_settings`, `device`, `screen`, `ui_manager`, `image_widget`, `saver_widget`, `blitbuffer`, `render_image`, `fs` and `rng`. Fake buffers and image widgets count calls to `free`.
- **Fix checking:** Properties 1 to 5 fail on the current code and pass after the fix.
- **Preservation checking:** Properties 2 (swap part), 6, 7 and 8 and the examples for 3.1 and 3.5 pass on the current code and must still pass after the fix.
- **Example tests:** 3.1 (field-by-field widget creation), 3.5 (manual refresh draws without a widget) and 3.6 (`onAlarm` sets the pending flag, calls `toggleSuspend` and never calls `addTask` or `removeTasks`).
- **Not automated:** the poll and settle delay in `main.lua` and the real RTC flow need the Kindle. They are covered by the manual test guide, which lists the expected `crash.log` lines.
- **Documentation:** two docs are added (`docs/wake-cycle.md` for the KOReader flow and `docs/manual-tests.md` for the test guide), with no tests.
