-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Sanity check: the fakes let ri_screensaver run without KOReader.
local Fakes = require("saver_fakes")
local RS = require("ri_screensaver")

describe("saver_fakes", function()
    it("drives showRandom with every dependency injected", function()
        local env = Fakes.new{ folder = "/pics", images = { "/pics/a.png", "/pics/b.jpg" } }
        local saver = RS.new(env.deps)
        assert.is_true(saver:showRandom())
        assert.is_true(env.device.screen_saver_mode)
        assert.equals(1, #env.saver_widgets)
        assert.is_not_nil(env.settings:getLastImage())
    end)

    it("counts free on buffers and injects render failures", function()
        local env = Fakes.new{ folder = "/pics", images = { "/pics/a.png" } }
        env.fail.render_raise["/pics/a.png"] = true
        local saver = RS.new(env.deps)
        assert.is_false(saver:showRandom())
        assert.equals(0, #env.buffers)
        env.fail.render_raise["/pics/a.png"] = nil
        assert.is_true(saver:showRandom())
        assert.equals(1, #env.buffers)
        assert.equals(0, env.buffers[1].free_calls)
    end)
end)
