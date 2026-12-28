-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Property test for the Evolution_Hint text (strip-evolution).
local Strip = require("ri_strip")
local Gen = require("gen")

local KINDS = { "evolve", "new_monster" }
local MODES = { "off", "ready", "progress" }

-- Words are random, distinct per kind, so a swap of the two is detected.
local function genWords(g)
    return {
        evolve = "E" .. g:string(1, 6, "abcdefghij"),
        new_monster = "N" .. g:string(1, 6, "klmnopqrst"),
    }
end

describe("ri_strip.hintText", function()
    -- Feature: strip-evolution, Property 1
    -- **Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7**
    it("follows mode, ready, kind and progress (Property 1)", function()
        Gen.property("Feature: strip-evolution, Property 1", function(g)
            local words = genWords(g)
            local mode = g:pick(MODES)
            local evolution = nil
            if g:int(1, 5) > 1 then
                evolution = {
                    kind = g:pick(KINDS),
                    ready = g:bool(),
                    progress = g:int(0, 100),
                }
                if g:bool() then
                    -- unused fields must not matter
                    evolution.remaining = g:int(0, 999)
                    evolution.unit = g:pick({ "pages", "days" })
                end
            end

            local got = Strip.hintText(evolution, mode, words)

            if mode == "off" or evolution == nil then
                assert(got == nil, "expected nil for off or missing evolution, got " .. tostring(got))
                return
            end
            local word = evolution.kind == "evolve" and words.evolve or words.new_monster
            if mode == "ready" then
                local want = evolution.ready and (word .. "!") or nil
                assert(got == want, string.format("ready mode: want %s got %s", tostring(want), tostring(got)))
            else
                local want = evolution.ready and (word .. "!")
                    or (word .. " " .. evolution.progress .. "%")
                assert(got == want, string.format("progress mode: want %s got %s", want, tostring(got)))
            end
        end)
    end)

    it("returns no text instead of raising when the words are missing or malformed", function()
        local e = { kind = "evolve", ready = true, progress = 100 }
        for _, mode in ipairs({ "ready", "progress" }) do
            assert.is_nil(Strip.hintText(e, mode, nil))
            assert.is_nil(Strip.hintText(e, mode, {}))
            assert.is_nil(Strip.hintText(e, mode, { evolve = "Evo" }))
            assert.is_nil(Strip.hintText(e, mode, { evolve = "Evo", new_monster = 7 }))
            assert.is_nil(Strip.hintText(e, mode, "Evo"))
        end
    end)

    it("shows Evo 60% in progress mode and nothing in ready mode", function()
        local words = { evolve = "Evo", new_monster = "New" }
        local e = { kind = "evolve", ready = false, progress = 60 }
        assert.are.equal("Evo 60%", Strip.hintText(e, "progress", words))
        assert.is_nil(Strip.hintText(e, "ready", words))
        e.ready = true
        assert.are.equal("Evo!", Strip.hintText(e, "ready", words))
    end)
end)

describe("ri_strip.layout without a hint", function()
    local StripGen = require("strip_gen")
    local function without(model)
        if not model then return nil end
        local copy = {}
        for k, v in pairs(model) do copy[k] = v end
        copy.hint_reason = nil
        return copy
    end
    -- Feature: strip-evolution, Property 5
    -- **Validates: Requirements 3.3, 3.8**
    it("equals the model with the mode off when there is no hint (Property 5)", function()
        local checked = 0
        Gen.property("Feature: strip-evolution, Property 5", function(g)
            local input = StripGen.input(g)
            local model, reason = Strip.layout(input)
            if model and model.pet and model.pet.hint then
                return -- a hint is shown: not this property
            end
            checked = checked + 1
            local off = {}
            for k, v in pairs(input) do off[k] = v end
            off.evolution_mode = "off"
            off.metrics = {}
            for k, v in pairs(input.metrics) do off.metrics[k] = v end
            off.metrics.hint_w = 0
            local off_model, off_reason = Strip.layout(off)
            assert.are.same(without(off_model), without(model))
            assert.are.equal(off_reason, reason)
            assert.is_nil(off_model and off_model.hint_reason)
        end)
        assert(checked > 0, "no iteration without a hint")
    end)
end)

describe("ri_strip.layout with an evolution hint", function()
    local WORDS = { evolve = "Evo", new_monster = "New" }
    local LABELS = { fullness = "Food", happiness = "Mood", energy = "Energy", hygiene = "Bath" }
    local function sprite()
        return { w = 4, h = 4, blocks = { { x = 0, y = 0, w = 4, color = 0 } } }
    end
    local function input(over)
        local pet = {
            needs = { fullness = 10, happiness = 20, energy = 30, hygiene = 40 },
            pose = "happy", sleeping = false, needs_care = false, sprite = sprite(),
            evolution = { kind = "evolve", ready = true, progress = 100 },
        }
        local i = {
            screen_w = 600, screen_h = 800, position = "bottom", height_percent = 9,
            battery = { level = 50, symbol = "=" },
            pet = pet, labels = LABELS, words = WORDS, evolution_mode = "ready",
            metrics = { text_h = 16, label_w = 50, battery_w = 70, symbol_w = 20, mark_w = 8, hint_w = 30 },
        }
        for k, v in pairs(over or {}) do i[k] = v end
        return i
    end

    -- Feature: strip-evolution, robustness
    it("keeps the pet and draws no hint when the words are missing", function()
        local i = input()
        i.words = nil
        local m = Strip.layout(i)
        assert.is_table(m)
        assert.is_table(m.pet)
        assert.is_nil(m.pet.hint)
        assert.is_nil(m.hint_reason)
    end)

    -- Feature: strip-evolution, Property 1 and 2 (examples)
    -- **Validates: Requirements 1.1**
    it("shows Evo! when evolve is ready in ready mode", function()
        local m = Strip.layout(input())
        assert.are.equal("Evo!", m.pet.hint.text)
        assert.are.equal(30, m.pet.hint.rect.w)
        assert.is_nil(m.hint_reason)
        -- sprite is 64 px wide at x=4, so the hint starts at 72 (one padding)
        assert.are.equal(72, m.pet.hint.rect.x)
    end)

    -- **Validates: Requirements 1.2, 3.3**
    it("shows no hint when not ready in ready mode, same rectangles as off", function()
        local i = input()
        i.pet.evolution.ready = false
        i.pet.evolution.progress = 60
        local m = Strip.layout(i)
        assert.is_nil(m.pet.hint)
        assert.is_nil(m.hint_reason)
        local off = input({ evolution_mode = "off" })
        off.pet.evolution.ready = false
        off.pet.evolution.progress = 60
        off.metrics.hint_w = 0
        assert.are.same(Strip.layout(off), m)
    end)

    -- **Validates: Requirements 1.3**
    it("shows Evo 60% when not ready in progress mode", function()
        local i = input({ evolution_mode = "progress" })
        i.pet.evolution.ready = false
        i.pet.evolution.progress = 60
        i.metrics.hint_w = 60
        local m = Strip.layout(i)
        assert.are.equal("Evo 60%", m.pet.hint.text)
        assert.are.equal(60, m.pet.hint.rect.w)
    end)

    -- **Validates: Requirements 1.5**
    it("shows New! for a ready new_monster", function()
        local i = input()
        i.pet.evolution.kind = "new_monster"
        local m = Strip.layout(i)
        assert.are.equal("New!", m.pet.hint.text)
    end)

    -- **Validates: Requirements 1.4**
    it("shows Evo 100% when progress is 100 but not ready", function()
        local i = input({ evolution_mode = "progress" })
        i.pet.evolution.ready = false
        i.metrics.hint_w = 60
        local m = Strip.layout(i)
        assert.are.equal("Evo 100%", m.pet.hint.text)
    end)

    -- **Validates: Requirements 3.7**
    it("keeps 8 px between the care marker and the hint", function()
        local i = input()
        i.pet.needs_care = true
        local m = Strip.layout(i)
        local care, hint = m.pet.care_rect, m.pet.hint.rect
        assert.are.equal(8, hint.x - (care.x + care.w))
    end)

    -- **Validates: Requirements 3.5**
    it("drops the hint and keeps the sprite on a narrow screen", function()
        local i = input({ screen_w = 300, battery = false })
        i.metrics.hint_w = 120
        local m = Strip.layout(i)
        assert.is_nil(m.pet.hint)
        assert.is_not_nil(m.pet.sprite)
        assert.is_string(m.hint_reason)
        assert.is_true(m.pet.bar_w >= Strip.MIN_BAR_W)
    end)

    -- **Validates: Requirements 3.5, 3.6**
    it("replaces the sprite by the symbol after the hint was dropped", function()
        local i = input({ screen_w = 200, battery = false })
        local m = Strip.layout(i)
        assert.is_nil(m.pet.hint)
        assert.is_nil(m.pet.sprite)
        assert.is_not_nil(m.pet.symbol_rect)
        assert.is_string(m.hint_reason)
        assert.is_true(m.pet.bar_w >= Strip.MIN_BAR_W)
    end)
end)

describe("ri_strip.layout hint placement", function()
    local StripGen = require("strip_gen")
    local function overlaps(a, b)
        return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
    end
    local function inside(r, outer)
        return r.x >= outer.x and r.y >= outer.y and r.x + r.w <= outer.x + outer.w
            and r.y + r.h <= outer.y + outer.h
    end
    -- Feature: strip-evolution, Property 2
    -- **Validates: Requirements 1.9, 3.1, 3.4, 3.5, 3.6, 3.7**
    it("places the hint inside the strip and drops it before the sprite (Property 2)", function()
        local shown, dropped, replaced, with_care = 0, 0, 0, 0
        Gen.property("Feature: strip-evolution, Property 2", function(g)
            -- Bias towards a wanted hint: a ready evolution and a mode that shows it.
            local pet = StripGen.pet(g)
            if pet then
                pet.evolution = StripGen.evolution(g)
                pet.evolution.ready = g:int(1, 3) > 1
            end
            if pet and not pet.sprite and g:bool() then
                pet.sprite = StripGen.sprite(g, false)
            end
            local input = StripGen.input(g, { pet = pet, evolution_mode = g:pick({ "ready", "progress", "progress" }) })
            -- Narrow screens (half of the cases) force the sprite-to-symbol fallback.
            if g:bool() then input.screen_w = g:int(120, 300) end
            -- Two targeted scenarios, so the coverage checks below do not depend on
            -- the seed. Both use a tall screen and short text, so the pet is drawn.
            local scenario
            local roll = pet and g:int(1, 3) or 0
            if roll == 1 then
                -- A usable sprite (scale >= 1) squeezed so that its bars are under
                -- 20 px while the symbol leaves room: the hint must go first, then
                -- the sprite. label_w is chosen from the layout formulas.
                scenario = "squeeze"
                input.screen_w = g:int(200, 256)
                input.screen_h = g:int(600, 900)
                input.height_percent = g:int(8, 15)
                input.battery = nil
                input.metrics.text_h = g:int(8, 16)
                pet.needs_care = false
                pet.evolution = { kind = g:pick({ "evolve", "new_monster" }), ready = true, progress = g:int(0, 100) }
                input.evolution_mode = g:pick({ "ready", "progress" })
                local sprite_w = math.floor(input.screen_w / 4)
                pet.sprite = { w = sprite_w, h = g:int(1, 8), blocks = {} }
                local symbol_w = g:int(8, 14)
                input.metrics.symbol_w = symbol_w
                local pad = Strip.PADDING
                local x1 = input.screen_w - pad
                local col_sprite = math.floor((x1 - (2 * pad + sprite_w)) / 2)
                local col_symbol = math.floor((x1 - (2 * pad + symbol_w)) / 2)
                -- label_w >= lo: the sprite attempt leaves bars under MIN_BAR_W.
                -- label_w <= hi: the symbol attempt leaves bars of MIN_BAR_W or more.
                local lo = col_sprite - 2 * pad - (Strip.MIN_BAR_W - 1)
                local hi = col_symbol - 2 * pad - Strip.MIN_BAR_W
                input.metrics.label_w = g:int(math.max(lo, 1), hi)
            elseif roll == 2 then
                -- A wide screen where the hint fits next to the care marker.
                scenario = "roomy"
                input.screen_w = g:int(500, 800)
                input.screen_h = g:int(600, 900)
                input.height_percent = g:int(9, 15)
                input.metrics.text_h = g:int(8, 16)
                pet.needs_care = true
                pet.evolution = { kind = g:pick({ "evolve", "new_monster" }), ready = true, progress = g:int(0, 100) }
                input.evolution_mode = g:pick({ "ready", "progress" })
            end
            local text = pet and Strip.hintText(pet.evolution, input.evolution_mode, input.words)
            -- Wide hints force the fallback; narrow ones fit.
            if scenario == "squeeze" then
                input.metrics.hint_w = g:int(150, 600)
            elseif scenario == "roomy" then
                input.metrics.hint_w = g:int(20, 60)
            else
                input.metrics.hint_w = text and (g:bool() and g:int(10, 120) or g:int(150, 600)) or 0
            end

            local model = Strip.layout(input)
            if not model or not model.pet then return end
            local mp = model.pet
            local P = Strip.PADDING

            -- The hint never changes the strip height (1.9).
            local base_in = {}
            for k, v in pairs(input) do base_in[k] = v end
            base_in.evolution_mode = "off"
            local base_model = Strip.layout(base_in)
            if base_model then
                assert.are.equal(base_model.rect.h, model.rect.h)
            end

            assert.is_true(mp.bars[1].bar_rect.w >= Strip.MIN_BAR_W, "bars narrower than 20 px")

            if mp.hint then
                shown = shown + 1
                assert.is_not_nil(text)
                assert.are.equal(text, mp.hint.text)
                assert.are.equal(input.metrics.hint_w, mp.hint.rect.w)
                assert.is_nil(model.hint_reason)
                local h = mp.hint.rect
                assert.is_true(inside(h, model.rect), "hint is outside the strip")
                local left = mp.sprite or mp.symbol_rect
                assert.is_true(h.x >= left.x + left.w, "hint is not right of the drawing")
                if mp.care_rect then
                    with_care = with_care + 1
                    assert.is_true(h.x >= mp.care_rect.x + mp.care_rect.w + 2 * P, "gap to the care marker below 8 px")
                end
                local others = { model.battery_rect, mp.sprite, mp.symbol_rect, mp.care_rect }
                for _, bar in ipairs(mp.bars) do
                    others[#others + 1] = bar.label_rect
                    others[#others + 1] = bar.bar_rect
                end
                for _, r in pairs(others) do
                    assert.is_false(overlaps(h, r), "hint overlaps another rectangle")
                end
            elseif text then
                dropped = dropped + 1
                assert.is_not_nil(model.hint_reason, "hint dropped without a reason")
                -- The hint goes before the sprite does (3.5): when a usable sprite
                -- is replaced by the symbol, the hint was already dropped.
                local usable = input.pet.sprite
                    and Strip.spriteScale(model.rect.h, input.pet.sprite.w, input.pet.sprite.h, input.screen_w) >= 1
                if usable and mp.symbol_rect then
                    replaced = replaced + 1
                    assert.is_nil(mp.hint, "hint kept while the usable sprite was replaced")
                    assert.is_not_nil(model.hint_reason, "no hint_reason after the sprite was replaced")
                end
            else
                assert.is_nil(model.hint_reason)
            end
        end)
        assert(shown >= 5, "too few cases with a hint shown: " .. shown)
        assert(dropped >= 5, "too few cases with a hint dropped: " .. dropped)
        assert(replaced >= 3, "too few cases with a usable sprite replaced by the symbol: " .. replaced)
        assert(with_care >= 3, "too few cases with hint and care marker: " .. with_care)
    end)
end)
