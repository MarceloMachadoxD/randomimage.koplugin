-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Fake dependencies for ri_screensaver, so it runs under busted without KOReader.
--
-- Usage:
--   local Fakes = require("saver_fakes")
--   local env = Fakes.new{ folder = "/pics", images = { "/pics/a.png", "/pics/b.png" } }
--   local saver = require("ri_screensaver").new(env.deps)
--   saver:showRandom()
--   assert.equals(0, env.counts.buffers_freed)
--
-- Failure injection (set on `env.fail`, can change between calls):
--   env.fail.render_raise[path] = true   render_image raises for this path
--   env.fail.render_nil[path]   = true   render_image returns nil for this path
--   env.fail.saver_new          = true   saver_widget:new raises
--   env.fail.ui_show            = true   ui_manager:show raises
--   env.fail.image_new          = true   image_widget:new raises
--
-- Every created buffer, image widget and saver widget is recorded in
-- `env.buffers`, `env.image_widgets` and `env.saver_widgets`. Each one counts
-- its own calls to `free` in `.free_calls`.

local Settings = require("ri_settings")
local Core = require("ri_core")

local Fakes = {}

-- Reader settings store (G_reader_settings stand-in).
local function newStore(initial)
    local store = { data = {} }
    for k, v in pairs(initial or {}) do store.data[k] = v end
    function store:readSetting(key) return self.data[key] end
    function store:saveSetting(key, value) self.data[key] = value end
    function store:isTrue(key) return self.data[key] == true end
    return store
end

-- Builds a directory map from a list of file paths. Each parent directory
-- lists its files and its child directories.
local function newFs(paths)
    local dirs = {}
    local function ensure(dir)
        dirs[dir] = dirs[dir] or { files = {}, subdirs = {} }
        return dirs[dir]
    end
    for _, path in ipairs(paths or {}) do
        local dir, name = path:match("^(.*)/([^/]+)$")
        ensure(dir).files[#ensure(dir).files + 1] = name
        -- register every ancestor as a subdirectory of its parent
        while dir and dir ~= "" do
            local parent, child = dir:match("^(.*)/([^/]+)$")
            if not parent then break end
            local p = ensure(parent)
            local known = false
            for _, s in ipairs(p.subdirs) do
                if s == child then known = true end
            end
            if not known then p.subdirs[#p.subdirs + 1] = child end
            dir = parent
        end
    end
    return {
        list = function(dir)
            local d = dirs[dir]
            if not d then error("cannot list " .. tostring(dir)) end
            local entries = {}
            for _, name in ipairs(d.subdirs) do
                entries[#entries + 1] = { name = name, is_dir = true }
            end
            for _, name in ipairs(d.files) do
                entries[#entries + 1] = { name = name, is_dir = false }
            end
            return entries
        end,
    }
end

-- Small deterministic generator (LCG), independent of math.random state.
local function newRng(seed)
    local state = seed or 1
    return function(n)
        state = (state * 1103515245 + 12345) % 2147483648
        return (state % n) + 1
    end
end

--- Creates a fake environment.
---@param opts table|nil
---   folder          string   image folder stored in settings (default none)
---   images          string[] image paths the fake filesystem contains
---   subfolders      boolean  include subfolders setting
---   store           table    initial reader settings values
---   screen          {w,h}    screen size (default 600x800)
---   image_size      {w,h}    size of decoded buffers (default 100x200)
---   screen_saver_mode boolean initial Device.screen_saver_mode
---   seed            integer  seed of the default rng
---   rng             function replaces the default rng
---@return table env { deps, fail, counts, buffers, image_widgets, saver_widgets,
---                    ui, device, screensaver, store, settings, logs, shown }
function Fakes.new(opts)
    opts = opts or {}
    local env = {
        fail = { render_raise = {}, render_nil = {} },
        buffers = {},
        image_widgets = {},
        saver_widgets = {},
        logs = {},
        shown = {}, -- widgets currently reported by isWidgetShown
        ui_calls = { show = 0, close = 0, setDirty = 0 },
        counts = { buffers_freed = 0, image_widgets_freed = 0 },
        renders = {}, -- paths passed to render_image, in order
    }
    local image_size = opts.image_size or { 100, 200 }
    local screen_size = opts.screen or { 600, 800 }

    -- Blitbuffer: fake decoded image with a counted free().
    local function newBuffer(path)
        local bb = { path = path, free_calls = 0 }
        function bb:getWidth() return image_size[1] end
        function bb:getHeight() return image_size[2] end
        function bb:free()
            self.free_calls = self.free_calls + 1
            env.counts.buffers_freed = env.counts.buffers_freed + 1
        end
        env.buffers[#env.buffers + 1] = bb
        return bb
    end

    local blitbuffer = { COLOR_BLACK = "black", COLOR_WHITE = "white" }

    local function render_image(path)
        env.renders[#env.renders + 1] = path
        if env.fail.render_raise[path] then error("render failed: " .. path) end
        if env.fail.render_nil[path] then return nil end
        return newBuffer(path)
    end

    -- ImageWidget class: keeps the options it was built with.
    local image_widget = {}
    function image_widget:new(o)
        if env.fail.image_new then error("image_widget:new failed") end
        local w = { opts = o, image = o.image, free_calls = 0, is_image_widget = true }
        function w:free()
            self.free_calls = self.free_calls + 1
            env.counts.image_widgets_freed = env.counts.image_widgets_freed + 1
            -- image_disposable: the widget owns and frees its buffer
            if self.opts.image_disposable and self.image and self.image.free then
                self.image:free()
            end
        end
        env.image_widgets[#env.image_widgets + 1] = w
        return w
    end

    -- ScreenSaverWidget class: a frame holding the image at index 1 and also
    -- referenced by `widget`, like the real widget.
    local saver_widget = {}
    function saver_widget:new(o)
        if env.fail.saver_new then error("saver_widget:new failed") end
        local w = { widget = o.widget, background = o.background,
                    covers_fullscreen = o.covers_fullscreen, free_calls = 0 }
        w[1] = { o.widget }
        function w:free() self.free_calls = self.free_calls + 1 end
        env.saver_widgets[#env.saver_widgets + 1] = w
        return w
    end

    local ui_manager = {}
    function ui_manager:show(w, mode)
        env.ui_calls.show = env.ui_calls.show + 1
        if env.fail.ui_show then error("ui_manager:show failed") end
        env.shown[w] = true
        env.last_show_mode = mode
    end
    function ui_manager:close(w)
        env.ui_calls.close = env.ui_calls.close + 1
        env.shown[w] = nil
    end
    function ui_manager:setDirty(w, mode)
        env.ui_calls.setDirty = env.ui_calls.setDirty + 1
        env.last_dirty = { widget = w, mode = mode }
    end
    function ui_manager:isWidgetShown(w) return env.shown[w] == true end

    local screen = {
        getWidth = function() return screen_size[1] end,
        getHeight = function() return screen_size[2] end,
    }

    local device = { screen = screen, screen_saver_mode = opts.screen_saver_mode or false }

    -- Screensaver table: `show` records its calls so tests can check pass-through.
    local screensaver = { show_calls = {} }
    function screensaver.show(self, ...)
        self.show_calls[#self.show_calls + 1] = { n = select("#", ...), ... }
    end

    local store = newStore(opts.store)
    local settings = Settings.new(store)
    if opts.folder then store:saveSetting(Settings.KEYS.folder, opts.folder) end
    if opts.subfolders ~= nil then store:saveSetting(Settings.KEYS.subfolders, opts.subfolders) end

    env.ui, env.device, env.screensaver = ui_manager, device, screensaver
    env.store, env.settings = store, settings

    env.deps = {
        screensaver = screensaver,
        settings = settings,
        core = Core,
        reader_settings = store,
        fs = newFs(opts.images),
        rng = opts.rng or newRng(opts.seed),
        device = device,
        screen = screen,
        ui_manager = ui_manager,
        render_image = render_image,
        image_widget = image_widget,
        saver_widget = saver_widget,
        blitbuffer = blitbuffer,
        log = function(msg) env.logs[#env.logs + 1] = msg end,
    }
    return env
end

--- Marks a fake widget as shown on screen (for example a foreign widget that
--- KOReader put in `screensaver.screensaver_widget`).
---@param env table
---@param widget table|nil a widget to use, or nil to create a plain one
---@return table widget
function Fakes.showForeign(env, widget)
    widget = widget or { foreign = true, free_calls = 0, [1] = { "foreign content" } }
    env.shown[widget] = true
    env.screensaver.screensaver_widget = widget
    return widget
end

Fakes.newRng = newRng
Fakes.newFs = newFs

return Fakes
