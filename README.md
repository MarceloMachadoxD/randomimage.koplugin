# RandomImage for KOReader
Leia em português: [README.pt-BR.md](README.pt-BR.md)

RandomImage is a [KOReader](https://koreader.rocks) plugin for Kindle. While the Kindle is asleep, it wakes the device with the real-time clock (RTC), replaces the sleep screen with a random image from a folder you choose, and puts the device back to sleep. The screen is not turned on for you during this cycle.

**No network is used.** Wi-Fi is never turned on, and your images are only read, never modified.

<p align="center">
  <img src="docs/images/sleep-strip.jpg" width="360" alt="A Kindle sleep screen with a random photo and, at the bottom, the status strip: the MyFriendPet cat, its four needs as bars, the hint Evo 29 percent, and the battery at 92 percent with the time">
  <br>
  <em>The sleep screen with the status strip: the pet, its four needs, the evolution hint, and the battery level with the time of the reading.</em>
</p>

The plugin was tested only on the **10th generation Kindle (2019, 6" screen)**. It may work on other devices with RTC support, but that has not been verified.

## Features
- Picks a random image from your folder on each wake-up. It does not repeat the previous image when more than one is available.
- Supported formats: png, jpg, jpeg, bmp, gif, webp (case-insensitive).
- Optional search in subfolders.
- Refresh interval presets and a custom value.
- Stops scheduled wake-ups when the battery is low (default 20%).
- "Change image now" action for testing.
- Optional status strip over the image with the battery level and, if you use the [MyFriendPet](https://github.com/MarceloMachadoxD/myfriendpet.koplugin) plugin, your pet.
- Menus in English (default) and Brazilian Portuguese.

## Install
Download `randomimage.koplugin-v<version>.zip` from the Releases tab of the GitHub repository and extract it. You get the `randomimage.koplugin` folder. Then:

1. Copy the `randomimage.koplugin` folder to your Kindle at:

   ```
   /mnt/us/koreader/plugins/randomimage.koplugin
   ```

2. Restart KOReader.

## How to use
1. Open **Settings > Screen > Sleep screen > Wallpaper** and select **Random image from folder (timed)**. If no folder is set yet, the plugin shows "Choose an image folder first". Selecting any other wallpaper turns the plugin off and cancels its alarm.
2. Open **Random image** in the Tools menu. It contains:
   - **Image folder**: choose the folder with your images.
   - **Include subfolders**: also search inside subfolders.
   - **Refresh interval**: **1 hour**, **3 hours**, **6 hours**, **12 hours (recommended, saves battery)**, **24 hours (recommended, saves battery)**, or **Custom (minutes)...** (dialog **Custom interval (minutes)**).
   - **Enable timed refresh**: turns scheduled wake-ups on or off.
   - **Stop below battery level**: opens **Battery level (%)** (default 20).
   - **Status strip**: the battery strip and the pet (see [Status strip](#status-strip)).
   - **Change image now**: changes the image immediately and does not put the Kindle to sleep.
3. Lock the Kindle. It wakes on schedule, changes the image, and goes back to sleep.

### Refresh interval
The default is **12 hours**. **12 hours** and **24 hours** are recommended because each wake-up uses battery. Shorter presets (1, 3 and 6 hours) are available if you accept faster battery drain.

For a **custom value**, enter whole minutes (minimum 5, because the Kindle drops shorter alarms). Values below 60 minutes are accepted with the warning "Short intervals drain the battery faster." Invalid values show "Enter a whole number of minutes, 5 or more." and the previous interval is kept.

### Battery
Scheduled wake-ups stop when the battery is below the configured level (default 20%), unless the Kindle is charging. After you wake the Kindle with enough battery, the schedule resumes.

### Compatibility
Scheduled wake-ups need RTC support. On a device without it, the plugin shows "Scheduled wake-ups are not available on this device" in its menu and registers no alarm.

## Status strip
A strip is drawn over the image, at the bottom or at the top of the screen. It does not resize the image. It shows the battery level and, when you turn it on, your [MyFriendPet](https://github.com/MarceloMachadoxD/myfriendpet.koplugin) pet: the monster, the four needs as bars (Food, Mood, Energy, Bath) and a ! when the pet needs care.

Options in **Random image > Status strip**:

- **Show battery strip**: on by default.
- **Show pet in the strip**: off by default.
- **Show time of reading**: adds the clock time of the battery reading. The strip is drawn at each wake-up, so the level is the one at that moment. Off by default.
- **Strip position**: **Top** or **Bottom** (default).
- **Strip height (%)**: 5 to 15 percent of the screen height (default 9, about 72 px on a 600x800 screen). With only the battery, the strip is half as tall. If the height is too small for the pet, only the battery is shown.
- **Evolution hint**: how much the strip says about the pet changing. **Off**, **Only when ready** (default) or **With progress**.

### Evolution hint
When the pet is about to change, a short text appears next to the pet drawing, beside the ! mark. The word is **Evo** when the monster has a next form to evolve into, and **New** when it is in the last form of its family and a new monster is coming. In Portuguese the words are **Evo** and **Novo**.

- **Off** (pt-BR: Desligada): no text.
- **Only when ready** (pt-BR: Só quando pronto, default): the text appears only when the change is ready, as the word followed by an exclamation mark: **Evo!** or **New!**. It means you can open the pet and let the change happen.
- **With progress** (pt-BR: Com progresso): the same **Evo!** or **New!** when ready, and before that the word with the progress in percent, for example **Evo 60%**.

The menu entry is **Evolution hint** (pt-BR: Dica de evolução), inside **Status strip**, and applies the next time an image is drawn. The text does not change the height of the strip. It takes width from the need bars only while it is shown. When the bars would get too narrow, the hint is the first thing dropped, before the pet drawing and before the pet itself, and a line starting with `RandomImage: strip:` is written to the log. A missing or invalid evolution value from MyFriendPet only removes the hint.

### Using it with MyFriendPet
The pet needs [MyFriendPet](https://github.com/MarceloMachadoxD/myfriendpet.koplugin) installed and nothing else. RandomImage only reads the read-only status that MyFriendPet publishes in KOReader's `pluginshare` table (`pluginshare.myfriendpet`, contract version 1, function `getStatus()`). It uses `version`, `needs`, `pose`, `sleeping`, `needs_care`, `departed`, `evolution` and `sprite`, ignores any other field, and never changes the pet. The pet does not need to be the selected wallpaper.

When the status is missing or invalid, the pet has departed, or the drawing has a problem, the strip falls back to the battery (or to a text face for a bad drawing) and writes a line starting with `RandomImage: strip:` to the log. No network is used.

## Preparing images (optional)
KOReader scales and converts every image on each wake-up. Converting them once on the PC makes each wake-up lighter, gives better quality and much smaller files. `scripts/convert-images.ps1` (in this repository, not in the release zip) writes one grayscale PNG per image, sized for the Kindle 10th generation screen (600×800, 16 gray levels, Floyd-Steinberg dithering).

```powershell
.\scripts\convert-images.ps1 -InputFolder "C:\Pictures\Kindle"
```

The results go to `C:\Pictures\Kindle\kindle-ready`. Your originals are never changed. Copy the PNG files to the image folder on the Kindle. Running the script again only converts new or changed images.

Nothing has to be installed. If [ImageMagick](https://imagemagick.org) is installed (`winget install ImageMagick.ImageMagick`), the script uses it automatically: slightly better quality, and it also reads webp, heic and avif. Without it, those formats are skipped and listed in the summary.

| Option | Default | Effect |
|---|---|---|
| `-Mode Auto\|Fill\|Fit` | `Auto` | Auto: portrait fills the screen (center crop), landscape fits with borders. |
| `-Rotate` | off | Rotate landscape images 90° to use the whole screen. |
| `-Background White\|Black` | `White` | Border color and color behind transparency. |
| `-Dither FloydSteinberg\|None` | `FloydSteinberg` | Smooth gradients on e-ink. |
| `-Width` / `-Height` | `600` / `800` | Other Kindle screens. |
| `-OutputFolder` | `<input>\kindle-ready` | Where the PNG files are written. |
| `-Engine Auto\|Builtin\|ImageMagick` | `Auto` | Force one engine. |
| `-Force` | off | Convert again even when up to date. |

If PowerShell blocks the script, run it with `powershell -ExecutionPolicy Bypass -File .\scripts\convert-images.ps1 ...`.

## Language and translation
The plugin follows the language set in KOReader. English is the base language. Brazilian Portuguese (pt-BR) is included as a translation. For any other language, or for a string without a translation, the plugin shows English.

Translations live in `l10n/`:

    l10n/templates/koreader.pot    template with every English string
    l10n/pt_BR/koreader.po         Brazilian Portuguese translation

## For developers

### Testing
Pure logic is covered by `busted` tests in `spec/`. The parts that touch KOReader need the emulator or a real device.

**Emulator limitation.** The KOReader emulator has no RTC and no real suspend. In the emulator you can check the menus, the folder chooser, the Wallpaper option and **Change image now**. You cannot test scheduled wake-ups there. Test those on the Kindle.

**Kindle 10th generation checklist**

1. **5-minute test** (the minimum is 5 minutes: the Kindle needs about a minute after locking before it accepts a wake-up alarm, so shorter alarms are dropped)
   1. Select the wallpaper, choose a folder with at least 3 images, and set **Custom (minutes)...** to 5.
   2. Lock the Kindle with the power button and wait about 8 minutes.
   3. Wake it. The sleep screen should show a different image than before.
   4. Repeat once or twice to confirm the image changes and the Kindle returns to sleep each time.
2. **Power button during a cycle**
   1. With the 5-minute interval, press the power button around the time the alarm fires.
   2. KOReader must keep running, the Kindle must stay awake as you requested, and no error appears.
   3. Lock it again and confirm the next cycle still happens.
3. **Charging**
   1. Connect the charger while the Kindle is locked and wait a few minutes.
   2. The image should still change on schedule (a timer is used while charging).
   3. Unplug the charger and confirm the 5-minute test still works.
4. **12-hour battery check**
   1. Set the interval to **12 hours (recommended, saves battery)**, charge fully, and lock the Kindle.
   2. Note the battery level, leave it for 24 hours, and check the level and that the image changed twice.
   3. Compare with the drain you get without the plugin. Set the interval back from 5 minutes before this check.

After the tests, set the interval back to 12 hours.

For the `crash.log` lines of a wake cycle and what each one means, see [docs/manual-tests.md](docs/manual-tests.md). For why the cycle polls and why the alarm callback never schedules, see [docs/wake-cycle.md](docs/wake-cycle.md).

### Releases
The release zip is built by `scripts/release.ps1` (Windows PowerShell 5.1 or PowerShell 7).

1. Change `version` in `_meta.lua` and commit.
2. Run `.\scripts\release.ps1`. It runs the tests (skip with `-SkipTests`) and writes `dist/randomimage.koplugin-v<version>.zip` and a `.sha256` file. The zip holds only the files the Kindle needs, inside a single `randomimage.koplugin` folder.
3. Tag and publish, for example with the GitHub CLI:

   ```
   git tag v<version>
   git push origin v<version>
   gh release create v<version> dist/randomimage.koplugin-v<version>.zip dist/randomimage.koplugin-v<version>.zip.sha256 --title "v<version>" --generate-notes
   ```

   Without the CLI, create the release on GitHub and attach the two files.

### Portability
The plugin uses only KOReader APIs (`lfs`, `WakeupMgr`, `Powerd`, `UIManager`). It runs no shell commands (`os.execute`, `io.popen`) and reads no device-specific paths, which keeps it portable across KOReader devices.

## License
Licensed under the [GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0). KOReader is also AGPL-3.0.

### Credits
The idea of waking the Kindle with the RTC to refresh the sleep screen was inspired by [WeatherLockscreen](https://github.com/loeffner/WeatherLockscreen) by Andreas Lösel (AGPL-3.0), whose "Active Sleep" feature uses the same approach. RandomImage is written independently and does not include code from that project.

### Disclaimer
RandomImage is an independent project. It is not affiliated with, endorsed by, or sponsored by Amazon or the KOReader project. Kindle is a trademark of Amazon.com, Inc. KOReader and WeatherLockscreen belong to their respective authors.
