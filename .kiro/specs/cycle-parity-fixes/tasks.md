# Implementation Plan

## Overview

Fix the three defects found by the MyFriend.PET audit in `ri_screensaver.lua` and `main.lua`. Tests come first: tests that fail on the current code prove each defect, and tests that pass on the current code protect the behavior that must not change. Each task ends in a commit that follows `.kiro/steering/commits.md`, without push.

## Tasks

- [x] 1. Write the exploration tests that fail on the unfixed code
  - [x] 1.1 Create `spec/helpers/saver_fakes.lua` with the fake dependencies for `ri_screensaver`
    - Fakes for screensaver, reader settings, device, screen, UI manager, image widget, saver widget, blitbuffer, `render_image`, `fs` and `rng`
    - Fake buffers and image widgets count calls to `free`
    - Commit: `spec: add fakes for ri_screensaver`
    - _Requirements: 3.1_
  - [x] 1.2 Write property test for Property 1: timer cycle never draws without an owned widget
    - **Property 1: Timer cycle never draws without an owned widget**
    - Generate states: no widget, closed widget, foreign widget shown
    - **Validates: Requirements 2.1**
    - _Requirements: 1.1, 1.2, 2.1_
  - [x] 1.3 Write property test for Property 3: failed widget build releases everything
    - **Property 3: Failed widget build releases everything**
    - **Validates: Requirements 2.3**
    - _Requirements: 1.3, 2.3_
  - [x] 1.4 Write property test for Property 4: failed decoding releases every decoded image
    - **Property 4: Failed decoding releases every decoded image**
    - **Validates: Requirements 2.4**
    - _Requirements: 1.4, 2.4_
  - [x] 1.5 Write property test for Property 5: foreign widgets are never touched
    - **Property 5: Foreign widgets are never touched**
    - **Validates: Requirements 2.5**
    - _Requirements: 1.5, 1.6, 2.5_
  - [x] 1.6 Run the exploration tests and record that they fail on the unfixed code
    - Failure is the expected result here
    - Commit the tests as `spec: add failing tests for the cycle parity defects`, marked pending until the fixes land, so `busted` still passes

- [x] 2. Write the preservation tests that pass on the unfixed code
  - [x] 2.1 Write example tests for the first sleep screen and the manual refresh
    - Widget fields, full refresh, `screen_saver_mode`, `screensaver_widget` and last image (3.1)
    - `showRandom` without options draws with no widget on screen (3.5)
    - _Requirements: 3.1, 3.5_
  - [x] 2.2 Write property test for Property 2: swap in place (preservation part)
    - **Property 2: Timer cycle swaps an owned widget in place**
    - **Validates: Requirements 2.2, 3.3**
    - _Requirements: 3.3_
  - [x] 2.3 Write property test for Property 6: other wallpaper types pass through
    - **Property 6: Other wallpaper types pass through**
    - **Validates: Requirements 3.2**
    - _Requirements: 3.2_
  - [x] 2.4 Write property test for Property 7: fallback restores the screensaver type
    - **Property 7: Fallback restores the screensaver type**
    - **Validates: Requirements 3.4**
    - _Requirements: 3.4_
  - [x] 2.5 Write property test for Property 8: cycle resilience, in `spec/ri_cycle_spec.lua`
    - **Property 8: Cycle resilience**
    - Keep the existing example tests
    - **Validates: Requirements 3.7**
    - _Requirements: 3.7_
  - [x] 2.6 Write example test for the alarm callback in `spec/ri_scheduler_spec.lua`
    - `onAlarm` sets `cycle_pending`, calls `toggleSuspend` and never calls `addTask` or `removeTasks`
    - _Requirements: 3.6_
  - [x] 2.7 Run all tests and confirm the preservation tests pass on the unfixed code
    - Commit as `spec: pin current ri_screensaver and cycle behavior`

- [x] 3. Implement the fixes
  - [x] 3.1 Free images and restore state when the widget build or the decode fails
    - Guard widget creation and `ui_manager:show`, free the image widget, restore `screen_saver_mode` and `screensaver_widget`
    - Free the `decoded` buffers when `render_image` raises
    - Commit: `ri_screensaver: free the image when the widget cannot be built`
    - _Requirements: 2.3, 2.4_
  - [x] 3.2 Add the ownership mark and ignore foreign widgets
    - `randomimage_owned` on the created widget, `Saver:isOnScreen`, `showRandom` returns false for a foreign widget
    - Commit: `ri_screensaver: only touch widgets created by the plugin`
    - _Requirements: 2.5_
  - [x] 3.3 Add `only_if_shown` to `showRandom` and use it in the timer cycle in `main.lua`
    - `false, "skipped"` is logged as info and is not an error
    - Commit: `main: skip the charging-timer cycle when our image is not shown`
    - _Requirements: 2.1, 2.2_
  - [x] 3.4 Verify that the exploration tests now pass and the preservation tests still pass
    - Remove the pending marks from task 1.6
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7_

- [x] 4. Checkpoint: run `busted` and confirm that every test passes. Ask the user if questions arise.

- [x] 5. Document the flow and the manual tests
  - [x] 5.1 Write `docs/wake-cycle.md` (English) with a pointer from `docs/ARCHITECTURE.pt-BR.md`
    - Why the cycle polls `Device.screen_saver_mode`: `Screensaver:close`, `ScreenSaverWidget:onCloseWidget`, `Screensaver:cleanup`
    - Why the alarm callback never schedules: `WakeupMgr:wakeupAction` runs the callback and then `removeTask(1)`, and `schedule()` calls `cancel()` first
    - Why a later `toggleSuspend` keeps the widget: `Kindle:intoScreenSaver` skips `show` when `screen_saver_mode` is true
    - Commit: `docs: explain the polling and the alarm callback`
  - [-] 5.2 Write `docs/manual-tests.md` (English) with the ordered `crash.log` lines of a cycle
    - What it means when each line is the last one
    - Lines for the user wake-up, the charging timer and the skipped timer cycle
    - Link both docs from `README.md`
    - Commit: `docs: add manual test guide with the crash.log sequence`

## Notes

- Tasks 5.1 and 5.2 are documentation requested with the audit. They have no requirement number because they change no behavior.
- `main.lua` cannot run on a PC, so only its calls into `ri_screensaver` are tested. The poll and the settle delay are covered by the manual test guide.
- No push. Every commit leaves `busted` passing. The pending marks in task 1.6 keep the suite green until the fixes land.
