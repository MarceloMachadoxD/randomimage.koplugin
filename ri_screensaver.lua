-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Screensaver.show wrapper and image widget for RandomImage.
--
-- Credit: wrapping Screensaver.show for a custom screensaver_type, and swapping
-- the content of a widget already on screen instead of closing it, follow the
-- pattern described by WeatherLockscreen by Andreas Losel (AGPL-3.0,
-- https://github.com/loeffner/WeatherLockscreen). Only the idea is reused. This
-- code is written independently.
--
-- Ownership: KOReader sets Screensaver.screensaver_widget for every wallpaper
-- type, so the field alone does not mean the widget is ours. Widgets created
-- here carry `randomimage_owned = true`, and only those are swapped in place.
--
-- Shell module. KOReader modules are required lazily (see defaultDeps), and
-- every dependency can be injected through `deps`, so tests can drive it
-- without KOReader.
--
-- deps = {
--   screensaver     the Screensaver table whose `show` is wrapped (required)
--   settings        ri_settings instance (required)
--   core            ri_core module (required)
--   reader_settings store with readSetting/saveSetting/isTrue (G_reader_settings)
--   fs              { list(dir) -> { {name=, is_dir=}, ... } }
--   rng             function(n) -> integer in 1..n
--   device          Device (screen_saver_mode flag)
--   screen          Device.screen (getWidth/getHeight)
--   ui_manager      UIManager (show, close, setDirty, isWidgetShown)
--   render_image    function(path) -> blitbuffer|nil (decodes an image file)
--   image_widget    ImageWidget class
--   saver_widget    ScreenSaverWidget class
--   blitbuffer      Blitbuffer module (COLOR_BLACK, COLOR_WHITE)
--   scheduler       optional; refresh() is called before an image is shown
--   strip           optional; object with build() -> widget|nil, reason (ri_strip_widget)
--   overlap_group   OverlapGroup class, used only when strip is set
--   geom            Geom class, used only when strip is set
--   log             function(msg)
-- }

local M = {}

M.TYPE = "randomimage"
M.FALLBACK_TYPE = "disable" -- "leave screen as is"

local function noop() end

-- Resolves KOReader modules. Only called on the device or emulator.
local function defaultDeps(deps)
    local d = {}
    for k, v in pairs(deps or {}) do d[k] = v end

    if d.screensaver == nil then d.screensaver = require("ui/screensaver") end
    if d.reader_settings == nil then d.reader_settings = G_reader_settings end
    if d.device == nil then d.device = require("device") end
    if d.screen == nil then d.screen = d.device.screen end
    if d.ui_manager == nil then d.ui_manager = require("ui/uimanager") end
    if d.log == nil then
        local logger = require("logger")
        d.log = function(msg) logger.warn(msg) end
    end
    if d.image_widget == nil then d.image_widget = require("ui/widget/imagewidget") end
    if d.saver_widget == nil then d.saver_widget = require("ui/widget/screensaverwidget") end
    if d.blitbuffer == nil then d.blitbuffer = require("ffi/blitbuffer") end
    if d.strip and d.overlap_group == nil then d.overlap_group = require("ui/widget/overlapgroup") end
    if d.strip and d.geom == nil then d.geom = require("ui/geometry") end
    if d.render_image == nil then
        local RenderImage = require("ui/renderimage")
        d.render_image = function(path)
            return RenderImage:renderImageFile(path, false)
        end
    end
    if d.fs == nil then
        local lfs = require("libs/libkoreader-lfs")
        d.fs = {
            list = function(dir)
                local entries = {}
                for name in lfs.dir(dir) do
                    if name ~= "." and name ~= ".." then
                        local attr = lfs.attributes(dir .. "/" .. name, "mode")
                        entries[#entries + 1] = { name = name, is_dir = attr == "directory" }
                    end
                end
                return entries
            end,
        }
    end
    if d.rng == nil then
        math.randomseed(os.time())
        d.rng = function(n) return math.random(n) end
    end
    return d
end

local Saver = {}
Saver.__index = Saver

-- Constructor. `deps` is merged with the real KOReader modules by defaultDeps,
-- so production code passes little and tests pass fakes.
function M.new(deps)
    local d = defaultDeps(deps)
    assert(d.settings and d.core, "settings and core required")
    local self = setmetatable({}, Saver)
    self.deps = d
    self.original_show = nil
    self.installed = false
    return self
end

function Saver:_log(msg)
    (self.deps.log or noop)(msg)
end

-- Background color from KOReader's "screensaver_img_background" option.
function Saver:_background()
    local d = self.deps
    local choice = d.reader_settings:readSetting("screensaver_img_background")
    local bb = d.blitbuffer
    if choice == "white" then
        return bb.COLOR_WHITE
    elseif choice == "none" then
        return nil
    end
    return bb.COLOR_BLACK
end

-- Builds the ImageWidget for a decoded blitbuffer, honoring the KOReader
-- options for stretching and rotating to best fit.
function Saver:_buildImage(bb)
    local d = self.deps
    local rs = d.reader_settings
    local sw, sh = d.screen:getWidth(), d.screen:getHeight()
    local iw, ih = bb:getWidth(), bb:getHeight()

    local angle = 0
    if rs:isTrue("screensaver_rotate_auto_for_best_fit") then
        local screen_portrait = sh >= sw
        local image_portrait = ih >= iw
        if screen_portrait ~= image_portrait then
            angle = 90
        end
    end

    local stretch = rs:isTrue("screensaver_stretch_images")
    local opts = {
        image = bb,
        image_disposable = true,
        file_do_cache = false,
        alpha = true,
        width = sw,
        height = sh,
        rotation_angle = angle,
        -- ImageWidget: nil fills the box, 0 fits it keeping the aspect ratio.
        scale_factor = (not stretch) and 0 or nil,
    }
    if stretch then
        local limit = rs:readSetting("screensaver_stretch_limit_percentage")
        if type(limit) == "number" then
            opts.stretch_limit_percentage = limit
        end
    end
    return d.image_widget:new(opts)
end

-- True when `ss.screensaver_widget` is set and shown, whoever created it.
-- KOReader fills this field for every wallpaper type (cover, message, other
-- plugins), so being set says nothing about who owns the widget.
function Saver:_anyWidgetShown(ss)
    local w = ss.screensaver_widget
    if w == nil then return false end
    local ui = self.deps.ui_manager
    if ui.isWidgetShown then
        return ui:isWidgetShown(w) and true or false
    end
    return true
end

-- True only when the widget on screen was created by this plugin
-- (randomimage_owned) and is still shown. `ss` defaults to the wrapped
-- Screensaver table.
---@param ss table|nil
---@return boolean
function Saver:isOnScreen(ss)
    ss = ss or self.deps.screensaver
    local w = ss.screensaver_widget
    if w == nil or not w.randomimage_owned then return false end
    return self:_anyWidgetShown(ss)
end

-- Same rule as isOnScreen, so the in-place swap never touches foreign widgets.
function Saver:_widgetOnScreen(ss)
    return self:isOnScreen(ss)
end

-- Decoding is the expensive step on a Kindle (limited RAM), so only the chosen
-- image stays in memory. Picks a loadable image and returns its path and widget, or nil.
-- Decoded images are kept only for the winner; failures are freed.
function Saver:_pickWidget()
    local d = self.deps
    local folder = d.settings:getFolder()
    if not folder then
        return nil, "no folder"
    end
    local candidates = d.core.listCandidates(d.fs, folder, d.settings:getSubfolders())
    if #candidates == 0 then
        return nil, "no images"
    end

    local decoded = {}
    local path = d.core.pickLoadable(candidates, d.settings:getLastImage(), d.rng, function(p)
        local bb = d.render_image(p)
        if bb then
            decoded[p] = bb
            return true
        end
        return false
    end)
    if not path then
        return nil, "all images failed"
    end

    local bb = decoded[path]
    decoded[path] = nil
    for _, other in pairs(decoded) do
        if other.free then pcall(other.free, other) end
    end
    local ok, widget = pcall(function() return self:_buildImage(bb) end)
    if not ok then
        if bb.free then pcall(bb.free, bb) end
        return nil, tostring(widget)
    end
    return path, widget
end

-- Puts the status strip over the image. The strip is an overlay: the image keeps
-- its size and position (status-strip 1.2). Any problem returns the image alone,
-- so the strip can never cost the user the wallpaper (status-strip 6.10). The
-- strip builder logs its own reasons, so a nil strip is not logged here.
function Saver:_compose(image)
    local d = self.deps
    if not d.strip then
        return image
    end
    local ok, strip = pcall(function() return d.strip:build() end)
    if not ok then
        self:_log("RandomImage: strip: build failed: " .. tostring(strip))
        return image
    end
    if not strip then
        return image
    end
    local composed, group = pcall(function()
        return d.overlap_group:new{
            dimen = d.geom:new{ x = 0, y = 0, w = d.screen:getWidth(), h = d.screen:getHeight() },
            image,
            strip,
        }
    end)
    if not composed then
        if strip.free then pcall(strip.free, strip) end
        self:_log("RandomImage: strip: compose failed: " .. tostring(group))
        return image
    end
    return group
end

-- Replaces the image of the widget already on screen, without closing it.
-- Closing a ScreenSaverWidget resets rotation and screen_saver_mode.
function Saver:_swapInPlace(ss, image)
    local ui = self.deps.ui_manager
    local sw = ss.screensaver_widget
    local frame = sw[1]
    if type(frame) ~= "table" then
        return false
    end
    local old = frame[1]
    frame[1] = image
    sw.widget = image
    if old and old.free then pcall(old.free, old) end
    ui:setDirty(sw, "full")
    return true
end

-- Shows a new random image. Returns true when an image is on screen, and
-- false (with "skipped" as second value when skipped on purpose) otherwise.
-- `ss` is the Screensaver table; it holds the widget in `screensaver_widget`.
-- `opts.only_if_shown`: draw only when a widget created by this plugin is on
-- screen (used by the charging timer so it never covers a book).
---@param ss table|nil
---@param opts table|nil
---@return boolean ok
---@return string|nil reason
function Saver:showRandom(ss, opts)
    local d = self.deps
    ss = ss or d.screensaver

    if opts and opts.only_if_shown and not self:isOnScreen(ss) then
        self:_log("RandomImage: skipped: no RandomImage screen is shown")
        return false, "skipped"
    end

    if d.scheduler and d.scheduler.refresh then
        local ok, err = pcall(d.scheduler.refresh, d.scheduler)
        if not ok then self:_log("RandomImage: scheduler refresh failed: " .. tostring(err)) end
    end

    -- A foreign widget (not created by us) is on screen. Swapping its content
    -- would corrupt it, and building a second widget would orphan it in the UI
    -- stack, so leave everything alone and let the caller fall back.
    local current = ss.screensaver_widget
    if current ~= nil and not current.randomimage_owned and self:_anyWidgetShown(ss) then
        self:_log("RandomImage: foreign screensaver widget on screen, not drawing")
        return false
    end

    local ok, path, widget = pcall(function() return self:_pickWidget() end)
    if not ok then
        self:_log("RandomImage: picking failed: " .. tostring(path))
        return false
    end
    if not path then
        self:_log("RandomImage: nothing to show (" .. tostring(widget) .. ")")
        return false
    end

    -- The strip is rebuilt on every draw, swaps included, so the battery shows the
    -- level at this wake-up (status-strip 1.6).
    widget = self:_compose(widget)

    if self:_widgetOnScreen(ss) and self:_swapInPlace(ss, widget) then
        d.settings:setLastImage(path)
        return true
    end

    -- Building or showing the widget can raise (for example low memory). Without
    -- the pcall the decoded image would leak, screen_saver_mode would stay true
    -- and the error would escape Screensaver.show.
    local prev_mode = d.device.screen_saver_mode
    local prev_widget = ss.screensaver_widget
    local built, err = pcall(function()
        d.device.screen_saver_mode = true
        local sw = d.saver_widget:new{
            widget = widget,
            background = self:_background(),
            covers_fullscreen = true,
        }
        sw.modal = true
        sw.dithered = true
        sw.randomimage_owned = true -- lets later swaps tell our widget from others
        ss.screensaver_widget = sw
        d.ui_manager:show(sw, "full")
    end)
    if not built then
        if widget and widget.free then pcall(widget.free, widget) end
        d.device.screen_saver_mode = prev_mode
        ss.screensaver_widget = prev_widget
        self:_log("RandomImage: showing the image failed: " .. tostring(err))
        return false
    end
    d.settings:setLastImage(path)
    return true
end

-- Used when no image could be shown (empty folder, all files corrupt). KOReader's
-- original show() does not know our type and could draw nothing, so we hand it
-- "disable" (leave the screen as is) and restore the setting right after.
-- Runs the original Screensaver.show with the type temporarily "disable".
function Saver:_fallback(ss, ...)
    local rs = self.deps.reader_settings
    local previous = rs:readSetting("screensaver_type")
    rs:saveSetting("screensaver_type", M.FALLBACK_TYPE)
    local ok, err = pcall(self.original_show, ss, ...)
    rs:saveSetting("screensaver_type", previous)
    if not ok then
        self:_log("RandomImage: original screensaver failed: " .. tostring(err))
    end
end

-- Monkey patching: Lua tables are mutable, so replacing ss.show is how the plugin
-- hooks KOReader without editing its code (like a proxy around a bean). The
-- original function is kept so other screensaver types behave exactly as before.
-- Wraps Screensaver.show once. Other screensaver types run unchanged.
function Saver:install()
    if self.installed then return false end
    local d = self.deps
    local ss = d.screensaver
    self.original_show = ss.show
    local this = self

    ss.show = function(ss_self, ...)
        local rs = this.deps.reader_settings
        if rs:readSetting("screensaver_type") ~= M.TYPE then
            return this.original_show(ss_self, ...)
        end
        local shown = this:showRandom(ss_self)
        if not shown then
            this:_fallback(ss_self, ...)
        end
    end
    self.installed = true
    return true
end

function Saver:uninstall()
    if not self.installed then return end
    self.deps.screensaver.show = self.original_show
    self.installed = false
end

return M
