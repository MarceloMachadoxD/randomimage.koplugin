-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Exploration tests for the ri_screensaver defects (spec cycle-parity-fixes).
--
-- These tests describe the expected behavior after the fixes, so they FAIL on
-- the unfixed code. They are declared with `case`, which is `pending` in a
-- normal run (the suite stays green) and `it` when RI_EXPLORE=1:
--   RI_EXPLORE=1 busted spec/ri_screensaver_defects_spec.lua
local Gen = require("gen")
local Fakes = require("saver_fakes")
local RS = require("ri_screensaver")

local explore = os.getenv("RI_EXPLORE") == "1"
local case = explore and it or pending

local IMAGES = { "/pics/a.png", "/pics/b.png", "/pics/c.jpg" }

local function newEnv(g)
    return Fakes.new{ folder = "/pics", images = IMAGES, seed = g:int(1, 100000) }
end

describe("Property 1: timer cycle never draws without an owned widget", function()
    -- Feature: cycle-parity-fixes, Property 1
    -- **Validates: Requirements 2.1**
    case("only_if_shown skips when no owned widget is shown", function()
        Gen.property("Feature: cycle-parity-fixes, Property 1", function(g)
            local env = newEnv(g)
            local saver = RS.new(env.deps)
            local ss = env.screensaver
            local mode = g:pick{ "none", "closed", "foreign" }

            if mode == "closed" then
                -- an owned widget created earlier, then closed
                assert(saver:showRandom(ss))
                env.ui:close(ss.screensaver_widget)
                env.device.screen_saver_mode = g:bool()
            elseif mode == "foreign" then
                Fakes.showForeign(env)
                env.device.screen_saver_mode = g:bool()
            end

            local before_widget = ss.screensaver_widget
            local before_mode = env.device.screen_saver_mode
            local before_renders = #env.renders
            local before_buffers = #env.buffers
            local before_images = #env.image_widgets
            local before_savers = #env.saver_widgets
            local before_show = env.ui_calls.show
            local before_dirty = env.ui_calls.setDirty

            local ok, reason = saver:showRandom(ss, { only_if_shown = true })

            assert.is_false(ok, mode .. ": returned true")
            assert.equals("skipped", reason, mode .. ": wrong reason")
            assert.equals(before_renders, #env.renders, mode .. ": decoded an image")
            assert.equals(before_buffers, #env.buffers, mode .. ": created a buffer")
            assert.equals(before_images, #env.image_widgets, mode .. ": built an image widget")
            assert.equals(before_savers, #env.saver_widgets, mode .. ": built a saver widget")
            assert.equals(before_show, env.ui_calls.show, mode .. ": showed a widget")
            assert.equals(before_dirty, env.ui_calls.setDirty, mode .. ": refreshed the screen")
            assert.equals(before_mode, env.device.screen_saver_mode, mode .. ": changed screen_saver_mode")
            assert.equals(before_widget, ss.screensaver_widget, mode .. ": changed screensaver_widget")
        end)
    end)

    case("only_if_shown does not skip when an owned widget is shown", function()
        Gen.property("Feature: cycle-parity-fixes, Property 1 (positive)", function(g)
            local env = newEnv(g)
            local saver = RS.new(env.deps)
            local ss = env.screensaver
            assert(saver:showRandom(ss))
            local owned = ss.screensaver_widget

            local ok, reason = saver:showRandom(ss, { only_if_shown = true })

            assert.is_true(ok, "owned widget shown: returned " .. tostring(reason))
            assert.is_not.equals("skipped", reason)
            assert.equals(owned, ss.screensaver_widget, "widget was replaced, not swapped")
        end)
    end)
end)

describe("Property 4: failed decoding releases every decoded image", function()
    -- Feature: cycle-parity-fixes, Property 4
    -- **Validates: Requirements 2.4**
    --
    -- Reachability note: Core.pickLoadable calls the load callback inside pcall
    -- and returns at the first success. So a render_image raise never escapes
    -- pickLoadable, is treated like a failed candidate, and `decoded` holds at
    -- most the winner when the raise happens (earlier candidates either failed,
    -- leaving nothing in `decoded`, or already ended the loop). A buffer pending
    -- at the moment of a raise is therefore unreachable with the current
    -- pickLoadable; the guard in the design is defense in depth. This test pins
    -- the reachable behavior: raises at generated positions never escape and
    -- never leak a buffer.
    case("render_image raising at generated positions never raises out or leaks", function()
        Gen.property("Feature: cycle-parity-fixes, Property 4", function(g)
            local env = newEnv(g)
            local saver = RS.new(env.deps)
            local ss = env.screensaver

            -- each candidate raises, returns nil, or decodes fine
            local usable = 0
            for _, p in ipairs(IMAGES) do
                local kind = g:pick{ "raise", "raise", "nil", "ok" }
                if kind == "raise" then env.fail.render_raise[p] = true
                elseif kind == "nil" then env.fail.render_nil[p] = true
                else usable = usable + 1 end
            end

            local ok, res = pcall(function() return saver:showRandom(ss) end)

            assert.is_true(ok, "showRandom raised: " .. tostring(res))
            if usable == 0 then
                assert.is_false(res, "no usable image but returned true")
                assert.equals(0, #env.buffers, "buffer decoded without a usable image")
                assert.is_nil(ss.screensaver_widget)
            else
                assert.is_true(res, "a usable image exists but showRandom returned false")
                -- only the winner is decoded, and it is owned by the shown widget
                assert.equals(1, #env.buffers, "expected exactly one decoded buffer")
                assert.equals(0, env.buffers[1].free_calls, "winner freed while shown")
                assert.equals(0, env.counts.buffers_freed)
            end
        end)
    end)
end)

describe("Property 3: failed widget build releases everything", function()
    -- Feature: cycle-parity-fixes, Property 3
    -- **Validates: Requirements 2.3**
    case("saver_widget:new or ui_manager:show raising frees the image and restores state", function()
        Gen.property("Feature: cycle-parity-fixes, Property 3", function(g)
            local env = newEnv(g)
            local saver = RS.new(env.deps)
            local ss = env.screensaver

            local point = g:pick{ "saver_new", "ui_show" }
            env.fail[point] = true

            local prev_mode = g:bool()
            local prev_widget = nil
            if g:bool() then prev_widget = { foreign = true, [1] = { "x" } } end -- not shown
            env.device.screen_saver_mode = prev_mode
            ss.screensaver_widget = prev_widget

            local ok, res = pcall(function() return saver:showRandom(ss) end)

            assert.is_true(ok, point .. ": showRandom raised: " .. tostring(res))
            assert.is_false(res, point .. ": did not return false")
            assert.equals(1, #env.image_widgets, point .. ": expected one built image")
            assert.equals(1, env.counts.image_widgets_freed, point .. ": image widget not freed once")
            assert.equals(1, env.counts.buffers_freed, point .. ": buffer not freed once")
            for i, bb in ipairs(env.buffers) do
                assert.equals(1, bb.free_calls, point .. ": buffer " .. i .. " free calls")
            end
            assert.equals(prev_mode, env.device.screen_saver_mode, point .. ": screen_saver_mode not restored")
            assert.equals(prev_widget, ss.screensaver_widget, point .. ": screensaver_widget not restored")
            assert.is_nil(env.settings:getLastImage(), point .. ": last_image recorded on failure")
        end)
    end)
end)

describe("Property 5: foreign widgets are never touched", function()
    -- Feature: cycle-parity-fixes, Property 5
    -- **Validates: Requirements 2.5**
    case("showRandom leaves a shown foreign widget and its content alone", function()
        Gen.property("Feature: cycle-parity-fixes, Property 5", function(g)
            local env = newEnv(g)
            local saver = RS.new(env.deps)
            local ss = env.screensaver

            local function content(name)
                local c = { name = name, free_calls = 0 }
                function c:free() self.free_calls = self.free_calls + 1 end
                return c
            end

            local shape = g:pick{ "frame_one_child", "frame_overlap", "frame_nil", "frame_nontable" }
            local fw = { foreign = true, free_calls = 0 }
            local contents = {}
            local inner = content("inner")
            contents[#contents + 1] = inner
            if shape == "frame_one_child" then
                fw[1] = { inner }
                fw.widget = inner
            elseif shape == "frame_overlap" then
                local overlap = content("overlap")
                overlap[1] = inner
                overlap[2] = content("sibling")
                contents[#contents + 1] = overlap
                contents[#contents + 1] = overlap[2]
                fw[1] = { overlap }
                fw.widget = overlap
            elseif shape == "frame_nontable" then
                fw[1] = g:pick{ "text", 42, true }
                fw.widget = inner
            else -- frame_nil
                fw.widget = g:bool() and inner or nil
            end
            Fakes.showForeign(env, fw)
            env.device.screen_saver_mode = g:bool()

            local frame = fw[1]
            local child = type(frame) == "table" and frame[1] or nil
            local widget_field = fw.widget
            local mode = env.device.screen_saver_mode
            local savers = #env.saver_widgets
            local renders = #env.renders

            local ok, res = pcall(function() return saver:showRandom(ss) end)

            assert.is_true(ok, shape .. ": showRandom raised: " .. tostring(res))
            assert.is_false(res, shape .. ": returned true")
            assert.equals(fw, ss.screensaver_widget, shape .. ": reference replaced")
            assert.equals(frame, fw[1], shape .. ": sw[1] changed")
            if type(frame) == "table" then
                assert.equals(child, frame[1], shape .. ": sw[1][1] changed")
            end
            assert.equals(widget_field, fw.widget, shape .. ": sw.widget changed")
            for _, c in ipairs(contents) do
                assert.equals(0, c.free_calls, shape .. ": foreign content freed: " .. c.name)
            end
            assert.equals(0, fw.free_calls, shape .. ": foreign widget freed")
            assert.equals(savers, #env.saver_widgets, shape .. ": created a second widget")
            assert.equals(mode, env.device.screen_saver_mode, shape .. ": changed screen_saver_mode")
            assert.equals(renders, #env.renders, shape .. ": decoded an image")
        end)
    end)
end)
