# Design Document

## Overview

Two defects in how RandomImage appears in KOReader's menus are fixed, plus one cleanup:

1. The Wallpaper radio item is injected on every load of `screensaver_menu.lua`, not only the first.
2. The Tools menu entry is registered in KOReader's menu order, before the divider that precedes "More tools".
3. The obsolete `name` field is removed from `_meta.lua`.

The menu logic stays in `ri_menu.lua`, which already takes its KOReader dependencies by injection. The order helper is a pure function on a table, so busted can test it on a PC. `main.lua` only gets one guarded call.

## Glossary

- **Bug_Condition (C)**: The input state that triggers a defect (see Bug Details).
- **Property (P)**: The expected behavior for inputs where C holds.
- **Preservation**: Behavior for inputs where C does not hold, which must not change.
- **Wallpaper list**: The first `sub_item_table` that holds radio items inside the table returned by `screensaver_menu.lua`.
- **Menu order table**: The table returned by `ui/elements/reader_menu_order` or `ui/elements/filemanager_menu_order`. Its `tools` list names the items of the Tools tab, with dividers written as strings of dashes.
- **Tools divider**: The divider string immediately before `"more_tools"` in the `tools` list.

## Bug Details

### Bug Condition

```
FUNCTION isBugCondition(input)
  RETURN (input.kind = "menu_load" AND input.loadIndex >= 2)
      OR (input.kind = "tools_menu" AND NOT inOrderTable("randomimage"))
      OR (input.kind = "meta" AND hasField(input.meta, "name"))
END FUNCTION
```

### Examples

- The user opens Sleep screen > Wallpaper in a book, goes back to the library and opens it again. The second `screensaver_menu.lua` load is not patched. Expected: the item is there both times.
- The Tools menu lists "Random image" after "More tools". Expected: it appears with the other tools, before the divider.
- KOReader logs `randomimage name in _meta.lua, is deprecated and will be ignored`. Expected: no such warning.

## Expected Behavior

See Requirements 2.1 to 2.9 in `bugfix.md`. Unchanged behavior is listed in 3.1 to 3.7.

## Hypothesized Root Cause

1. `patchWallpaperMenu` restores the original `dofile` and clears `self.dofile_original` inside the wrapper, right after the first matching load. KOReader runs `screensaver_menu.lua` again for each new reader or file manager menu, so later loads bypass the patch. The wrapper also returns only its first result.
2. The entry has `sorting_hint = "tools"` but no id in the order table. `MenuSorter` appends such orphans to the hinted menu in alphabetical order, after "More tools" (it uses `FFIUtil.orderedPairs`).
3. `_meta.lua` still carries a field that `PluginLoader` now ignores and warns about.

## Fix Implementation

### 1. Permanent dofile wrapper (`ri_menu.lua`)

`Menu:patchWallpaperMenu()` keeps its contract: it returns `true` the first time and `false` afterwards, guarded by `self.dofile_original`. The wrapper is no longer removed.

```lua
local function pack(...) return { n = select("#", ...), ... } end
local unpack = table.unpack or unpack

dofile = function(path, ...)
    local results = pack(original(path, ...))
    if type(path) == "string" and path:match("screensaver_menu%.lua$") then
        local ok, err = pcall(this.injectWallpaperItem, this, results[1])
        if not ok then this:_log("RandomImage: wallpaper menu patch failed: " .. tostring(err)) end
    end
    return unpack(results, 1, results.n)
end
```

Decisions:

- `pack` is a local helper instead of `table.pack`, because KOReader's LuaJIT may lack `table.pack` and busted may run on a different Lua. `table.unpack or unpack` covers Lua 5.1 to 5.4.
- `injectWallpaperItem` becomes idempotent per table. Our item carries `randomimage_item = true`. If the Wallpaper list already holds one, the function returns without changes, so a table that KOReader ever reuses does not get a second item or a double-wrapped sibling.
- The wrapper stays installed for the life of the process. Cost: one string match per `dofile` call.

Alternative rejected: re-arm the wrapper on every menu build. KOReader exposes no hook for that, and the permanent wrapper is simpler.

### 2. Menu order registration (`ri_menu.lua`, `main.lua`)

New pure function:

```lua
---@param order table  a menu order table (modified in place)
---@param id string
---@return boolean changed
function Menu.insertInOrder(order, id)
```

Rules:

1. If `order.tools` is not a list, return `false`.
2. If `id` is already in the list, return `false`.
3. Find `"more_tools"`. If it is missing, return `false`.
4. If the entry before it is a divider (a string matching `^%-+$`), insert `id` at the divider's index. Otherwise return `false`, so an unexpected layout keeps today's behavior.

`main.lua` calls it once, inside `if not shared`, for both order modules, each under `guard` so a failed `require` or an unexpected shape only logs. The order modules are singletons, so the change holds for every menu build in the process. Plugin `init` runs before the first menu build, which still needs confirmation on the emulator.

`sorting_hint = "tools"` stays as the fallback: if the insertion is skipped, the entry still appears at the end as it does today. When the id is in the order table, `MenuSorter` places it by the order and the hint is not used.

### 3. `_meta.lua`

Remove `name = "randomimage"`. `RandomImage` in `main.lua` keeps its own `name` class field, which `WidgetContainer` uses and `PluginLoader` does not read from `_meta.lua`.

### 4. Wallpaper item position (`ri_menu.lua`)

KOReader's Wallpaper list starts with a run of radio items ("Show book cover", ..., "Leave screen as-is"). The last radio item carries `separator = true`, then non-radio entries follow ("Custom cover images", border settings). Appending put our item after those entries, on page 2 of the menu. `injectWallpaperItem` now inserts the item at index `last + 1`, where `last` is the end of the leading run of radio items, and moves `separator` from that radio item to the new one, so the divider stays under the whole group. With MyFriendPet loaded first, its radio item is part of the run and ours lands right after it. If the list has no leading radio run, the item is appended as before.
### Documentation

Update the `ri_menu.lua` header and function comments (state why the wrapper stays and why the order table is edited), `.kiro/steering/reference.md` (Screensaver menu patch), `docs/ARCHITECTURE.pt-BR.md`, and the references to the one-shot wrapper in `.kiro/specs/random-image-wake`. Comments in `ri_menu.lua` keep the `Credit:` paragraph: the idea of wrapping `dofile` still comes from WeatherLockscreen, and the permanent wrapper and the order edit are original.

## Correctness Properties

### Property 1: Item injected on every load

_For any_ number of loads N >= 1 of `screensaver_menu.lua` through the wrapped `dofile`, each returning a fresh menu with a Wallpaper list of any size, every returned menu SHALL hold exactly one `randomimage` radio item, and each original radio sibling SHALL refresh the scheduler once when selected.

**Validates: Requirements 2.1, 2.2**

### Property 2: Wrapper installs once

_For any_ number k >= 1 of calls to `patchWallpaperMenu`, the first SHALL return `true`, the others `false`, and one call of `dofile` SHALL invoke the original exactly once.

**Validates: Requirements 2.3**

### Property 3: All return values are forwarded

_For any_ original `dofile` returning a random number of values (including nils and zero), the wrapped `dofile` SHALL return the same values with the same count, for matching and non-matching paths.

**Validates: Requirements 2.4, 3.1**

### Property 4: Other paths and menus are untouched

_For any_ path that does not end in `screensaver_menu.lua` (including non-strings), and _for any_ menu without a radio list, the returned values SHALL be deeply equal to what the original returned.

**Validates: Requirements 3.1, 3.2, 3.5**

### Property 5: Menu order placement

_For any_ `tools` list that contains a divider immediately before `"more_tools"`, `insertInOrder` SHALL return `true`, place `id` at the divider's former index, and keep every other entry in its original relative order. A second call SHALL return `false` and leave the list unchanged. _For any_ order table without a `tools` list, without `"more_tools"`, or with no divider before it, the table SHALL stay unchanged and the function SHALL return `false`.

**Validates: Requirements 2.7, 2.9, 3.6**

### Property 6: Wallpaper item position

_For any_ Wallpaper list with a leading run of radio items (possibly including another plugin's item) followed by any other entries, injection SHALL place the item right after the last radio item of the run, move the `separator` of that radio item to the new item, and keep every other entry in its original relative order. _For any_ list with no leading radio run, the item SHALL be appended.

**Validates: Requirements 2.8, 3.7**
## Testing Strategy

New file `spec/ri_menu_patch_spec.lua`, using the seeded generator in `spec/gen_spec.lua`, at least 100 iterations per property, with the seed printed on failure. Each property is tagged `Feature: menu-patch-persist, Property N` and `**Validates: Requirements X.Y**`.

- Properties 1 to 4 replace the global `dofile` with a fake in a `before_each` and restore it in `after_each`. The fake returns generated menus.
- Example tests:
  - Three loads in a row, with the real `Menu.new` and a mock scheduler (Requirement 2.1, the regression test).
  - A raising injection is logged and the original values still return (2.5).
  - `_meta.lua` has no `name`, and keeps `fullname`, `description` and `version` (2.6).
  - `insertInOrder` on copies of the real reader and file manager `tools` lists puts the id after `qrclipboard` (1.5, 2.7).
  - The item callback still saves `screensaver_type`, asks for a folder and refreshes (3.3). Covered by the existing menu specs, which must keep passing.
- Manual on the Kindle: open Wallpaper in a book, return to the library and reopen it; open the Tools menu in both places and check the position; confirm the `_meta.lua` warning is gone from `crash.log`.
