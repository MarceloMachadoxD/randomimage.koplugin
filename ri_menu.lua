-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Menus for RandomImage: the Wallpaper item and the Tools menu entry.
--
-- Credit: the idea of adding a radio item to the Sleep screen > Wallpaper menu
-- by wrapping dofile while screensaver_menu.lua loads comes from
-- WeatherLockscreen by Andreas Losel (AGPL-3.0,
-- https://github.com/loeffner/WeatherLockscreen). Only the idea is reused. The
-- code is original, and so is the permanent wrapper that patches every load.
--
-- Shell module. Every KOReader dependency is injected through `deps`, so the
-- menu tables can be built and exercised on a PC with mocks. main.lua passes
-- the real objects; the default `ui` helpers load KOReader widgets lazily.
--
-- deps = {
--   settings   ri_settings instance (required)
--   core       ri_core module (required, uses validateInterval)
--   scheduler  object with refresh() and cancel() (required)
--   store      screensaver settings store (G_reader_settings): readSetting,
--              saveSetting, optional flush (required)
--   translate  function(key) -> text (defaults to identity)
--   change_image function() -> "ok" | "nofolder" | "noimages"
--              Applies a new random image now. Must never suspend the device.
--   ui         optional overrides for the dialogs:
--                info(text)
--                chooseFolder(start_path, on_pick)
--                inputText(title, default, on_ok)
--                inputNumber(title, value, min, max, on_ok, step)
--   log        function(msg) (defaults to no-op)
-- }

local Menu = {}
Menu.__index = Menu

Menu.WALLPAPER_TYPE = "randomimage"
Menu.TYPE_KEY = "screensaver_type"

-- Presets in hours. 12 h and 24 h are the battery-friendly recommendations.
Menu.PRESETS = {
    { hours = 1 },
    { hours = 3 },
    { hours = 6 },
    { hours = 12, recommended = true },
    { hours = 24, recommended = true },
}

-- Reading guide for readers new to Lua: this module builds menu definitions as
-- nested tables ({ text = ..., callback = function() ... end }). KOReader reads
-- those tables and draws the menu, so there is no view or template layer.
-- Default dialog helpers (KOReader widgets, loaded on first use)

local function defaultUi()
    local ui = {}

    function ui.info(text)
        local UIManager = require("ui/uimanager")
        local InfoMessage = require("ui/widget/infomessage")
        UIManager:show(InfoMessage:new{ text = text })
    end

    function ui.chooseFolder(start_path, on_pick)
        local UIManager = require("ui/uimanager")
        local PathChooser = require("ui/widget/pathchooser")
        UIManager:show(PathChooser:new{
            select_directory = true,
            select_file = false,
            show_files = false,
            path = start_path,
            onConfirm = on_pick,
        })
    end

    function ui.inputText(title, default, on_ok)
        local UIManager = require("ui/uimanager")
        local InputDialog = require("ui/widget/inputdialog")
        local dialog
        dialog = InputDialog:new{
            title = title,
            input = default and tostring(default) or "",
            input_type = "number",
            buttons = {{
                {
                    text = require("gettext")("Cancel"),
                    id = "close",
                    callback = function() UIManager:close(dialog) end,
                },
                {
                    text = require("gettext")("OK"),
                    is_enter_default = true,
                    callback = function()
                        local text = dialog:getInputText()
                        UIManager:close(dialog)
                        on_ok(text)
                    end,
                },
            }},
        }
        UIManager:show(dialog)
        dialog:onShowKeyboard()
    end

    function ui.inputNumber(title, value, min, max, on_ok, step)
        local UIManager = require("ui/uimanager")
        local SpinWidget = require("ui/widget/spinwidget")
        UIManager:show(SpinWidget:new{
            title_text = title,
            value = value,
            value_min = min,
            value_max = max,
            value_step = step or 5,
            value_hold_step = (step or 5) * 2,
            callback = function(spin) on_ok(spin.value) end,
        })
    end

    return ui
end

function Menu.new(deps)
    assert(type(deps) == "table", "deps required")
    assert(deps.settings and deps.core and deps.scheduler and deps.store,
        "settings, core, scheduler and store required")
    local self = setmetatable({}, Menu)
    self.deps = deps
    self.ui = setmetatable(deps.ui or {}, { __index = function(t, k)
        -- Fill in missing helpers from the KOReader defaults, once.
        local d = rawget(t, "_defaults")
        if not d then
            d = defaultUi()
            rawset(t, "_defaults", d)
        end
        return d[k]
    end })
    return self
end

function Menu:_(key)
    local tr = self.deps.translate
    if tr then
        return tr(key)
    end
    return key
end

function Menu:_log(msg)
    if self.deps.log then
        self.deps.log(msg)
    end
end

function Menu:_refresh()
    local ok, err = pcall(self.deps.scheduler.refresh, self.deps.scheduler)
    if not ok then
        self:_log("RandomImage: refresh failed: " .. tostring(err))
    end
end

function Menu:isWallpaperSelected()
    return self.deps.store:readSetting(Menu.TYPE_KEY) == Menu.WALLPAPER_TYPE
end

local function updateItems(touchmenu_instance)
    if touchmenu_instance and touchmenu_instance.updateItems then
        touchmenu_instance:updateItems()
    end
end

-- Wallpaper_Menu item

function Menu:_saveType(value)
    local store = self.deps.store
    store:saveSetting(Menu.TYPE_KEY, value)
    if store.flush then
        store:flush()
    end
end

-- Radio item "Random image from folder (timed)".
function Menu:wallpaperItem()
    return {
        text = self:_("Random image from folder (timed)"),
        randomimage_item = true, -- marks our item so a list is never patched twice
        radio = true,
        checked_func = function()
            return self:isWallpaperSelected()
        end,
        callback = function(touchmenu_instance)
            self:_saveType(Menu.WALLPAPER_TYPE)
            if not self.deps.settings:getFolder() then
                self.ui.info(self:_("Choose an image folder first"))
            end
            self:_refresh()
            updateItems(touchmenu_instance)
        end,
    }
end

-- Finds the Wallpaper submenu: the first sub_item_table that holds radio items.
local function findRadioList(items, depth)
    if type(items) ~= "table" or depth > 4 then
        return nil
    end
    for _, item in ipairs(items) do
        if type(item) == "table" and item.radio then
            return items
        end
    end
    for _, item in ipairs(items) do
        if type(item) == "table" and type(item.sub_item_table) == "table" then
            local found = findRadioList(item.sub_item_table, depth + 1)
            if found then
                return found
            end
        end
    end
    return nil
end

-- Without this, choosing another wallpaper would leave our alarm pending and the
-- device would keep waking up for nothing.
-- Makes picking any other wallpaper cancel our alarm (random-image-wake 10.5).
function Menu:_wrapSibling(item)
    local original = item.callback
    if type(original) ~= "function" then
        return
    end
    item.callback = function(...)
        local r = original(...)
        self:_refresh()
        return r
    end
end

-- Adds our radio item to the loaded screensaver menu table, right after the
-- last radio item of the leading run (appended when there is no such run).
-- Returns true when a Wallpaper radio list was found. A list that already holds our item is left
-- as is (still returns true), so siblings are never wrapped twice.
function Menu:injectWallpaperItem(menu)
    local list = findRadioList(type(menu) == "table" and { { sub_item_table = menu } } or nil, 0)
    if not list then
        return false
    end
    for _, item in ipairs(list) do
        if type(item) == "table" and item.randomimage_item then
            return true
        end
    end
    for _, item in ipairs(list) do
        if type(item) == "table" and item.radio then
            self:_wrapSibling(item)
        end
    end
    -- Position: KOReader's list starts with a run of radio items, the last one
    -- carries the divider, then non-radio entries follow (custom covers,
    -- borders). Appending put our item on page 2, away from the other
    -- wallpaper choices. Insert right after the run instead, and move the
    -- divider down so it stays under the whole group. Another plugin's radio
    -- item (MyFriendPet) is part of the run, so ours lands after it.
    local last = 0
    for i, item in ipairs(list) do
        if type(item) == "table" and item.radio then
            last = i
        else
            break
        end
    end
    local new_item = self:wallpaperItem()
    if last > 0 then
        local prev = list[last]
        if prev.separator and not new_item.separator then
            prev.separator = nil
            new_item.separator = true
        end
        table.insert(list, last + 1, new_item)
    else
        table.insert(list, new_item)
    end
    return true
end

-- Why wrap dofile: KOReader builds the Sleep screen menu by running
-- screensaver_menu.lua, and exposes no hook to add items. Intercepting that one
-- load is the least invasive way to get the plugin's radio item into the list.
-- The wrapper stays installed for the life of the process: KOReader runs
-- screensaver_menu.lua again for every new reader or file manager menu, and a
-- wrapper that removed itself after the first load left later menus without our
-- item. The cost is one string match per dofile call.
local function pack(...)
    return { n = select("#", ...), ... }
end
local unpack = table.unpack or unpack

-- Wraps `dofile` once. Every load of screensaver_menu.lua is patched, and all
-- values of the original call are returned unchanged (count included, nils too).
-- Returns false when already armed.
function Menu:patchWallpaperMenu()
    if self.dofile_original then
        return false
    end
    local original = dofile
    self.dofile_original = original
    local this = self
    dofile = function(path, ...)
        local results = pack(original(path, ...))
        if type(path) == "string" and path:match("screensaver_menu%.lua$") then
            local ok, err = pcall(this.injectWallpaperItem, this, results[1])
            if not ok then
                this:_log("RandomImage: wallpaper menu patch failed: " .. tostring(err))
            end
        end
        return unpack(results, 1, results.n)
    end
    return true
end

-- Menu order registration
-- Why: MenuSorter appends an item that has only a sorting_hint after every
-- item named in the order table, which puts ours after "More tools". Naming
-- the id in the order table, before the divider that precedes "more_tools",
-- places it with the other tools.

---Inserts `id` into `order.tools`, at the index of the divider that precedes
---"more_tools". Changes nothing and returns false when `order.tools` is not a
---list, `id` is already there, "more_tools" is missing, or the entry before it
---is not a divider (a string of dashes).
---@param order table  a menu order table (modified in place)
---@param id string
---@return boolean changed
function Menu.insertInOrder(order, id)
    local tools = type(order) == "table" and order.tools
    if type(tools) ~= "table" then
        return false
    end
    local more
    for i, entry in ipairs(tools) do
        if entry == id then
            return false
        end
        if entry == "more_tools" and not more then
            more = i
        end
    end
    if not more or more < 2 then
        return false
    end
    local before = tools[more - 1]
    if type(before) ~= "string" or not before:match("^%-+$") then
        return false
    end
    table.insert(tools, more - 1, id)
    return true
end

-- Tools menu

function Menu:_intervalItem(preset)
    local key
    if preset.hours == 1 then
        key = self:_("1 hour")
    elseif preset.hours == 3 then
        key = self:_("3 hours")
    elseif preset.hours == 6 then
        key = self:_("6 hours")
    elseif preset.hours == 12 then
        key = self:_("12 hours (recommended, saves battery)")
    else
        key = self:_("24 hours (recommended, saves battery)")
    end
    local minutes = preset.hours * 60
    return {
        text = key,
        radio = true,
        keep_menu_open = true,
        checked_func = function()
            return self.deps.settings:getIntervalMinutes() == minutes
        end,
        callback = function(touchmenu_instance)
            self.deps.settings:setIntervalMinutes(minutes)
            self:_refresh()
            updateItems(touchmenu_instance)
        end,
    }
end

local function isPreset(minutes)
    for _, p in ipairs(Menu.PRESETS) do
        if p.hours * 60 == minutes then
            return true
        end
    end
    return false
end

-- Applies a custom interval typed by the user. Returns true when accepted.
function Menu:applyCustomInterval(text)
    local value = tonumber(text)
    local res = self.deps.core.validateInterval(value)
    if not res.ok then
        self.ui.info(self:_("Enter a whole number of minutes, 5 or more."))
        return false
    end
    self.deps.settings:setIntervalMinutes(res.minutes)
    self:_refresh()
    if res.warn_short then
        self.ui.info(self:_("Short intervals drain the battery faster."))
    end
    return true
end

function Menu:_customItem()
    return {
        text = self:_("Custom (minutes)..."),
        radio = true,
        keep_menu_open = true,
        checked_func = function()
            return not isPreset(self.deps.settings:getIntervalMinutes())
        end,
        callback = function(touchmenu_instance)
            self.ui.inputText(self:_("Custom interval (minutes)"),
                self.deps.settings:getIntervalMinutes(),
                function(text)
                    self:applyCustomInterval(text)
                    updateItems(touchmenu_instance)
                end)
        end,
    }
end

-- Manual refresh. Never suspends (random-image-wake 8.2).
function Menu:changeImageNow()
    if not self.deps.settings:getFolder() then
        self.ui.info(self:_("Choose an image folder first"))
        return "nofolder"
    end
    local f = self.deps.change_image
    local result = "noimages"
    if f then
        local ok, r = pcall(f)
        if ok then
            result = r
        else
            self:_log("RandomImage: change image failed: " .. tostring(r))
        end
    end
    if result == "noimages" then
        self.ui.info(self:_("The image folder has no usable images."))
    elseif result == "nofolder" then
        self.ui.info(self:_("Choose an image folder first"))
    end
    return result
end

-- Sub-menu "Status strip". Changes need no scheduler refresh: the strip is
-- rebuilt the next time an image is drawn (status-strip 3.8).
function Menu:_stripItems()
    local settings = self.deps.settings
    local function toggle(text, get, set)
        return {
            text = self:_(text),
            keep_menu_open = true,
            checked_func = function() return get(settings) end,
            callback = function(touchmenu_instance)
                set(settings, not get(settings))
                updateItems(touchmenu_instance)
            end,
        }
    end
    local function position(text, value)
        return {
            text = self:_(text),
            radio = true,
            keep_menu_open = true,
            checked_func = function() return settings:getStripPosition() == value end,
            callback = function(touchmenu_instance)
                settings:setStripPosition(value)
                updateItems(touchmenu_instance)
            end,
        }
    end
    local function evolution(text, value)
        return {
            text = self:_(text),
            radio = true,
            keep_menu_open = true,
            checked_func = function() return settings:getStripEvolution() == value end,
            callback = function(touchmenu_instance)
                settings:setStripEvolution(value)
                updateItems(touchmenu_instance)
            end,
        }
    end
    return {
        toggle("Show battery strip", settings.getStripEnabled, settings.setStripEnabled),
        toggle("Show pet in the strip", settings.getStripPet, settings.setStripPet),
        toggle("Show time of reading", settings.getStripTime, settings.setStripTime),
        {
            text = self:_("Evolution hint"),
            sub_item_table = {
                evolution("Off", "off"),
                evolution("Only when ready", "ready"),
                evolution("With progress", "progress"),
            },
        },
        {
            text = self:_("Strip position"),
            sub_item_table = { position("Top", "top"), position("Bottom", "bottom") },
        },
        {
            text = self:_("Strip height (%)"),
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                self.ui.inputNumber(self:_("Strip height (%)"), settings:getStripHeight(), 5, 15,
                    function(value)
                        settings:setStripHeight(tonumber(value))
                        updateItems(touchmenu_instance)
                    end, 1)
            end,
        },
    }
end

-- Sub-menu items of "Random image" in the Tools menu.
function Menu:buildItems()
    local settings = self.deps.settings

    local interval_items = {}
    for _, preset in ipairs(Menu.PRESETS) do
        interval_items[#interval_items + 1] = self:_intervalItem(preset)
    end
    interval_items[#interval_items + 1] = self:_customItem()

    return {
        {
            text = self:_("Image folder"),
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                self.ui.chooseFolder(settings:getFolder(), function(path)
                    settings:setFolder(path)
                    self:_refresh()
                    updateItems(touchmenu_instance)
                end)
            end,
        },
        {
            text = self:_("Include subfolders"),
            keep_menu_open = true,
            checked_func = function()
                return settings:getSubfolders()
            end,
            callback = function(touchmenu_instance)
                settings:setSubfolders(not settings:getSubfolders())
                self:_refresh()
                updateItems(touchmenu_instance)
            end,
        },
        {
            text = self:_("Refresh interval"),
            sub_item_table = interval_items,
        },
        {
            text = self:_("Enable timed refresh"),
            keep_menu_open = true,
            checked_func = function()
                return settings:getEnabled()
            end,
            callback = function(touchmenu_instance)
                settings:setEnabled(not settings:getEnabled())
                self:_refresh()
                updateItems(touchmenu_instance)
            end,
        },
        {
            text = self:_("Stop below battery level"),
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                self.ui.inputNumber(self:_("Battery level (%)"),
                    settings:getMinBattery(), 0, 100,
                    function(value)
                        if settings:setMinBattery(tonumber(value)) then
                            self:_refresh()
                        end
                        updateItems(touchmenu_instance)
                    end)
            end,
        },
        {
            text = self:_("Status strip"),
            sub_item_table = self:_stripItems(),
        },
        {
            text = self:_("Change image now"),
            keep_menu_open = true,
            callback = function()
                self:changeImageNow()
            end,
        },
    }
end

-- Top-level Tools menu entry.
function Menu:getMenuItem()
    return {
        text = self:_("Random image"),
        sub_item_table = self:buildItems(),
    }
end

-- Called from the plugin's addToMainMenu(menu_items).
function Menu:addToMainMenu(menu_items)
    menu_items.randomimage = self:getMenuItem()
end

return Menu
