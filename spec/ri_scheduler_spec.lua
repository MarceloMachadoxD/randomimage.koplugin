-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Scheduler = require("ri_scheduler")
local Core = require("ri_core")

-- Feature: cycle-parity-fixes, preservation of Scheduler:onAlarm.
-- **Validates: Requirements 3.6**
describe("ri_scheduler onAlarm", function()
    local function make(toggle)
        local rec = { add = 0, remove = 0, toggle = 0, logs = {}, cb = nil }
        local wm = {
            addTask = function(_, _seconds, cb)
                rec.add = rec.add + 1
                rec.cb = cb
            end,
            removeTasks = function()
                rec.remove = rec.remove + 1
            end,
        }
        local powerd = {
            toggleSuspend = function()
                rec.toggle = rec.toggle + 1
                if toggle then toggle() end
            end,
        }
        local settings = {
            getEnabled = function() return true end,
            getFolder = function() return "/img" end,
            getMinBattery = function() return 20 end,
            getIntervalMinutes = function() return 720 end,
        }
        local s = Scheduler.new({
            settings = settings,
            core = Core,
            wakeup_mgr = wm,
            is_kindle = true,
            powerd = powerd,
            is_charging = function() return false end,
            battery = function() return 80 end,
            wallpaper_selected = function() return true end,
            log = function(m) rec.logs[#rec.logs + 1] = m end,
        })
        assert.is_true(s:schedule(720))
        assert.is_function(rec.cb)
        return s, rec
    end

    it("sets the pending flag once", function()
        local s, rec = make()
        rec.cb()
        assert.is_true(s:consumeCyclePending())
        assert.is_false(s:consumeCyclePending())
    end)

    it("calls toggleSuspend exactly once", function()
        local _, rec = make()
        rec.cb()
        assert.equals(1, rec.toggle)
    end)

    it("never calls addTask or removeTasks", function()
        local _, rec = make()
        local add, remove = rec.add, rec.remove
        rec.cb()
        assert.equals(add, rec.add)
        assert.equals(remove, rec.remove)
    end)

    it("logs a raising toggleSuspend and keeps the pending flag", function()
        local s, rec = make(function() error("boom") end)
        assert.has_no.errors(function() rec.cb() end)
        assert.equals(1, #rec.logs)
        assert.truthy(rec.logs[1]:find("toggleSuspend failed", 1, true))
        assert.is_true(s:consumeCyclePending())
    end)
end)
