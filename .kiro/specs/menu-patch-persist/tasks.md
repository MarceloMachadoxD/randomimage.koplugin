# Implementation Plan

## Overview

Fix the Wallpaper menu patch that works only once, move the Tools menu entry before the "More tools" divider, and drop the obsolete `name` field from `_meta.lua`. Tests come first: tests that fail on the current code prove each defect, and tests that pass on the current code protect the behavior that must not change. Each task ends in a commit that follows `.kiro/steering/commits.md`, without push.

## Tasks

- [x] 1. Write the exploration tests that fail on the unfixed code
  - [x] 1.1 Create `spec/ri_menu_patch_spec.lua` with the helpers
    - Fake `dofile` that returns generated menus (a Wallpaper list with radio siblings), a mock scheduler and store, and `before_each` and `after_each` that restore the global `dofile`
    - Use the seeded generator in `spec/gen_spec.lua`, at least 100 iterations, and print the seed on failure
    - Commit: `spec: add helpers for the wallpaper menu patch`
    - _Requirements: 2.1_
  - [x] 1.2 Write property test for Property 1: item injected on every load
    - **Property 1: Item injected on every load**
    - Generate N loads and menu shapes, check exactly one `randomimage` item per menu and one scheduler refresh per sibling selection
    - **Validates: Requirements 2.1, 2.2**
    - _Requirements: 1.2, 1.3, 2.1, 2.2_
  - [x] 1.3 Write property test for Property 3: all return values are forwarded
    - **Property 3: All return values are forwarded**
    - Generate originals that return 0 to 5 values, including nils
    - **Validates: Requirements 2.4, 3.1**
    - _Requirements: 2.4_
  - [x] 1.4 Write property test for Property 5: menu order placement
    - **Property 5: Menu order placement**
    - Generate `tools` lists with a divider before `"more_tools"`, and lists without `tools`, without `"more_tools"` or without the divider
    - **Validates: Requirements 2.7, 2.9, 3.6**
    - _Requirements: 1.5, 2.7, 2.9_
  - [x] 1.5 Write example tests for `insertInOrder` and `_meta.lua`
    - Copies of the real reader and file manager `tools` lists get the id right after `"qrclipboard"` (1.5, 2.7)
    - `_meta.lua` has no `name` and keeps `fullname`, `description` and `version` (1.4, 2.6)
    - _Requirements: 1.4, 1.5, 2.6, 2.7_
  - [x] 1.6 Run the exploration tests and record that they fail on the unfixed code
    - Failure is the expected result here
    - Commit the tests as `spec: add failing tests for the menu patch defects`, marked pending until the fixes land, so `busted` still passes

- [x] 2. Write the preservation tests that pass on the unfixed code
  - [x] 2.1 Write property test for Property 2: wrapper installs once
    - **Property 2: Wrapper installs once**
    - Call `patchWallpaperMenu` k times without a load in between and count calls of the original `dofile`
    - **Validates: Requirements 2.3**
    - _Requirements: 2.3_
  - [x] 2.2 Write property test for Property 4: other paths and menus are untouched
    - **Property 4: Other paths and menus are untouched**
    - Paths that do not end in `screensaver_menu.lua`, non-string paths, and menus without a radio list
    - **Validates: Requirements 3.1, 3.2, 3.5**
    - _Requirements: 3.1, 3.2, 3.5_
  - [x] 2.3 Write example test for a raising injection
    - The error is logged and the original value is still returned (2.5)
    - _Requirements: 2.5_
  - [x] 2.4 Run all tests and confirm the preservation tests pass on the unfixed code
    - The existing menu specs (item callback, folder prompt, scheduler refresh) must keep passing (3.3)
    - Commit as `spec: pin current wallpaper menu behavior`
    - _Requirements: 3.3_

- [x] 3. Implement the fixes
  - [x] 3.1 Keep the `dofile` wrapper installed and forward every return value
    - Local `pack` helper and `table.unpack or unpack`, no `table.pack`
    - Keep the `self.dofile_original` guard
    - Mark the injected item with `randomimage_item` and make `injectWallpaperItem` skip a list that already holds it
    - Update the `ri_menu.lua` header and function comments: why the wrapper stays, and keep the `Credit:` paragraph accurate
    - Commit: `ri_menu: keep the dofile wrapper for every menu load`
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5_
  - [x] 3.2 Add `Menu.insertInOrder` and call it from `main.lua`
    - Pure function with LuaLS annotations, rules as in the design
    - In `main.lua`, inside `if not shared`, call it for `ui/elements/reader_menu_order` and `ui/elements/filemanager_menu_order`, each under `guard`
    - Keep `sorting_hint = "tools"` as the fallback and comment why the order table is edited
    - Commit: `ri_menu: place the Tools entry before the More tools divider`
    - _Requirements: 2.7, 2.9, 3.6_
  - [x] 3.3 Remove the obsolete `name` field from `_meta.lua`
    - Check that nothing else reads `name` from `_meta.lua`
    - Commit: `_meta: drop the obsolete name field`
    - _Requirements: 2.6_
  - [x] 3.4 Verify that the exploration tests now pass and the preservation tests still pass
    - Remove the pending marks from task 1.6
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 2.9, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7_

- [x] 4. Checkpoint: run `busted` and confirm that every test passes. Ask the user if questions arise.

- [x] 5. Update the documentation
  - [x] 5.1 Update `.kiro/steering/reference.md`, `docs/ARCHITECTURE.pt-BR.md` and the one-shot wrapper wording in `.kiro/specs/random-image-wake`
    - Describe the permanent wrapper and the menu order registration
    - Commit: `docs: describe the permanent menu wrapper and the Tools placement`
  - [x] 5.2 Add the manual checks to `docs/manual-tests.md`
    - Reopen Wallpaper in a book and in the library, check the Tools position in both, and confirm the `_meta.lua` warning is gone from `crash.log`
    - Confirm on the emulator that `init` runs before the first menu build
    - Commit: `docs: add manual checks for the menu patch and placement`

- [x] 6. Place the Wallpaper item with the other wallpaper radio items
  - [x] 6.1 Write the tests for Property 6 in `spec/ri_menu_patch_spec.lua`
    - **Property 6: Wallpaper item position**
    - Generate Wallpaper lists with a leading run of radio items (the last one may carry `separator`), followed by non-radio items, with and without another plugin's radio item in the run
    - Check the index, the moved `separator` and the relative order of the other entries, and the append fallback when there is no leading radio run
    - **Validates: Requirements 2.8, 3.7**
    - _Requirements: 1.6, 2.8, 3.7_
  - [x] 6.2 Insert the item after the last radio item of the leading run in `Menu:injectWallpaperItem`
    - Move `separator` from that radio item to the new item, keep the append fallback, keep the idempotence mark
    - Update the comments in `ri_menu.lua`, `.kiro/steering/reference.md` and `docs/ARCHITECTURE.pt-BR.md`
    - Commit: `ri_menu: insert the wallpaper item with the other radio items`
    - _Requirements: 2.8, 3.7_
  - [x] 6.3 Run `busted` and confirm that every test passes, then build `dist/randomimage.koplugin-v1.1.2.zip` with `scripts/release.ps1` after bumping the version in `_meta.lua`
    - _Requirements: 2.1, 2.8, 3.7_
## Notes

- Tasks 5.1 and 5.2 are documentation. They have no requirement number because they change no behavior.
- `main.lua` cannot run on a PC, so only `ri_menu.lua` is tested. The order of `init` and the first menu build is checked on the emulator and the Kindle.
- No push. Every commit leaves `busted` passing. The pending marks in task 1.6 keep the suite green until the fixes land.
