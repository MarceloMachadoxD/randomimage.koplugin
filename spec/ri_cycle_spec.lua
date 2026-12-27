-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Cycle = require("ri_cycle")

local function make(over)
    local calls = { shown = nil, scheduled = nil, suspended = 0, logs = 0 }
    local deps = {
        state = function() return { battery = 80, threshold = 20, charging = false, interval_minutes = 60 } end,
        pick = function() return "/img/a.png" end,
        show = function(p) calls.shown = p end,
        schedule = function(m) calls.scheduled = m end,
        suspend = function() calls.suspended = calls.suspended + 1 end,
        user_woke = function() return false end,
        log = function() calls.logs = calls.logs + 1 end,
    }
    for k, v in pairs(over or {}) do deps[k] = v end
    return deps, calls
end

describe("ri_cycle", function()
    it("shows, reschedules and suspends on the normal path", function()
        local deps, calls = make()
        local r = Cycle.run(deps)
        assert.equals("/img/a.png", r.shown)
        assert.is_true(r.rescheduled)
        assert.is_true(r.suspended)
        assert.equals(60, calls.scheduled)
        assert.equals(1, calls.suspended)
    end)

    it("suspends without scheduling when battery is low and not charging", function()
        local deps, calls = make({ state = function() return { battery = 5, threshold = 20, charging = false } end })
        local r = Cycle.run(deps)
        assert.is_nil(r.shown)
        assert.is_false(r.rescheduled)
        assert.is_true(r.suspended)
        assert.is_nil(calls.scheduled)
    end)

    it("keeps working when battery is low but charging", function()
        local deps = make({ state = function() return { battery = 5, threshold = 20, charging = true, interval_minutes = 30 } end })
        local r = Cycle.run(deps)
        assert.is_true(r.rescheduled)
    end)

    it("does not suspend when the user woke the device", function()
        local deps, calls = make({ user_woke = function() return true end })
        local r = Cycle.run(deps)
        assert.is_false(r.suspended)
        assert.is_true(r.rescheduled)
        assert.equals(0, calls.suspended)
    end)

    it("survives failures in pick and show and still reschedules and suspends", function()
        local deps = make({ pick = function() error("boom") end })
        local r = Cycle.run(deps)
        assert.is_nil(r.shown)
        assert.is_true(r.rescheduled)
        assert.is_true(r.suspended)

        deps = make({ show = function() error("boom") end })
        r = Cycle.run(deps)
        assert.is_nil(r.shown)
        assert.is_true(r.suspended)
    end)

    it("never raises with missing or failing dependencies", function()
        assert.has_no.errors(function() Cycle.run(nil) end)
        assert.has_no.errors(function() Cycle.run({}) end)
        local deps = make({ state = function() error("x") end, schedule = function() error("y") end })
        local r
        assert.has_no.errors(function() r = Cycle.run(deps) end)
        assert.is_false(r.rescheduled)
        assert.is_true(r.suspended)
    end)
end)
