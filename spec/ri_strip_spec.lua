-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Strip = require("ri_strip")
local Pet = require("ri_pet")
local Gen = require("gen")
local SG = require("strip_gen")

local P, B = Strip.PADDING, Strip.BORDER

local function overlaps(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function inside(r, outer)
    return r.x >= outer.x and r.y >= outer.y and r.x + r.w <= outer.x + outer.w and r.y + r.h <= outer.y + outer.h
end

-- Fixed input for the example tests: the 600x800 screen of the Kindle 10th gen.
local function base(overrides)
    local input = {
        screen_w = 600, screen_h = 800, position = "bottom", height_percent = 9,
        battery = { level = 73, symbol = "=", time = nil },
        pet = nil,
        metrics = { text_h = 16, label_w = 50, battery_w = 70, symbol_w = 20, mark_w = 8 },
        labels = SG.LABELS,
    }
    for k, v in pairs(overrides or {}) do input[k] = v end
    if input.battery == false then input.battery = nil end -- false means "no battery"
    return input
end

local function samplePet(sprite, extra)
    local pet = {
        needs = { fullness = 10, happiness = 20, energy = 30, hygiene = 40 },
        pose = "happy", sleeping = false, needs_care = false, sprite = sprite,
    }
    for k, v in pairs(extra or {}) do pet[k] = v end
    return pet
end

local function block16()
    local blocks = {}
    for y = 0, 15 do blocks[#blocks + 1] = { x = 0, y = y, w = 16, color = 100 } end
    return { w = 16, h = 16, blocks = blocks }
end

describe("ri_strip", function()
    it("Feature: status-strip, Property 1: battery text shows the whole percent", function()
        -- **Validates: Requirements 1.3, 1.9**
        Gen.property("Feature: status-strip, Property 1", function(g)
            local time = g:bool() and "07:05" or nil
            local level = g:int(0, 100)
            local symbol = g:string(1, 3, "=+-#")
            local model = Strip.layout(SG.input(g, {
                battery = { level = level, symbol = symbol, time = time }, pet = nil,
            }))
            assert.is_truthy(model.battery_text:find(level .. "%", 1, true))
            assert.equals(time ~= nil, model.battery_text:find("07:05", 1, true) ~= nil)
        end)
    end)

    it("Feature: status-strip, Property 2: strip geometry", function()
        -- **Validates: Requirements 1.8, 2.1, 2.2, 2.3, 2.4, 2.5, 2.7, 2.8**
        Gen.property("Feature: status-strip, Property 2", function(g)
            local input = SG.input(g)
            local model, reason = Strip.layout(input)
            local th = input.metrics.text_h
            local full = Strip.fullHeight(input.screen_h, input.height_percent)
            if not model then
                assert.is_nil(input.battery)
                assert.is_string(reason)
                return
            end
            assert.equals(0, model.rect.x)
            assert.equals(input.screen_w, model.rect.w)
            if model.pet then
                assert.equals(full, model.rect.h)
                assert.is_true(full >= Strip.minPetHeight(th))
            else
                assert.equals(math.max(math.floor(full / 2), th + 2 * P + B), model.rect.h)
            end
            if input.position == "top" then
                assert.equals(0, model.rect.y)
                assert.equals(model.rect.h - B, model.border.y)
            else
                assert.equals(input.screen_h - model.rect.h, model.rect.y)
                assert.equals(model.rect.y, model.border.y)
            end
            assert.equals(B, model.border.h)
            assert.is_true(inside(model.rect, { x = 0, y = 0, w = input.screen_w, h = input.screen_h }))
            if full < Strip.minPetHeight(th) then
                assert.is_nil(model.pet)
            end
        end)
    end)

    it("Feature: status-strip, Property 5: need bars follow the contract order", function()
        -- **Validates: Requirements 4.1, 4.2, 4.7, 4.8, 4.9**
        local shown = 0
        Gen.property("Feature: status-strip, Property 5", function(g)
            local input = SG.input(g, { pet = SG.pet(g) })
            local model = Strip.layout(input)
            assert.same(model, Strip.layout(input)) -- deterministic
            if not (model and model.pet) then return end
            shown = shown + 1
            local bars = model.pet.bars
            assert.equals(4, #bars)
            for i, key in ipairs({ "fullness", "happiness", "energy", "hygiene" }) do
                assert.equals(key, bars[i].key)
                assert.equals(input.pet.needs[key], bars[i].value)
                assert.equals(model.pet.bar_w, bars[i].bar_rect.w)
                assert.equals(model.pet.label_w, bars[i].label_rect.w)
            end
            assert.is_true(model.pet.bar_w >= Strip.MIN_BAR_W)
            assert.equals(bars[1].bar_rect.y, bars[2].bar_rect.y)
            assert.equals(bars[3].bar_rect.y, bars[4].bar_rect.y)
            assert.is_true(bars[3].bar_rect.y > bars[1].bar_rect.y)
            assert.equals(bars[1].bar_rect.x, bars[3].bar_rect.x)
            assert.is_true(bars[2].bar_rect.x > bars[1].bar_rect.x)

            local asleep = { sleeping = not input.pet.sleeping }
            for k, v in pairs(input.pet) do if asleep[k] == nil then asleep[k] = v end end
            local other = Strip.layout({
                screen_w = input.screen_w, screen_h = input.screen_h, position = input.position,
                height_percent = input.height_percent, battery = input.battery, pet = asleep,
                metrics = input.metrics, labels = input.labels,
                evolution_mode = input.evolution_mode, words = input.words,
            })
            assert.same(model, other)
        end)
        assert.is_true(shown > 10, "generator produced too few pet strips: " .. shown)
    end)

    it("Feature: status-strip, Property 6: bar fill width", function()
        -- **Validates: Requirements 4.3, 4.4, 4.5**
        Gen.property("Feature: status-strip, Property 6", function(g)
            local bar_w = g:int(1, 400)
            local v = g:int(0, 100)
            local fill = Strip.fillWidth(v, bar_w)
            assert.equals(math.floor(v * bar_w / 100), fill)
            assert.is_true(fill >= 0 and fill <= bar_w)
            assert.equals(0, Strip.fillWidth(0, bar_w))
            assert.equals(bar_w, Strip.fillWidth(100, bar_w))
            if v < 100 then
                assert.is_true(Strip.fillWidth(v + 1, bar_w) >= fill)
            end
        end)
    end)

    it("Feature: status-strip, Property 7: sprite scale and fit", function()
        -- **Validates: Requirements 5.1, 5.2, 5.4, 5.5, 5.7**
        local drawn = 0
        Gen.property("Feature: status-strip, Property 7", function(g)
            local strip_h, sw, sh = g:int(20, 160), g:int(1, 64), g:int(1, 64)
            local screen_w = g:int(240, 1200)
            local expected = 0
            for s = 1, 200 do
                if s * sh <= strip_h - 2 * P and s * sw <= math.floor(screen_w * 25 / 100) then
                    expected = s
                end
            end
            assert.equals(expected, Strip.spriteScale(strip_h, sw, sh, screen_w))

            local input = SG.input(g, { pet = SG.pet(g) })
            local model = Strip.layout(input)
            if not (model and model.pet) then return end
            local pet = model.pet
            if pet.sprite then
                drawn = drawn + 1
                local want = Strip.spriteScale(model.rect.h, input.pet.sprite.w, input.pet.sprite.h, input.screen_w)
                assert.is_true(want >= 1)
                assert.equals(want, pet.sprite.scale)
                assert.equals(P, pet.sprite.x)
                assert.is_true(inside(pet.sprite, model.rect))
                local region_y = input.position == "top" and model.rect.y or model.rect.y + B
                local free_top = pet.sprite.y - region_y
                local free_bottom = (region_y + model.rect.h - B) - (pet.sprite.y + pet.sprite.h)
                assert.is_true(math.abs(free_top - free_bottom) <= 1)
                local icon = input.pet.sprite.icon
                assert.equals(icon ~= nil, pet.icon ~= nil)
                if icon then
                    assert.equals(pet.sprite.x + pet.sprite.w, pet.icon.x + pet.icon.w)
                    assert.equals(pet.sprite.y, pet.icon.y)
                    assert.equals(want, pet.icon.scale)
                end
            else
                assert.is_table(pet.symbol_rect)
                assert.equals(Pet.poseSymbol(input.pet.pose), pet.pose_symbol)
            end
        end)
        assert.is_true(drawn > 5, "generator drew too few sprites: " .. drawn)
    end)

    it("Feature: status-strip, Property 8: gray tone is preserved", function()
        -- **Validates: Requirements 5.3**
        Gen.property("Feature: status-strip, Property 8", function(g)
            local sprite = SG.sprite(g, false)
            local scale, x, y = g:int(1, 6), g:int(0, 100), g:int(0, 100)
            local cmds = Strip.paintCommands(sprite, scale, x, y)
            assert.equals(#sprite.blocks, #cmds)
            local area = { x = x, y = y, w = sprite.w * scale, h = sprite.h * scale }
            for i, c in ipairs(cmds) do
                assert.equals(sprite.blocks[i].color, c.gray)
                assert.is_true(inside(c, area))
            end
        end)
    end)

    it("Feature: status-strip, Property 12: no overlap and everything inside the strip", function()
        -- **Validates: Requirements 1.2, 4.1, 4.10, 5.1**
        Gen.property("Feature: status-strip, Property 12", function(g)
            local input = SG.input(g, { pet = g:bool() and SG.pet(g) or nil })
            local model = Strip.layout(input)
            if not model then return end
            local rects = { { name = "border", x = 0, y = model.border.y, w = input.screen_w, h = model.border.h } }
            local function add(name, r) if r then rects[#rects + 1] = { name = name, x = r.x, y = r.y, w = r.w, h = r.h } end end
            add("battery", model.battery_rect)
            if model.pet then
                add("sprite", model.pet.sprite)
                add("symbol", model.pet.symbol_rect)
                add("care", model.pet.care_rect)
                add("hint", model.pet.hint and model.pet.hint.rect)
                for _, bar in ipairs(model.pet.bars) do
                    add("label", bar.label_rect)
                    add("bar", bar.bar_rect)
                end
                assert.equals(input.pet.needs_care, model.pet.care_rect ~= nil)
                assert.is_true((model.pet.sprite ~= nil) ~= (model.pet.symbol_rect ~= nil))
            end
            for i, a in ipairs(rects) do
                assert.is_true(inside(a, model.rect), a.name .. " is outside the strip")
                for j = i + 1, #rects do
                    assert.is_false(overlaps(a, rects[j]), a.name .. " overlaps " .. rects[j].name)
                end
            end
        end)
    end)

    describe("layout examples", function()
        it("builds a battery-only strip with half height", function()
            local m = Strip.layout(base())
            assert.equals("= 73%", m.battery_text)
            assert.is_nil(m.pet)
            assert.equals(math.max(36, 16 + 2 * P + B), m.rect.h)
            assert.equals(800 - m.rect.h, m.rect.y)
        end)

        it("omits the battery cell when there is no battery", function()
            local m = Strip.layout(base({ battery = false, pet = samplePet(nil) }))
            assert.is_nil(m.battery_text)
            assert.is_nil(m.battery_rect)
            assert.is_table(m.pet)
        end)

        it("draws nothing when there is neither battery nor pet", function()
            local m, reason = Strip.layout(base({ battery = false }))
            assert.is_nil(m)
            assert.matches("nothing", reason)
        end)

        it("scales a 16x16 sprite by 4 in 72 px and puts the icon at the top right", function()
            local sprite = block16()
            sprite.icon = { w = 4, h = 4, blocks = { { x = 0, y = 0, w = 4, color = 0 } } }
            local m = Strip.layout(base({ pet = samplePet(sprite) }))
            assert.equals(72, m.rect.h)
            assert.equals(4, m.pet.sprite.scale)
            assert.equals(64, m.pet.sprite.w)
            assert.equals(m.pet.sprite.x + 64, m.pet.icon.x + m.pet.icon.w)
            assert.equals(m.pet.sprite.y, m.pet.icon.y)
            assert.equals(16, m.pet.icon.w)
        end)

        it("shrinks a wide sprite before falling back to the symbol", function()
            local wide = { w = 40, h = 16, blocks = { { x = 0, y = 0, w = 40, color = 1 } } }
            local m = Strip.layout(base({ pet = samplePet(wide) }))
            assert.equals(3, m.pet.sprite.scale) -- 4 by height, 3 by the 150 px width limit
            local huge = { w = 64, h = 64, blocks = { { x = 0, y = 0, w = 64, color = 1 } } }
            m = Strip.layout(base({ pet = samplePet(huge), screen_w = 240, screen_h = 320, height_percent = 15 }))
            assert.is_nil(m.pet and m.pet.sprite)
        end)

        it("shows the symbol when the pet has no sprite", function()
            local m = Strip.layout(base({ pet = samplePet(nil, { pose = "sleeping" }) }))
            assert.equals("z", m.pet.pose_symbol)
            assert.is_table(m.pet.symbol_rect)
        end)

        it("drops the pet when the strip is too small for two lines", function()
            local m = Strip.layout(base({ height_percent = 5, pet = samplePet(nil) }))
            assert.is_nil(m.pet)
            assert.matches("too small", m.pet_reason)
            assert.equals(26, m.rect.h) -- max(floor(40 / 2), 16 + 8 + 2)
        end)

        it("drops the pet when a wide label leaves no room for the bars", function()
            local metrics = { text_h = 16, label_w = 250, battery_w = 70, symbol_w = 20, mark_w = 8 }
            local m = Strip.layout(base({ pet = samplePet(nil), metrics = metrics }))
            assert.is_nil(m.pet)
            assert.matches("no room", m.pet_reason)
        end)

        it("shows the care marker only when the pet needs care", function()
            assert.is_nil(Strip.layout(base({ pet = samplePet(nil) })).pet.care_rect)
            assert.is_table(Strip.layout(base({ pet = samplePet(nil, { needs_care = true }) })).pet.care_rect)
        end)

        it("lays out a landscape screen", function()
            local m = Strip.layout(base({ screen_w = 800, screen_h = 600, pet = samplePet(block16()) }))
            assert.equals(54, m.rect.h) -- floor(600 * 9 / 100)
            assert.is_table(m.pet)
            assert.equals(2, m.pet.sprite.scale) -- floor((54 - 8) / 16)
        end)

        it("appends the time to the battery text", function()
            local m = Strip.layout(base({ battery = { level = 5, symbol = "!", time = "09:30" } }))
            assert.equals("! 5% 09:30", m.battery_text)
        end)
    end)
end)
