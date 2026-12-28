-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Builds the status strip drawn over the random sleep screen.
--
-- Shell module. It gathers the inputs (settings, battery, pet status, text
-- sizes), asks the pure modules `ri_pet` and `ri_strip` what to draw, and hands
-- the resulting model to a small painter widget. Every KOReader dependency is
-- injected through `deps`, so the orchestration runs on a PC with fakes.
--
-- Failure policy: nothing here may stop the wake cycle. A bad pet falls back to
-- the battery alone, and build() returns nil plus a reason when no strip can be
-- drawn. Every log line starts with "RandomImage: strip:" (status-strip 6.13).
--
-- KOReader notes (taken from MyFriend.PET, which paints the same way; not yet
-- confirmed on the emulator, see spec status-strip task 0):
--   * the painter fills rectangles with Blitbuffer:paintRect(x, y, w, h, color);
--   * gray tones are built with Blitbuffer.Color8(value) (koreader-base has no
--     Blitbuffer.gray). The Kindle panel shows 16 gray levels, so neighbouring
--     tones may look the same;
--   * Screen:getWidth() and getHeight() already follow the rotation, so the
--     strip is built from the size in use when the image is drawn.
--
-- deps = {
--   settings   ri_settings instance (required)
--   strip      ri_strip module (required)
--   pet        ri_pet module (required)
--   translate  function(text) -> text
--   battery    function() -> { level, symbol }|nil     (nil: device has no battery)
--   pet_share  function() -> table|nil                 (pluginshare.myfriendpet)
--   clock      function() -> "HH:MM"
--   screen     { getWidth, getHeight }
--   measure    { height = function() -> px, width = function(text) -> px }
--   make_widget function(model) -> widget              (the painter)
--   log        function(msg)
-- }

local M = {}

M.LOG_PREFIX = "RandomImage: strip: "

local FONT_NAME, FONT_SIZE = "cfont", 17

local function noop() end

local Builder = {}
Builder.__index = Builder

--- Creates the strip builder.
---@param deps table
---@return table builder  has build() -> widget|nil, reason|nil
function M.new(deps)
    assert(deps and deps.settings and deps.strip and deps.pet, "settings, strip and pet required")
    assert(deps.screen and deps.measure and deps.make_widget, "screen, measure and make_widget required")
    return setmetatable({ deps = deps }, Builder)
end

function Builder:_log(msg)
    (self.deps.log or noop)(M.LOG_PREFIX .. msg)
end

local function widest(measure, texts)
    local w = 0
    for _, text in pairs(texts) do
        w = math.max(w, measure.width(text))
    end
    return w
end

-- Reads the battery. A failure or a device without a battery gives nil.
function Builder:_battery()
    local d = self.deps
    if not d.battery then return nil end
    local ok, b = pcall(d.battery)
    if not ok then
        self:_log("battery read failed: " .. tostring(b))
        return nil
    end
    if type(b) ~= "table" then return nil end
    -- A reading without a usable level or symbol must cost only the battery
    -- cell, not the whole strip (the text concatenation would raise).
    local level = b.level
    if type(level) ~= "number" or level ~= level or level < 0 or level > 100 then
        self:_log("battery level is not usable: " .. tostring(level))
        return nil
    end
    local battery = { level = math.floor(level), symbol = type(b.symbol) == "string" and b.symbol or "" }
    if d.settings:getStripTime() and d.clock then
        local okc, time = pcall(d.clock)
        if okc and type(time) == "string" then
            battery.time = time
        end
    end
    return battery
end

-- Reads and validates the pet. Called only when the Pet_Option is on, so the
-- share is never touched otherwise (status-strip 3.9, 6.1).
function Builder:_pet()
    local d = self.deps
    local okg, share = true, nil
    if d.pet_share then
        okg, share = pcall(d.pet_share)
    end
    if not okg then
        self:_log("pet share not readable: " .. tostring(share))
        return nil
    end
    local pet, reason, sprite_reason, evolution_reason = d.pet.read(share)
    if not pet then
        self:_log("pet not shown: " .. tostring(reason))
        return nil
    end
    if sprite_reason then
        self:_log("pet drawing rejected: " .. tostring(sprite_reason))
    end
    -- With the hint off the user asked not to hear about evolution at all.
    if evolution_reason and d.settings:getStripEvolution() ~= "off" then
        self:_log("pet evolution rejected: " .. tostring(evolution_reason))
    end
    return pet
end

-- Measures every text the layout needs. Sizes depend on the font, so they come
-- from the shell and the pure layout only sees numbers.
function Builder:_metrics(battery, labels, hint_text)
    local d = self.deps
    local measure, strip, pet = d.measure, d.strip, d.pet
    local symbols = {}
    for _, symbol in pairs(pet.POSE_SYMBOLS) do symbols[#symbols + 1] = symbol end
    return {
        text_h = measure.height(),
        label_w = widest(measure, labels),
        battery_w = battery and measure.width(strip.batteryText(battery)) or 0,
        symbol_w = widest(measure, symbols),
        mark_w = measure.width("!"),
        -- The layout reserves exactly the width of the text shown, so the
        -- bars only shrink while a hint exists. Same font as the Care_Marker.
        hint_w = hint_text and measure.width(hint_text) or 0,
    }
end

function Builder:_build()
    local d = self.deps
    local st = d.settings
    if not st:getStripEnabled() then
        return nil, "strip off"
    end

    local battery = self:_battery()
    local pet = st:getStripPet() and self:_pet() or nil
    local tr = d.translate or function(s) return s end
    local labels = {
        fullness = tr("Food"), happiness = tr("Mood"), energy = tr("Energy"), hygiene = tr("Bath"),
    }
    local mode = st:getStripEvolution()
    local words = { evolve = tr("Evo"), new_monster = tr("New") }
    local hint_text = pet and d.strip.hintText(pet.evolution, mode, words) or nil
    local model, reason = d.strip.layout({
        screen_w = d.screen:getWidth(),
        screen_h = d.screen:getHeight(),
        position = st:getStripPosition(),
        height_percent = st:getStripHeight(),
        battery = battery,
        pet = pet,
        metrics = self:_metrics(battery, labels, hint_text),
        labels = labels,
        evolution_mode = mode,
        words = words,
    })
    if not model then
        if pet then self:_log("not drawn: " .. tostring(reason)) end
        return nil, reason
    end
    if model.pet_reason then
        self:_log("pet not shown: " .. model.pet_reason)
    end
    if model.hint_reason then
        self:_log("evolution hint dropped: " .. model.hint_reason)
    end
    return d.make_widget(model)
end

--- Builds the strip widget for the current screen and settings.
---@return table|nil widget
---@return string|nil reason  why there is no widget (also set when it raised)
function Builder:build()
    local ok, widget, reason = pcall(self._build, self)
    if not ok then
        self:_log("build failed: " .. tostring(widget))
        return nil, "build failed"
    end
    return widget, reason
end

-- ---------------------------------------------------------------------------
-- KOReader side: real measure and painter. Required lazily, only on the device
-- or emulator.
-- ---------------------------------------------------------------------------

--- Fills in the KOReader-backed dependencies that `deps` does not provide.
---@param deps table
---@return table deps
function M.withKoreader(deps)
    local d = {}
    for k, v in pairs(deps or {}) do d[k] = v end
    local Blitbuffer = require("ffi/blitbuffer")
    local Font = require("ui/font")
    local Geom = require("ui/geometry")
    local TextWidget = require("ui/widget/textwidget")
    local Widget = require("ui/widget/widget")

    local face = Font:getFace(FONT_NAME, FONT_SIZE)
    local bold_face = Font:getFace("cfont", FONT_SIZE)

    d.measure = d.measure or {
        height = function()
            local tw = TextWidget:new{ text = "Ag", face = face }
            local h = tw:getSize().h
            tw:free()
            return h
        end,
        width = function(text)
            local tw = TextWidget:new{ text = text, face = face }
            local w = tw:getSize().w
            tw:free()
            return w
        end,
    }

    -- One gray tone from the contract's 0..255 value. koreader-base has no
    -- Blitbuffer.gray, so build the tone with Color8 directly.
    local function gray(value)
        return Blitbuffer.Color8(value)
    end

    local Painter = Widget:extend{ model = nil }

    function Painter:init()
        local m = self.model
        self.dimen = Geom:new{ x = 0, y = 0, w = m.rect.w, h = m.rect.h }
        -- OverlapGroup places the child at this offset inside the full screen.
        self.overlap_offset = { 0, m.rect.y }
        self.texts = {}
        local function text(str, rect, f)
            self.texts[#self.texts + 1] = { widget = TextWidget:new{ text = str, face = f or face }, rect = rect }
        end
        if m.battery_text then text(m.battery_text, m.battery_rect) end
        if m.pet then
            for _, bar in ipairs(m.pet.bars) do text(bar.label, bar.label_rect) end
            if m.pet.symbol_rect then text(m.pet.pose_symbol, m.pet.symbol_rect) end
            if m.pet.care_rect then text("!", m.pet.care_rect, bold_face) end
            if m.pet.hint then text(m.pet.hint.text, m.pet.hint.rect, bold_face) end
        end
    end

    function Painter:getSize()
        return self.dimen
    end

    function Painter:paintTo(bb, x, y)
        local m = self.model
        local ox, oy = x - m.rect.x, y - m.rect.y -- model coordinates are screen pixels
        local black = Blitbuffer.COLOR_BLACK
        bb:paintRect(x, y, m.rect.w, m.rect.h, Blitbuffer.COLOR_WHITE)
        bb:paintRect(ox + m.rect.x, oy + m.border.y, m.rect.w, m.border.h, black)
        for _, t in ipairs(self.texts) do
            t.widget:paintTo(bb, ox + t.rect.x, oy + t.rect.y)
        end
        if m.pet then
            for _, bar in ipairs(m.pet.bars) do
                local r = bar.bar_rect
                bb:paintRect(ox + r.x, oy + r.y, r.w, 1, black)
                bb:paintRect(ox + r.x, oy + r.y + r.h - 1, r.w, 1, black)
                bb:paintRect(ox + r.x, oy + r.y, 1, r.h, black)
                bb:paintRect(ox + r.x + r.w - 1, oy + r.y, 1, r.h, black)
                if bar.fill_w > 0 then
                    bb:paintRect(ox + r.x, oy + r.y + 2, bar.fill_w, r.h - 4, black)
                end
            end
            if m.pet.sprite then
                for _, c in ipairs(m.pet.sprite.commands) do
                    bb:paintRect(ox + c.x, oy + c.y, c.w, c.h, gray(c.gray))
                end
            end
            if m.pet.icon then
                for _, c in ipairs(m.pet.icon.commands) do
                    bb:paintRect(ox + c.x, oy + c.y, c.w, c.h, gray(c.gray))
                end
            end
        end
    end

    function Painter:free()
        for _, t in ipairs(self.texts or {}) do
            if t.widget.free then t.widget:free() end
        end
        self.texts = {}
    end

    d.make_widget = d.make_widget or function(model)
        return Painter:new{ model = model }
    end
    return d
end

return M
