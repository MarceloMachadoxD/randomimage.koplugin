# Reference: WeatherLockscreen patterns

WeatherLockscreen (AGPL-3.0) is a pattern reference only. Rewrite the ideas; do not copy code.

## Screensaver menu patch

It wraps `dofile` once. When the loaded path ends with `screensaver_menu.lua`, it inserts its own radio item into the Wallpaper submenu, then restores the original `dofile`. RandomImage does the same with `screensaver_type` value `randomimage` and a `checked_func` that compares the setting.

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
