# Wake cycle: why it polls and why the alarm callback never schedules

This note explains two choices in the RTC wake cycle that look odd at first:
the cycle waits by polling `Device.screen_saver_mode`, and the RTC alarm
callback only sets a flag and never schedules the next alarm. Both follow from
how KOReader handles the sleep screen and its wake-up tasks.

The statements below were checked against the KOReader master branch. The
code can change, so reread these files if the behavior stops matching:

- [`frontend/ui/screensaver.lua`](https://github.com/koreader/koreader/blob/master/frontend/ui/screensaver.lua)
- [`frontend/ui/widget/screensaverwidget.lua`](https://github.com/koreader/koreader/blob/master/frontend/ui/widget/screensaverwidget.lua)
- [`frontend/device/kindle/device.lua`](https://github.com/koreader/koreader/blob/master/frontend/device/kindle/device.lua)
- [`frontend/device/wakeupmgr.lua`](https://github.com/koreader/koreader/blob/master/frontend/device/wakeupmgr.lua)

## Sequence of one RTC cycle

1. The RTC alarm fires. KOReader resumes and `WakeupMgr:wakeupAction` runs
   our alarm callback.
2. The callback sets `cycle_pending` and calls `toggleSuspend`, which
   simulates a power-button press.
3. The Resume event arrives. `onResume` sees the pending flag and runs the
   cycle.
4. The cycle waits until the previous sleep screen is gone (the poll), draws a
   new image, and schedules the next alarm.
5. The suspend step waits a short settle delay. It then suspends, but only if
   the device is still in the sleep screen and the wallpaper is still
   `randomimage`. Otherwise it leaves the device awake.

## Why the cycle polls `Device.screen_saver_mode`

### How the Kindle enters and leaves the sleep screen

`Kindle:intoScreenSaver` runs `Screensaver:setup()` and `Screensaver:show()`
only when `Device.screen_saver_mode` is false. `Screensaver:show()` sets the
flag to true. If the flag is already true, the function skips both calls and
only runs `powerd:beforeSuspend()`.

This is what keeps our image on screen. The cycle draws its widget while the
flag is true. The later `toggleSuspend` therefore goes through the "flag is
true" branch, does not redraw the sleep screen, and the widget the cycle drew
stays visible while the device sleeps.

`Kindle:outofScreenSaver` (the resume side) calls `Screensaver:close()`.
What that does depends on the `screensaver_delay` setting:

- With `disable`, the widget is closed at once and `close()` returns true.
- With a number, the close is scheduled after that many seconds.
- With `gesture`, or with no value (tap to exit), the widget stays until the
  user acts.

When the widget closes, `ScreenSaverWidget:onCloseWidget` runs. It restores
the rotation, broadcasts `OutOfScreenSaver`, and calls `Screensaver:cleanup()`.
`cleanup()` sets `screensaver_widget` to nil and `Device.screen_saver_mode` to
false.

### The race

Our Resume handler can run before that close and cleanup have finished. A
widget drawn at that moment belongs to the old sleep screen, and the pending
close removes it together with the old one. The cycle would show nothing and
`screen_saver_mode` would flip to false behind our back, so the next suspend
would run `setup()` and `show()` with KOReader's own settings.

Because `Device.screen_saver_mode` becomes false only after `cleanup()`, it is
a reliable signal that the old widget is gone. The function
`runCycleWhenClosed` in `main.lua` polls it in 1 second steps for up to 10
seconds. If the flag never clears, the cycle proceeds after the limit instead
of hanging.

### Settle delay and delay values seen in logs

The settle delay comes after the image is drawn and the next alarm is
scheduled, not before. The suspend step of `runCycle` in `main.lua` calls
`UIManager:scheduleIn(SETTLE_SECONDS, ...)` with 5 seconds. When the timer
fires, it calls `toggleSuspend` only if `Device.screen_saver_mode` is still
true and the wallpaper is still `randomimage`. The wait lets the e-ink panel
finish refreshing, so the new frame stays on screen while the device sleeps.
It is a tuning value of this plugin, not something KOReader defines.

In `crash.log` the close usually shows up 1 to 2 seconds after the Resume. That
figure is an observation on one device. The KOReader source does not promise
it: the delay depends on `screensaver_delay` and on the event queue. The poll
limit of 10 seconds exists because of this uncertainty.

## Why the alarm callback never schedules

`WakeupMgr:wakeupAction` runs `task.callback()` first and calls
`removeTask(1)` afterwards. While our callback runs, the task that fired is
still at index 1 of the queue.

`Scheduler:schedule()` starts with `cancel()`, which calls
`removeTasks(nil, alarm_callback)`. If `schedule()` ran inside the callback:

1. `cancel()` would remove the running task from index 1.
2. `schedule()` would add the new task, which moves into index 1.
3. `wakeupAction` would then call `removeTask(1)` and drop the new task.

The next alarm would be lost and the device would never wake again on its own.

So `Scheduler:onAlarm` does the minimum: it sets `cycle_pending` and calls
`toggleSuspend`, which writes the `powerButton` lipc property. It does not
touch the task queue. The Resume event arrives later, after `wakeupAction` has
finished. `onResume` runs the work and schedules the next alarm at that point,
when the queue is consistent.

If `onResume` finds no pending flag, the user woke the device. The plugin
then cancels its alarm instead of suspending a device in use.

## The user-woke check

After drawing and scheduling, the cycle asks whether the user woke the device
during the cycle. If so, the cycle does not suspend. Without this check the
plugin would put the device to sleep under the user's hands.

## Charging path

The Kindle does not deep-suspend while charging, so the RTC alarm never
brings the device out of anything. While the charger is connected, the
scheduler uses a UI timer (`UIManager:scheduleIn`) instead of the RTC, and
sets `PluginShare.pause_auto_suspend` so KOReader's auto-suspend does not
interfere. Both are undone when the charger is removed.

The timer cycle (`runCycle(false)`) runs while the device is awake and does
not suspend. It draws only when a RandomImage widget is already on screen. If
the user is reading, or another screensaver type is shown, it draws nothing
and still schedules the next timer.
