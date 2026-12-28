# Bugfix Requirements Document

## Introduction

An audit of the MyFriend.PET plugin, which was adapted from RandomImage, compared its wake cycle with the one in this plugin and with the KOReader sources (`screensaver.lua`, `screensaverwidget.lua`, `kindle/device.lua`, `wakeupmgr.lua`). The audit found no defect that breaks the RTC wake cycle. It did point at three places in RandomImage where the screen or memory handling is unsafe. Each one was confirmed by reading `main.lua`, `ri_screensaver.lua` and `ri_scheduler.lua`:

- The charging timer draws a new sleep screen over the reader.
- A decoded image is not freed when the sleep-screen widget cannot be built.
- The in-place swap accepts a sleep-screen widget that RandomImage did not create.

The RTC flow itself (polling `Device.screen_saver_mode`, the 5 s settle delay, the alarm callback that never schedules) stays as it is.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN the charging timer fires and no RandomImage widget is on screen THEN the system builds a new modal full-screen sleep-screen widget, sets `Device.screen_saver_mode` to true and covers the book or file manager the user may be using.

1.2 WHEN the charging timer fires and the wallpaper is no longer `randomimage` THEN the system still draws a new image, because the timer cycle does not check the wallpaper selection.

1.3 WHEN `saver_widget:new` or `ui_manager:show` raises an error after the image was decoded THEN the system does not free the image widget, leaves `Device.screen_saver_mode` set to true and lets the error escape from the wrapped `Screensaver.show`.

1.4 (withdrawn) Unreachable. `Core.pickLoadable` calls the load callback in `pcall` and `decoded` only keeps the winner, so a raise in `render_image` cannot leave decoded images behind.

1.5 WHEN `Screensaver.screensaver_widget` is a widget created by KOReader or another plugin and is shown THEN the system replaces the content of that widget and frees the original content.

1.6 WHEN `Screensaver.screensaver_widget` is a widget the system did not create and cannot be swapped THEN the system builds a second widget and overwrites `Screensaver.screensaver_widget`, which leaves the first widget orphaned in the UI stack.

### Expected Behavior (Correct)

2.1 WHEN the charging timer fires and no RandomImage widget is on screen THEN the system SHALL NOT build or show any widget, SHALL NOT change `Device.screen_saver_mode`, SHALL log that the draw was skipped and SHALL still register the next wake-up.

2.2 WHEN the charging timer fires and a RandomImage widget is on screen THEN the system SHALL replace the image of that widget in place.

2.3 WHEN `saver_widget:new` or `ui_manager:show` raises an error after the image was decoded THEN the system SHALL free the image widget, SHALL restore `Device.screen_saver_mode` and `Screensaver.screensaver_widget` to their previous values, SHALL log the error and SHALL return false so the fallback runs.

2.4 (withdrawn) No change needed, see 1.4.

2.5 WHEN `Screensaver.screensaver_widget` is a widget the system did not create THEN the system SHALL NOT change its content, SHALL NOT replace the reference to it, SHALL log the reason and SHALL return false.

### Unchanged Behavior (Regression Prevention)

3.1 WHEN the wallpaper is `randomimage` and Screensaver.show runs with no widget on screen THEN the system SHALL CONTINUE TO build a widget with the same fields (`modal`, `dithered`, `covers_fullscreen`, background), show it with a full refresh, store it in `Screensaver.screensaver_widget`, set `Device.screen_saver_mode` and record the last image.

3.2 WHEN the wallpaper is not `randomimage` THEN the system SHALL CONTINUE TO call the original `Screensaver.show` without any change.

3.3 WHEN a RandomImage widget is on screen and a new image is requested THEN the system SHALL CONTINUE TO swap the image in place, free the old image, request a full refresh and not create a second widget.

3.4 WHEN the folder has no usable image THEN the system SHALL CONTINUE TO return false and run the original `Screensaver.show` with `screensaver_type` set to `disable`, then restore the previous value.

3.5 WHEN the user triggers "change image now" from the Tools menu THEN the system SHALL CONTINUE TO show a new image even when no widget is on screen, and SHALL CONTINUE TO not suspend the device.

3.6 WHEN the RTC alarm fires THEN the system SHALL CONTINUE TO set the cycle pending flag and simulate the resume without scheduling inside the callback, wait for `Device.screen_saver_mode` to turn false (at most 10 s), run the cycle, wait 5 s and suspend only if the user has not woken the device.

3.7 WHEN a wake cycle runs THEN the system SHALL CONTINUE TO run the steps in the order state, low-battery check, pick, show, schedule, user check, suspend, and SHALL CONTINUE TO schedule and suspend even when pick or show fails.
