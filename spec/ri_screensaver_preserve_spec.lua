-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Preservation tests for ri_screensaver (cycle-parity-fixes, task 2).
-- They pass on the unfixed code and must keep passing after the fixes.

local Gen = require("gen")
local Fakes = require("saver_fakes")
local Saver = require("ri_screensaver")

local IMAGES = { "/pics/a.png", "/pics/b.png", "/pics/c.png" }

local function newEnv(store)
    local s = { screensaver_type = "randomimage" }
    for k, v in pairs(store or {}) do s[k] = v end
    return Fakes.new{ folder = "/pics", images = IMAGES, store = s }
end

describe("ri_screensaver preservation: first sleep screen", function()
    -- Requirement 3.1 (cycle-parity-fixes)
    local backgrounds = {
        { setting = nil, expected = "black" },
        { setting = "black", expected = "black" },
        { setting = "white", expected = "white" },
        { setting = "none", expected = nil },
    }
    for _, case in ipairs(backgrounds) do
        it("Screensaver.show builds and shows the widget (background "
            .. tostring(case.setting) .. ")", function()
            local env = newEnv{ screensaver_img_background = case.setting }
            local saver = Saver.new(env.deps)
            assert.is_true(saver:install())

            env.screensaver:show()

            local sw = env.screensaver.screensaver_widget
            assert.is_table(sw)
            assert.equals(1, #env.saver_widgets)
            assert.equals(sw, env.saver_widgets[1])
            assert.equals(1, #env.image_widgets)
            assert.equals(env.image_widgets[1], sw.widget)
            assert.equals(case.expected, sw.background)
            assert.is_true(sw.covers_fullscreen)
            assert.is_true(sw.modal)
            assert.is_true(sw.dithered)

            assert.equals(1, env.ui_calls.show)
            assert.equals("full", env.last_show_mode)
            assert.is_true(env.shown[sw])
            assert.is_true(env.device.screen_saver_mode)

            local last = env.settings:getLastImage()
            assert.equals(env.renders[#env.renders], last)
            assert.equals(last, env.image_widgets[1].image.path)
            -- the original show was not called
            assert.equals(0, #env.screensaver.show_calls)
        end)
    end

    it("builds the image widget with the expected options", function()
        local env = newEnv()
        Saver.new(env.deps):showRandom()
        local o = env.image_widgets[1].opts
        assert.is_true(o.image_disposable)
        assert.is_false(o.file_do_cache)
        assert.equals(600, o.width)
        assert.equals(800, o.height)
        assert.equals(0, o.scale_factor)
        assert.equals(env.buffers[1], o.image)
    end)

    it("leaves scale_factor nil when stretching images", function()
        local env = newEnv{ screensaver_stretch_images = true }
        Saver.new(env.deps):showRandom()
        assert.is_nil(env.image_widgets[1].opts.scale_factor)
    end)
end)

describe("ri_screensaver preservation: manual refresh", function()
    -- Requirement 3.5 (cycle-parity-fixes)
    it("showRandom without options draws a new widget when none is on screen", function()
        local env = newEnv()
        local saver = Saver.new(env.deps)

        assert.is_true(saver:showRandom(env.screensaver))

        local sw = env.screensaver.screensaver_widget
        assert.is_table(sw)
        assert.is_true(env.shown[sw])
        assert.equals(1, env.ui_calls.show)
        assert.is_true(env.device.screen_saver_mode)
        assert.equals(env.renders[#env.renders], env.settings:getLastImage())
    end)
end)

describe("ri_screensaver preservation: timer cycle swap", function()
    -- Feature: cycle-parity-fixes, Property 2
    -- **Validates: Requirements 2.2, 3.3**
    it("swaps the image of the owned widget in place", function()
        Gen.property("Feature: cycle-parity-fixes, Property 2", function(g)
            local n = g:int(1, 6)
            local paths = {}
            for i = 1, n do paths[i] = "/pics/img" .. i .. ".png" end
            local env = Fakes.new{
                folder = "/pics", images = paths, seed = g:int(1, 1000000),
                store = { screensaver_type = "randomimage" },
            }
            local saver = Saver.new(env.deps)
            local ss = env.screensaver

            assert.is_true(saver:showRandom(ss))
            local sw = ss.screensaver_widget
            local old_iw = env.image_widgets[1]
            local old_bb = env.buffers[1]
            local dirty_before = env.ui_calls.setDirty

            assert.is_true(saver:showRandom(ss))

            assert.equals(1, #env.saver_widgets)
            assert.equals(sw, ss.screensaver_widget)
            assert.equals(1, env.ui_calls.show)
            assert.equals(2, #env.image_widgets)
            assert.equals(1, old_iw.free_calls)
            assert.equals(1, old_bb.free_calls)
            assert.equals(0, env.image_widgets[2].free_calls)
            assert.equals(env.image_widgets[2], sw[1][1])
            assert.equals(env.image_widgets[2], sw.widget)
            assert.equals(dirty_before + 1, env.ui_calls.setDirty)
            assert.equals(sw, env.last_dirty.widget)
            assert.equals("full", env.last_dirty.mode)
            assert.equals(env.renders[#env.renders], env.settings:getLastImage())
            assert.equals(env.image_widgets[2].image.path, env.settings:getLastImage())
        end)
    end)
end)

describe("ri_screensaver preservation: other wallpaper types", function()
    -- Feature: cycle-parity-fixes, Property 6
    -- **Validates: Requirements 3.2**
    local FIXED_TYPES = { "cover", "message", "disable", "image_file",
        "random_image", "document", "" }

    it("passes through to the original show unchanged", function()
        Gen.property("Feature: cycle-parity-fixes, Property 6", function(g)
            local stype
            if g:int(1, 4) == 1 then
                repeat
                    stype = g:string(1, 12)
                until stype ~= "randomimage"
            else
                stype = g:pick(FIXED_TYPES)
            end
            if g:int(1, 8) == 1 then stype = nil end

            local store = { randomimage_last_image = "/pics/old.png" }
            store.screensaver_type = stype
            local mode = g:bool()
            local env = Fakes.new{ folder = "/pics", images = IMAGES,
                store = store, screen_saver_mode = mode }
            local ss = env.screensaver
            local sentinel_widget = { sentinel = true }
            ss.screensaver_widget = g:bool() and sentinel_widget or nil
            local widget_before = ss.screensaver_widget

            -- original show that records args and returns a generated result
            local ret1, ret2 = g:int(1, 1000), g:string(0, 5)
            local calls = {}
            ss.show = function(self, ...)
                calls[#calls + 1] = { self = self, n = select("#", ...), ... }
                return ret1, ret2
            end

            local saver = Saver.new(env.deps)
            assert.is_true(saver:install())

            local args = {}
            local n = g:int(0, 4)
            for i = 1, n do
                args[i] = g:bool() and g:int(1, 100) or { i }
            end
            local r1, r2 = ss.show(ss, table.unpack(args, 1, n))

            assert.equals(1, #calls)
            assert.equals(ss, calls[1].self)
            assert.equals(n, calls[1].n)
            for i = 1, n do assert.equals(args[i], calls[1][i]) end
            assert.equals(ret1, r1)
            assert.equals(ret2, r2)

            assert.equals(0, #env.renders)
            assert.equals(0, #env.image_widgets)
            assert.equals(0, #env.saver_widgets)
            assert.equals(0, #env.buffers)
            assert.equals(0, env.ui_calls.show)
            assert.equals(0, env.ui_calls.close)
            assert.equals(0, env.ui_calls.setDirty)
            assert.equals(mode, env.device.screen_saver_mode)
            assert.equals(widget_before, ss.screensaver_widget)
            assert.equals(stype, env.store:readSetting("screensaver_type"))
            assert.equals("/pics/old.png", env.settings:getLastImage())
        end)
    end)
end)

describe("ri_screensaver preservation: fallback restores the type", function()
    -- Feature: cycle-parity-fixes, Property 7
    -- **Validates: Requirements 3.4**
    it("calls the original once with type disable, then restores the type", function()
        Gen.property("Feature: cycle-parity-fixes, Property 7", function(g)
            local case = g:pick({ "no_folder", "empty", "render_nil", "render_raise" })
            local n = g:int(1, 5)
            local paths = {}
            for i = 1, n do paths[i] = "/pics/img" .. i .. ".png" end

            local env
            if case == "no_folder" then
                env = Fakes.new{ images = paths, seed = g:int(1, 1000000),
                    store = { screensaver_type = "randomimage" } }
            elseif case == "empty" then
                env = Fakes.new{ folder = "/pics", images = { "/pics/notes.txt" },
                    seed = g:int(1, 1000000),
                    store = { screensaver_type = "randomimage" } }
            else
                env = Fakes.new{ folder = "/pics", images = paths,
                    seed = g:int(1, 1000000),
                    store = { screensaver_type = "randomimage" } }
                for _, p in ipairs(paths) do env.fail[case][p] = true end
            end
            env.store:saveSetting("randomimage_last_image", "/pics/old.png")

            local ss = env.screensaver
            local raises = g:bool()
            local seen = {}
            ss.show = function()
                seen[#seen + 1] = env.store:readSetting("screensaver_type")
                if raises then error("original show failed") end
            end

            local saver = Saver.new(env.deps)
            assert.is_true(saver:install())
            local ok = pcall(ss.show, ss)

            assert.is_true(ok)
            assert.equals(1, #seen)
            assert.equals("disable", seen[1])
            assert.equals("randomimage", env.store:readSetting("screensaver_type"))
            if raises then
                local found = false
                for _, m in ipairs(env.logs) do
                    if m:find("original screensaver failed", 1, true) then found = true end
                end
                assert.is_true(found)
            end
            assert.equals(0, #env.image_widgets)
            assert.equals(0, #env.saver_widgets)
            assert.equals(0, env.ui_calls.show)
            assert.equals("/pics/old.png", env.settings:getLastImage())
        end)
    end)
end)
