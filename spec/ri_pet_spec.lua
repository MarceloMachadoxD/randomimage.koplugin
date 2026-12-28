-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Pet = require("ri_pet")
local Gen = require("gen")

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[deepCopy(k)] = deepCopy(x) end
    return out
end

local function deepEqual(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not deepEqual(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local function genSprite(g, with_icon)
    local w, h = g:int(1, 64), g:int(1, 64)
    local s = { w = w, h = h, blocks = g:list(0, 12, function(gg)
        local x = gg:int(0, w - 1)
        return { x = x, y = gg:int(0, h - 1), w = gg:int(1, w - x), color = gg:int(0, 255) }
    end) }
    if with_icon then
        local iw, ih = g:int(1, w), g:int(1, h)
        s.icon = { w = iw, h = ih, blocks = { { x = 0, y = 0, w = iw, color = g:int(0, 255) } } }
    end
    return s
end

local function genStatus(g)
    return {
        version = 1,
        needs = { fullness = g:int(0, 100), happiness = g:int(0, 100), energy = g:int(0, 100), hygiene = g:int(0, 100) },
        pose = g:pick({ "sleeping", "sad", "happy", "normal" }),
        sleeping = g:bool(),
        needs_care = g:bool(),
        departed = false,
        sprite = g:bool() and genSprite(g, g:bool()) or nil,
    }
end

describe("ri_pet", function()
    it("Feature: status-strip, Property 9: pose symbol", function()
        -- **Validates: Requirements 5.6**
        assert.equals("z", Pet.poseSymbol("sleeping"))
        assert.equals(":(", Pet.poseSymbol("sad"))
        assert.equals(":)", Pet.poseSymbol("happy"))
        assert.equals(":|", Pet.poseSymbol("normal"))
        Gen.property("Feature: status-strip, Property 9", function(g)
            local other = g:pick({ g:string(0, 10), 42, true, false, {}, "Sleeping", "" })
            assert.equals(":|", Pet.poseSymbol(other))
            assert.equals(":|", Pet.poseSymbol(nil))
        end)
    end)

    it("Feature: status-strip, Property 10: invalid status degrades without raising", function()
        -- **Validates: Requirements 5.8, 6.4, 6.6, 6.7, 6.12, 6.14**
        Gen.property("Feature: status-strip, Property 10", function(g)
            local st = genStatus(g)
            local pet = Pet.normalize(deepCopy(st))
            assert.is_table(pet)

            local bad = deepCopy(st)
            bad.version = g:pick({ 0, 2, "1", true, 1.5 })
            local p, why = Pet.normalize(bad)
            assert.is_nil(p)
            assert.is_string(why)

            bad = deepCopy(st)
            bad.departed = true
            p, why = Pet.normalize(bad)
            assert.is_nil(p)
            assert.is_string(why)

            local need = g:pick(Pet.NEEDS)
            bad = deepCopy(st)
            bad.needs[need] = g:pick({ -1, 101, 50.5, "50", true, {}, 0 / 0, 1 / 0 })
            p, why = Pet.normalize(bad)
            assert.is_nil(p)
            assert.is_string(why)

            bad = deepCopy(st)
            bad.needs[need] = nil
            p, why = Pet.normalize(bad)
            assert.is_nil(p)

            assert.is_nil(Pet.normalize(g:pick({ 5, "x", true })))

            -- a corrupted sprite keeps the needs and drops only the sprite
            local sp = deepCopy(st)
            sp.sprite = genSprite(g, false)
            local mutate = g:int(1, 5)
            if mutate == 1 then sp.sprite.w = g:pick({ 0, 65, 2.5, "8" })
            elseif mutate == 2 then sp.sprite.blocks = "x"
            elseif mutate == 3 then sp.sprite.blocks = { { x = -1, y = 0, w = 1, color = 0 } }
            elseif mutate == 4 then sp.sprite.blocks = { { x = 0, y = 0, w = 1, color = 256 } }
            else sp.sprite.blocks = { { x = sp.sprite.w, y = 0, w = 1, color = 0 } } end
            local got, reason, sprite_reason = Pet.normalize(sp)
            assert.is_table(got)
            assert.is_nil(reason)
            assert.is_nil(got.sprite)
            assert.is_string(sprite_reason)
            assert.same(st.needs, got.needs)

            -- an icon larger than the sprite, or broken, is dropped alone
            local ic = deepCopy(st)
            ic.sprite = genSprite(g, false)
            ic.sprite.icon = g:bool()
                and { w = ic.sprite.w + 1, h = 1, blocks = { { x = 0, y = 0, w = 1, color = 0 } } }
                or { w = 1, h = 1, blocks = "x" }
            got, reason, sprite_reason = Pet.normalize(ic)
            assert.is_table(got.sprite)
            assert.is_nil(got.sprite.icon)
            assert.is_string(sprite_reason)

            -- needs_care is true only for exactly true
            local nc = deepCopy(st)
            nc.needs_care = g:pick({ 1, "true", {}, false, true })
            assert.equals(nc.needs_care == true, Pet.normalize(nc).needs_care)
        end)
    end)

    it("Feature: status-strip, Property 11: normalization is read-only and ignores extra fields", function()
        -- **Validates: Requirements 6.8, 6.9**
        Gen.property("Feature: status-strip, Property 11", function(g)
            local st = genStatus(g)
            local before = deepCopy(st)
            local pet = Pet.normalize(st)
            assert.is_true(deepEqual(before, st))

            local noisy = deepCopy(st)
            noisy.phrase, noisy.name, noisy.evolution = g:string(1, 8), g:string(1, 8), { ready = true }
            noisy.needs.extra = g:int(0, 9)
            if noisy.sprite then
                noisy.sprite.extra = g:string(1, 5)
                if noisy.sprite.blocks[1] then noisy.sprite.blocks[1].extra = 7 end
            end
            assert.is_true(deepEqual(pet, Pet.normalize(noisy)))

            -- mutating the original afterwards does not alter the copy
            if pet.sprite and pet.sprite.blocks[1] then
                local c = pet.sprite.blocks[1].color
                if st.sprite.blocks[1] then st.sprite.blocks[1].color = (c + 1) % 256 end
                assert.equals(c, pet.sprite.blocks[1].color)
            end
        end)
    end)

    describe("read", function()
        local function share(getStatus, version)
            return { version = version == nil and 1 or version, getStatus = getStatus }
        end
        local valid = {
            version = 1,
            needs = { fullness = 1, happiness = 2, energy = 3, hygiene = 4 },
            pose = "happy",
        }

        it("returns a pet and calls getStatus exactly once", function()
            local calls = 0
            local pet, reason = Pet.read(share(function() calls = calls + 1; return valid end))
            assert.is_nil(reason)
            assert.equals(1, calls)
            assert.equals("happy", pet.pose)
            assert.is_false(pet.needs_care)
        end)

        it("explains a missing share", function()
            local pet, reason = Pet.read(nil)
            assert.is_nil(pet)
            assert.matches("not available", reason)
        end)

        it("rejects a wrong share version", function()
            local pet, reason = Pet.read(share(function() return valid end, 2))
            assert.is_nil(pet)
            assert.matches("version", reason)
        end)

        it("rejects a getStatus that is not a function", function()
            local pet, reason = Pet.read({ version = 1, getStatus = "x" })
            assert.is_nil(pet)
            assert.matches("getStatus", reason)
        end)

        it("handles nil and raising getStatus", function()
            local pet, reason = Pet.read(share(function() return nil end))
            assert.is_nil(pet)
            assert.matches("nothing", reason)
            pet, reason = Pet.read(share(function() error("boom") end))
            assert.is_nil(pet)
            assert.matches("raised", reason)
        end)

        it("touches no member other than version and getStatus", function()
            local touched = {}
            local proxy = setmetatable({}, {
                __index = function(_, k)
                    touched[#touched + 1] = k
                    if k == "version" then return 1 end
                    if k == "getStatus" then return function() return valid end end
                    error("unexpected member " .. tostring(k))
                end,
                __newindex = function() error("write to share") end,
            })
            local pet = Pet.read(proxy)
            assert.is_table(pet)
            table.sort(touched)
            assert.same({ "getStatus", "version" }, touched)
        end)
    end)
end)
