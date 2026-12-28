-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Strip menu items and translations (status-strip, task 7.3).
local Menu = require("ri_menu")
local Settings = require("ri_settings")
local Core = require("ri_core")
local I18N = require("ri_i18n")

local function memStore()
    local s = { data = {} }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    return s
end

local function newMenu(inputs)
    local settings = Settings.new(memStore())
    local refreshes = 0
    local menu = Menu.new({
        settings = settings,
        core = Core,
        scheduler = { refresh = function() refreshes = refreshes + 1 end, cancel = function() end },
        store = memStore(),
        ui = {
            inputNumber = function(title, value, min, max, on_ok, step)
                inputs[#inputs + 1] = { title = title, value = value, min = min, max = max, step = step }
                on_ok(inputs.answer)
            end,
        },
    })
    return menu, settings, function() return refreshes end
end

local function find(items, text)
    for _, item in ipairs(items) do
        if item.text == text then return item end
    end
    error("menu item not found: " .. text)
end

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    return text
end

describe("strip menu", function()
    it("evolution hint radio selects off, ready and progress without refresh", function()
        local menu, settings, refreshes = newMenu({})
        local items = find(find(menu:buildItems(), "Status strip").sub_item_table, "Evolution hint").sub_item_table
        assert.equals(3, #items)
        local off, ready, progress = find(items, "Off"), find(items, "Only when ready"), find(items, "With progress")
        assert.is_true(ready.checked_func())
        progress.callback()
        assert.equals("progress", settings:getStripEvolution())
        assert.is_true(progress.checked_func())
        assert.is_false(ready.checked_func())
        off.callback()
        assert.equals("off", settings:getStripEvolution())
        assert.equals(0, refreshes())
    end)

    -- strip-evolution 5.4: exactly one check mark at any time, and no refresh per selection.
    it("evolution hint keeps one check mark and lists the items in order", function()
        local menu, settings, refreshes = newMenu({})
        local items = find(find(menu:buildItems(), "Status strip").sub_item_table, "Evolution hint").sub_item_table
        local values = { Off = "off", ["Only when ready"] = "ready", ["With progress"] = "progress" }
        assert.same({ "Off", "Only when ready", "With progress" },
            { items[1].text, items[2].text, items[3].text })
        for _, selected in ipairs(items) do
            selected.callback()
            assert.equals(values[selected.text], settings:getStripEvolution())
            for _, item in ipairs(items) do
                assert.equals(item == selected, item.checked_func(), item.text)
            end
            assert.equals(0, refreshes())
        end
    end)

    it("holds the six strip controls", function()
        local menu = newMenu({})
        local strip = find(menu:buildItems(), "Status strip")
        local items = strip.sub_item_table
        assert.equals(6, #items)
        find(items, "Show battery strip")
        find(items, "Show pet in the strip")
        find(items, "Show time of reading")
        local position = find(items, "Strip position")
        assert.equals(2, #position.sub_item_table)
        find(items, "Strip height (%)")
    end)

    it("toggles apply to the settings and need no scheduler refresh", function()
        local menu, settings, refreshes = newMenu({})
        local items = find(menu:buildItems(), "Status strip").sub_item_table
        local pet = find(items, "Show pet in the strip")
        assert.is_false(pet.checked_func())
        pet.callback()
        assert.is_true(settings:getStripPet())
        assert.is_true(pet.checked_func())
        find(items, "Show battery strip").callback()
        assert.is_false(settings:getStripEnabled())
        find(items, "Show time of reading").callback()
        assert.is_true(settings:getStripTime())
        assert.equals(0, refreshes())
    end)

    it("position radio items select top and bottom", function()
        local menu, settings = newMenu({})
        local items = find(find(menu:buildItems(), "Status strip").sub_item_table, "Strip position").sub_item_table
        local top, bottom = find(items, "Top"), find(items, "Bottom")
        assert.is_true(bottom.checked_func())
        top.callback()
        assert.equals("top", settings:getStripPosition())
        assert.is_true(top.checked_func())
        assert.is_false(bottom.checked_func())
    end)

    it("height spin runs from 5 to 15 in steps of 1 and keeps the old value on bad input", function()
        local inputs = {}
        local menu, settings = newMenu(inputs)
        local height = find(find(menu:buildItems(), "Status strip").sub_item_table, "Strip height (%)")
        inputs.answer = 12
        height.callback()
        assert.equals(12, settings:getStripHeight())
        assert.same({ title = "Strip height (%)", value = 9, min = 5, max = 15, step = 1 }, inputs[1])
        inputs.answer = 40
        height.callback()
        assert.equals(12, settings:getStripHeight())
    end)

    it("uses the translation function for the labels", function()
        local menu = Menu.new({
            settings = Settings.new(memStore()), core = Core,
            scheduler = { refresh = function() end }, store = memStore(),
            translate = function(key) return "<" .. key .. ">" end,
        })
        assert.equals("<Status strip>", menu:buildItems()[6].text)
    end)
end)

describe("strip translations", function()
    local pot = readFile("l10n/templates/koreader.pot")
    local po = I18N.parsePo(readFile("l10n/pt_BR/koreader.po"))

    it("every msgid of the template has a pt-BR translation", function()
        local missing = {}
        for id in pot:gmatch('\nmsgid "([^"\n]+)"') do
            if not po[id] then missing[#missing + 1] = id end
        end
        assert.same({}, missing)
    end)

    it("the new strip strings are translated", function()
        for _, id in ipairs({ "Status strip", "Show battery strip", "Show pet in the strip",
            "Show time of reading", "Strip position", "Top", "Bottom", "Strip height (%)",
            "Food", "Mood", "Energy", "Bath" }) do
            assert.is_string(po[id], id)
            assert.is_truthy(pot:find('msgid "' .. id .. '"', 1, true), id)
        end
        assert.equals("Fome", po["Food"])
    end)

    -- strip-evolution 5.1: the evolution hint strings exist in both files.
    it("the evolution hint strings are in the template and translated", function()
        local expected = {
            Evo = "Evo",
            New = "Novo",
            ["Evolution hint"] = "Dica de evolução",
            Off = "Desligada",
            ["Only when ready"] = "Só quando pronto",
            ["With progress"] = "Com progresso",
        }
        for id, text in pairs(expected) do
            assert.is_truthy(pot:find('msgid "' .. id .. '"', 1, true), id)
            assert.equals(text, po[id], id)
        end
    end)

    it("falls back to English when a translation is missing", function()
        assert.equals("Food", I18N.translate({}, "Food"))
        assert.equals("Food", I18N.translate(nil, "Food"))
    end)
end)
