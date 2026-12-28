-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Settings = require("ri_settings")
local Gen = require("gen")

local function memStore()
    local s = { data = {} }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    return s
end

-- A value that is never a valid boolean, position or height.
local function junk(g)
    return g:pick({ "x", "", 0, -3, 4, 16, 9.5, {}, true, false, 1 / 0, 0 / 0 })
end

describe("status-strip settings", function()
    it("Feature: status-strip, Property 3: round trip and defaults", function()
        -- **Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.10**
        local empty = Settings.new(memStore())
        assert.is_true(empty:getStripEnabled())
        assert.is_false(empty:getStripPet())
        assert.is_false(empty:getStripTime())
        assert.equals("bottom", empty:getStripPosition())
        assert.equals(9, empty:getStripHeight())

        Gen.property("Feature: status-strip, Property 3", function(g)
            local store = memStore()
            local a = Settings.new(store)
            local enabled, pet, time = g:bool(), g:bool(), g:bool()
            local position = g:pick({ "top", "bottom" })
            local height = g:int(5, 15)
            a:setStripEnabled(enabled)
            a:setStripPet(pet)
            a:setStripTime(time)
            assert.is_true(a:setStripPosition(position))
            assert.is_true(a:setStripHeight(height))
            local b = Settings.new(store)
            assert.equals(enabled, b:getStripEnabled())
            assert.equals(pet, b:getStripPet())
            assert.equals(time, b:getStripTime())
            assert.equals(position, b:getStripPosition())
            assert.equals(height, b:getStripHeight())
        end)
    end)

    it("Feature: strip-evolution, Property 3: evolution setting", function()
        -- **Validates: Requirements 2.1, 2.2, 2.3**
        local VALID = { "off", "ready", "progress" }
        assert.equals("ready", Settings.new(memStore()):getStripEvolution())

        Gen.property("Feature: strip-evolution, Property 3", function(g)
            -- Valid value: round trip through a fresh Settings on the same store.
            local store = memStore()
            local mode = g:pick(VALID)
            assert.is_true(Settings.new(store):setStripEvolution(mode))
            assert.equals(mode, Settings.new(store):getStripEvolution())

            -- Invalid stored value: the getter falls back to the default.
            local bad = g:pick({ "x", "", "READY", "Off", 0, 1, {}, true, false, 9.5 })
            local raw = memStore()
            raw.data["randomimage_strip_evolution"] = bad
            assert.equals("ready", Settings.new(raw):getStripEvolution())

            -- Invalid given value: the setter refuses and keeps the previous one.
            local st = Settings.new(memStore())
            local prev = g:pick(VALID)
            assert.is_true(st:setStripEvolution(prev))
            assert.is_false(st:setStripEvolution(bad))
            assert.is_false(st:setStripEvolution(nil))
            assert.equals(prev, st:getStripEvolution())
        end)
    end)

    it("Feature: status-strip, Property 4: invalid settings never take effect", function()
        -- **Validates: Requirements 3.5, 3.6**
        Gen.property("Feature: status-strip, Property 4", function(g)
            local store = memStore()
            local st = Settings.new(store)
            local bad = junk(g)
            store.data["randomimage_strip_enabled"] = bad
            store.data["randomimage_strip_pet"] = bad
            store.data["randomimage_strip_time"] = bad
            store.data["randomimage_strip_position"] = bad
            store.data["randomimage_strip_height"] = bad
            if type(bad) ~= "boolean" then
                assert.is_true(st:getStripEnabled())
                assert.is_false(st:getStripPet())
                assert.is_false(st:getStripTime())
            end
            assert.equals("bottom", st:getStripPosition())
            assert.equals(9, st:getStripHeight())

            local good = g:int(5, 15)
            local clean = Settings.new(memStore())
            assert.is_true(clean:setStripHeight(good))
            assert.is_false(clean:setStripHeight(bad))
            assert.is_false(clean:setStripPosition(bad))
            assert.equals(good, clean:getStripHeight())
        end)
    end)
end)
