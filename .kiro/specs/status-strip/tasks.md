# Implementation Plan

## Overview

The feature is written in Lua for KOReader. A short spike on the emulator comes first, because the shell depends on KOReader calls that the design cannot confirm (gray helper, `fillRect`, text metrics, refresh). Pure logic follows and is tested on a PC with busted: strip settings, the Pet_Status validator (`ri_pet`) and the layout model (`ri_strip`). The KOReader shell comes next: the widget builder (`ri_strip_widget`), the composition in `ri_screensaver`, the menu items, the translations and the wiring in `main.lua`. Documentation and manual tests come last. Property tests use `spec/helpers/gen.lua`, run at least 100 iterations and print the seed on failure. Each property test carries the tags `Feature: status-strip, Property N` and `**Validates: Requirements X.Y**`.

MyFriend.PET already publishes the contract this plan reads (`pluginshare.myfriendpet`, version 1, including `needs_care` and `departed`). No change is needed in that plugin.

## Tasks

- [ ] 0. Spike on the KOReader emulator
  - [ ] 0.1 Check the shell calls the design depends on
    - In a throwaway plugin or the Lua console, confirm: the Blitbuffer gray helper name and how gray levels render, `fillRect` on a widget `paintTo`, `TextWidget` height and width measurement with the chosen face and size, `Screen` size and rotation, and which refresh type avoids ghosting when a composed widget replaces another
    - Record the confirmed names and the chosen font size in the "Notes" section of this file and in the header comments of `ri_strip_widget.lua` when it is written
    - _Requirements: 2.6, 2.7, 5.3_

- [x] 1. Strip settings
  - [x] 1.1 Add the strip settings to `ri_settings.lua`
    - Add the keys `randomimage_strip_enabled`, `randomimage_strip_pet`, `randomimage_strip_time`, `randomimage_strip_position` and `randomimage_strip_height` with the getters and setters from the design
    - Defaults are `true`, `false`, `false`, `"bottom"` and `9`; `setStripHeight` rejects anything but a whole number from 5 to 15 and keeps the previous value
    - Add LuaLS annotations on the public functions
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.10_
  - [x]* 1.2 Write property test for settings round trip and defaults
    - **Property 3: Settings round trip and defaults**
    - **Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.10**
  - [x]* 1.3 Write property test for invalid settings
    - **Property 4: Invalid settings never take effect**
    - **Validates: Requirements 3.5, 3.6**

- [x] 2. Pet status validator
  - [x] 2.1 Create `ri_pet.lua`
    - Implement `read(share)`, `normalize(status)` and `poseSymbol(pose)` as in the design, with no KOReader requires
    - `read` checks `share.version == 1`, calls only `getStatus`, inside `pcall`, and returns a reason string for each failure case; `normalize` copies only the fields in use (including `needs_care` as a strict boolean) and never modifies its input
    - Validate version 1, `departed`, the four needs (whole numbers 0 to 100), the sprite (size 1 to 64, whole non-negative block fields, color 0 to 255, blocks inside the sprite) and the optional icon (same rules, and not larger than the sprite); a bad sprite or icon is dropped alone
    - Add LuaLS annotations on the public functions
    - _Requirements: 5.5, 5.6, 5.8, 6.3, 6.4, 6.5, 6.6, 6.7, 6.8, 6.9, 6.12, 6.14_
  - [x]* 2.2 Write property test for the pose symbol
    - **Property 9: Pose symbol**
    - **Validates: Requirements 5.6**
  - [x]* 2.3 Write property test for invalid status handling
    - **Property 10: Invalid status degrades without raising**
    - **Validates: Requirements 5.8, 6.4, 6.6, 6.7, 6.12, 6.14**
  - [x]* 2.4 Write property test for read-only normalization
    - **Property 11: Normalization is read-only and ignores extra fields**
    - **Validates: Requirements 6.8, 6.9**
  - [x] 2.5 Write example tests for `ri_pet.read`
    - Missing share, wrong share version, `getStatus` not a function, `getStatus` returning nil, `getStatus` raising, and a share that raises on any other member access; check the reason text and that exactly one call is made
    - _Requirements: 6.2, 6.3, 6.4, 6.5, 6.8_

- [x] 3. Strip layout model
  - [x] 3.1 Create `ri_strip.lua`
    - Implement `fullHeight`, `minBatteryHeight`, `minPetHeight`, `stripHeight`, `fillWidth`, `spriteScale`, `paintCommands` and `layout` as in the design, with the constants `PADDING = 4`, `BORDER = 2`, `MIN_BAR_W = 20` and the 25 percent width limit
    - `layout` takes the measured `metrics` as numbers, returns nil plus a reason when there is nothing to show, drops the pet with a `pet_reason` when the height is below `minPetHeight` or the bars are narrower than 20 px (after retrying with the Pose_Symbol), and places the Care_Marker
    - The battery text is `"<symbol> <level>%"` with the time appended when given; the bars follow the fixed order; the sprite scale honors both the height and the 25 percent width
    - No KOReader requires; add LuaLS annotations on the public functions
    - _Requirements: 1.2, 1.3, 1.5, 1.8, 1.9, 2.1, 2.2, 2.3, 2.4, 2.5, 2.7, 2.8, 4.1, 4.2, 4.3, 4.7, 4.8, 4.9, 4.10, 5.1, 5.2, 5.3, 5.4, 5.7, 5.8_
  - [x]* 3.2 Write property test for the battery text
    - **Property 1: Battery text shows the whole percent**
    - **Validates: Requirements 1.3, 1.9**
  - [x]* 3.3 Write property test for strip geometry
    - **Property 2: Strip geometry**
    - **Validates: Requirements 1.8, 2.1, 2.2, 2.3, 2.4, 2.5, 2.7, 2.8**
  - [x]* 3.4 Write property test for the bar order
    - **Property 5: Need bars follow the contract order and the layout is deterministic**
    - **Validates: Requirements 4.1, 4.2, 4.7, 4.8, 4.9**
  - [x]* 3.5 Write property test for the bar fill width
    - **Property 6: Bar fill width**
    - **Validates: Requirements 4.3, 4.4, 4.5**
  - [x]* 3.6 Write property test for sprite scale and fit
    - **Property 7: Sprite scale and fit**
    - **Validates: Requirements 5.1, 5.2, 5.4, 5.5, 5.7**
  - [x]* 3.7 Write property test for gray tone preservation
    - **Property 8: Gray tone is preserved**
    - **Validates: Requirements 5.3**
  - [x] 3.8 Write example tests for `ri_strip.layout`
    - A battery-only layout, a layout without battery (Requirement 1.5), no battery and no pet (nil, Requirement 1.8), the icon at the top right of the sprite at the same scale, an icon larger than the sprite, a 16x16 sprite on the 600x800 screen at the default 9 percent (height 72, scale 4), a wide sprite that drops to a smaller scale before falling back to the symbol, the height 5 percent case where the pet is dropped, a wider pt-BR label that narrows the bars, and a landscape screen
    - _Requirements: 1.5, 1.8, 2.4, 2.7, 2.8, 4.8, 4.9, 5.2, 5.4, 5.7, 5.8_
  - [x]* 3.9 Write property test for no overlap
    - **Property 12: No overlap and everything inside the strip**
    - **Validates: Requirements 1.2, 4.1, 4.10, 5.1**

- [x] 4. Checkpoint: pure modules
  - Ensure all tests pass with `busted`, ask the user if questions arise.

- [x] 5. Widget builder (shell)
  - [x] 5.1 Create `ri_strip_widget.lua`
    - Build the KOReader widgets from the `ri_strip` model: white `FrameContainer`, 2 px border on the image-facing edge, Battery_Cell (with time when the Strip_Time_Option is on), four Need_Bars (label, outline, fill), Pet_Sprite and icon painted with one `fillRect` per paint command, the Pose_Symbol text as fallback and the Care_Marker
    - Measure `text_h`, `label_w`, `battery_w`, `symbol_w` and `mark_w` with the face chosen in task 0 and pass them as `metrics`; read the current screen size on every build
    - Read the battery through the Device power manager (injected) and the Pet_Share through an injected reader; never read the share when the Strip_Option or Pet_Option is off; log each rejection reason with the prefix `RandomImage: strip:`
    - Return `nil, reason` when the strip is off or there is nothing to show; wrap battery and layout work in `pcall`
    - Include the file header comments in English; comment the KOReader quirks confirmed in task 0
    - _Requirements: 1.1, 1.3, 1.4, 1.5, 1.8, 1.9, 2.6, 2.7, 3.9, 4.6, 4.10, 5.3, 6.1, 6.2, 6.3, 6.5, 6.10, 6.11, 6.12, 6.13_
  - [x] 5.2 Write example tests for `ri_strip_widget` with mocks
    - Strip off (no widget, share spy never called), pet off (share spy never called), pet on (one call), each failure case logs with the `RandomImage: strip:` prefix and falls back to battery only, departed pet, charging symbol passed through, no battery, time shown only when the option is on, and a source scan that the new modules require nothing network related
    - _Requirements: 1.4, 1.9, 3.9, 6.1, 6.2, 6.3, 6.5, 6.6, 6.7, 6.10, 6.11, 6.12, 6.13_

- [x] 6. Integrate with the sleep screen
  - [x] 6.1 Compose the strip in `ri_screensaver.lua`
    - Add the optional `strip` dependency; `_compose(image)` returns an `OverlapGroup` of image and strip, and the plain image when `build` returns nil or raises (the error is logged)
    - `_swapInPlace` replaces the whole composed widget with a full refresh, so the strip is rebuilt with the current battery on every swap; the original `Screensaver.show` is untouched for other wallpaper types
    - _Requirements: 1.1, 1.2, 1.6, 1.7, 6.10_
  - [x] 6.2 Write example tests for the composition
    - The image rectangle is unchanged, the swap path rebuilds the strip with a new battery level, a raising strip builder still shows the image, and no strip is built while another wallpaper type is selected
    - Extend `spec/helpers/saver_fakes.lua` if the existing fakes need an `OverlapGroup`
    - _Requirements: 1.2, 1.6, 1.7, 6.10_

- [x] 7. Menu and translations
  - [x] 7.1 Add the strip items to `ri_menu.lua`
    - Five items in `buildItems`: strip on/off, show pet on/off, show time on/off, position (top, bottom) and height (spin 5 to 15); each change takes effect at the next draw
    - _Requirements: 3.7, 3.8_
  - [x] 7.2 Add the new strings to `l10n/templates/koreader.pot` and `l10n/pt_BR/koreader.po`
    - Use the final menu wording from 7.1. Menu entries, "Top", "Bottom", "Food", "Mood", "Energy" and "Bath", with pt-BR translations
    - _Requirements: 4.6, 7.1, 7.2_
  - [x] 7.3 Write example tests for the menu and translations
    - The built menu holds the five controls, a changed setting is read at the next build, and every new msgid in the template has a pt-BR entry
    - _Requirements: 3.7, 3.8, 7.1_

- [x] 8. Wire `main.lua`
  - [x] 8.1 Create the strip widget with the real dependencies and pass it to `Screensaver.new`
    - Battery from `Device:getPowerDevice()` (guarded by `Device:hasBattery()`, a false result gives `battery = nil`), Pet_Share reader `function() return require("pluginshare").myfriendpet end`, clock `os.date("%H:%M")`, `ri_i18n` translate, KOReader logger
    - Keep all handlers guarded: an error in the strip setup must not stop the plugin from loading
    - _Requirements: 1.3, 1.4, 1.5, 6.10_
  - [ ] 8.2 Check the layout on the KOReader emulator
    - Run the emulator with the plugin: battery only, with time, with and without a MyFriend.PET save, a pet needing care, both positions, heights 5 and 15, portrait and landscape; confirm the font size and that the pt-BR labels fit
    - _Requirements: 2.2, 2.3, 2.6, 2.7, 4.8, 5.3_

- [x] 9. Documentation
  - [x] 9.1 Update `README.md` and `README.pt-BR.md`
    - Describe the strip options and the Pet_Share contract version 1 that RandomImage reads; mention that the pet needs MyFriend.PET installed and that nothing else is required
    - _Requirements: 8.1_
  - [x] 9.2 Update `.kiro/steering/structure.md` and `docs/manual-tests.md`
    - List `ri_pet`, `ri_strip` (pure) and `ri_strip_widget` (shell); add the manual Kindle checks from the design
    - _Requirements: 8.2, 8.3_

- [x] 10. Final checkpoint
  - Ensure all tests pass with `busted`, ask the user if questions arise.

## Notes

- Tasks marked `*` are optional property tests. They are linked one to one with the properties in the design.
- Wake cycle safety: the strip must never stop the device from reaching `suspend`. Task 6.1 and its test cover this.
- Commits follow the project rules (`module: imperative summary`, one logical change each, `busted` passing). Cite the spec folder `.kiro/specs/status-strip` when a body mentions a requirement.
- Spike (task 0.1) and the emulator check (task 8.2) are not done: there is no KOReader emulator on the development machine. The shell was written from the calls MyFriend.PET already makes on the device (Blitbuffer:paintRect, Font:getFace, TextWidget, OverlapGroup). Still unconfirmed: that Blitbuffer.gray(level) exists (the painter falls back to Blitbuffer.Color8(value)), that overlap_offset places the strip in OverlapGroup, the font size 17 in i_strip_widget.lua, and the refresh after a swap in place. Run the manual checks in section 6 of docs/manual-tests.md and fix what they show.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["0.1", "1.1", "2.1"] },
    { "id": 1, "tasks": ["1.2", "1.3", "2.2", "2.3", "2.4", "2.5", "3.1"] },
    { "id": 2, "tasks": ["3.2", "3.3", "3.4", "3.5", "3.6", "3.7", "3.8", "3.9"] },
    { "id": 3, "tasks": ["4"] },
    { "id": 4, "tasks": ["5.1"] },
    { "id": 5, "tasks": ["5.2", "6.1", "7.1"] },
    { "id": 6, "tasks": ["6.2", "7.2", "8.1"] },
    { "id": 7, "tasks": ["7.3", "8.2", "9.1", "9.2"] },
    { "id": 8, "tasks": ["10"] }
  ]
}
