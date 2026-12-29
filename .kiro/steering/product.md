---
inclusion: always
---

# Product

## Goal

RandomImage is a KOReader plugin. While the Kindle is asleep, it wakes the device on a timer (RTC alarm), swaps the sleep screen for a random image from a folder the user chose, and puts the device back to sleep.

- The user enables it in Settings > Screen > Sleep screen > Wallpaper as "Random image from folder (timed)".
- That choice sets the KOReader key `screensaver_type` to `randomimage`.
- When `screensaver_type` has any other value, the plugin must not change any behavior.

## User

A Kindle 10th generation (2019, 6" screen) owner who runs KOReader and wants a varied lock screen using their own images.

Design for this device:

- E-ink display: avoid unnecessary screen refreshes.
- Limited battery and memory.
- RTC wake and suspend cannot be tested in the emulator or with busted. Never claim they were verified without a device test.

## Languages

- English is the default. Write all plugin text in English first.
- Brazilian Portuguese (pt-BR) is the second supported language, through `l10n/pt_BR/koreader.po`.
- Any other language falls back to English. A missing translation falls back to the English string.
- When adding or changing user-visible text, update these together: `l10n/templates/koreader.pot`, `l10n/pt_BR/koreader.po`, `README.md` and `README.pt-BR.md`.

## Rules

- Battery first. Recommended intervals are 12 h (default) and 24 h. Scheduled wake-ups stop when the battery is below the threshold (default 20%) unless the device is charging.
- No network. A wake cycle never requires or enables Wi-Fi.
- Source images are read-only. The plugin never modifies them.
- Failure handling: if anything fails, log it, go back to sleep, and keep KOReader running. Never leave the device awake because of an error.
- Scope: do not add features, settings or menu entries beyond what the task requests.
- Any change that raises wake frequency or battery use needs explicit user approval. Ask before making it.
