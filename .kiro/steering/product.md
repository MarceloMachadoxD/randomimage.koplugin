# Product

## Goal

RandomImage is a KOReader plugin. While the Kindle is asleep, it wakes the device on a timer (RTC alarm), swaps the sleep screen for a random image from a folder the user chose, and puts the device back to sleep.

The user picks it in Settings > Screen > Sleep screen > Wallpaper as "Random image from folder (timed)".

## User

A Kindle 10th generation (2019, 6" screen) owner who runs KOReader and wants a varied lock screen using their own images.

## Languages

- English is the default. All plugin text is written in English first.
- Brazilian Portuguese (pt-BR) is the second supported language, through `l10n/pt_BR/koreader.po`.
- Any other language falls back to English. A missing translation falls back to the English string.

## Rules

- Battery first. Recommended intervals are 12 h (default) and 24 h. Scheduled wake-ups stop when the battery is below the threshold (default 20%) unless the device is charging.
- No network. A wake cycle never requires or enables Wi-Fi.
- Source images are read-only. The plugin never modifies them.
- If anything fails, log it, go back to sleep, and keep KOReader running.
