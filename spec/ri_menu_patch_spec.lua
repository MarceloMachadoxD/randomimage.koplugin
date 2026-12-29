-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Wallpaper menu patch (menu-patch-persist). This file holds the helpers
-- shared by the property and example tests added in the next tasks: a fake
-- dofile that returns generated menus, a mock scheduler and store, and hooks
-- that restore the global dofile after every test.
local Menu = require("ri_menu")
local Settings = require("ri_settings")
local Core = require("ri_core")
local Gen = require("gen")

local MENU_PATH = "frontend/ui/screensaver_menu.lua"

local H = {}

function H.memStore()
    local s = { data = {} }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    return s
end

-- Scheduler mock that counts refresh and cancel calls.
function H.mockScheduler()
    local s = { refreshes = 0, cancels = 0 }
    function s.refresh() s.refreshes = s.refreshes + 1 end
    function s.cancel() s.cancels = s.cancels + 1 end
    return s
end

-- Builds a Menu with a mock scheduler and an in-memory store. Returns the
-- menu, the scheduler mock, the settings store and the log lines.
function H.newMenu()
    local scheduler = H.mockScheduler()
    local store = H.memStore()
    local logs = {}
    local menu = Menu.new({
        settings = Settings.new(H.memStore()),
        core = Core,
        scheduler = scheduler,
        store = store,
        ui = { info = function() end },
        log = function(msg) logs[#logs + 1] = msg end,
    })
    return menu, scheduler, store, logs
end

-- Generates a menu shaped like screensaver_menu.lua: a few plain items, then
-- an item whose sub_item_table is the Wallpaper list of 1..6 radio siblings.
-- Each radio callback increments `calls[i]`. Returns the menu table, the
-- Wallpaper list and the call counters.
function H.genMenu(g)
    local calls = {}
    local list = {}
    local n = g:int(1, 6)
    for i = 1, n do
        calls[i] = 0
        list[i] = {
            text = "wallpaper " .. i .. " " .. g:string(0, 6),
            radio = true,
            callback = function() calls[i] = calls[i] + 1 end,
        }
    end
    local menu = {}
    for i = 1, g:int(0, 3) do menu[#menu + 1] = { text = "plain " .. i } end
    menu[#menu + 1] = { text = "Wallpaper", sub_item_table = list }
    for i = 1, g:int(0, 2) do menu[#menu + 1] = { text = "after " .. i } end
    return menu, list, calls
end

-- Installs a fake global dofile. `produce(path, ...)` returns the values the
-- original dofile would give. Returns a record with the call count.
function H.installFakeDofile(produce)
    local rec = { calls = 0 }
    rec.fake = function(...)
        rec.calls = rec.calls + 1
        return produce(...)
    end
    _G.dofile = rec.fake
    return rec
end

-- Fake dofile that returns a fresh generated menu on every load of
-- screensaver_menu.lua. `rec.menus` holds each menu handed out.
function H.installMenuDofile(g)
    local rec
    rec = H.installFakeDofile(function()
        local menu, list, calls = H.genMenu(g)
        rec.menus[#rec.menus + 1] = { menu = menu, list = list, calls = calls }
        return menu
    end)
    rec.menus = {}
    return rec
end

-- Counts the items of a Wallpaper list that belong to the plugin.
function H.countOurs(list)
    local n = 0
    for _, item in ipairs(list) do
        if type(item) == "table" and item.text == "Random image from folder (timed)" then
            n = n + 1
        end
    end
    return n
end

H.MENU_PATH = MENU_PATH

-- The exploration tests (tasks 1.2 to 1.5) failed on the unfixed code
-- (seed 1798547705):
--   Property 1: load 2 had no randomimage item (wrapper restored dofile).
--   Property 3: wrapper returned 1 value instead of 5.
--   Property 5 and the two insertInOrder examples: Menu.insertInOrder missing.
--   _meta.lua: name was still "randomimage".
-- They pass now that tasks 3.1 to 3.3 landed.

describe("wallpaper menu patch helpers", function()
    local saved_dofile

    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)

    it("restores the global dofile after a test replaced it", function()
        H.installFakeDofile(function() return 1 end)
        assert.is_not.equals(saved_dofile, _G.dofile)
    end)

    it("starts the next test with the original dofile", function()
        assert.equals(saved_dofile, _G.dofile)
    end)

    -- Feature: menu-patch-persist, helper sanity
    -- **Validates: Requirements 2.1**
    it("fake dofile hands out a fresh Wallpaper menu on every load", function()
        local iterations = Gen.property("Feature: menu-patch-persist, helpers", function(g)
            local rec = H.installMenuDofile(g)
            local loads = g:int(1, 5)
            local seen = {}
            for _ = 1, loads do
                local menu = _G.dofile(MENU_PATH)
                assert.is_nil(seen[menu])
                seen[menu] = true
            end
            assert.equals(loads, rec.calls)
            assert.equals(loads, #rec.menus)
            for _, m in ipairs(rec.menus) do
                assert.is_true(#m.list >= 1)
                assert.equals(0, H.countOurs(m.list))
                for _, item in ipairs(m.list) do assert.is_true(item.radio) end
            end
        end)
        assert.is_true(iterations >= 100)
    end)

    it("builds a menu with a counting scheduler mock", function()
        local menu, scheduler = H.newMenu()
        assert.is_table(menu)
        menu:_refresh()
        assert.equals(1, scheduler.refreshes)
    end)
end)

-- Exploration test: it failed on the unfixed code, because the wrapper restored
-- dofile after the first load (bugfix 1.2, 1.3).
describe("wallpaper menu patch persistence", function()
    local saved_dofile

    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)

    -- Feature: menu-patch-persist, Property 1
    -- **Validates: Requirements 2.1, 2.2**
    it("injects one item and wraps every sibling on every load", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 1", function(g)
            _G.dofile = saved_dofile
            local menu, scheduler = H.newMenu()
            local rec = H.installMenuDofile(g)
            assert.is_true(menu:patchWallpaperMenu())

            -- Gen.property seeds iterations with base + i, so the first draw
            -- barely moves between iterations. Skip two draws to decorrelate.
            g:next(); g:next()
            local loads = g:int(1, 5)
            for n = 1, loads do
                local result = _G.dofile(MENU_PATH)
                local m = rec.menus[n]
                assert.equals(m.menu, result)
                assert.is_true(#m.list >= 1)
                -- Exactly one randomimage item on load n.
                assert.equals(1, H.countOurs(m.list),
                    "load " .. n .. " of " .. loads .. ": randomimage item count")
                -- Each original sibling refreshes the scheduler once.
                for i = 1, #m.list do
                    local item = m.list[i]
                    if item.text ~= "Random image from folder (timed)" then
                        local before = scheduler.refreshes
                        item.callback()
                        assert.equals(before + 1, scheduler.refreshes,
                            "load " .. n .. ": sibling " .. i .. " scheduler refreshes")
                        assert.equals(1, m.calls[i])
                    end
                end
            end
        end)
        assert.is_true(iterations >= 100)
    end)
end)

-- Passes on the unfixed code too: it pins the install-once contract that the
-- fix must keep (bugfix 2.3).
describe("wallpaper menu patch install once", function()
    local saved_dofile
    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)

    -- Feature: menu-patch-persist, Property 2
    -- **Validates: Requirements 2.3**
    it("installs the wrapper once and calls the original once per dofile", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 2", function(g)
            _G.dofile = saved_dofile
            local menu = H.newMenu()
            local rec = H.installMenuDofile(g)
            -- Gen.property seeds iterations with base + i, so the first draw
            -- barely moves between iterations. Skip two draws to decorrelate.
            g:next(); g:next()
            local k = g:int(1, 8)
            for n = 1, k do
                local installed = menu:patchWallpaperMenu()
                assert.equals(n == 1, installed, "call " .. n .. " of " .. k)
            end
            assert.is_not.equals(rec.fake, _G.dofile)
            -- No load happened yet, so the original has not run.
            assert.equals(0, rec.calls)
            -- One call of the wrapped dofile reaches the original once, so the
            -- wrapper was not stacked k times.
            _G.dofile(MENU_PATH)
            assert.equals(1, rec.calls)
        end)
        assert.is_true(iterations >= 100)
    end)
end)

-- Passes on the unfixed code too: it pins that other paths and menus without
-- a radio list pass through the wrapper untouched (bugfix 3.1, 3.2, 3.5).
-- Every case returns a single value, because the unfixed wrapper returns only
-- the first one for a matching path.
describe("wallpaper menu patch pass-through", function()
    local saved_dofile
    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)

    local function copy(t)
        if type(t) ~= "table" then return t end
        local out = {}
        for k, v in pairs(t) do out[k] = copy(v) end
        return out
    end

    -- Menu tables with no item that has `radio`, at any depth.
    local function plainMenu(g)
        local menu = {}
        for i = 1, g:int(0, 4) do
            local item = { text = "plain " .. i .. " " .. g:string(0, 5), checked = g:bool() }
            if g:bool() then
                item.sub_item_table = {}
                for j = 1, g:int(0, 3) do
                    item.sub_item_table[j] = { text = "sub " .. j .. " " .. g:string(0, 4) }
                end
            end
            menu[#menu + 1] = item
        end
        return menu
    end

    -- Feature: menu-patch-persist, Property 4
    -- **Validates: Requirements 3.1, 3.2, 3.5**
    it("leaves other paths and menus without a radio list untouched", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 4", function(g)
            _G.dofile = saved_dofile
            local menu = H.newMenu()
            -- Gen.property seeds iterations with base + i, so the first draw
            -- barely moves between iterations. Skip two draws to decorrelate.
            g:next(); g:next()

            local returned
            local rec = H.installFakeDofile(function() return returned end)
            assert.is_true(menu:patchWallpaperMenu())

            -- Paths that do not end in screensaver_menu.lua, some not strings.
            local paths = {
                "other/" .. g:string(1, 8) .. ".lua",
                "screensaver_menu.lua.bak",
                "screensaver_menu_lua",
                "",
                g:int(-1000, 1000),
                { path = g:string(0, 5) },
            }
            for n, path in ipairs(paths) do
                -- The returned value may even look like a Wallpaper menu.
                returned = g:bool() and plainMenu(g) or g:pick({ g:int(1, 99), g:string(0, 6), true })
                local snapshot = copy(returned)
                local got = _G.dofile(path)
                assert.equals(returned, got, "path " .. n .. ": same value")
                assert.same(snapshot, got, "path " .. n .. ": unchanged")
            end
            assert.equals(#paths, rec.calls)

            -- A matching path whose menu has no radio list: nothing injected.
            returned = plainMenu(g)
            local snapshot = copy(returned)
            local got = _G.dofile(MENU_PATH)
            assert.equals(returned, got)
            assert.same(snapshot, got, "menu without a radio list changed")
            assert.equals(0, H.countOurs(got))
            for _, item in ipairs(got) do
                if item.sub_item_table then
                    assert.equals(0, H.countOurs(item.sub_item_table))
                end
            end

            -- A matching path that returns a non-table: passed through as is.
            local scalar = g:pick({ g:int(1, 99), g:string(0, 6), false })
            returned = scalar
            assert.equals(scalar, _G.dofile(MENU_PATH))
        end)
        assert.is_true(iterations >= 100)
    end)
end)

-- Exploration test: it FAILS on the unfixed code, because the wrapper returns
-- only the first result of the original dofile (bugfix 2.4).
describe("wallpaper menu patch return values", function()
    local saved_dofile
    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)
    local function pack(...) return { n = select("#", ...), ... } end
    -- Feature: menu-patch-persist, Property 3
    -- **Validates: Requirements 2.4, 3.1**
    it("forwards every return value with the same count", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 3", function(g)
            _G.dofile = saved_dofile
            local menu = H.newMenu()
            -- Gen.property seeds iterations with base + i, so the first draw
            -- barely moves between iterations. Skip two draws to decorrelate.
            g:next(); g:next()
            -- 0 to 5 values; slots may be nil, so the count is tracked apart.
            local count = g:int(0, 5)
            local expected = { n = count }
            for i = 1, count do
                local kind = g:int(1, 5)
                if kind == 2 then expected[i] = g:int(-100, 100)
                elseif kind == 3 then expected[i] = g:string(0, 6)
                elseif kind == 4 then expected[i] = g:bool()
                elseif kind == 5 then expected[i] = { id = g:int(1, 1000) }
                end -- kind 1 leaves a nil
            end
            local rec = H.installFakeDofile(function()
                return table.unpack(expected, 1, expected.n)
            end)
            assert.is_true(menu:patchWallpaperMenu())
            local paths = { MENU_PATH, "other/" .. g:string(1, 8) .. ".lua" }
            for _, path in ipairs(paths) do
                local got = pack(_G.dofile(path))
                assert.equals(expected.n, got.n,
                    "path " .. path .. ": return count")
                for i = 1, expected.n do
                    assert.is_true(rawequal(expected[i], got[i]),
                        "path " .. path .. ": return value " .. i)
                end
            end
            assert.equals(#paths, rec.calls)
        end)
        assert.is_true(iterations >= 100)
    end)
end)

-- Exploration test: it FAILS on the unfixed code, because Menu.insertInOrder
-- does not exist yet (bugfix 1.5, 2.7, 2.8).
describe("menu order placement", function()
    local function copy(t)
        local out = {}
        for k, v in pairs(t) do out[k] = type(v) == "table" and copy(v) or v end
        return out
    end

    local function divider(g) return string.rep("-", g:int(1, 12)) end

    -- Entries that are neither "more_tools" nor the new id. Some are dividers.
    local function filler(g, count, tag)
        local out = {}
        for i = 1, count do
            if g:int(1, 4) == 1 then out[i] = divider(g)
            else out[i] = tag .. i .. "_" .. g:string(0, 5) end
        end
        return out
    end

    local function append(dst, src)
        for _, v in ipairs(src) do dst[#dst + 1] = v end
    end

    -- Feature: menu-patch-persist, Property 5
    -- **Validates: Requirements 2.7, 2.8, 3.6**
    it("places the id at the divider and leaves other layouts alone", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 5", function(g)
            -- Gen.property seeds iterations with base + i, so the first draw
            -- barely moves between iterations. Skip two draws to decorrelate.
            g:next(); g:next()
            assert.is_function(Menu.insertInOrder, "Menu.insertInOrder is missing")
            -- Ids use the "new_" prefix; filler uses "pre"/"post", so never present.
            local id = "new_" .. g:string(1, 8)

            -- Positive case: divider immediately before "more_tools".
            local tools = filler(g, g:int(0, 8), "pre")
            local div = divider(g)
            tools[#tools + 1] = div
            local div_index = #tools
            tools[#tools + 1] = "more_tools"
            append(tools, filler(g, g:int(0, 3), "post"))
            local original = copy(tools)
            local order = { tools = tools, other = { "keep_" .. g:string(0, 4) } }
            local other_before = copy(order.other)

            assert.is_true(Menu.insertInOrder(order, id), "first call returns true")
            assert.equals(#original + 1, #order.tools)
            assert.equals(id, order.tools[div_index], "id at the divider's former index")
            assert.equals(div, order.tools[div_index + 1])
            local rest = {}
            for i, v in ipairs(order.tools) do
                if i ~= div_index then rest[#rest + 1] = v end
            end
            assert.same(original, rest)
            assert.same(other_before, order.other)

            local after_first = copy(order.tools)
            assert.is_false(Menu.insertInOrder(order, id), "second call returns false")
            assert.same(after_first, order.tools)

            -- Negative cases: the table must stay unchanged and return false.
            local variants = {}
            -- No tools list at all.
            variants[#variants + 1] = { other = { "x" } }
            -- tools is not a list.
            variants[#variants + 1] = { tools = g:pick({ "more_tools", 42, true }) }
            -- No "more_tools" entry.
            variants[#variants + 1] = { tools = filler(g, g:int(0, 8), "pre") }
            -- "more_tools" first, so nothing precedes it.
            local first = { "more_tools" }
            append(first, filler(g, g:int(0, 4), "post"))
            variants[#variants + 1] = { tools = first }
            -- "more_tools" preceded by a non-divider entry.
            local plain = filler(g, g:int(0, 6), "pre")
            plain[#plain + 1] = "plain_" .. g:string(1, 5)
            plain[#plain + 1] = "more_tools"
            append(plain, filler(g, g:int(0, 3), "post"))
            variants[#variants + 1] = { tools = plain }
            -- A near-divider string does not count.
            local near = filler(g, g:int(0, 4), "pre")
            near[#near + 1] = g:pick({ "--x", "- -", "", "-- ", "x--" })
            near[#near + 1] = "more_tools"
            variants[#variants + 1] = { tools = near }

            for n, variant in ipairs(variants) do
                local snapshot = copy(variant)
                assert.is_false(Menu.insertInOrder(variant, id), "variant " .. n .. " returns false")
                assert.same(snapshot, variant, "variant " .. n .. " unchanged")
            end
        end)
        assert.is_true(iterations >= 100)
    end)
end)

-- Example tests. Both FAIL on the unfixed code: Menu.insertInOrder does not
-- exist yet (bugfix 1.5) and _meta.lua still has a name field (bugfix 1.4).
describe("menu order on the real KOReader tools lists", function()
    -- Copies of the tools lists in KOReader's reader and file manager menu
    -- order tables. The file manager has no progress_sync.
    local function readerTools()
        return {
            "read_timer", "calibre", "exporter", "statistics", "progress_sync",
            "cloudstorage", "move_to_archive", "wallabag", "news_downloader",
            "text_editor", "profiles", "qrclipboard",
            "----------------------------",
            "more_tools",
        }
    end

    local function fileManagerTools()
        return {
            "read_timer", "calibre", "exporter", "statistics",
            "cloudstorage", "move_to_archive", "wallabag", "news_downloader",
            "text_editor", "profiles", "qrclipboard",
            "----------------------------",
            "more_tools",
        }
    end

    local function indexOf(list, value)
        for i, v in ipairs(list) do
            if v == value then return i end
        end
    end

    -- Feature: menu-patch-persist, example
    -- **Validates: Requirements 1.5, 2.7**
    for name, build in pairs({ reader = readerTools, file_manager = fileManagerTools }) do
        it("puts randomimage right after qrclipboard in the " .. name .. " list", function()
            assert.is_function(Menu.insertInOrder, "Menu.insertInOrder is missing")
            local tools = build()
            local before = #tools
            assert.is_true(Menu.insertInOrder({ tools = tools }, "randomimage"))
            assert.equals(before + 1, #tools)
            local q = indexOf(tools, "qrclipboard")
            assert.equals("randomimage", tools[q + 1])
            assert.equals("----------------------------", tools[q + 2])
            assert.equals("more_tools", tools[#tools])
        end)
    end
end)

describe("_meta.lua", function()
    local function loadMeta()
        local chunk, err = loadfile("_meta.lua")
        assert.is_function(chunk, "cannot load _meta.lua: " .. tostring(err))
        return chunk()
    end

    -- Feature: menu-patch-persist, example
    -- **Validates: Requirements 1.4, 2.6**
    it("has no name field", function()
        local meta = loadMeta()
        assert.is_table(meta)
        assert.is_nil(meta.name, "_meta.lua still declares name")
    end)

    -- **Validates: Requirements 2.6**
    it("keeps fullname, description and version", function()
        local meta = loadMeta()
        assert.is_string(meta.fullname)
        assert.is_string(meta.description)
        assert.is_string(meta.version)
    end)
end)

-- Passes on the unfixed code too: a raising injection never breaks the menu
-- load. The error is logged and the original value is still returned
-- (bugfix 2.5).
describe("wallpaper menu patch failure handling", function()
    local saved_dofile
    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)

    -- **Validates: Requirements 2.5**
    it("logs a raising injection and still returns the original value", function()
        local menu, _, _, logs = H.newMenu()
        local loaded = { { text = "Wallpaper" } }
        H.installFakeDofile(function() return loaded end)
        menu.injectWallpaperItem = function() error("boom") end
        assert.is_true(menu:patchWallpaperMenu())

        local got
        local count
        assert.has_no.errors(function()
            local r = table.pack(_G.dofile(MENU_PATH))
            count = r.n
            got = r[1]
        end)
        assert.equals(1, count)
        assert.equals(loaded, got)
        assert.equals(1, #logs)
        assert.equals(1, logs[1]:find("RandomImage: wallpaper menu patch failed", 1, true))
    end)
end)
-- Tests for Property 6 (wallpaper item position).
describe("wallpaper item position", function()
    local saved_dofile
    before_each(function() saved_dofile = _G.dofile end)
    after_each(function() _G.dofile = saved_dofile end)

    local function indexOf(list, value)
        for i, v in ipairs(list) do
            if v == value then return i end
        end
    end

    local function noop() end

    -- Builds the menu table that screensaver_menu.lua returns, with `list` as
    -- the Wallpaper submenu.
    local function menuWith(list)
        return { { text = "Wallpaper", sub_item_table = list } }
    end

    -- Checks the shape Property 6 requires for a list that had `run` leading
    -- radio items, with `before` as a copy of the entries before injection.
    local function assertPlaced(list, before, run, had_separator)
        assert.equals(#before + 1, #list, "one entry added")
        local ours = list[run + 1]
        assert.is_true(type(ours) == "table" and ours.randomimage_item == true,
            "our item must sit at index " .. (run + 1))
        assert.equals(1, H.countOurs(list))
        -- Every other entry keeps its relative order.
        local rest = {}
        for i, v in ipairs(list) do
            if i ~= run + 1 then rest[#rest + 1] = v end
        end
        assert.equals(#before, #rest)
        for i, v in ipairs(before) do
            assert.is_true(rawequal(v, rest[i]), "entry " .. i .. " moved")
        end
        -- The separator moved from the last radio item to ours.
        assert.is_true(not list[run].separator, "separator left on radio item " .. run)
        assert.equals(had_separator or nil, ours.separator or nil)
    end

    -- Feature: menu-patch-persist, Property 6
    -- **Validates: Requirements 2.8, 3.7**
    it("inserts after the leading radio run and moves the separator", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 6", function(g)
            -- Gen.property seeds iterations with base + i, so the first draw
            -- barely moves between iterations. Skip two draws to decorrelate.
            g:next(); g:next()
            local menu = H.newMenu()

            local list = {}
            local run = g:int(1, 7)
            for i = 1, run do
                list[i] = { text = "radio " .. i .. " " .. g:string(0, 4), radio = true, callback = noop }
            end
            -- Another plugin's radio item may sit anywhere in the run.
            if run > 1 and g:bool() then
                list[g:int(1, run)] = { text = "MyFriendPet", radio = true, callback = noop }
            end
            local had_separator = g:bool() or nil
            list[run].separator = had_separator
            for i = 1, g:int(0, 5) do
                local entry = { text = "other " .. i .. " " .. g:string(0, 4) }
                if g:bool() then entry.sub_item_table = { { text = "sub" } } end
                -- Entries after the run may even be radio items; the run ends
                -- at the first non-radio entry.
                if i > 1 and g:int(1, 4) == 1 then entry.radio = true end
                list[#list + 1] = entry
            end
            local before = {}
            for i, v in ipairs(list) do before[i] = v end

            assert.is_true(menu:injectWallpaperItem(menuWith(list)))
            assertPlaced(list, before, run, had_separator)
        end)
        assert.is_true(iterations >= 100)
    end)

    -- Feature: menu-patch-persist, Property 6 (no leading run)
    -- **Validates: Requirements 2.8, 3.7**
    it("appends the item when the list has no leading radio run", function()
        local iterations = Gen.property("Feature: menu-patch-persist, Property 6 (append)", function(g)
            g:next(); g:next()
            local menu = H.newMenu()
            local list = {}
            for i = 1, g:int(1, 3) do
                list[i] = { text = "other " .. i .. " " .. g:string(0, 4), separator = g:bool() or nil }
            end
            -- A radio item later in the list makes the Wallpaper list findable.
            list[#list + 1] = { text = "late radio", radio = true, callback = noop }
            for i = 1, g:int(0, 2) do list[#list + 1] = { text = "tail " .. i } end
            local before = {}
            for i, v in ipairs(list) do before[i] = v end
            local seps = {}
            for i, v in ipairs(before) do seps[i] = v.separator end

            assert.is_true(menu:injectWallpaperItem(menuWith(list)))
            assert.equals(#before + 1, #list)
            assert.is_true(list[#list].randomimage_item == true, "item appended at the end")
            for i, v in ipairs(before) do
                assert.is_true(rawequal(v, list[i]), "entry " .. i .. " moved")
                assert.equals(seps[i], v.separator, "separator of entry " .. i .. " changed")
            end
        end)
        assert.is_true(iterations >= 100)
    end)

    -- Feature: menu-patch-persist, example (real KOReader shape)
    -- **Validates: Requirements 1.6, 2.8, 3.7**
    it("lands after 'Leave screen as-is' and before 'Custom cover images'", function()
        local menu = H.newMenu()
        local cover = { text = "Show book cover on sleep screen", radio = true, callback = noop }
        local custom = { text = "Show custom image", radio = true, callback = noop }
        local random = { text = "Show random image", radio = true, callback = noop }
        local pet = { text = "MyFriendPet", radio = true, callback = noop }
        local leave = { text = "Leave screen as-is", radio = true, callback = noop, separator = true }
        local covers = { text = "Custom cover images", sub_item_table = { { text = "Choose" } } }
        local border = { text = "Border fill, rotation and fit" }
        local list = { cover, custom, random, pet, leave, covers, border }

        assert.is_true(menu:injectWallpaperItem(menuWith(list)))
        assert.equals(8, #list)
        assert.is_true(rawequal(cover, list[1]))
        assert.is_true(rawequal(pet, list[4]))
        assert.is_true(rawequal(leave, list[5]))
        assert.is_true(list[6].randomimage_item == true, "our item is right after the run")
        assert.is_true(list[6].separator, "separator moved to our item")
        assert.is_true(not leave.separator, "separator left on 'Leave screen as-is'")
        assert.is_true(rawequal(covers, list[7]))
        assert.is_true(rawequal(border, list[8]))
        assert.equals(6, indexOf(list, list[6]))
    end)
end)

return H
