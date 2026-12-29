# Manual tests on the Kindle

The RTC wake cycle cannot run on a PC or in the emulator. The only way to see
where a cycle stops is the log. This guide lists the log lines in the order
the code writes them, what it means when each one is the last line, and a
short checklist to run on the device. For the reasons behind the poll and the
settle delay, see [wake-cycle.md](wake-cycle.md).

## 1. Reading the log

KOReader writes to `/mnt/us/koreader/crash.log` on the Kindle. Copy it to a PC
over USB, or filter it on a device with a shell:

```
grep RandomImage /mnt/us/koreader/crash.log
```

Progress lines are written at info level, so they appear without debug
logging. Each line carries KOReader's own timestamp and level before the
text, and the text starts with `RandomImage: `. Problems are written at warn
level. Warn lines from the cycle itself start with `randomimage: ` in lower
case (for example `randomimage: show failed: ...`).

## 2. Lines of a full RTC cycle

The order below comes from `main.lua`, `ri_scheduler.lua`,
`ri_screensaver.lua` and `ri_cycle.lua`. The lines in `[brackets]` appear
only in some cases.

Locking the Kindle:

1. `RandomImage: onSuspend`
2. `RandomImage: refresh: supported=... enabled=... folder=... wallpaper=... battery=... threshold=... charging=... -> schedule=true`
3. `RandomImage: scheduling the next wake-up in N s (charging=false)`

   When the refresh line ends with `schedule=false`, line 3 is missing and no
   alarm is registered. The fields before it show the reason (not enabled, no
   folder, another wallpaper type, low battery).

When the alarm fires:

4. `RandomImage: RTC alarm callback fired, simulating a resume`
5. `RandomImage: onResume: scheduled wake-up, waiting for the old sleep screen to close`
6. `RandomImage: old sleep screen closed after N s, running the cycle` (N is 0 to 10)
7. `RandomImage: wake cycle started (suspend=true)`
8. `RandomImage: refresh: ... -> schedule=true`, then `RandomImage: scheduling the next wake-up in N s (charging=false)`.
   `showRandom` calls `scheduler.refresh` before it picks the image.
9. `[RandomImage: ...]` warn lines from picking or showing, if something fails
   (see section 4).
10. `RandomImage: scheduling the next wake-up in N s (charging=false)`. This is
    the cycle's own `schedule` step. It has no `refresh:` line before it.
11. `RandomImage: wake cycle finished: shown=randomimage rescheduled=true suspend_requested=true`
12. About 5 seconds later, one of:
    - `RandomImage: suspending after the wake cycle`
    - `RandomImage: not suspending: the user is using the device`

Lines 8 and 10 each cancel the pending task and register a new one, so the
last scheduling line wins. Only one task stays pending.

On a low battery (below the threshold and not charging), the cycle skips the
image and the scheduling. Line 8 is absent when the refresh decides not to
schedule, line 10 is absent, and line 11 reads `shown=nil rescheduled=false`.
Line 12 still follows and the device goes back to sleep without a new alarm.

## 3. What it means when a line is the last one

Find the last `RandomImage` line of the log and read the row.

| Last line | Where the cycle stopped and likely cause |
| --- | --- |
| `onSuspend` | `refresh` raised before it logged. Look for a warn line `RandomImage: onSuspend failed: ...`. |
| `refresh: ... -> schedule=false` | No alarm was registered. Check the fields: `enabled`, `folder`, `wallpaper` (must be true), `battery` against `threshold`, `supported`. |
| `refresh: ... -> schedule=true` | `schedule` did not log. Look for a warn line about `addTask` or `removeTasks`. |
| `scheduling the next wake-up in N s` | The alarm was registered and the Kindle then did not come back, or it is still asleep waiting. Compare N with the time that passed. The Kindle ignores alarms shorter than about a minute after locking. |
| `RTC alarm callback fired, simulating a resume` | `toggleSuspend` did not produce a Resume event. Look for the warn line `RandomImage: toggleSuspend failed: ...`. Without it, the power-button simulation was accepted but no Resume reached KOReader. |
| `onResume: scheduled wake-up, waiting for the old sleep screen to close` | The poll never ran or errored. Look for a warn line `RandomImage: runCycle failed: ...` or `RandomImage: onResume failed: ...`. |
| `old sleep screen closed after 10 s, running the cycle` | The poll hit its limit. `Device.screen_saver_mode` never cleared, so the old widget may still be open and may hide or remove the new image. A value below 10 means the old screen closed normally. |
| `old sleep screen closed after N s, running the cycle` (N below 10) | `runCycle` raised or the process died before `wake cycle started`. Look for `RandomImage: runCycle failed: ...`. |
| `wake cycle started (suspend=true)` with no `finished` | An error before the cycle returned, or KOReader was killed (out of memory while decoding is the usual cause on a Kindle). Look for warn lines from `randomimage:` and `RandomImage:`. |
| `wake cycle finished: shown=nil ...` | Pick or show failed. Look for the warn line just before it: `randomimage: show failed: ... no image could be shown`, `RandomImage: nothing to show (...)`, `RandomImage: picking failed: ...`, `RandomImage: showing the image failed: ...`. |
| `wake cycle finished: ... rescheduled=false` | The next alarm was not registered. Look for `RandomImage: addTask failed: ...` or a low battery. |
| `wake cycle finished: ... suspend_requested=false` | The cycle decided the user was awake (the wallpaper type changed) or the suspend step failed. No `suspending` line follows. |
| `wake cycle finished: ... suspend_requested=true`, then nothing | The settle callback (5 s) never ran. KOReader was stopped, frozen, or the Kindle slept before the timer fired. |
| `suspending after the wake cycle` | Normal end. If the Kindle did not sleep, `toggleSuspend` failed after this line, look for a warn line. |
| `not suspending: the user is using the device` | Normal when the user woke the device. Unexpected when nobody touched it: `Device.screen_saver_mode` was false (the old widget was cleaned up late and flipped the flag) or the wallpaper type is not `randomimage`. |

## 4. Other sequences

### The user wakes the device

```
RandomImage: onResume: user wake-up, cancelling the pending alarm
```

The pending alarm is removed. The next `onSuspend` registers it again. No
cycle runs. The line is not written while the charger is connected.

### Charging timer

While charging, the alarm is replaced by a UI timer. After
`refresh: ... charging=true` the scheduling line reads
`scheduling the next wake-up in N s (charging=true)`. When the timer fires:

1. `RandomImage: charging timer fired`
2. `RandomImage: wake cycle started (suspend=false)`
3. Then one of these:
   - A RandomImage screen is shown: `refresh: ...` and
     `scheduling the next wake-up in N s (charging=true)` from `showRandom`,
     and the image is swapped in place.
   - No RandomImage screen is shown (the user is reading, or another
     wallpaper type is up): warn `RandomImage: skipped: no RandomImage screen is shown`,
     then info `RandomImage: timer cycle skipped: no RandomImage screen shown`.
     Nothing is drawn.
4. `RandomImage: scheduling the next wake-up in N s (charging=true)` from the
   cycle's `schedule` step.
5. `RandomImage: wake cycle finished: shown=randomimage rescheduled=true suspend_requested=false`

The skipped case still prints `shown=randomimage`. That value is only the
placeholder returned by `pick`, since a skip is not an error. Use the
`timer cycle skipped` line to tell the two cases apart. A timer cycle never
suspends, so no `suspending` line follows.

If the log ends at `charging timer fired`, `runCycle` raised. Look for
`RandomImage: timer cycle failed: ...`.

### Another screensaver widget is on screen

```
RandomImage: foreign screensaver widget on screen, not drawing
randomimage: show failed: ...: no image could be shown
```

The plugin did not touch the widget. The cycle still reschedules and, for an
RTC cycle, suspends.

### Showing the image failed

```
RandomImage: showing the image failed: <error>
```

Widget creation or `UIManager:show` raised, for example from low memory. The
decoded image is freed and `screen_saver_mode` and the widget field are
restored. A `randomimage: show failed:` line follows from the cycle, and the
cycle still reschedules.

## 5. Checklist on the Kindle

Use a short interval only for the test. The minimum is 5 minutes. Short
intervals wake the device often and drain the battery. Set the interval back to
12 hours when you finish. The longer battery check is in the README.

1. **Set the wallpaper.** Settings > Screen > Sleep screen > Wallpaper >
   Random image from folder (timed). Choose a folder with at least 3 images.
2. **Interval.** Use **Custom (minutes)...** with 5 for the test, or 12 hours
   for the real run.
3. **First cycle.** Lock the Kindle, wait about 8 minutes, wake it. Expected:
   a different image, and in the log the lines of section 2 in order, ending
   with `suspending after the wake cycle`.
4. **Ghosting.** Compare the first sleep screen (drawn by `Screensaver.show`)
   with a screen drawn by a cycle. Known gap: the widgets of a cycle get no
   KOReader pre-flash, so a cycle screen can show more ghosting of the
   previous image. Note this when you test, it is not a new failure.
5. **Charging while reading.** Open a book, connect the charger and wait for
   the timer to fire. Expected: the book stays on screen, nothing is drawn over
   it, and the log shows `timer cycle skipped: no RandomImage screen shown`.
6. **Charging while locked.** Lock the Kindle, connect the charger and wait.
   Expected: the image changes on schedule through the timer, with
   `charging timer fired` in the log.
7. **Wallpaper type change.** Pick a different wallpaper type (for example the
   book cover) and lock the Kindle. Expected: no alarm. The next `refresh:`
   line shows `wallpaper=false -> schedule=false`, and no cycle runs.
8. **User wake-up.** Wake the Kindle yourself before the alarm. Expected:
   `onResume: user wake-up, cancelling the pending alarm`, and the next lock
   registers the alarm again.

## 6. Status strip

The strip is built each time an image is drawn. Every log line about it starts
with `RandomImage: strip:`. Use `grep "RandomImage: strip"` to see why a pet or
the strip itself is missing. Open **Tools > Random image > Status strip** for
the options. Lock and wake the Kindle (or use **Change image now**) after each
change, because a change applies at the next draw.

1. **Battery only.** Strip on, pet off. Expected: a thin strip with the battery
   symbol and the percent, at the bottom, and the image unchanged above it.
2. **Time of reading.** Turn on **Show time of reading**. Expected: the clock
   time follows the percent.
3. **Pet with a normal monster.** Turn on **Show pet in the strip** with
   MyFriendPet installed and a pet that has a drawing. Expected: the monster at
   the left, four bars (Food, Mood, Energy, Bath) in two rows, the battery at
   the right. Compare the bars with the values in MyFriendPet.
4. **Pet without a drawing.** Use a monster that only has a PNG. Expected: a
   text face (`:)`, `:(`, `z` or `:|`) in place of the drawing.
5. **Pet needing care.** Let a need fall low until MyFriendPet reports that
   the pet needs care. Expected: a `!` next to the monster.
6. **Departed pet (Care Mode).** Expected: battery only and the log line
   `RandomImage: strip: pet not shown: the pet has departed`.
7. **MyFriendPet missing or disabled.** Expected: battery only and a log line
   `pet not shown: MyFriendPet share is not available`. The sleep cycle is not
   affected.
8. **Position.** Switch between **Top** and **Bottom**. Expected: the strip sits
   at that edge with a black line on the side facing the image.
9. **Height.** Try 5 and 15. At 5 with the pet on, expected: battery only and
   the log line `pet not shown: strip height is too small for the pet`. At 15
   the pet strip is taller and the drawing is larger.
10. **Orientation.** Rotate KOReader to landscape and lock. Expected: the strip
    spans the new width and nothing overlaps.
11. **Battery symbols.** Check a low battery and the charging symbol. Expected:
    the same symbols as the KOReader footer.
12. **Translations.** Switch KOReader to Portuguese. Expected: the menu entries
    and the labels (Fome, Humor, Energia, Banho) are translated, and the labels
    do not overlap the bars.
13. **Ghosting.** After a swap in place (**Change image now** while the sleep
    screen is shown), check the strip and the image for ghosting of the
    previous image.
14. **Wake cycle.** With the strip and the pet on, run the checklist in section
    5. Expected: the cycle ends with `suspending after the wake cycle` and the
    Kindle sleeps as before.
## 7. Evolution hint

The hint is a short text in the Pet_Cell, to the right of the drawing and of
the care `!`. Open **Tools > Random image > Status strip > Evolution hint** for
the three modes: **Off**, **Only when ready** (default) and **With progress**.
The pet and the strip must be on. Lock and wake the Kindle (or use **Change
image now**) after each change. Use `grep "RandomImage: strip"` for the log
lines.

1. **Off.** Pick **Off** with a pet that is ready to evolve. Expected: no hint,
   the strip looks as in section 6, and nothing about the evolution is logged.
2. **Pet in progress, Only when ready.** Use a pet that is not ready to evolve.
   Expected: no hint, and the bars use the full width beside the drawing.
3. **Pet in progress, With progress.** Expected: `Evo 60%` (the number is the
   progress reported by MyFriendPet) beside the drawing, with no `!`.
4. **Pet ready to evolve.** Use a pet that is ready, in both **Only when
   ready** and **With progress**. Expected: `Evo!` in both modes.
5. **Pet in the last form.** Use a pet that can get a new monster. Expected:
   `New!` in both modes. In **With progress** before it is ready, expected:
   `New 60%`.
6. **Pet needing care and ready to evolve.** Expected: the care `!` and `Evo!`
   are both shown, with a visible gap of 8 px between them, so they do not read
   as one message such as `!Evo!`.
7. **Progress 100 but not ready.** Use Care Mode with a family that has no form
   for poor care. In **With progress** expected: `Evo 100%` and it does not
   touch the bars. In **Only when ready** expected: no hint.
8. **No evolution data.** Use a monster without evolution data (not loaded, or
   departed). Expected: no hint and no log line about the evolution.
9. **Hint fits.** In every case above, the text fits beside the drawing and the
   care `!` with the font in use, is not cut, and does not overlap the drawing,
   the labels or the bars.
10. **Bars when the hint disappears.** Take a pet from ready to not ready (or
    switch from **With progress** to **Only when ready**) and redraw. Expected:
    the bars widen to the layout of section 6 and look normal, with the same
    height and rows.
11. **Translations.** Switch KOReader to Portuguese. Expected: the menu entries
    (Dica de evolução, Desligada, Só quando pronto, Com progresso) are
    translated, the hint reads `Evo!` or `Evo 60%` for an evolution and `Novo!`
    or `Novo 60%` for a new monster, and the text does not overlap the bars.
12. **Orientation.** Rotate KOReader to landscape and lock. Expected: the strip
    spans the new width, the hint sits beside the drawing and nothing overlaps.
13. **Narrow case.** Use a small width (portrait with the largest strip height
    and a long hint such as `Evo 100%`, or a narrow window in the emulator).
    Expected: the hint is dropped, the drawing stays, the bars keep at least
    20 px, and the log shows
    `RandomImage: strip: evolution hint dropped: no room for the evolution hint`.
14. **Invalid evolution data.** If you can, make MyFriendPet report a broken
    `evolution` (for example `progress` of 150). Expected: no hint, the rest of
    the pet drawn, and the log line `RandomImage: strip: pet evolution rejected: ...`
    (not written in **Off**).
15. **Wake cycle.** With the hint on, run the checklist in section 5.
    Expected: the cycle ends with `suspending after the wake cycle` and the
    Kindle sleeps as before.

## 8. Wallpaper menu patch and Tools placement

These checks cover the menu patch that stays installed for every menu load,
the position of the Tools entry, and the `_meta.lua` cleanup. Run them on the
emulator first, then on the Kindle.

1. **Wallpaper item in a book.** Open a book and go to Settings > Screen >
   Sleep screen > Wallpaper. Expected: "Random image from folder (timed)" is
   in the list. Close the menu.
2. **Wallpaper item in the library.** Close the book to return to the file
   manager and open the same Wallpaper submenu. Expected: the item is present
   again, once. Repeat the book and library round trip a second time to
   confirm the item does not disappear or appear twice.
3. **Tools position in the reader.** Open the Tools menu inside a book.
   Expected: "Random image" sits before the divider that precedes "More
   tools", not after "More tools".
4. **Tools position in the file manager.** Open the Tools menu in the
   library. Expected: the same position as in the reader.
5. **No deprecation warning.** Search the log:
   ```
   grep "is deprecated" /mnt/us/koreader/crash.log
   ```
   Expected: no line like `randomimage name in _meta.lua, is deprecated`.
   On the emulator, check the console output or `crash.log` in the emulator
   data directory after a fresh start.
6. **Wallpaper item position.** Open Settings > Screen > Sleep screen >
   Wallpaper. Expected: "Random image from folder (timed)" sits right below
   the last radio option (for example "Leave screen as-is", or the MyFriendPet
   option when that plugin is installed), on the same page as the other
   wallpaper choices, with the divider under it and "Custom cover images"
   below the divider. It must not be on page 2.
7. **Init before the first menu build (emulator).** Start the emulator with a
   fresh process, open the Tools menu for the first time and look at the
   position of "Random image". Expected: it is already before the divider
   that precedes "More tools" on this first open. If it is at the end of the
   menu on the first open and correct only after reopening a book or the
   library, `init` ran after the first menu build. Report this as a defect,
   because the order table is edited inside `init`. The entry then stays at
   the end through the `sorting_hint` fallback.
