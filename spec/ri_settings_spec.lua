-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Settings = require("ri_settings")

local function memStore(data)
    data = data or {}
    local s = { data = data, flushes = 0 }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    function s:flush() self.flushes = self.flushes + 1 end
    return s
end

describe("ri_settings", function()
    it("returns defaults on an empty store", function()
        local st = Settings.new(memStore())
        assert.is_nil(st:getFolder())
        assert.is_false(st:getSubfolders())
        assert.is_true(st:getEnabled())
        assert.equals(720, st:getIntervalMinutes())
        assert.equals(20, st:getMinBattery())
        assert.is_nil(st:getLastImage())
    end)

    it("persists values across a fresh Settings over the same store", function()
        local store = memStore()
        local a = Settings.new(store)
        a:setFolder("/mnt/us/pics")
        a:setSubfolders(true)
        a:setEnabled(false)
        assert.is_true(a:setIntervalMinutes(1))
        assert.is_true(a:setMinBattery(0))
        a:setLastImage("/mnt/us/pics/a.png")
        assert.is_true(store.flushes > 0)
        local b = Settings.new(store)
        assert.equals("/mnt/us/pics", b:getFolder())
        assert.is_true(b:getSubfolders())
        assert.is_false(b:getEnabled())
        assert.equals(1, b:getIntervalMinutes())
        assert.equals(0, b:getMinBattery())
        assert.equals("/mnt/us/pics/a.png", b:getLastImage())
    end)

    it("rejects invalid interval and battery values and keeps the previous one", function()
        local st = Settings.new(memStore())
        assert.is_true(st:setIntervalMinutes(30))
        assert.is_false(st:setIntervalMinutes(0))
        assert.is_false(st:setIntervalMinutes(1.5))
        assert.is_false(st:setIntervalMinutes("5"))
        assert.equals(30, st:getIntervalMinutes())
        assert.is_false(st:setMinBattery(101))
        assert.is_false(st:setMinBattery(-1))
        assert.equals(20, st:getMinBattery())
    end)

    it("falls back to defaults for corrupt stored values", function()
        local st = Settings.new(memStore({
            randomimage_interval_minutes = -5,
            randomimage_enabled = "yes",
            randomimage_min_battery = 500,
        }))
        assert.equals(720, st:getIntervalMinutes())
        assert.is_true(st:getEnabled())
        assert.equals(20, st:getMinBattery())
    end)
end)
