-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Layout model of the status strip drawn over the sleep screen.
-- Pure module: does not require KOReader. It works on numbers only. Text sizes
-- depend on the font, so the shell measures them and passes them in `metrics`.
-- The shell then only has to paint the rectangles this module returns.
--
-- All coordinates are screen pixels with the origin at the top left.
local Pet = require("ri_pet")

local Strip = {}

Strip.PADDING = 4
Strip.BORDER = 2
Strip.MAX_SPRITE_WIDTH_PERCENT = 25
Strip.MIN_BAR_W = 20

local P, B = Strip.PADDING, Strip.BORDER

--- Strip height with a Pet_Cell: the percent of the screen height, rounded
--- down (status-strip 2.4).
---@param screen_h integer
---@param percent integer
---@return integer
function Strip.fullHeight(screen_h, percent)
    return math.floor(screen_h * percent / 100)
end

--- Smallest height that holds one line of text, padding and the border.
---@param text_h integer
---@return integer
function Strip.minBatteryHeight(text_h)
    return text_h + 2 * P + B
end

--- Smallest height that holds two lines of text, padding and the border
--- (status-strip 2.8).
---@param text_h integer
---@return integer
function Strip.minPetHeight(text_h)
    return 2 * text_h + 3 * P + B
end

--- Height of the strip. Without a pet it is half of the full height, but never
--- below one readable line (status-strip 2.5).
---@param screen_h integer
---@param percent integer
---@param with_pet boolean
---@param text_h integer
---@return integer
function Strip.stripHeight(screen_h, percent, with_pet, text_h)
    local full = Strip.fullHeight(screen_h, percent)
    if with_pet then
        return full
    end
    return math.max(math.floor(full / 2), Strip.minBatteryHeight(text_h))
end

--- Filled width of a need bar (status-strip 4.3).
---@param value integer 0..100
---@param bar_w integer
---@return integer
function Strip.fillWidth(value, bar_w)
    return math.floor(value * bar_w / 100)
end

--- Largest integer scale at which the sprite fits the strip height (minus
--- padding above and below) and 25% of the screen width. 0 when none fits
--- (status-strip 5.2, 5.4).
---@param strip_h integer
---@param sprite_w integer
---@param sprite_h integer
---@param screen_w integer
---@return integer
function Strip.spriteScale(strip_h, sprite_w, sprite_h, screen_w)
    local by_height = math.floor((strip_h - 2 * P) / sprite_h)
    local by_width = math.floor(math.floor(screen_w * Strip.MAX_SPRITE_WIDTH_PERCENT / 100) / sprite_w)
    return math.max(0, math.min(by_height, by_width))
end

--- One rectangle per sprite block, in screen pixels (status-strip 5.3).
---@param sprite { blocks: table[] }
---@param scale integer
---@param x integer
---@param y integer
---@return { x: integer, y: integer, w: integer, h: integer, gray: integer }[]
function Strip.paintCommands(sprite, scale, x, y)
    local out = {}
    for i, b in ipairs(sprite.blocks) do
        out[i] = { x = x + b.x * scale, y = y + b.y * scale, w = b.w * scale, h = scale, gray = b.color }
    end
    return out
end

--- Text of the Battery_Cell: symbol, whole percent and, when given, the time
--- of the reading (status-strip 1.3, 1.9).
---@param battery { level: integer, symbol: string, time: string|nil }
---@return string
function Strip.batteryText(battery)
    local text = battery.symbol .. " " .. battery.level .. "%"
    if battery.time then
        text = text .. " " .. battery.time
    end
    return text
end

--- Text of the Evolution_Hint, or nil when nothing is to be shown
--- (strip-evolution 1.1 to 1.7). The ready text is the word followed by "!".
--- In "progress" mode, before it is ready, the text is the word, a space, the
--- percent and "%". The text follows `ready`, not `progress`.
---@param evolution { kind: "evolve"|"new_monster", ready: boolean, progress: integer }|nil
---@param mode "off"|"ready"|"progress"|nil
---@param words { evolve: string, new_monster: string }|nil  missing words mean no hint
---@return string|nil
function Strip.hintText(evolution, mode, words)
    if not evolution or (mode ~= "ready" and mode ~= "progress") then
        return nil
    end
    -- A caller that sets a mode but gives no words must not raise inside the
    -- layout: the whole strip would then be lost, not only the hint.
    if type(words) ~= "table" or type(words.evolve) ~= "string" or type(words.new_monster) ~= "string" then
        return nil
    end
    local word = evolution.kind == "new_monster" and words.new_monster or words.evolve
    if evolution.ready then
        return word .. "!"
    end
    if mode == "progress" then
        return word .. " " .. evolution.progress .. "%"
    end
    return nil
end

-- Builds the Pet_Cell for a strip of height `h` whose region (strip minus the
-- border) starts at `region_y`. Returns the pet model, or nil plus the reason.
local function buildPet(input, pet, rect, region_y, region_h, battery_w)
    local m = input.metrics
    local scale = 0
    if pet.sprite then
        scale = Strip.spriteScale(rect.h, pet.sprite.w, pet.sprite.h, input.screen_w)
    end
    local reason = "no room for the bars"
    local hint_text = Strip.hintText(pet.evolution, input.evolution_mode, input.words)
    local hint_w = m.hint_w or 0
    -- Attempt order (strip-evolution 3.4, 3.5): sprite with hint, sprite, then
    -- Pose_Symbol with hint (only when no sprite is usable), Pose_Symbol.
    local attempts = {}
    if scale >= 1 then
        if hint_text then attempts[#attempts + 1] = { true, true } end
        attempts[#attempts + 1] = { true, false }
        attempts[#attempts + 1] = { false, false }
    else
        if hint_text then attempts[#attempts + 1] = { false, true } end
        attempts[#attempts + 1] = { false, false }
    end
    for _, attempt in ipairs(attempts) do
        local use_sprite, use_hint = attempt[1], attempt[2]
        do
            local left_w = use_sprite and scale * pet.sprite.w or m.symbol_w
            local left_end = P + left_w
            if pet.needs_care then
                left_end = left_end + P + m.mark_w
            end
            local hint_x
            if use_hint then
                -- 8 px between the Care_Marker and the hint (strip-evolution 3.7).
                hint_x = left_end + P + (pet.needs_care and P or 0)
                left_end = hint_x + hint_w
            end
            local x0 = left_end + P
            local x1 = input.screen_w - P - (battery_w > 0 and (battery_w + P) or 0)
            local col_w = math.floor((x1 - x0) / 2)
            local bar_w = col_w - m.label_w - 2 * P
            if bar_w >= Strip.MIN_BAR_W then
                local row_h = math.floor((region_h - 2 * P) / 2)
                local model = {
                    label_w = m.label_w,
                    bar_w = bar_w,
                    bars = {},
                    pose_symbol = Pet.poseSymbol(pet.pose),
                }
                local keys = Pet.NEEDS -- fullness, happiness, energy, hygiene
                for i, key in ipairs(keys) do
                    local row = math.floor((i - 1) / 2)
                    local col = (i - 1) % 2
                    local cx = x0 + col * col_w
                    local cy = region_y + P + row * row_h + math.floor((row_h - m.text_h) / 2)
                    model.bars[i] = {
                        key = key,
                        label = input.labels[key],
                        value = pet.needs[key],
                        fill_w = Strip.fillWidth(pet.needs[key], bar_w),
                        label_rect = { x = cx, y = cy, w = m.label_w, h = m.text_h },
                        bar_rect = { x = cx + m.label_w + P, y = cy, w = bar_w, h = m.text_h },
                    }
                end
                local mid = region_y + math.floor(region_h / 2)
                if use_sprite then
                    local sw, sh = scale * pet.sprite.w, scale * pet.sprite.h
                    model.sprite = { scale = scale, x = P, y = region_y + math.floor((region_h - sh) / 2), w = sw, h = sh }
                    model.sprite.commands = Strip.paintCommands(pet.sprite, scale, model.sprite.x, model.sprite.y)
                    local icon = pet.sprite.icon
                    if icon then
                        local iw, ih = icon.w * scale, icon.h * scale
                        model.icon = { scale = scale, x = P + sw - iw, y = model.sprite.y, w = iw, h = ih }
                        model.icon.commands = Strip.paintCommands(icon, scale, model.icon.x, model.icon.y)
                    end
                else
                    model.symbol_rect = { x = P, y = mid - math.floor(m.text_h / 2), w = m.symbol_w, h = m.text_h }
                end
                if pet.needs_care then
                    model.care_rect = { x = P + left_w + P, y = mid - math.floor(m.text_h / 2), w = m.mark_w, h = m.text_h }
                end
                local hint_reason
                if use_hint then
                    model.hint = {
                        text = hint_text,
                        rect = { x = hint_x, y = mid - math.floor(m.text_h / 2), w = hint_w, h = m.text_h },
                    }
                elseif hint_text then
                    hint_reason = "no room for the evolution hint"
                end
                return model, nil, hint_reason
            end
        end
    end
    return nil, reason
end

--- Computes the strip model. Returns nil plus a reason when there is nothing
--- to draw (status-strip 1.8).
---@param input table  see the design document, StripInput
---@return table|nil model
---@return string|nil reason
function Strip.layout(input)
    local m = input.metrics
    local battery = input.battery
    local battery_w = battery and (m.battery_w or 0) or 0
    local full = Strip.fullHeight(input.screen_h, input.height_percent)
    local pet_reason

    local function frame(h)
        local y = input.position == "top" and 0 or input.screen_h - h
        local rect = { x = 0, y = y, w = input.screen_w, h = h }
        local border_y = input.position == "top" and (y + h - B) or y
        local region_y = input.position == "top" and y or (y + B)
        return rect, { y = border_y, h = B }, region_y, h - B
    end

    local model
    if input.pet then
        if full < Strip.minPetHeight(m.text_h) then
            pet_reason = "strip height is too small for the pet"
        else
            local rect, border, region_y, region_h = frame(full)
            local pet, why, hint_reason = buildPet(input, input.pet, rect, region_y, region_h, battery_w)
            if pet then
                model = { rect = rect, border = border, pet = pet, hint_reason = hint_reason }
                if battery then
                    model.battery_rect = {
                        x = input.screen_w - P - battery_w,
                        y = region_y + math.floor((region_h - m.text_h) / 2),
                        w = battery_w,
                        h = m.text_h,
                    }
                end
            else
                pet_reason = why
            end
        end
    end

    if not model then
        if not battery then
            return nil, pet_reason or "nothing to show"
        end
        local h = Strip.stripHeight(input.screen_h, input.height_percent, false, m.text_h)
        local rect, border, region_y, region_h = frame(h)
        model = {
            rect = rect,
            border = border,
            battery_rect = {
                x = math.floor((input.screen_w - battery_w) / 2),
                y = region_y + math.floor((region_h - m.text_h) / 2),
                w = battery_w,
                h = m.text_h,
            },
        }
    end
    if battery then
        model.battery_text = Strip.batteryText(battery)
    end
    model.pet_reason = pet_reason
    return model
end

return Strip
