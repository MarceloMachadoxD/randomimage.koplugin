-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Pure wake-cycle sequence for RandomImage. Does not require KOReader.
-- All side effects are injected through deps:
--   state()      -> { battery, threshold, charging, interval_minutes, ... }
--   pick()       -> path | nil
--   show(path)   -> displays the image
--   schedule(m)  -> registers the next alarm in m minutes
--   suspend()    -> puts the device back to sleep
--   user_woke()  -> true when the user woke the device or changed the wallpaper
--   log(msg)     -> optional logger
--
-- Reading guide (for readers new to Lua): `deps` is a plain table of functions,
-- the equivalent of an interface injected through a constructor. Tests pass
-- fakes, main.lua passes the real KOReader-backed functions. The flow is:
--   state -> (battery low? stop) -> pick -> show -> schedule -> (user awake? stay) -> suspend

local Cycle = {}

local DEFAULT_INTERVAL_MINUTES = 720

---@class RandomImageCycleDeps
---@field state fun(): table battery, threshold, charging, interval_minutes
---@field pick fun(): string|nil
---@field show fun(path: string)
---@field schedule fun(minutes: number): boolean
---@field suspend fun(): boolean
---@field user_woke fun(): boolean
---@field log? fun(msg: string)

--- Runs one Wake_Cycle. Never raises: every step is guarded, a failure is
--- logged, and the cycle still reaches the next alarm and suspend
--- (random-image-wake 6.2, 6.3, 7.2).
---@param deps RandomImageCycleDeps
---@return { shown: string|nil, suspended: boolean, rescheduled: boolean }
function Cycle.run(deps)
    local result = { shown = nil, suspended = false, rescheduled = false }
    deps = type(deps) == "table" and deps or {}

    local function log(msg)
        if type(deps.log) == "function" then pcall(deps.log, msg) end
    end

    -- Calls fn(...) and logs a failure. Returns ok, value.
    local function guarded(name, fn, ...)
        if type(fn) ~= "function" then
            log("randomimage: missing dependency " .. name)
            return false, nil
        end
        local ok, value = pcall(fn, ...)
        if not ok then
            log("randomimage: " .. name .. " failed: " .. tostring(value))
            return false, nil
        end
        return true, value
    end

    local ok_state, state = guarded("state", deps.state)
    if not ok_state or type(state) ~= "table" then state = {} end

    -- Battery rule (7.2): below threshold and not charging, sleep without a new alarm.
    local low_battery = type(state.battery) == "number"
        and type(state.threshold) == "number"
        and state.battery < state.threshold
        and not state.charging

    if not low_battery then
        local ok_pick, path = guarded("pick", deps.pick)
        if ok_pick and path ~= nil then
            local ok_show = guarded("show", deps.show, path)
            if ok_show then result.shown = path end
        end

        local minutes = state.interval_minutes
        if type(minutes) ~= "number" or minutes < 1 then
            minutes = DEFAULT_INTERVAL_MINUTES
        end
        result.rescheduled = (guarded("schedule", deps.schedule, minutes))
    end

    local ok_woke, woke = guarded("user_woke", deps.user_woke)
    if ok_woke and woke then
        return result -- the user is using the device: stay awake (6.3)
    end

    result.suspended = (guarded("suspend", deps.suspend))
    return result
end

return Cycle
