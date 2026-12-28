-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Generators for the status-strip property tests.
local Pet = require("ri_pet")
local Strip = require("ri_strip")

local M = {}

function M.sprite(g, with_icon)
    local w, h = g:int(1, 64), g:int(1, 64)
    local s = { w = w, h = h, blocks = g:list(0, 10, function(gg)
        local x = gg:int(0, w - 1)
        return { x = x, y = gg:int(0, h - 1), w = gg:int(1, w - x), color = gg:int(0, 255) }
    end) }
    if with_icon then
        local iw, ih = g:int(1, w), g:int(1, h)
        s.icon = { w = iw, h = ih, blocks = { { x = 0, y = 0, w = iw, color = g:int(0, 255) } } }
    end
    return s
end

--- A normalized pet, as ri_pet.read would return it.
function M.pet(g)
    local status = {
        version = 1,
        needs = { fullness = g:int(0, 100), happiness = g:int(0, 100), energy = g:int(0, 100), hygiene = g:int(0, 100) },
        pose = g:pick({ "sleeping", "sad", "happy", "normal" }),
        sleeping = g:bool(),
        needs_care = g:bool(),
        sprite = g:bool() and M.sprite(g, g:bool()) or nil,
    }
    local pet = (Pet.normalize(status))
    if pet and g:bool() then
        pet.evolution = M.evolution(g)
    end
    return pet
end

--- A valid evolution, as ri_pet.normalize copies it.
function M.evolution(g)
    return {
        kind = g:pick({ "evolve", "new_monster" }),
        ready = g:bool(),
        progress = g:int(0, 100),
    }
end

M.WORDS = { evolve = "Evo", new_monster = "New" }

M.LABELS = { fullness = "Food", happiness = "Mood", energy = "Energy", hygiene = "Bath" }

--- A layout input. Sizes cover portrait and landscape screens.
function M.input(g, overrides)
    local portrait = g:bool()
    local a, b = g:int(240, 1200), g:int(320, 1600)
    local input = {
        screen_w = portrait and math.min(a, b) or math.max(a, b),
        screen_h = portrait and math.max(a, b) or math.min(a, b),
        position = g:pick({ "top", "bottom" }),
        height_percent = g:int(5, 15),
        battery = g:bool() and {
            level = g:int(0, 100),
            symbol = g:string(1, 3, "=+-#"),
            time = g:bool() and "12:34" or nil,
        } or nil,
        pet = g:bool() and M.pet(g) or nil,
        metrics = {
            text_h = g:int(8, 40),
            label_w = g:int(20, 120),
            battery_w = g:int(20, 160),
            symbol_w = g:int(8, 40),
            mark_w = g:int(4, 16),
        },
        labels = M.LABELS,
    }
    input.evolution_mode = g:pick({ "off", "ready", "progress" })
    input.words = M.WORDS
    for k, v in pairs(overrides or {}) do input[k] = v end
    if not (overrides and overrides.metrics) then
        local text = input.pet and Strip.hintText(input.pet.evolution, input.evolution_mode, input.words)
        input.metrics.hint_w = text and g:int(10, 120) or 0
    end
    return input
end

return M
