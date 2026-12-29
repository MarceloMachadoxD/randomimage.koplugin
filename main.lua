-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- RandomImage plugin entry point.
-- Wires the pure modules (settings, core, cycle, i18n) to the KOReader shell
-- modules (menu, screensaver, scheduler). Every event handler is guarded, so a
-- failure is logged and KOReader keeps running (random-image-wake 9.5).
--
-- Credit: the wake cycle (RTC alarm, simulated resume, work in onResume, then
-- suspend again) is inspired by WeatherLockscreen by Andreas Losel (AGPL-3.0,
-- https://github.com/loeffner/WeatherLockscreen). Only the idea is reused. This
-- code is written independently.
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

-- KOReader loads plugins without adding their folder to package.path, so a plain
-- require("ri_core") could fail on some builds. Derive the folder from this
-- file's own path (debug.getinfo) and prepend it.
-- Make the plugin's own modules requirable, whatever the loader did to the path.
do
    local src = debug.getinfo(1, "S").source or ""
    local dir = src:match("^@(.*)[/\\][^/\\]*$")
    if dir and not package.path:find(dir .. "/?.lua", 1, true) then
        package.path = dir .. "/?.lua;" .. package.path
    end
end

local Settings = require("ri_settings")
local Core = require("ri_core")
local Cycle = require("ri_cycle")
local I18N = require("ri_i18n")
local Scheduler = require("ri_scheduler")
local Screensaver = require("ri_screensaver")
local RiStrip = require("ri_strip")
local RiPet = require("ri_pet")
local StripWidget = require("ri_strip_widget")
local Menu = require("ri_menu")

local WALLPAPER_TYPE = "randomimage"
local CYCLE_MARKER = "randomimage" -- placeholder "path": the saver picks the image itself

-- Shared by all plugin instances (FileManager and Reader each create one).
local shared
-- The instance that owns the pending wake-up; only it cancels tasks on close.
local active

local function log(msg)
    logger.warn(msg)
end

-- Progress line in crash.log (info level, visible without debug logging).
-- Wake cycles only happen on the device, so these lines are the way to see
-- where a cycle stops.
local function info(msg)
    logger.info("RandomImage: " .. tostring(msg))
end

-- Seconds to wait after painting the new image before suspending again, so the
-- e-ink panel finishes refreshing and the frame stays on screen while asleep.
local SETTLE_SECONDS = 5

-- After an RTC wake-up, KOReader closes the old sleep screen about 1 to 2
-- seconds later (Screensaver:close is delayed). A new image drawn before that
-- point lands on the old widget and is closed with it, which leaves the file
-- manager on screen. The cycle therefore waits until the sleep screen is gone,
-- polling every second for at most this many seconds.
local CLOSE_POLL_SECONDS = 1
local CLOSE_POLL_LIMIT = 10

-- Runs fn(...) and logs a failure instead of raising it. Every event handler goes
-- through this: an uncaught error in a plugin event could break KOReader itself.
local function guard(name, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        log("RandomImage: " .. name .. " failed: " .. tostring(result))
        return nil
    end
    return result
end

-- Composition root: creates every collaborator and wires them together, like a
-- Spring @Configuration class. KOReader modules are required here, inside the
-- function, so loading main.lua does not touch the device until the plugin runs.
local function build()
    local Device = require("device")
    local UIManager = require("ui/uimanager")
    local store = G_reader_settings

    local s = {}
    s.translate = I18N.forSettings(store)
    s.settings = Settings.new(store)

    local function powerd()
        return Device:getPowerDevice()
    end

    local function wallpaperSelected()
        return store:readSetting("screensaver_type") == WALLPAPER_TYPE
    end

    s.scheduler = Scheduler.new({
        settings = s.settings,
        core = Core,
        wakeup_mgr = Device.wakeup_mgr,
        is_kindle = function() return Device:isKindle() end,
        powerd = Device.powerd or powerd(),
        ui_manager = UIManager,
        plugin_share = require("pluginshare"),
        is_charging = function() return powerd():isCharging() == true end,
        battery = function() return powerd():getCapacity() end,
        wallpaper_selected = wallpaperSelected,
        on_timer = function()
            -- Charging timer: the screen is awake, so refresh without suspending.
            if s.runCycle then s.runCycle(false) end
        end,
        notify = function(text)
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new{ text = text })
        end,
        translate = s.translate,
        log = log,
        info = info,
    })

    -- Status strip over the image. A failure to set it up must not stop the
    -- plugin from loading, so the saver then simply runs without a strip.
    local strip = guard("strip setup", function()
        return StripWidget.new(StripWidget.withKoreader({
            settings = s.settings,
            strip = RiStrip,
            pet = RiPet,
            translate = s.translate,
            battery = function()
                if not Device:hasBattery() then return nil end
                local pd = powerd()
                local level = pd:getCapacity()
                return {
                    level = level,
                    symbol = pd:getBatterySymbol(pd:isCharged(), pd:isCharging(), level),
                }
            end,
            -- MyFriendPet publishes its read-only status here (contract version 1).
            pet_share = function() return require("pluginshare").myfriendpet end,
            clock = function() return os.date("%H:%M") end,
            screen = Device.screen,
            log = log,
        }))
    end)

    s.saver = Screensaver.new({
        settings = s.settings,
        core = Core,
        scheduler = s.scheduler,
        strip = strip,
        log = log,
    })

    -- Wake-cycle state: scheduler state plus the interval ri_cycle schedules with.
    function s.cycleState()
        local st = s.scheduler:state()
        st.interval_minutes = s.settings:getIntervalMinutes()
        return st
    end

    -- Runs one Wake_Cycle. With `suspend` false it never suspends (charging timer).
    function s.runCycle(suspend)
        info("wake cycle started (suspend=" .. tostring(suspend) .. ")")
        local result = Cycle.run({
            state = s.cycleState,
            pick = function() return CYCLE_MARKER end,
            show = function()
                -- The charging timer (suspend=false) fires while the user may be
                -- reading. Drawing then would put a modal sleep screen over the
                -- book, so it only refreshes a RandomImage screen already shown.
                -- The RTC cycle (suspend=true) always draws.
                local shown, reason = s.saver:showRandom(nil, { only_if_shown = not suspend })
                if not shown then
                    if reason == "skipped" then
                        info("timer cycle skipped: no RandomImage screen shown")
                        return
                    end
                    error("no image could be shown")
                end
            end,
            schedule = function(minutes) return s.scheduler:schedule(minutes) end,
            suspend = function()
                if suspend then
                    -- Wait for the panel to settle. Skip the suspend when the user
                    -- woke the device or changed the wallpaper in the meantime.
                    UIManager:scheduleIn(SETTLE_SECONDS, function()
                        if Device.screen_saver_mode and wallpaperSelected() then
                            info("suspending after the wake cycle")
                            powerd():toggleSuspend()
                        else
                            info("not suspending: the user is using the device")
                        end
                    end)
                end
            end,
            -- Stay awake when the user switched wallpaper, or when no suspend is wanted.
            user_woke = function()
                return not suspend or not wallpaperSelected()
            end,
            log = log,
        })
        info(string.format("wake cycle finished: shown=%s rescheduled=%s suspend_requested=%s",
            tostring(result.shown), tostring(result.rescheduled), tostring(result.suspended)))
        return result
    end

    -- Runs the RTC wake cycle once KOReader has finished closing the old sleep
    -- screen (Device.screen_saver_mode turns false), so the new image is drawn
    -- on a fresh widget that nothing closes afterwards.
    function s.runCycleWhenClosed()
        local waited = 0
        local function attempt()
            if Device.screen_saver_mode and waited < CLOSE_POLL_LIMIT then
                waited = waited + 1
                UIManager:scheduleIn(CLOSE_POLL_SECONDS, attempt)
                return
            end
            info("old sleep screen closed after " .. waited .. " s, running the cycle")
            guard("runCycle", s.runCycle, true)
        end
        attempt()
    end

    s.menu = Menu.new({
        settings = s.settings,
        core = Core,
        scheduler = s.scheduler,
        store = store,
        translate = s.translate,
        log = log,
        change_image = function()
            if not s.settings:getFolder() then
                return "nofolder"
            end
            if s.saver:showRandom() then
                return "ok"
            end
            return "noimages"
        end,
    })

    s.saver:install()
    return s
end

local RandomImage = WidgetContainer:extend{
    name = "randomimage",
    is_doc_only = false,
}

-- KOReader calls init() once per plugin instance: one for the file manager and
-- another for each opened book. `shared` makes sure build() runs only once.
function RandomImage:init()
    guard("init", function()
        if not shared then
            shared = build()
            shared.menu:patchWallpaperMenu()
            -- Name the entry in KOReader's menu order tables. With only a
            -- sorting_hint, MenuSorter appends it after "More tools". The
            -- tables are singletons, so one edit covers every menu built later.
            for _, module in ipairs({
                "ui/elements/reader_menu_order",
                "ui/elements/filemanager_menu_order",
            }) do
                guard("menu order " .. module, function()
                    Menu.insertInOrder(require(module), "randomimage")
                end)
            end
        end
        active = self
        if self.ui and self.ui.menu then
            self.ui.menu:registerToMainMenu(self)
        end
        shared.scheduler:refresh()
    end)
end

function RandomImage:addToMainMenu(menu_items)
    guard("addToMainMenu", function()
        shared.menu:addToMainMenu(menu_items)
        -- Fallback when the order table was not edited: the entry then lands
        -- at the end of the Tools tab instead of vanishing.
        menu_items.randomimage.sorting_hint = "tools"
    end)
end

-- Before sleeping: make sure the next wake-up is registered.
function RandomImage:onSuspend()
    guard("onSuspend", function()
        if not shared then return end
        info("onSuspend")
        shared.scheduler:refresh()
    end)
end

-- After waking. Two cases: our alarm fired (cycle pending, run the cycle and go
-- back to sleep) or the user pressed the power button (just cancel the alarm).
function RandomImage:onResume()
    guard("onResume", function()
        if not shared then return end
        local sched = shared.scheduler
        if sched:consumeCyclePending() then
            info("onResume: scheduled wake-up, waiting for the old sleep screen to close")
            shared.runCycleWhenClosed()
        elseif not sched:state().charging then
            info("onResume: user wake-up, cancelling the pending alarm")
            -- The user woke the device: drop the alarm so it cannot suspend
            -- the device while it is in use. onSuspend registers it again.
            sched:cancel()
        end
    end)
end

-- Charger events swap the RTC alarm for a UI timer, because a charging Kindle
-- never reaches deep suspend and the RTC would not fire.
function RandomImage:onCharging()
    guard("onCharging", function()
        if shared then shared.scheduler:onCharging() end
    end)
end

function RandomImage:onNotCharging()
    guard("onNotCharging", function()
        if shared then shared.scheduler:onNotCharging() end
    end)
end

function RandomImage:onCloseWidget()
    guard("onCloseWidget", function()
        if shared and active == self then
            shared.scheduler:cancel()
            active = nil
        end
    end)
end

return RandomImage
