# Design Document

## Overview

This feature draws a Status_Strip over the RandomImage sleep screen. The strip always holds the battery level. When the user turns on the Pet_Option, it also holds a Pet_Cell: a small drawing of the monster, a care marker and the four needs as bars. The pet data comes from `pluginshare.myfriendpet.getStatus()`, the read-only contract version 1 that MyFriend.PET publishes (see its README section "Status for other plugins" and its spec `pet-status-share`).

Key decisions:

1. **Overlay, not resize.** The strip is drawn over the image. The image keeps its full size and position (Requirement 1.2). The user sets the strip height as a percent of the screen height, so the cost in image area is theirs to tune.
2. **Pure modules decide, the shell draws and measures.** What to show, where, at which scale and how wide each bar is lives in two pure modules, `ri_pet` and `ri_strip`. Text widths and heights depend on the font, so the shell measures them and passes them in as numbers (`metrics`). A new shell module, `ri_strip_widget`, turns the model into KOReader widgets. This follows the project rule to keep decisions in pure modules and the shell thin.
3. **The contract is a boundary.** `ri_pet` validates the Pet_Status like untrusted input. Any problem degrades to "battery only" and never reaches the sleep cycle. RandomImage does not `require` any MyFriend.PET file, so the two plugins stay independent.
4. **Rebuilt on every draw.** The strip is built each time an image is drawn, including the in-place swap. The battery on screen is the level at the last wake-up (Requirement 1.6). The optional Strip_Time shows when that was. No timer is added for the strip.
5. **Position means top or bottom.** The strip spans the full width, so left, center and right do not apply. The screen size is read at draw time, so landscape works (Requirement 2.7).
6. **Sprite as rectangles.** The sprite is a list of horizontal runs with gray tones. A small custom widget fills one rectangle per run at an integer scale, the same way MyFriend.PET paints it. No image file is decoded.
7. **Need labels are words, not letters.** "Food", "Mood", "Energy" and "Bath" avoid single-letter msgids. Labels have different widths per language, so the label column is as wide as the widest label in the language in use (Requirement 4.8).
8. **Readable minimum.** Heights have a floor derived from the measured text height. A low percent never produces a strip too small for its text. When the Pet_Cell does not fit, the strip falls back to battery only and logs the reason (Requirements 2.5, 2.8, 4.9).
9. **Scale honors height and width.** The sprite scale is the largest integer that fits both the strip height and 25% of the screen width, so a wide sprite shrinks before it is replaced by the Pose_Symbol (Requirement 5.2).
10. **Care marker, not per-need highlight.** The contract has a single boolean `needs_care`. The strip shows one `!` next to the sprite when it is true. `departed` is treated as no pet.
11. **Early spike.** The KOReader calls the shell depends on (gray helper, `fillRect`, font metrics, refresh type) are checked on the emulator first (task 0), before the widget is written.

## Architecture

```mermaid
flowchart TD
    subgraph Shell
        SSV[ri_screensaver.lua<br/>showRandom, swap in place]
        WID[ri_strip_widget.lua<br/>measure, widgets, painting]
        MENU[ri_menu.lua<br/>strip settings]
        MAIN[main.lua<br/>wires dependencies]
    end
    subgraph Pure
        STRIP[ri_strip.lua<br/>model and geometry]
        PET[ri_pet.lua<br/>validate Pet_Status]
        SET[ri_settings.lua<br/>strip settings]
        I18N[ri_i18n.lua]
    end
    PS[(pluginshare.myfriendpet)]
    PW[(Device power manager)]
    SSV --> WID
    WID --> STRIP
    WID --> PET
    WID --> PS
    WID --> PW
    STRIP --> SET
    MENU --> SET
    MAIN --> SSV
    MAIN --> MENU
```

Draw sequence for one image:

```mermaid
sequenceDiagram
    participant S as ri_screensaver
    participant W as ri_strip_widget
    participant P as ri_pet
    participant L as ri_strip
    S->>W: build()
    W->>W: read settings, screen size, battery (pcall), measure text
    alt Pet_Option on
        W->>PS: getStatus() (pcall)
        W->>P: normalize(status)
        P-->>W: pet table or nil + reason
    end
    W->>L: layout(inputs + metrics)
    L-->>W: model (rects, bars, sprite scale) or nil + reason
    W-->>S: widget (OverlapGroup child) or nil + reason
    S->>S: compose image + strip, show or swap
```

If `build` returns nil or raises, `ri_screensaver` shows the image alone and logs the reason (Requirement 6.10). The wake cycle still reaches `suspend`.

## Components and Interfaces

### `ri_pet.lua` (pure)

Validates and copies the Pet_Status. Requires nothing from KOReader.

```lua
---@class RiPet
---@field SUPPORTED_VERSION integer  -- 1
---@field MAX_SIDE integer           -- 64
---@field POSE_SYMBOLS table<string,string>

--- Reads the share and returns a clean pet table.
---@param share table|nil   pluginshare.myfriendpet
---@return table|nil pet    { needs, pose, sleeping, needs_care, sprite|nil }
---@return string|nil reason  English text for the log when pet is nil
---@return string|nil sprite_reason  set when only the sprite (or icon) was rejected
function RiPet.read(share) end

--- Validates a Pet_Status table already obtained.
function RiPet.normalize(status) end

--- Pose_Symbol for a pose; unknown values give the "normal" symbol.
---@param pose any
---@return string
function RiPet.poseSymbol(pose) end
```

Rules inside:
- `read` checks the share is a table with `getStatus` as a function and `version == 1`, then calls `getStatus` inside `pcall`. It calls nothing else on the share (Requirement 6.8). A missing or wrong `share.version` returns nil with a reason (Requirement 6.4).
- `normalize` returns nil plus a reason when the status is not a table, `version ~= 1`, `departed == true`, or any of `fullness`, `happiness`, `energy`, `hygiene` in `needs` is missing, not a whole number or outside 0..100.
- `needs_care` is copied as a boolean: `true` only when the value is exactly `true`; any other value gives `false` (Requirement 6.14).
- It copies only the fields it uses (`needs`, `pose`, `sleeping`, `needs_care`, `sprite`) into a new table. Extra fields are dropped, so they cannot change the result (Requirement 6.9). The input is never modified.
- `sprite` is valid when `w` and `h` are whole numbers from 1 to 64, `blocks` is a list, and each block has whole `x >= 0`, `y >= 0`, `w >= 1` and a whole `color` from 0 to 255, with `x + w <= sprite.w` and `y < sprite.h`. A bad sprite becomes nil and the reason goes to `sprite_reason` (Requirement 6.7). An optional `icon` with the same shape is validated the same way; a bad icon is dropped alone. An icon with `w > sprite.w` or `h > sprite.h` is dropped (Requirement 5.8).
- Blocks are copied, so a later change to the original cannot alter the model.

### `ri_strip.lua` (pure)

Computes everything that depends only on numbers. No drawing and no text measuring.

```lua
---@class StripMetrics     -- measured by the shell, in pixels
---@field text_h integer    -- height of one text line
---@field label_w integer   -- widest of the four Need_Bar labels in the language in use
---@field battery_w integer -- width of the Battery_Cell text, 0 when there is no battery
---@field symbol_w integer  -- widest Pose_Symbol
---@field mark_w integer    -- width of the Care_Marker "!"

---@class StripInput
---@field screen_w integer
---@field screen_h integer
---@field position "top"|"bottom"
---@field height_percent integer      -- 5..15
---@field battery { level:integer, symbol:string, time:string|nil }|nil
---@field pet table|nil               -- result of RiPet.read
---@field metrics StripMetrics
---@field labels { fullness:string, happiness:string, energy:string, hygiene:string }

---@class StripModel
---@field rect { x:integer, y:integer, w:integer, h:integer }
---@field border { y:integer, h:integer }          -- edge facing the image
---@field battery_text string|nil                  -- "<symbol> <level>%" or "<symbol> <level>% <time>"
---@field battery_rect table|nil
---@field pet table|nil   -- { bars, label_w, bar_w, sprite = {scale,x,y,w,h}|nil, icon = {...}|nil, pose_symbol, symbol_rect|nil, care_rect|nil }
---@field pet_reason string|nil                    -- why the pet was dropped, for the log

function RiStrip.fullHeight(screen_h, percent) end            -- floor(screen_h * percent / 100)
function RiStrip.minBatteryHeight(text_h) end                  -- text_h + 2 * PADDING + BORDER
function RiStrip.minPetHeight(text_h) end                      -- 2 * text_h + 3 * PADDING + BORDER
function RiStrip.stripHeight(screen_h, percent, with_pet, text_h) end
function RiStrip.fillWidth(value, bar_w) end                   -- floor(value * bar_w / 100)
function RiStrip.spriteScale(strip_h, sprite_w, sprite_h, screen_w) end
function RiStrip.layout(input) end                             -- returns StripModel or nil, reason
function RiStrip.paintCommands(sprite, scale, x, y) end        -- list of { x, y, w, h, gray } in screen pixels
```

`stripHeight`: with a pet it is `fullHeight`; without a pet it is `max(floor(fullHeight / 2), minBatteryHeight(text_h))` (Requirements 2.4, 2.5).

`spriteScale` returns the largest integer `s` with `s * sprite_h <= strip_h - 2 * PADDING` and `s * sprite_w <= floor(screen_w * 25 / 100)`, or 0 when none is 1 or more (Requirements 5.2, 5.4).

`paintCommands` turns each sprite block into one rectangle: `x + block.x * scale`, `y + block.y * scale`, width `block.w * scale`, height `scale`, and `gray = block.color`. The shell only has to fill each rectangle.

Constants: `PADDING = 4` px, `BORDER = 2` px, `MAX_SPRITE_WIDTH_PERCENT = 25`, `MIN_BAR_W = 20` px.

Rules inside `layout`:
- `rect.w = screen_w`. `rect.y = 0` for `top`, `screen_h - rect.h` for `bottom`. The border sits on the bottom of a top strip and on the top of a bottom strip.
- If there is neither a battery nor a usable pet, `layout` returns nil and `"nothing to show"` (Requirement 1.8).
- The pet is tried first. It is dropped (with `pet_reason`) when `fullHeight < minPetHeight(text_h)` (Requirement 2.8) or when the bars do not fit (below). Then the strip is rebuilt as battery only.
- Battery text is `"<symbol> <level>%"`, plus `" <time>"` when `battery.time` is set.
- The Battery_Cell sits against the right padding in a pet strip and is centered horizontally in a battery-only strip, vertically centered in both.
- Pet strip, left to right: the left area, the bars, the Battery_Cell.
  - The left area starts at `PADDING`. It holds the sprite, or the Pose_Symbol (`symbol_w` wide) when there is no usable sprite. When `pet.needs_care` is true, the Care_Marker takes `PADDING + mark_w` more, placed to the right of the sprite or symbol and vertically centered.
  - The bars area goes from the end of the left area plus `PADDING` to the start of the Battery_Cell minus `PADDING` (or to the right padding when there is no battery).
  - The area is split into two equal columns, each with the label column `label_w`, a gap of `PADDING` and the bar: `bar_w = column_w - label_w - PADDING`. Two rows split the strip height inside the padding.
  - If `bar_w < MIN_BAR_W` with the sprite, the layout retries with the Pose_Symbol. If it is still below, the pet is dropped with the reason "no room for the bars" (Requirement 4.9).
  - Bars are listed in the fixed order fullness, happiness, energy, hygiene. `fill_w = fillWidth(value, bar_w)`.
- The sprite rect is vertically centered and starts at `PADDING` from the left edge. The icon, when present, has its top and right edges on those of the sprite rect, at the same scale (Requirement 5.7).
- No two rectangles of the model (sprite, symbol, care mark, bars, battery) overlap, and all lie inside the strip rect.

### `ri_strip_widget.lua` (shell)

Builds KOReader widgets from the model. It follows the same dependency-injection style as `ri_screensaver`.

```lua
-- deps = {
--   settings, strip (ri_strip), pet (ri_pet), translate,
--   battery   function() -> { level, symbol }|nil   -- Device power manager
--   pet_share function() -> table|nil               -- require("pluginshare").myfriendpet
--   clock     function() -> "HH:MM"                 -- os.date("%H:%M")
--   screen    { getWidth, getHeight },              -- current size and rotation
--   widgets   { OverlapGroup, FrameContainer, TextWidget, Widget, ... }   -- lazy defaults
--   blitbuffer, face,
--   log       function(msg)
-- }
function Widget.new(deps) end
---@return table|nil widget, string|nil reason
function Widget:build() end
```

- `build` reads the settings, the screen size, the battery (`pcall`) and, only when the Pet_Option is on, the Pet_Share through `ri_pet.read`. It measures the text with the strip font (`text_h`, `label_w`, `battery_w`, `symbol_w`, `mark_w`) and calls `ri_strip.layout`. It logs every reason with the prefix `RandomImage: strip:` and keeps drawing the battery alone when the pet is rejected (Requirements 6.3 to 6.7, 6.12, 6.13).
- It returns nil, "strip off" when the Strip_Option is off. It never touches the share in that case (Requirements 3.9, 6.1). It returns nil with the layout reason when there is nothing to show.
- The time text is added only when the Strip_Time_Option is on (Requirement 1.9).
- Battery data: `Device:hasBattery()`, `powerd:getCapacity()`, `powerd:isCharging()`, `powerd:isCharged()` and `powerd:getBatterySymbol(charged, charging, level)`, as MyFriend.PET does in its pet view. When the device has no battery, `battery` is nil (Requirement 1.5).
- A small `SpriteWidget` (extends `Widget`) paints one `fillRect` per paint command, with the gray from `Blitbuffer`. The spike (task 0) confirms the helper name and the gray quantization on the Kindle's 16 gray levels; the pure model does not depend on it.
- Each Need_Bar is a label `TextWidget` plus an outline rectangle and a filled rectangle of `fill_w` pixels. The Care_Marker is a `TextWidget` with `!`.
- The whole strip is a `FrameContainer` with a white background. The border line is a separate 2 px rectangle on the image-facing edge.
- Refresh: the composed widget is shown by the same call the plugin already uses for the image, and the swap in place asks for a full refresh, to limit ghosting from the previous image. The spike confirms this on the device.

### Changes to existing modules

- `ri_settings.lua`: new keys `randomimage_strip_enabled`, `randomimage_strip_pet`, `randomimage_strip_time`, `randomimage_strip_position`, `randomimage_strip_height`; getters with defaults; setters with validation (`setStripHeight` rejects values that are not whole numbers from 5 to 15).
- `ri_screensaver.lua`: new optional dependency `strip` (an object with `build()`). `_pickWidget` composes `OverlapGroup{ image, strip }` through a helper `_compose(image)`. `_swapInPlace` replaces the whole composed widget, so the strip is rebuilt on every swap (Requirement 1.6). Composition runs inside `pcall`; on failure the image alone is used.
- `ri_menu.lua`: five new items in `buildItems` (strip on/off, show pet on/off, show time on/off, position radio, height spin 5..15).
- `main.lua`: creates the strip widget with the real battery and `pluginshare` readers and passes it to `Screensaver.new`.
- `l10n/templates/koreader.pot` and `l10n/pt_BR/koreader.po`: new strings.
- READMEs, `docs/manual-tests.md` and `.kiro/steering/structure.md`: new section and module list.
- New headers carry the `Credit:` paragraph rule only if an idea is borrowed. The strip does not borrow from WeatherLockscreen. The Pet_Share contract and the gray palette follow MyFriend.PET by the same author; the code is original.

## Data Models

Settings (store `G_reader_settings`):

| Key | Type | Default | Valid values |
| --- | --- | --- | --- |
| `randomimage_strip_enabled` | boolean | `true` | true, false |
| `randomimage_strip_pet` | boolean | `false` | true, false |
| `randomimage_strip_time` | boolean | `false` | true, false |
| `randomimage_strip_position` | string | `"bottom"` | `"top"`, `"bottom"` |
| `randomimage_strip_height` | integer | `9` | whole number 5..15 |

Pet_Status fields used (all others ignored):

```lua
{
  version = 1,
  needs = { fullness = 0..100, happiness = 0..100, energy = 0..100, hygiene = 0..100 },
  pose = "sleeping" | "sad" | "happy" | "normal",
  sleeping = boolean,
  needs_care = boolean,   -- anything else counts as false
  departed = boolean,     -- true means "no pet"
  sprite = { w, h, blocks = { { x, y, w, color }, ... },
             icon = { w, h, blocks = { ... } } | nil } | nil,
}
```

Pose_Symbol table: `sleeping` = `z`, `sad` = `:(`, `happy` = `:)`, `normal` = `:|`.

New Plugin_Text strings: "Status strip", "Show battery strip", "Show pet in the strip", "Show time of reading", "Strip position", "Top", "Bottom", "Strip height (%)", "Food", "Mood", "Energy", "Bath". pt-BR: "Barra de status", "Mostrar barra de bateria", "Mostrar o pet na barra", "Mostrar hora da leitura", "Posição da barra", "Topo", "Rodapé", "Altura da barra (%)", "Fome", "Humor", "Energia", "Banho". The final menu wording is set during implementation, but every msgid must exist in both files.

## Error Handling

| Situation | Behavior | Requirement |
| --- | --- | --- |
| Strip option off | No strip, share not read | 3.9, 6.1 |
| Device has no battery | Battery_Cell omitted; strip may still show the pet | 1.5 |
| No battery and no usable pet | No strip | 1.8 |
| Battery read raises | Log; Battery_Cell omitted | 6.10 |
| `pluginshare.myfriendpet` missing, `getStatus` not a function, or returns nil | Log the cause, battery only | 6.3 |
| `getStatus` raises | Log, battery only | 6.5 |
| `version` of the share or status is not 1 | Log, battery only | 6.4 |
| A need is missing or invalid | Log, battery only | 6.6 |
| `departed` is true | Log, battery only | 6.12 |
| `needs_care` is not a boolean | Treated as false | 6.14 |
| Strip height too small for two text lines | Log, battery only | 2.8 |
| Bars narrower than 20 px (after trying the Pose_Symbol) | Log, battery only | 4.9 |
| Sprite malformed | Log, Pose_Symbol instead of sprite | 5.5, 6.7 |
| Sprite does not fit any scale of 1 or more | Pose_Symbol instead of sprite | 5.4 |
| Icon larger than the sprite | Sprite without icon | 5.8 |
| Unknown pose | `:|` symbol | 5.6 |
| Widget building raises | Log, image without strip, cycle continues to suspend | 6.10 |

A log line is one English sentence that starts with `RandomImage: strip:` so it can be found in the KOReader log (Requirement 6.13). No error reaches the wake cycle. Nothing in this feature opens a network connection (Requirement 6.11).

## Testing Strategy

- **Property tests** (busted, helper `spec/helpers/gen.lua`, at least 100 iterations, seed printed on failure) for the pure modules `ri_pet`, `ri_strip` and `ri_settings`. Each test is tagged `Feature: status-strip, Property N` and `**Validates: Requirements X.Y**`. Generators cover portrait and landscape screens.
- **Example tests with mocks** for `ri_strip_widget`, `ri_screensaver` composition and swap, `ri_menu` items, share spy (no read when off, one call when on), log messages and the `RandomImage: strip:` prefix for each failure case, a pt-BR label wider than the English one (the label column follows the widest), no-network scan, and the pt-BR coverage of new strings.
- **KOReader emulator** to check layout, fonts, the gray helper, the border and the refresh. No RTC or suspend is available there.
- **Manual tests on the Kindle** (added to `docs/manual-tests.md`): battery only; battery with time; pet on with a normal monster; pet on with a PNG-only monster (no sprite); pet needing care (marker); departed pet; MyFriend.PET disabled; position top and bottom; heights 5 and 15 (battery only, and pet dropped at 5 if it does not fit); landscape; low and charging battery symbols; ghosting after a swap in place; a wake cycle with the strip on, checking that the device still sleeps.

## Correctness Properties

A property is a statement that holds for every valid input. The properties below are for the pure modules.

### Property 1: Battery text shows the whole percent

*For any* battery level from 0 to 100, any symbol string and any optional time string, the Battery_Cell text contains the level as a whole number followed by `%`, and contains the time exactly when one is given.

**Validates: Requirements 1.3, 1.9**

### Property 2: Strip geometry

*For any* screen size of at least 200 px in each side, any percent from 5 to 15, any position and any text height from 8 to 40 px, the strip rectangle spans the full screen width and lies entirely inside the screen. Its height is `floor(screen_h * percent / 100)` when a Pet_Cell is in the model, and `max(floor(full / 2), text_h + 8 + 2)` otherwise. It sits at `y = 0` for `top` and at `y = screen_h - height` for `bottom`. When `full` is below `2 * text_h + 12 + 2`, the model never holds a Pet_Cell. When there is neither battery nor usable pet, `layout` returns nil and a reason.

**Validates: Requirements 1.8, 2.1, 2.2, 2.3, 2.4, 2.5, 2.7, 2.8**

### Property 3: Settings round trip and defaults

*For any* valid value of the Strip_Option, Pet_Option, Strip_Time_Option, Strip_Position and Strip_Height, storing it and reading it back gives the same value. *For any* empty store, the getters return `true`, `false`, `false`, `"bottom"` and `9`.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.10**

### Property 4: Invalid settings never take effect

*For any* stored value that is not valid for its setting (wrong type, out of range, non-integer, unknown position), the getter returns the default. *For any* height that is not a whole number from 5 to 15, `setStripHeight` returns false and the stored height is unchanged.

**Validates: Requirements 3.5, 3.6**

### Property 5: Need bars follow the contract order and the layout is deterministic

*For any* valid pet and metrics where a Pet_Cell is shown, the layout holds exactly four bars, in the order fullness, happiness, energy, hygiene, in two rows of two, each carrying the received value, all with the same `bar_w` of at least 20 and all with the same label column width. Changing only `sleeping` from false to true gives the same layout. The same input always gives the same model.

**Validates: Requirements 4.1, 4.2, 4.7, 4.8, 4.9**

### Property 6: Bar fill width

*For any* value from 0 to 100 and any bar width of at least 1, the filled width equals `floor(value * bar_w / 100)`, lies between 0 and the bar width, is 0 when the value is 0, equals the bar width when the value is 100, and never decreases as the value grows.

**Validates: Requirements 4.3, 4.4, 4.5**

### Property 7: Sprite scale and fit

*For any* strip height, sprite size up to 64 by 64 and screen width, the scale is the largest integer `s` with `s * sprite.h <= strip_h - 8` and `s * sprite.w <= floor(screen_w * 25 / 100)`, or 0 when no integer of 1 or more qualifies. The sprite is drawn only when the scale is at least 1, and only when the bars still fit beside it (otherwise the Pose_Symbol is used). When it is drawn, its rectangle lies inside the strip, is vertically centered, and starts at the left padding, and an icon that fits the sprite has its top and right edges on those of the sprite rectangle. When it is not drawn, the layout carries the Pose_Symbol.

**Validates: Requirements 5.1, 5.2, 5.4, 5.5, 5.7**

### Property 8: Gray tone is preserved

*For any* block color from 0 to 255, the paint command for the block carries the same gray tone, and every paint command stays inside the sprite rectangle.

**Validates: Requirements 5.3**

### Property 9: Pose symbol

*For any* pose string, the Pose_Symbol is `z`, `:(`, `:)` or `:|` for `sleeping`, `sad`, `happy` and `normal`, and `:|` for every other value, including non-string values.

**Validates: Requirements 5.6**

### Property 10: Invalid status degrades without raising

*For any* status whose version is not 1, or whose `departed` is true, or in which a need is missing, not a whole number or outside 0 to 100, `ri_pet.normalize` returns nil and a reason, and never raises. *For any* valid status whose sprite is corrupted (bad size, bad blocks), it returns the pet with the same needs and no sprite. *For any* valid status whose icon is larger than the sprite or corrupted, it returns the pet with the sprite and no icon. *For any* `needs_care` value, the normalized field is `true` only when the input is exactly `true`.

**Validates: Requirements 5.8, 6.4, 6.6, 6.7, 6.12, 6.14**

### Property 11: Normalization is read-only and ignores extra fields

*For any* valid status, a deep copy taken before `ri_pet.normalize` equals the status after it. Adding any extra fields to the status, at the top level or inside `needs` and `sprite`, does not change the normalized pet.

**Validates: Requirements 6.8, 6.9**

### Property 12: No overlap and everything inside the strip

*For any* valid input that produces a model, every rectangle of the model (sprite or Pose_Symbol, Care_Marker, each bar with its label, Battery_Cell) lies inside the strip rectangle, and no two of them intersect. The Care_Marker is present exactly when the pet has `needs_care` and a Pet_Cell is shown.

**Validates: Requirements 1.2, 4.1, 4.10, 5.1**
