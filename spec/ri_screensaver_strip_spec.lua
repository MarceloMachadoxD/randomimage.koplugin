-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Composition of the status strip over the image (status-strip, tasks 6.1 and 6.2).
local Fakes = require("saver_fakes")
local Saver = require("ri_screensaver")

local IMAGES = { "/pics/a.png", "/pics/b.png", "/pics/c.png" }

-- Fake strip builder: every build() returns a new widget carrying the level it
-- "read", so tests can tell a rebuilt strip from a reused one.
local function newStrip(env)
    local strip = { builds = 0, level = 80, widgets = {} }
    function strip:build()
        self.builds = self.builds + 1
        if self.fail then error("strip exploded") end
        if self.none then return nil, "strip off" end
        local w = { is_strip = true, level = self.level, free_calls = 0 }
        function w:free() self.free_calls = self.free_calls + 1 end
        self.widgets[#self.widgets + 1] = w
        return w
    end
    return strip
end

local function newEnv(strip_overrides, store)
    local s = { screensaver_type = "randomimage" }
    for k, v in pairs(store or {}) do s[k] = v end
    local env = Fakes.new{ folder = "/pics", images = IMAGES, store = s }
    env.strip = newStrip(env)
    for k, v in pairs(strip_overrides or {}) do env.strip[k] = v end
    env.groups = {}
    env.deps.strip = env.strip
    env.deps.overlap_group = {
        new = function(_, o)
            if env.fail.group_new then error("overlap failed") end
            local g = { dimen = o.dimen, free_calls = 0 }
            for i, child in ipairs(o) do g[i] = child end
            function g:free()
                self.free_calls = self.free_calls + 1
                for _, child in ipairs(self) do
                    if child.free then child:free() end
                end
            end
            env.groups[#env.groups + 1] = g
            return g
        end,
    }
    env.deps.geom = { new = function(_, o) return o end }
    return env
end

describe("ri_screensaver strip composition", function()
    it("puts the strip over the image without resizing the image", function()
        local env = newEnv()
        local saver = Saver.new(env.deps)
        assert.is_true(saver:showRandom())
        local sw = env.screensaver.screensaver_widget
        local group = env.groups[1]
        assert.equals(group, sw.widget)
        assert.equals(env.image_widgets[1], group[1])
        assert.equals(env.strip.widgets[1], group[2])
        assert.same({ x = 0, y = 0, w = 600, h = 800 }, group.dimen)
        -- the image widget keeps the full-screen box it had without a strip
        assert.equals(600, env.image_widgets[1].opts.width)
        assert.equals(800, env.image_widgets[1].opts.height)
    end)

    it("rebuilds the strip on a swap in place, with the current level", function()
        local env = newEnv()
        local saver = Saver.new(env.deps)
        assert.is_true(saver:showRandom())
        local sw = env.screensaver.screensaver_widget
        local first_group = env.groups[1]
        env.strip.level = 55
        assert.is_true(saver:showRandom())
        assert.equals(2, env.strip.builds)
        assert.equals(1, #env.saver_widgets) -- swapped, not reshown
        assert.equals(env.groups[2], sw.widget)
        assert.equals(55, env.groups[2][2].level)
        -- the old composition, strip and image included, was freed
        assert.equals(1, first_group.free_calls)
        assert.equals(1, env.strip.widgets[1].free_calls)
        assert.equals(1, env.image_widgets[1].free_calls)
    end)

    it("shows the image alone when the strip builder raises", function()
        local env = newEnv({ fail = true })
        local saver = Saver.new(env.deps)
        assert.is_true(saver:showRandom())
        local sw = env.screensaver.screensaver_widget
        assert.equals(env.image_widgets[1], sw.widget)
        assert.equals(0, #env.groups)
        assert.matches("strip: build failed", env.logs[#env.logs])
    end)

    it("shows the image alone when the strip has nothing to show", function()
        local env = newEnv({ none = true })
        local saver = Saver.new(env.deps)
        assert.is_true(saver:showRandom())
        assert.equals(env.image_widgets[1], env.screensaver.screensaver_widget.widget)
    end)

    it("shows the image alone and frees the strip when composing raises", function()
        local env = newEnv()
        env.fail.group_new = true
        local saver = Saver.new(env.deps)
        assert.is_true(saver:showRandom())
        assert.equals(env.image_widgets[1], env.screensaver.screensaver_widget.widget)
        assert.equals(1, env.strip.widgets[1].free_calls)
        assert.matches("compose failed", env.logs[#env.logs])
    end)

    it("builds no strip while another wallpaper type is selected", function()
        local env = newEnv(nil, { screensaver_type = "cover" })
        local saver = Saver.new(env.deps)
        saver:install()
        env.screensaver:show()
        assert.equals(0, env.strip.builds)
        assert.equals(1, #env.screensaver.show_calls)
    end)

    it("behaves as before when no strip is configured", function()
        local env = newEnv()
        env.deps.strip = nil
        local saver = Saver.new(env.deps)
        assert.is_true(saver:showRandom())
        assert.equals(env.image_widgets[1], env.screensaver.screensaver_widget.widget)
        assert.equals(0, #env.groups)
    end)
end)
