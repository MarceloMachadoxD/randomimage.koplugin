# Reference: WeatherLockscreen patterns

WeatherLockscreen (AGPL-3.0) is a pattern reference only. Rewrite the ideas; do not copy code.

## Screensaver menu patch

It wraps `dofile`. When the loaded path ends with `screensaver_menu.lua`, it inserts its own radio item into the Wallpaper submenu. RandomImage does the same with `screensaver_type` value `randomimage` and a `checked_func` that compares the setting.

RandomImage keeps the wrapper installed for the life of the process. KOReader reloads `screensaver_menu.lua` for each new reader or file manager menu, so restoring the original `dofile` after the first load would leave later menus without the item. Rules:

- `Menu:patchWallpaperMenu` installs the wrapper once, guarded by `self.dofile_original`.
- The wrapper returns every value of the original `dofile`, nils included (local `pack`, `table.unpack or unpack`).
- Injection is idempotent: the item carries `randomimage_item = true`, and a Wallpaper list that already holds it is left alone.
- Position: the Wallpaper list starts with a run of radio items, and the last one carries `separator = true`. The item is inserted right after that run (so after another plugin's radio item, such as MyFriendPet's), and the `separator` moves from the old last radio item to ours. With no leading radio run, the item is appended. Appending put it on page 2, after the non-radio entries.
- A failure while injecting is logged and the original values are still returned.

## Tools menu order

The Tools entry has `sorting_hint = "tools"`, but `MenuSorter` appends entries that are missing from the order table after "More tools". `Menu.insertInOrder(order, id)` adds the id to the `tools` list of `reader_menu_order` and `filemanager_menu_order`, at the index of the divider that precedes `"more_tools"`. It does nothing when the list, `"more_tools"` or that divider is missing, or when the id is already there. `sorting_hint` stays as the fallback, so a skipped insertion keeps the entry at the end of the Tools menu.

## Screensaver.show

It wraps `Screensaver.show`. When `screensaver_type` has its value, the plugin takes over. Otherwise the original function runs unchanged. Closing a `ScreenSaverWidget` resets rotation and `Device.screen_saver_mode`, so refresh the content in place when a widget is already on screen.

## WakeupMgr

It registers a task with the device `WakeupMgr` (`addTask(seconds, callback)`, `removeTasks`). Keep at most one pending task of this plugin.

## Simulated resume on Kindle

When the RTC alarm fires, the callback sets a pending flag and calls `Powerd:toggleSuspend()` to simulate a resume. Work happens in `onResume`, then `toggleSuspend()` is called again to sleep.

## Low battery

It stops scheduling when the battery is below the threshold.

## Charging

The Kindle does not deep-suspend while charging, so the RTC never fires. It uses a UI timer (`UIManager:scheduleIn`) and sets `PluginShare.pause_auto_suspend`, then restores both when the charger is removed.
