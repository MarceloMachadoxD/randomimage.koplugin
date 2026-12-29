# Bugfix Requirements Document

## Introduction

The "Random image from folder (timed)" radio item disappears from Settings > Screen > Sleep screen > Wallpaper after the first load of `screensaver_menu.lua`. `Menu:patchWallpaperMenu()` in `ri_menu.lua` wraps `dofile`, patches the first menu table it sees, then restores the original `dofile`. KOReader runs `screensaver_menu.lua` again whenever it builds the menu for a new reader or file manager instance. Those later loads are never patched, so the item is missing.

Reproduction: open the Wallpaper menu in a book, return to the library, open the Wallpaper menu again. The item is gone. The report was made with the MyFriendPet plugin also installed. The Kindle `crash.txt` (KOReader v2026.07.2, about 33,600 lines, 12/27 to 12/29) holds no Lua error or stack trace. It shows `wallpaper=false` in the plugin's refresh lines after a restart, which is consistent with the item being absent, and no `wallpaper menu patch failed` line. It also shows KOReader's own warning `PluginLoader: randomimage name in _meta.lua, is deprecated and will be ignored`, which confirms the obsolete `name` field.

This spec also covers three small changes: placing the Wallpaper item next to the other wallpaper radio items (a photo from the Kindle shows it on page 2 of the menu, after "Custom cover images", while MyFriendPet sits right after "Leave screen as-is"), removing the obsolete `name` field from `_meta.lua`, and moving the plugin's Tools menu entry. The entry uses `sorting_hint = "tools"` without a position in KOReader's menu order, so MenuSorter appends it alphabetically after "More tools", at the very end of the Tools menu. The fix is to register `randomimage` in the `tools` list of the reader and file manager menu order tables, just before the divider that precedes "More tools".

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN `screensaver_menu.lua` is loaded for the first time after the plugin starts THEN the system patches the menu and restores the original `dofile`.

1.2 WHEN `screensaver_menu.lua` is loaded a second or later time (for example after leaving a book for the library) THEN the system does not patch the returned menu, so the "Random image from folder (timed)" item is missing from the Wallpaper menu.

1.3 WHEN `screensaver_menu.lua` is loaded a second or later time THEN the system leaves the sibling Wallpaper items unwrapped, so choosing another wallpaper does not refresh the scheduler and our RTC alarm can stay pending.

1.4 WHEN `_meta.lua` is read THEN the system exposes an obsolete `name` field.

1.5 WHEN the Tools menu is built THEN the system places the "Random image" entry at the end of the list, after "More tools".

1.6 WHEN the Wallpaper item is injected THEN the system appends it at the end of the Wallpaper list, after the non-radio entries (for example "Custom cover images"), instead of with the other wallpaper radio items.

### Expected Behavior (Correct)

2.1 WHEN `screensaver_menu.lua` is loaded any number of times THEN the system SHALL inject the "Random image from folder (timed)" radio item into the returned Wallpaper menu on every load, exactly once per loaded table.

2.2 WHEN `screensaver_menu.lua` is loaded any number of times THEN the system SHALL wrap the sibling radio items on every load so that choosing another wallpaper refreshes the scheduler.

2.3 WHEN `patchWallpaperMenu()` is called more than once THEN the system SHALL install the `dofile` wrapper only once and SHALL return false on the repeated calls, guarded by `self.dofile_original`.

2.4 WHEN the wrapped `dofile` is called THEN the system SHALL return every value returned by the original `dofile`, not only the first.

2.5 IF injecting the item raises an error THEN the system SHALL log it and SHALL still return the original values of `dofile`.

2.6 WHEN `_meta.lua` is read THEN the system SHALL NOT expose the `name` field and SHALL keep `fullname`, `description` and `version`.

2.7 WHEN the Tools menu is built in the reader or the file manager THEN the system SHALL place the "Random image" entry in the main `tools` list, before the divider that precedes "More tools".

2.8 WHEN the Wallpaper item is injected THEN the system SHALL insert it right after the last radio item of the leading run of radio items, and SHALL move the divider (`separator`) that sat under that radio item to the new item, so the entry stays inside the wallpaper group. IF the list has no leading radio run THEN the system SHALL append the item as today.

2.9 WHEN the plugin adds its id to a menu order table THEN the system SHALL add it only once, SHALL skip it if the id is already present, and SHALL leave the order unchanged if the `tools` list or the divider is not found.

### Unchanged Behavior (Regression Prevention)

3.1 WHEN `dofile` is called with a path that does not end in `screensaver_menu.lua` THEN the system SHALL CONTINUE TO return the original results and leave them untouched.

3.2 WHEN `dofile` is called with a non-string path THEN the system SHALL CONTINUE TO delegate to the original `dofile` without error.

3.3 WHEN the item is selected THEN the system SHALL CONTINUE TO save `screensaver_type = randomimage`, ask for a folder if none is set, and refresh the scheduler.

3.4 WHEN `screensaver_type` is not `randomimage` THEN the system SHALL CONTINUE TO leave the sleep screen behavior unchanged.

3.5 WHEN the menu table has no Wallpaper radio list THEN the system SHALL CONTINUE TO skip injection and return the menu unchanged.

3.6 WHEN other plugins or KOReader items are in the Tools menu THEN the system SHALL CONTINUE TO leave their order and entries untouched.

3.7 WHEN another plugin (for example MyFriendPet) has already injected a radio item into the Wallpaper list THEN the system SHALL CONTINUE TO keep that item and the original entries in their relative order, and SHALL place the Random image item after the last radio item of the run.
