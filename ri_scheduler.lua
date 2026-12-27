-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- RTC alarm and charging timer for RandomImage.
--
-- Credit: the approach (a WakeupMgr task whose callback simulates a resume with
-- toggleSuspend, and a UIManager timer plus PluginShare.pause_auto_suspend while
-- charging) is inspired by "Active Sleep" in WeatherLockscreen by Andreas Losel
-- (AGPL-3.0, https://github.com/loeffner/WeatherLockscreen). Only the idea is
-- reused. This code is written independently.
--
-- Shell module, but every KOReader dependency is injected through `deps`, so a
-- mock wakeup manager can drive it on a PC. main.lua passes the real objects.
--
-- deps = {
--   settings           ri_settings instance (required)
--   core               ri_core module (required, uses shouldSchedule)
--   wakeup_mgr         object with addTask(seconds, cb) and removeTasks(epoch, cb)
--                      (Device.wakeup_mgr); nil when the device has none
--   is_kindle          boolean or function -> boolean (Device:isKindle())
--   powerd             object with toggleSuspend() (Device.powerd)
--   ui_manager         object with scheduleIn(seconds, cb) and unschedule(cb)
--   plugin_share       table shared between plugins (PluginShare)
--   is_charging        function -> boolean
--   battery            function -> integer|nil (battery level in percent)
--   wallpaper_selected function -> boolean (screensaver_type == "randomimage")
--   on_timer           function called when the charging timer fires
--   notify             function(text) shows a message to the user
--   translate          function(key) -> text (defaults to identity)
--   log                function(msg) (defaults to no-op)
--   info               function(msg) progress messages (defaults to no-op)
-- }

local Scheduler = {}
Scheduler.__index = Scheduler

-- Must match an entry in l10n/templates/koreader.pot.
Scheduler.MSG_UNSUPPORTED = "Scheduled wake-ups are not available on this device"

-- Constructor. Reading guide for readers new to Lua: `Scheduler.__index` plus
-- setmetatable below is how Lua builds a class. `self` is the instance.
function Scheduler.new(deps)
    assert(type(deps) == "table", "deps required")
    assert(deps.settings and deps.core, "settings and core required")
    local self = setmetatable({}, Scheduler)
    self.deps = deps
    self.cycle_pending = false
    self.charging_timer_active = false
    self.pause_saved = false -- true while we hold PluginShare.pause_auto_suspend
    self.pause_previous = nil

    -- One stable function object, so removeTasks can find our task again.
    self.alarm_callback = function()
        self:onAlarm()
    end
    self.timer_callback = function()
        self:onTimer()
    end
    return self
end

function Scheduler:_log(msg)
    if self.deps.log then
        self.deps.log(msg)
    end
end

-- Progress messages for field debugging. The RTC flow cannot be reproduced on a
-- PC, so these lines in KOReader's crash.log show where a wake cycle stops.
function Scheduler:_info(msg)
    if self.deps.info then
        pcall(self.deps.info, msg)
    end
end

function Scheduler:_translate(key)
    if self.deps.translate then
        return self.deps.translate(key)
    end
    return key
end

-- RTC wake-ups need a Kindle with a wakeup manager (random-image-wake 9.3).
function Scheduler:isSupported()
    local d = self.deps
    local kindle = d.is_kindle
    if type(kindle) == "function" then
        kindle = kindle()
    end
    return kindle == true and d.wakeup_mgr ~= nil
end

-- Text for the menu when wake-ups cannot work, nil when they can.
function Scheduler:unsupportedNote()
    if self:isSupported() then
        return nil
    end
    return self:_translate(Scheduler.MSG_UNSUPPORTED)
end

function Scheduler:_charging()
    local f = self.deps.is_charging
    return f ~= nil and f() == true
end

-- Builds the State used by Core.shouldSchedule.
function Scheduler:state()
    local d = self.deps
    local s = d.settings
    return {
        supported = self:isSupported(),
        enabled = s:getEnabled(),
        folder = s:getFolder(),
        wallpaper_selected = d.wallpaper_selected ~= nil and d.wallpaper_selected() == true,
        battery = d.battery and d.battery() or nil,
        threshold = s:getMinBattery(),
        charging = self:_charging(),
    }
end

function Scheduler:_removeAlarm()
    local wm = self.deps.wakeup_mgr
    if wm then
        local ok, err = pcall(wm.removeTasks, wm, nil, self.alarm_callback)
        if not ok then
            self:_log("RandomImage: removeTasks failed: " .. tostring(err))
        end
    end
end

function Scheduler:_stopTimer()
    if self.charging_timer_active then
        local ui = self.deps.ui_manager
        if ui then
            pcall(ui.unschedule, ui, self.timer_callback)
        end
        self.charging_timer_active = false
    end
end

-- Holds PluginShare.pause_auto_suspend while the charging timer runs.
function Scheduler:_holdAutoSuspend()
    local share = self.deps.plugin_share
    if share and not self.pause_saved then
        self.pause_previous = share.pause_auto_suspend
        share.pause_auto_suspend = true
        self.pause_saved = true
    end
end

function Scheduler:_releaseAutoSuspend()
    local share = self.deps.plugin_share
    if share and self.pause_saved then
        share.pause_auto_suspend = self.pause_previous
        self.pause_previous = nil
        self.pause_saved = false
    end
end

-- Removes the RTC task, the charging timer and the auto-suspend hold.
function Scheduler:cancel()
    self:_removeAlarm()
    self:_stopTimer()
    self:_releaseAutoSuspend()
end

-- Why two mechanisms: on battery, an RTC alarm wakes the Kindle from deep
-- suspend. While charging the device never deep-suspends, so the alarm would
-- never fire and a regular UI timer is used instead.
-- Registers the next wake-up `minutes` from now. Always leaves at most one
-- pending task of this plugin (random-image-wake 2.9, 4.4). While charging, the
-- device does not deep-suspend, so a UI timer replaces the RTC alarm.
function Scheduler:schedule(minutes)
    local d = self.deps
    if type(minutes) ~= "number" or minutes < 1 then
        return false
    end
    self:cancel()
    local seconds = minutes * 60
    self:_info(string.format("scheduling the next wake-up in %d s (charging=%s)",
        seconds, tostring(self:_charging())))

    if self:_charging() then
        local ui = d.ui_manager
        if not ui then
            return false
        end
        self:_holdAutoSuspend()
        ui:scheduleIn(seconds, self.timer_callback)
        self.charging_timer_active = true
        return true
    end

    local ok, err = pcall(d.wakeup_mgr.addTask, d.wakeup_mgr, seconds, self.alarm_callback)
    if not ok then
        self:_log("RandomImage: addTask failed: " .. tostring(err))
        return false
    end
    return true
end

-- Makes the pending wake-up match the current settings and device state.
-- Returns true when a wake-up is pending afterwards.
function Scheduler:refresh()
    local st = self:state()
    local should = self.deps.core.shouldSchedule(st)
    self:_info(string.format(
        "refresh: supported=%s enabled=%s folder=%s wallpaper=%s battery=%s threshold=%s charging=%s -> schedule=%s",
        tostring(st.supported), tostring(st.enabled), tostring(st.folder ~= nil),
        tostring(st.wallpaper_selected), tostring(st.battery), tostring(st.threshold),
        tostring(st.charging), tostring(should)))
    if should then
        return self:schedule(self.deps.settings:getIntervalMinutes())
    end
    self:cancel()
    return false
end

-- Runs inside KOReader's WakeupMgr callback, before the UI is back. Do no real
-- work here: only mark the cycle and simulate the resume, so onResume does it.
-- RTC alarm fired: ask main.lua to run a cycle on the next resume, and simulate
-- that resume (Kindle does not leave suspend by itself in this flow).
function Scheduler:onAlarm()
    self:_info("RTC alarm callback fired, simulating a resume")
    self.cycle_pending = true
    local p = self.deps.powerd
    if p then
        local ok, err = pcall(p.toggleSuspend, p)
        if not ok then
            self:_log("RandomImage: toggleSuspend failed: " .. tostring(err))
        end
    end
end

-- Charging timer fired: the screen is awake, so run the cycle callback
-- directly. The cycle registers the next wake-up through schedule/refresh.
function Scheduler:onTimer()
    self:_info("charging timer fired")
    self.charging_timer_active = false
    self:_releaseAutoSuspend()
    local f = self.deps.on_timer
    if f then
        local ok, err = pcall(f)
        if not ok then
            self:_log("RandomImage: timer cycle failed: " .. tostring(err))
        end
    end
end

-- Returns true once when an alarm marked a cycle as pending, then clears it.
function Scheduler:consumeCyclePending()
    local pending = self.cycle_pending
    self.cycle_pending = false
    return pending
end

-- Charger plugged in: switch from the RTC alarm to the UI timer.
function Scheduler:onCharging()
    return self:refresh()
end

-- Charger removed: restore the RTC alarm and auto-suspend (random-image-wake 4.3).
function Scheduler:onNotCharging()
    return self:refresh()
end

-- Shows the unsupported note once per call when wake-ups are unavailable.
-- Returns true when the note was shown.
function Scheduler:notifyIfUnsupported()
    local note = self:unsupportedNote()
    if note and self.deps.notify then
        self.deps.notify(note)
        return true
    end
    return false
end

return Scheduler
