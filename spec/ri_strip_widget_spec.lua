-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local StripWidget = require("ri_strip_widget")
local Settings = require("ri_settings")
local Strip = require("ri_strip")
local Pet = require("ri_pet")

local function memStore()
    local s = { data = {} }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    return s
end

local VALID = {
    version = 1,
    needs = { fullness = 10, happiness = 20, energy = 30, hygiene = 40 },
    pose = "happy",
}

-- Returns the builder plus the spies the tests look at.
local function make(overrides)
    local env = { logs = {}, share_reads = 0, status_calls = 0, built = {} }
    env.store = memStore()
    env.settings = Settings.new(env.store)
    local deps = {
        settings = env.settings,
        strip = Strip,
        pet = Pet,
        translate = function(s) return s end,
        battery = function() return { level = 80, symbol = "=" } end,
        pet_share = function()
            env.share_reads = env.share_reads + 1
            return {
                version = 1,
                getStatus = function()
                    env.status_calls = env.status_calls + 1
                    return VALID
                end,
            }
        end,
        clock = function() return "10:20" end,
        screen = { getWidth = function() return 600 end, getHeight = function() return 800 end },
        measure = {
            height = function() return 16 end,
            width = function(text) return 8 * #text end,
        },
        make_widget = function(model)
            env.built[#env.built + 1] = model
            return { model = model }
        end,
        log = function(msg) env.logs[#env.logs + 1] = msg end,
    }
    for k, v in pairs(overrides or {}) do deps[k] = v end
    env.deps = deps
    env.builder = StripWidget.new(deps)
    return env
end

describe("ri_strip_widget", function()
    it("builds nothing and never reads the share when the strip is off", function()
        local env = make()
        env.settings:setStripEnabled(false)
        env.settings:setStripPet(true)
        local widget, reason = env.builder:build()
        assert.is_nil(widget)
        assert.equals("strip off", reason)
        assert.equals(0, env.share_reads)
    end)

    it("does not read the share when the pet option is off", function()
        local env = make()
        local widget = env.builder:build()
        assert.is_table(widget)
        assert.equals(0, env.share_reads)
        assert.is_nil(widget.model.pet)
        assert.equals("= 80%", widget.model.battery_text)
    end)

    it("calls getStatus exactly once when the pet option is on", function()
        local env = make()
        env.settings:setStripPet(true)
        env.settings:setStripHeight(15)
        local widget = env.builder:build()
        assert.equals(1, env.status_calls)
        assert.is_table(widget.model.pet)
        assert.equals("Food", widget.model.pet.bars[1].label)
        assert.equals(0, #env.logs)
    end)

    it("passes the charging symbol through", function()
        local env = make({ battery = function() return { level = 50, symbol = "+" } end })
        assert.equals("+ 50%", env.builder:build().model.battery_text)
    end)

    it("drops only the battery cell when the level is not usable", function()
        for _, bad in ipairs({ "x", -1, 101, 0/0 }) do
            local env = make({ battery = function() return { level = bad, symbol = "=" } end })
            env.settings:setStripPet(true)
            env.settings:setStripHeight(15)
            local widget = env.builder:build()
            assert.is_table(widget)
            assert.is_nil(widget.model.battery_text)
            assert.is_table(widget.model.pet)
            assert.matches("battery level is not usable", env.logs[1])
        end
    end)

    it("treats a missing level as no battery instead of dropping the strip", function()
        local env = make({ battery = function() return { symbol = "=" } end })
        env.settings:setStripPet(true)
        env.settings:setStripHeight(15)
        local widget = env.builder:build()
        assert.is_table(widget)
        assert.is_nil(widget.model.battery_text)
        assert.is_table(widget.model.pet)
    end)
    it("omits the battery cell when the device has no battery", function()
        local env = make({ battery = function() return nil end })
        env.settings:setStripPet(true)
        env.settings:setStripHeight(15)
        local widget = env.builder:build()
        assert.is_nil(widget.model.battery_text)
        assert.is_table(widget.model.pet)
    end)

    it("returns nothing to show without battery and without pet", function()
        local env = make({ battery = function() return nil end })
        local widget, reason = env.builder:build()
        assert.is_nil(widget)
        assert.matches("nothing", reason)
    end)

    it("shows the time only when the option is on", function()
        local env = make()
        assert.is_nil(env.builder:build().model.battery_text:find("10:20", 1, true))
        env.settings:setStripTime(true)
        assert.equals("= 80% 10:20", env.builder:build().model.battery_text)
    end)

    it("falls back to the battery and logs when the battery read raises", function()
        local env = make({ battery = function() error("no powerd") end })
        local widget, reason = env.builder:build()
        assert.is_nil(widget)
        assert.matches("nothing", reason)
        assert.matches("^RandomImage: strip: battery read failed", env.logs[1])
    end)

    describe("pet failures keep the battery and log with the prefix", function()
        local function check(share, pattern)
            local env = make({ pet_share = function() return share end })
            env.settings:setStripPet(true)
            local widget = env.builder:build()
            assert.is_table(widget)
            assert.is_nil(widget.model.pet)
            assert.equals("= 80%", widget.model.battery_text)
            assert.equals(1, #env.logs)
            assert.matches("^RandomImage: strip: ", env.logs[1])
            assert.matches(pattern, env.logs[1])
        end

        it("missing share", function() check(nil, "not available") end)
        it("getStatus raises", function()
            check({ version = 1, getStatus = function() error("boom") end }, "raised")
        end)
        it("getStatus returns nothing", function()
            check({ version = 1, getStatus = function() return nil end }, "nothing")
        end)
        it("wrong version", function()
            check({ version = 1, getStatus = function() return { version = 2 } end }, "version")
        end)
        it("invalid need", function()
            local bad = { version = 1, needs = { fullness = 101, happiness = 1, energy = 1, hygiene = 1 } }
            check({ version = 1, getStatus = function() return bad end }, "fullness")
        end)
        it("departed pet", function()
            local gone = { version = 1, departed = true, needs = VALID.needs }
            check({ version = 1, getStatus = function() return gone end }, "departed")
        end)
        it("the share getter itself raises", function()
            local env = make({ pet_share = function() error("no pluginshare") end })
            env.settings:setStripPet(true)
            assert.is_table(env.builder:build())
            assert.matches("not readable", env.logs[1])
        end)
    end)

    it("logs a malformed sprite and still draws the pet with the symbol", function()
        local status = { version = 1, needs = VALID.needs, pose = "sad", sprite = { w = 0, h = 4, blocks = {} } }
        local env = make({ pet_share = function() return { version = 1, getStatus = function() return status end } end })
        env.settings:setStripPet(true)
        env.settings:setStripHeight(15)
        local widget = env.builder:build()
        assert.is_table(widget.model.pet)
        assert.is_table(widget.model.pet.symbol_rect)
        assert.matches("^RandomImage: strip: pet drawing rejected", env.logs[1])
    end)

    it("logs when the strip is too small for the pet and shows the battery", function()
        local env = make()
        env.settings:setStripPet(true)
        env.settings:setStripHeight(5)
        local widget = env.builder:build()
        assert.is_nil(widget.model.pet)
        assert.matches("too small", env.logs[1])
    end)

    it("reads the screen size at build time", function()
        local w, h = 600, 800
        local env = make({ screen = { getWidth = function() return w end, getHeight = function() return h end } })
        assert.equals(600, env.builder:build().model.rect.w)
        w, h = 800, 600
        assert.equals(800, env.builder:build().model.rect.w)
    end)

    it("returns nil and logs when building raises", function()
        local env = make({ make_widget = function() error("no memory") end })
        local widget, reason = env.builder:build()
        assert.is_nil(widget)
        assert.equals("build failed", reason)
        assert.matches("^RandomImage: strip: build failed", env.logs[1])
    end)

    describe("evolution hint (strip-evolution)", function()
        local function status(evolution)
            return { version = 1, needs = VALID.needs, pose = "happy", evolution = evolution }
        end

        -- Builds with a pet carrying `evolution`; `seen.input` keeps the layout input.
        local function withEvolution(evolution, mode, overrides)
            local seen = {}
            local spy = setmetatable({
                layout = function(input)
                    seen.input = input
                    return Strip.layout(input)
                end,
            }, { __index = Strip })
            local o = {
                strip = spy,
                pet_share = function()
                    return { version = 1, getStatus = function() return status(evolution) end }
                end,
            }
            for k, v in pairs(overrides or {}) do o[k] = v end
            local env = make(o)
            env.settings:setStripPet(true)
            env.settings:setStripHeight(15)
            if mode then env.settings:setStripEvolution(mode) end
            env.seen = seen
            return env
        end

        local READY = { kind = "evolve", ready = true, progress = 100 }
        local BAD = { kind = "bogus", ready = true, progress = 100 }

        it("logs nothing about evolution when it is nil", function()
            local env = withEvolution(nil)
            local widget = env.builder:build()
            assert.is_nil(widget.model.pet.hint)
            assert.equals(0, #env.logs)
            assert.equals(0, env.seen.input.metrics.hint_w)
        end)

        it("logs one prefixed line for an invalid evolution and keeps the bars", function()
            local env = withEvolution(BAD, "ready")
            local widget = env.builder:build()
            assert.equals(1, #env.logs)
            assert.equals(1, env.logs[1]:find("RandomImage: strip: pet evolution rejected:", 1, true))
            assert.equals(4, #widget.model.pet.bars)
            assert.is_nil(widget.model.pet.hint)
        end)

        it("logs nothing for an invalid evolution when the mode is off", function()
            local env = withEvolution(BAD, "off")
            local widget = env.builder:build()
            assert.equals(0, #env.logs)
            assert.equals(4, #widget.model.pet.bars)
        end)

        it("measures hint_w as the width of the text shown", function()
            local env = withEvolution(READY, "ready")
            local widget = env.builder:build()
            assert.equals("Evo!", widget.model.pet.hint.text)
            assert.equals(8 * #"Evo!", env.seen.input.metrics.hint_w)
            assert.equals(0, #env.logs)
        end)

        it("sets hint_w to 0 when no text is shown", function()
            -- Not ready in ready mode, and ready in off mode.
            local env = withEvolution({ kind = "evolve", ready = false, progress = 40 }, "ready")
            assert.is_nil(env.builder:build().model.pet.hint)
            assert.equals(0, env.seen.input.metrics.hint_w)
            env = withEvolution(READY, "off")
            assert.is_nil(env.builder:build().model.pet.hint)
            assert.equals(0, env.seen.input.metrics.hint_w)
        end)

        it("measures the progress text in progress mode", function()
            local env = withEvolution({ kind = "new_monster", ready = false, progress = 60 }, "progress")
            local widget = env.builder:build()
            assert.equals("New 60%", widget.model.pet.hint.text)
            assert.equals(8 * #"New 60%", env.seen.input.metrics.hint_w)
        end)

        it("logs the dropped hint with the prefix and still draws the pet", function()
            local env = withEvolution(READY, "ready", {
                measure = {
                    height = function() return 16 end,
                    width = function(text) return text == "Evo!" and 2000 or 8 * #text end,
                },
            })
            local widget = env.builder:build()
            assert.is_table(widget.model.pet)
            assert.is_nil(widget.model.pet.hint)
            local found
            for _, line in ipairs(env.logs) do
                if line:find("RandomImage: strip: evolution hint dropped:", 1, true) == 1 then found = true end
            end
            assert.is_true(found)
        end)
    end)

    it("requires nothing network related in the new modules", function()
        for _, name in ipairs({ "ri_pet.lua", "ri_strip.lua", "ri_strip_widget.lua" }) do
            local f = assert(io.open(name, "rb"))
            local src = f:read("*a")
            f:close()
            for _, banned in ipairs({ "socket", "NetworkMgr", "http", "wifi", "Wifi", "WiFi" }) do
                assert.is_nil(src:find(banned, 1, true), name .. " mentions " .. banned)
            end
        end
    end)
end)
