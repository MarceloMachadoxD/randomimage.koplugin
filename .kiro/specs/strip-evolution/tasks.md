# Implementation Plan

## Overview

The feature extends the status strip of RandomImage (spec `status-strip`, released in 1.0.0). Pure logic comes first and is tested on a PC with busted: the setting, the evolution validation in `ri_pet`, and the hint text and layout in `ri_strip`. The shell follows (`ri_strip_widget` and the menu), then translations, documentation and a check on the Kindle. Property tests use `spec/helpers/gen.lua`, run at least 100 iterations and print the seed on failure. Each carries the tags `Feature: strip-evolution, Property N` and `**Validates: Requirements X.Y**`.

MyFriend.PET already publishes the `evolution` field (contract version 1). No change is needed in that plugin. Without a hint, the layout is the one of `status-strip`, so its existing tests keep passing, with only the test helper and the overlap check extended.

## Tasks

- [x] 1. Evolution setting
  - [x] 1.1 Add `strip_evolution` to `ri_settings.lua`
    - Key `randomimage_strip_evolution`, default `"ready"`, getter `getStripEvolution` and setter `setStripEvolution` that accepts only `"off"`, `"ready"` and `"progress"` and returns false and keeps the previous value otherwise; add LuaLS annotations
    - _Requirements: 2.1, 2.2, 2.3_
  - [x] 1.2 Write property test for the evolution setting
    - **Property 3: Evolution setting**
    - **Validates: Requirements 2.1, 2.2, 2.3**

- [x] 2. Evolution validation in `ri_pet`
  - [x] 2.1 Copy and validate `evolution` in `ri_pet.lua`
    - `normalize` copies `{ kind, ready, progress }` when `kind` is `evolve` or `new_monster`, `ready` is a boolean and `progress` is a whole number from 0 to 100; it ignores `remaining`, `unit` and unknown fields
    - A nil `evolution` gives no field and no reason; any other invalid value gives `pet.evolution = nil` and a fourth return value with an English reason, and leaves needs, pose and sprite untouched
    - Update the LuaLS annotations of `normalize` and `read`
    - _Requirements: 4.1, 4.2, 4.3, 4.4_
  - [x] 2.2 Write property test for invalid evolution handling
    - **Property 4: Invalid evolution costs only the evolution**
    - **Validates: Requirements 4.1, 4.2, 4.3, 4.4**
  - [x] 2.3 Write example tests for the evolution reasons
    - A nil `evolution` (no reason), a non-table value, a wrong `kind`, a non-boolean `ready` and `progress` of 101, -1 and 50.5; check that each reason is an English sentence and that the pet keeps its needs and sprite
    - _Requirements: 1.7, 4.1, 4.2_

- [x] 3. Hint text and layout in `ri_strip`
  - [x] 3.1 Add `hintText` to `ri_strip.lua`
    - Implement the rules of the design for the three modes (the ready text is the word followed by `!`); no KOReader requires; add LuaLS annotations
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7_
  - [x] 3.2 Write property test for the hint text
    - **Property 1: Hint text**
    - **Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7**
  - [x] 3.3 Place the hint in `Strip.layout` with the fallback order
    - Read `evolution_mode`, `words` and `metrics.hint_w` from the input (a missing mode counts as `off`, a missing width as 0); run the attempts in the order of the design; leave a gap of 8 px between the Care_Marker and the hint; set `model.pet.hint` and `model.hint_reason`
    - Extend `spec/helpers/strip_gen.lua` with an optional valid `evolution`, a random mode, the words and `hint_w`; add the hint rectangle to the no-overlap check of `spec/ri_strip_spec.lua`
    - _Requirements: 1.8, 1.9, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8_
  - [x] 3.4 Write property test for the hint layout and fallback
    - **Property 2: Hint layout and fallback**
    - **Validates: Requirements 1.9, 3.1, 3.4, 3.5, 3.6, 3.7**
  - [x] 3.5 Write property test for the case with no hint
    - **Property 5: No hint, same strip as with the hint off**
    - **Validates: Requirements 3.3, 3.8**
  - [x] 3.6 Write example tests for `ri_strip.layout` with a hint
    - A 600x800 screen at 9 percent: `evolve` ready in `ready` mode ("Evo!" shown), not ready in `ready` mode (no hint, same rectangles as mode `off`), not ready in `progress` mode ("Evo 60%"), `new_monster` ready ("New!"), progress 100 with `ready` false in `progress` mode ("Evo 100%"), a pet that needs care and is ready (8 px between the `!` and "Evo!"), a narrow screen where the hint is dropped and the sprite kept (with `hint_reason`), and one where the symbol replaces the sprite after the hint was dropped
    - _Requirements: 1.1, 1.2, 1.3, 1.5, 3.5, 3.6_

- [x] 4. Checkpoint: pure modules
  - Ensure all tests pass with `busted`, ask the user if questions arise.

- [x] 5. Widget builder and menu
  - [x] 5.1 Update `ri_strip_widget.lua`
    - Read the mode from the settings, build `words` with `translate` ("Evo", "New"), measure the width of the text `hintText` returns as `hint_w` (0 when nil), and pass `evolution_mode`, `words` and `hint_w` to the layout
    - Take the fourth value of `d.pet.read` in `Builder:_pet` and log it as `RandomImage: strip: pet evolution rejected: <reason>`, only when the mode is not `off`; log `hint_reason` as `RandomImage: strip: evolution hint dropped: <reason>`; draw the hint text like the Care_Marker
    - _Requirements: 1.1, 1.5, 2.6, 3.2, 4.1, 4.5_
  - [x] 5.2 Write example tests for the widget
    - No log when `evolution` is nil; one log line with the prefix when it is invalid, and the Need_Bars still drawn; `hint_w` is the measured width of the text shown and 0 when no text is shown; the dropped-hint log line; with the mode `off`, an invalid `evolution` logs nothing
    - _Requirements: 1.7, 2.6, 3.2, 3.5, 4.1, 4.2, 4.5_
  - [x] 5.3 Add the "Evolution hint" radio to `ri_menu.lua`
    - Inside the "Status strip" submenu: three radio items "Off", "Only when ready" and "With progress" bound to the setting; no scheduler refresh
    - _Requirements: 2.4, 2.5_
  - [x] 5.4 Write example tests for the menu
    - The submenu holds the three items, selecting one stores the value and moves the check mark, and no scheduler refresh happens
    - _Requirements: 2.4, 2.5_

- [x] 6. Translations
  - [x] 6.1 Add the new strings to `l10n/templates/koreader.pot` and `l10n/pt_BR/koreader.po`
    - "Evo" ("Evo"), "New" ("Novo"), "Evolution hint" ("Dica de evolução"), "Off" ("Desligada"), "Only when ready" ("Só quando pronto"), "With progress" ("Com progresso")
    - _Requirements: 5.1, 5.2_
  - [x] 6.2 Extend the translation test
    - The generic test in `spec/ri_menu_strip_spec.lua` already checks that every msgid of the template has a pt-BR entry; add an assertion that the six new strings are in both files with the translations above
    - _Requirements: 5.1_

- [x] 7. Documentation
  - [x] 7.1 Update `README.md` and `README.pt-BR.md`
    - Describe the Evolution_Hint, its three modes and the words "Evo" and "New"; say that the text appears only when the pet is ready by default, and that it is the first thing dropped when the strip is narrow
    - _Requirements: 6.1_
  - [x] 7.2 Update `docs/manual-tests.md`
    - Add the Kindle checks: each mode with a pet in progress, a pet ready to evolve ("Evo!"), a pet in the last form ("New!"), a pet that needs care and is ready to evolve, Portuguese texts, landscape, and a narrow case
    - _Requirements: 6.2_

- [x] 8. Check on the Kindle
  - [x] 8.1 Run the new manual checks on the device
    - Confirm that the hint fits beside the drawing and the `!` with the font in use, that "Evo!" and the care `!` do not read as one message when shown together, that "Evo 100%" does not touch the bars, and that the bars widen when the hint disappears without looking wrong
    - _Requirements: 1.1, 1.3, 3.1, 3.2_

- [x] 9. Final checkpoint
  - Ensure all tests pass with `busted`, ask the user if questions arise.

## Notes

- Tasks marked `*` are optional property tests, linked one to one with the properties of the design.
- Commits follow the project rules (`module: imperative summary`, one logical change each, `busted` passing). Task 3.3 and its test updates go in one commit.
- Cite the spec folder `.kiro/specs/strip-evolution` when a commit body mentions a requirement.
- The next release after this feature is a minor version (1.1.0).

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "2.1", "6.1"] },
    { "id": 1, "tasks": ["1.2", "2.2", "2.3", "3.1", "6.2"] },
    { "id": 2, "tasks": ["3.2", "3.3"] },
    { "id": 3, "tasks": ["3.4", "3.5", "3.6"] },
    { "id": 4, "tasks": ["4"] },
    { "id": 5, "tasks": ["5.1", "5.3"] },
    { "id": 6, "tasks": ["5.2", "5.4", "7.1", "7.2"] },
    { "id": 7, "tasks": ["8.1"] },
    { "id": 8, "tasks": ["9"] }
  ]
}
```
