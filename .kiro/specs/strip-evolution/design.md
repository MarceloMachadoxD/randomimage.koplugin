# Design Document

## Overview

This feature adds an Evolution_Hint to the Pet_Cell of the Status_Strip (spec `status-strip`). The hint is a short text that tells the user the pet is ready to change: "Evo!" for an evolution, "New!" for a new monster. In an optional mode it also shows the progress before it is ready, for example "Evo 60%". It comes from the optional `evolution` field of the MyFriend.PET contract version 1: `ready`, `kind` and `progress`. MyFriend.PET is not changed.

The strip keeps its height and its two Need_Bar columns. The hint sits in the left area, to the right of the drawing and of the Care_Marker, and takes width from the bars only while it is shown.

Key decisions:

1. **Text, not bar or icon.** A word reads at once, follows the style of the "Food" and "Mood" labels, does not depend on glyphs of the font and can be translated.
2. **A setting with three values.** `off`, `ready` (default) and `progress`. The default answers the question the user has when looking at the sleep screen: should I open the pet now?
3. **Left area, beside the Care_Marker.** The Need_Bars keep their two columns. No third column.
4. **Width of the text shown, only while shown.** The width taken for the hint is the measured width of the text actually shown. When nothing is shown (not ready in `ready` mode, no evolution data, `off`), the layout is exactly the one of `status-strip`. The bars therefore widen when the hint disappears, which happens only when the pet's state changes. In `progress` mode the width can change by a few pixels between wake-ups, because the percent has one to three digits.
5. **`!` means act.** The ready text ends with `!` ("Evo!"), so it differs from the progress text ("Evo 60%") and reads as something to do. It sits at least 8 px away from the Care_Marker, so the two do not read as one message.
6. **The hint is the first thing dropped.** If the bars would be narrower than 20 px, the hint goes before the sprite does, and the cause is logged.
7. **The text follows `ready`.** The progress can be 100 while `ready` is false (Care Mode, family without a form for poor care). In `progress` mode the text then reads "Evo 100%". In `ready` mode nothing is shown.
8. **Evolution errors cost only the hint.** A bad `evolution` value is dropped alone, like a bad sprite in `status-strip`.

## Architecture

The module split of `status-strip` does not change.

```mermaid
flowchart TD
    SET[ri_settings.lua<br/>strip_evolution] --> WID
    PET[ri_pet.lua<br/>validate Pet_Status + evolution] --> STRIP[ri_strip.lua<br/>hint text and layout]
    STRIP --> WID[ri_strip_widget.lua<br/>labels, metrics, painting]
    MENU[ri_menu.lua<br/>Evolution hint radio] --> SET
    WID --> PS[(pluginshare.myfriendpet)]
```

Data flow for one draw: `ri_pet.read` returns the pet with an `evolution` table or nil, plus reasons for rejected parts. `ri_strip_widget` logs each reason, measures the hint text and calls `ri_strip.layout` with the Evolution_Option. The model carries the hint text and its rectangle. The painter draws the text.

## Components and Interfaces

### `ri_settings.lua` (pure)

```lua
Settings.DEFAULTS.strip_evolution = "ready"
Settings.KEYS.strip_evolution = "randomimage_strip_evolution"

---@return "off"|"ready"|"progress"
function Settings:getStripEvolution() end
---@param mode "off"|"ready"|"progress"
---@return boolean stored   -- false and unchanged for any other value
function Settings:setStripEvolution(mode) end
```

The getter returns the default when the stored value is missing or not one of the three strings (Requirements 2.1, 2.2, 2.3).

### `ri_pet.lua` (pure)

`normalize` copies one more optional field.

```lua
---@return table|nil pet       { needs, pose, sleeping, needs_care, sprite|nil, evolution|nil }
---@return string|nil reason          when pet is nil
---@return string|nil sprite_reason   only the sprite or icon was rejected
---@return string|nil evolution_reason  only the evolution was rejected
function Pet.normalize(status) end
```

Rules for `evolution`:
- `nil` in the status: no `evolution` in the pet and no reason (normal case: monster not loaded, or departed).
- A table with `kind` equal to `"evolve"` or `"new_monster"`, `ready` a boolean and `progress` a whole number from 0 to 100: copied as `{ kind, ready, progress }`. Other fields (`remaining`, `unit`, unknown ones) are not copied.
- Anything else: `pet.evolution = nil` and `evolution_reason` holds an English sentence. The rest of the pet is unaffected (Requirements 4.1, 4.2).
- The input is never modified (Requirement 4.3).

`read` already returns whatever `normalize` returns, so the fourth value reaches the caller.

### `ri_strip.lua` (pure)

New functions:

```lua
--- Text of the Evolution_Hint, or nil when nothing is to be shown.
---@param evolution table|nil   { kind, ready, progress }
---@param mode "off"|"ready"|"progress"
---@param words { evolve: string, new_monster: string }   translated "Evo" and "New"
---@return string|nil
function Strip.hintText(evolution, mode, words) end

```

`hintText` rules (Requirements 1.1 to 1.6):
- `off`, or no evolution: nil.
- `ready`: `word .. "!"` when `ready` is true, otherwise nil.
- `progress`: `word .. "!"` when `ready` is true, otherwise `word .. " " .. progress .. "%"`.
- The word is `words.evolve` for `evolve` and `words.new_monster` for `new_monster`.

Layout input and model:
- `input.evolution_mode` (`"off"` when absent), `input.words`, and `input.metrics.hint_w`, the measured width of the text `hintText` returns (0 when it returns nil).
- `model.pet.hint = { text = string, rect = { x, y, w, h } }`, present only when the hint is shown.
- `model.hint_reason`: set when the hint was wanted but dropped for lack of width.

Layout changes in `buildPet`. The attempts run in this order, and the first one whose `bar_w >= MIN_BAR_W` wins:
1. sprite with hint, only when the sprite scale is at least 1 and a hint text exists;
2. sprite without hint, only when the sprite scale is at least 1;
3. Pose_Symbol with hint, only when there is no usable sprite (scale 0 or no sprite) and a hint text exists;
4. Pose_Symbol without hint.

When the sprite is usable, attempt 3 is skipped and the Pose_Symbol is tried only without a hint: the hint is dropped before the sprite is (Requirement 3.5). If attempt 1 or 3 failed and a later one wins, `hint_reason = "no room for the evolution hint"`. If all fail, the pet is dropped as in `status-strip` (Requirement 3.6).

Positions: with a hint, `hint_x = left_end + PADDING`, plus another `PADDING` when the Care_Marker is shown (a gap of 8 px between the two), where `left_end` already includes the Care_Marker, and then `left_end = hint_x + hint_w`. The hint rectangle is `{ x = hint_x, y = centered, w = hint_w, h = text_h }`. The bars start at `left_end + PADDING` as before. Without a hint nothing changes.

### `ri_strip_widget.lua` (shell)

- Reads the Evolution_Option from the settings and builds `words` with `translate`: "Evo" and "New".
- Calls `Strip.hintText` and measures the text it returns as `hint_w`; 0 when it returns nil.
- Logs `evolution_reason` as `RandomImage: strip: pet evolution rejected: <reason>`, only when the mode is not `off`, and `hint_reason` as `RandomImage: strip: evolution hint dropped: <reason>`.
- The painter draws the hint text like the Care_Marker.

### `ri_menu.lua`

In the "Status strip" submenu, an item "Evolution hint" with three radio items "Off", "Only when ready" and "With progress". No scheduler refresh.

### Other changes

- `l10n/templates/koreader.pot` and `l10n/pt_BR/koreader.po`: "Evo" (pt-BR "Evo"), "New" ("Novo"), "Evolution hint" ("Dica de evolução"), "Off" ("Desligada"), "Only when ready" ("Só quando pronto") and "With progress" ("Com progresso").
- READMEs and `docs/manual-tests.md`: new section on the hint.

## Data Models

Settings:

| Key | Type | Default | Valid values |
| --- | --- | --- | --- |
| `randomimage_strip_evolution` | string | `"ready"` | `"off"`, `"ready"`, `"progress"` |

Fields of the Pet_Status used by this feature, in addition to those of `status-strip`:

```lua
evolution = {
  ready = boolean,
  kind = "evolve" | "new_monster",
  progress = 0..100,
  -- remaining, unit and other fields are ignored
} | nil
```

## Error Handling

| Situation | Behavior | Requirement |
| --- | --- | --- |
| `evolution` is nil | No hint, no log | 1.7 |
| Mode `off` | No hint, and nothing is logged about the evolution | 1.6, 2.6 |
| Mode `ready` and `ready` false | No hint | 1.2 |
| `evolution` not a table, bad `kind`, `ready` not a boolean, `progress` not a whole number 0..100 | Log, no hint, rest of the Pet_Cell drawn | 4.1, 4.2 |
| Bars narrower than 20 px with the hint | Hint dropped, sprite kept, cause logged | 3.5 |
| Bars narrower than 20 px without the hint | Pose_Symbol, then battery only, cause logged | 3.6 |
| Unknown or extra fields in `evolution` | Ignored | 4.4 |
| Stored mode invalid | Default `ready` | 2.2 |

Every log line starts with `RandomImage: strip:` (Requirement 4.5). Nothing here reaches the wake cycle.

## Testing Strategy

- **Property tests** (busted, `spec/helpers/gen.lua`, at least 100 iterations, seed printed on failure) for `ri_settings`, `ri_pet` and `ri_strip`. Each is tagged `Feature: strip-evolution, Property N` and `**Validates: Requirements X.Y**`. The generators in `spec/helpers/strip_gen.lua` gain an optional `evolution`, the mode, the words and `hint_w`.
- **Example tests** for the widget (no log when `evolution` is nil, the log lines and their prefix, `hint_w` equal to the width of the text shown, reasons logged), the menu (three radio items, no scheduler refresh) and the translations.
- **Existing tests of `status-strip`** keep passing without a change of behavior, because without a hint the layout is the same. Only the generator helper and the overlap check are extended.
- **Manual tests on the Kindle**: each mode with a pet in progress, a pet ready to evolve, a pet in the last form ("New!"), Portuguese texts, landscape, and a narrow case where the hint is dropped.

## Correctness Properties

### Property 1: Hint text

*For any* evolution, mode and words, `hintText` returns nil for `off` and for a missing evolution; in `ready` mode it returns `word .. "!"` (the word is `words.evolve` for `evolve`, `words.new_monster` for `new_monster`) when `ready` is true and nil otherwise; in `progress` mode it returns `word .. "!"` when `ready` is true and `word .. " " .. progress .. "%"` otherwise.

**Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7**

### Property 2: Hint layout and fallback

*For any* screen size, position, metrics, pet and mode, when the Pet_Cell has a hint, its rectangle lies inside the strip, to the right of the sprite or symbol and of the Care_Marker, and overlaps no other rectangle of the model. The bars are at least 20 px wide. When a hint text exists but the model has none, `hint_reason` is set. When the sprite was usable and the symbol replaces it while a hint text exists, the model has no hint and has a `hint_reason`. When the Care_Marker and the hint are both shown, there are at least 8 px between them.

**Validates: Requirements 1.9, 3.1, 3.4, 3.5, 3.6, 3.7**

### Property 3: Evolution setting

*For any* of the three valid values, storing and reading it back gives the same value, and an empty store gives `ready`. *For any* stored or given value that is not one of the three, the getter returns `ready` and the setter returns false and keeps the previous value.

**Validates: Requirements 2.1, 2.2, 2.3**

### Property 4: Invalid evolution costs only the evolution

*For any* status with a valid pet and an `evolution` whose type, `kind`, `ready` or `progress` is invalid, `ri_pet.normalize` returns the pet with the same needs, pose and sprite, no `evolution`, and an evolution reason, and never raises. *For any* valid `evolution`, the copy holds only `kind`, `ready` and `progress` with the same values. A deep copy of the status taken before the call equals the status after it, and adding unknown fields to `evolution` does not change the result.

**Validates: Requirements 4.1, 4.2, 4.3, 4.4**

### Property 5: No hint, same strip as with the hint off

*For any* screen size, position, metrics, pet, evolution and mode, when the model has no hint, every rectangle and every other field of the model (except hint_reason) equals the model of the same input with the mode off. This covers the mode `ready` with `ready` false and a missing evolution.

**Validates: Requirements 3.3, 3.8**
