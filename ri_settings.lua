-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Typed access to RandomImage settings.
-- Pure module: does not require KOReader. The store is injected and must offer
-- readSetting(key), saveSetting(key, value) and, optionally, flush().
-- G_reader_settings satisfies this interface.
--
-- Reading guide (for readers new to Lua): this is a "class". `Settings` is the
-- class table, and `Settings.__index = Settings` makes instances created with
-- setmetatable look up their methods in it. `function Settings:getFolder()`
-- (colon) is an instance method: `self` is the implicit first argument, so a
-- call `s:getFolder()` is the same as `Settings.getFolder(s)`. Think of it as a
-- repository with typed getters, defaults and validation on every setter.

local Settings = {}
Settings.__index = Settings

Settings.DEFAULTS = {
    subfolders = false,
    enabled = true,
    interval_minutes = 720, -- 12 h
    min_interval_minutes = 5, -- the Kindle drops alarms shorter than this
    min_battery = 20,
}

local KEYS = {
    folder = "randomimage_folder",
    subfolders = "randomimage_subfolders",
    enabled = "randomimage_enabled",
    interval_minutes = "randomimage_interval_minutes",
    min_battery = "randomimage_min_battery",
    last_image = "randomimage_last_image",
}
Settings.KEYS = KEYS

--- Creates a settings accessor over the given store (constructor).
---@param store { readSetting: fun(self, key: string): any, saveSetting: fun(self, key: string, value: any), flush?: fun(self) }
---@return table settings
function Settings.new(store)
    assert(store and store.readSetting and store.saveSetting, "store with readSetting/saveSetting required")
    return setmetatable({ store = store }, Settings)
end

-- Private by convention (leading underscore): saves and flushes to disk so the
-- value survives a reboot or a crash.
function Settings:_save(key, value)
    self.store:saveSetting(key, value)
    if self.store.flush then
        self.store:flush()
    end
end

local function isInteger(v)
    return type(v) == "number" and v == math.floor(v) and v == v and v ~= math.huge and v ~= -math.huge
end

-- Reads a boolean setting, falling back to the default when the stored value is
-- missing or has the wrong type.
local function readBool(self, name)
    local v = self.store:readSetting(KEYS[name])
    if type(v) ~= "boolean" then
        return Settings.DEFAULTS[name]
    end
    return v
end

--- Image folder. Empty or non-string values count as not set.
---@return string|nil
function Settings:getFolder()
    local v = self.store:readSetting(KEYS.folder)
    if type(v) == "string" and v ~= "" then
        return v
    end
    return nil
end

---@param path string
function Settings:setFolder(path)
    self:_save(KEYS.folder, path)
end

--- Include subfolders (default false).
---@return boolean
function Settings:getSubfolders()
    return readBool(self, "subfolders")
end

---@param value boolean
function Settings:setSubfolders(value)
    self:_save(KEYS.subfolders, value and true or false)
end

--- Timed refresh switched on (default true).
---@return boolean
function Settings:getEnabled()
    return readBool(self, "enabled")
end

---@param value boolean
function Settings:setEnabled(value)
    self:_save(KEYS.enabled, value and true or false)
end

--- Refresh interval in minutes (integer >= 5, default 720 = 12 h).
---@return integer
function Settings:getIntervalMinutes()
    local v = self.store:readSetting(KEYS.interval_minutes)
    if isInteger(v) and v >= Settings.DEFAULTS.min_interval_minutes then
        return v
    end
    return Settings.DEFAULTS.interval_minutes
end

--- Stores the interval. A non-integer or a value below 5 is rejected and the
--- previous value is kept (random-image-wake 2.7).
---@param minutes integer
---@return boolean stored
function Settings:setIntervalMinutes(minutes)
    if not isInteger(minutes) or minutes < Settings.DEFAULTS.min_interval_minutes then
        return false
    end
    self:_save(KEYS.interval_minutes, minutes)
    return true
end

--- Battery threshold in percent (integer 0..100, default 20).
---@return integer
function Settings:getMinBattery()
    local v = self.store:readSetting(KEYS.min_battery)
    if isInteger(v) and v >= 0 and v <= 100 then
        return v
    end
    return Settings.DEFAULTS.min_battery
end

--- Stores the threshold. Out-of-range values are rejected.
---@param percent integer
---@return boolean stored
function Settings:setMinBattery(percent)
    if not isInteger(percent) or percent < 0 or percent > 100 then
        return false
    end
    self:_save(KEYS.min_battery, percent)
    return true
end

--- Image shown most recently, used to avoid repeating it.
---@return string|nil
function Settings:getLastImage()
    local v = self.store:readSetting(KEYS.last_image)
    if type(v) == "string" and v ~= "" then
        return v
    end
    return nil
end

---@param path string
function Settings:setLastImage(path)
    self:_save(KEYS.last_image, path)
end

return Settings
