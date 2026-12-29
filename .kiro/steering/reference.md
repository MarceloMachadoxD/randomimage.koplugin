---
inclusion: fileMatch
fileMatchPattern: ['main.lua', 'ri_menu.lua', 'ri_screensaver.lua', 'ri_scheduler.lua', 'ri_strip_widget.lua']
---

# Reference: WeatherLockscreen patterns

WeatherLockscreen (AGPL-3.0) is a pattern reference only. Rewrite the ideas; do not copy code. Keep the `Credit:` header comments and the README Credits section consistent.

These notes apply to the shell modules. Keep decisions in pure modules and wire KOReader calls only here.

## Screensaver menu patch (`ri_menu`)

The patch wraps `dofile`. When the loaded path ends with `screensaver_menu.lua`, it inserts a radio item into the Wallpaper submenu, with `screensaver_type` value `randomimage` and a `checked_func` that compares the setting.

The wrapper stays installed for the life of the process. KOReader reloads `screensaver_menu.lua` for each new reader or file manager menu, so restoring the original `dofile` would leave later menus without the item. Rules:

- `Menu:patchWallpaperMenu` installs the wrapper once, guarded by `self.dofile_original`.
- The wrapper returns every value of the original `dofile`, nils included (local `pack`, `table.unpack or unpack`).
- Injection is idempotent: the item carries `randomimage_item = true`, and a Wallpaper list that already holds it is left alone.
- Position: the Wallpaper list starts with a run of radio items, and the last one carries `separator = true`. Insert the item right after that run (so after another plugin's radio item, such as MyFriendPet's) and move the `separator` from the old last radio item to ours. With no leading radio run, append the item. Appending puts it on page 2, after the non-radio entries.
- A failure while injecting is logged, and the original values are still returned.

## Tools menu order (`ri_menu`)

The Tools entry has `sorting_hint = "tools"`, but `MenuSorter` places entries missing from the order table after "More tools". `Menu.insertInOrder(order, id)` adds the id to the `tools` list of `reader_menu_order` and `filemanager_menu_order`, at the index of the divider that precedes `"more_tools"`.

- It does nothing when the list, `"more_tools"` or that divider is missing, or when the id is already there.
- Keep `sorting_hint` as the fallback: a skipped insertion leaves the entry at the end of the Tools menu.

## Screensaver.show (`ri_screensaver`)

The plugin wraps `Screensaver.show`.

- When `screensaver_type` is `randomimage`, the plugin takes over. Otherwise the original function runs unchanged.
- Closing a `ScreenSaverWidget` resets rotation and `Device.screen_saver_mode`. When a widget is already on screen, refresh its content in place instead of closing it.

## WakeupMgr (`ri_scheduler`)

Register tasks with the device `WakeupMgr` (`addTask(seconds, callback)`, `removeTasks`). Keep at most one pending task of this plugin.

## Simulated resume on Kindle

When the RTC alarm fires, the callback sets a pending flag and calls `Powerd:toggleSuspend()` to simulate a resume. Work happens in `onResume`, then `toggleSuspend()` is called again to sleep. Wrap the work in `pcall` so the sleep call is always reached.

## Low battery

Stop scheduling when the battery is below the threshold, unless the device is charging.

## Charging

The Kindle does not deep-suspend while charging, so the RTC never fires. While charging, use a UI timer (`UIManager:scheduleIn`) and set `PluginShare.pause_auto_suspend`. Restore both (cancel the timer, clear the flag, resume RTC scheduling) when the charger is removed.
