-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Pure logic for RandomImage: listing, picking, validation, decisions.
-- Does not require KOReader. Filesystem, rng and loader are injected.
-- The folder is only listed, never written (random-image-wake 9.4).
--
-- Reading guide (for readers new to Lua): this file returns one table, `Core`,
-- and every `function Core.x` is a public function of it, like a static method.
-- Functions declared `local` are private to the file. Typical use:
--   local paths = Core.listCandidates(fs, "/mnt/us/pics", true)
--   local path  = Core.pickLoadable(paths, last_image, rng, load)

local Core = {}

local SUPPORTED = { png = true, jpg = true, jpeg = true, bmp = true, gif = true, webp = true }
Core.SUPPORTED_EXTENSIONS = SUPPORTED

--- Shortest accepted refresh interval, in minutes. The Kindle reaches the
--- ready-to-suspend state about a minute after locking, and KOReader drops an
--- alarm that is already in the past by then, so shorter intervals never fire.
Core.MIN_INTERVAL_MINUTES = 5

local MAX_DEPTH = 32 -- guards against symlink loops

--- True when the file name has a supported image extension (case-insensitive).
---@param filename any
---@return boolean
function Core.isSupportedImage(filename)
    if type(filename) ~= "string" then return false end
    local ext = filename:match("%.([^%./\\]+)$")
    return ext ~= nil and SUPPORTED[ext:lower()] == true
end

-- Joins a directory and a file name with exactly one "/".
local function join(dir, name)
    if dir:sub(-1) == "/" then return dir .. name end
    return dir .. "/" .. name
end

--- Returns the paths of supported images in folder (and subfolders when asked).
--- Unreadable folders are skipped, and depth is limited to avoid symlink loops.
---@param fs { list: fun(dir: string): { name: string, is_dir: boolean }[] } injected filesystem
---@param folder string|nil
---@param include_subfolders boolean|nil
---@return string[] paths
function Core.listCandidates(fs, folder, include_subfolders)
    local result = {}
    if type(folder) ~= "string" or folder == "" then return result end

    -- Depth-first walk. pcall acts as try/catch: an unreadable folder is skipped.
    local function walk(dir, depth)
        local ok, entries = pcall(fs.list, dir)
        if not ok or type(entries) ~= "table" then return end
        for _, entry in ipairs(entries) do
            local name = entry.name
            if type(name) == "string" and name ~= "." and name ~= ".." then
                if entry.is_dir then
                    if include_subfolders and depth < MAX_DEPTH then
                        walk(join(dir, name), depth + 1)
                    end
                elseif Core.isSupportedImage(name) then
                    result[#result + 1] = join(dir, name)
                end
            end
        end
    end

    walk(folder, 0)
    return result
end

--- Picks one candidate at random. With more than one candidate the result
--- differs from last_image (random-image-wake 5.2). Returns nil for an empty list.
---@param candidates string[]
---@param last_image string|nil
---@param rng fun(n: integer): integer returns an integer in 1..n
---@return string|nil path
function Core.pickImage(candidates, last_image, rng)
    if type(candidates) ~= "table" or #candidates == 0 then return nil end
    local pool = {}
    for _, path in ipairs(candidates) do
        if path ~= last_image then pool[#pool + 1] = path end
    end
    if #pool == 0 then
        -- every candidate equals last_image: nothing else to choose
        return candidates[1]
    end
    local index = rng(#pool)
    return pool[index]
end

--- Picks until a candidate passes load. Failing paths are removed from the
--- working list, so it always terminates (random-image-wake 5.7).
--- `load` is a callback (like a Predicate<String>) that tries to decode the
--- image; the caller keeps the decoded result, this function only needs a yes/no.
---@param candidates string[]
---@param last_image string|nil
---@param rng fun(n: integer): integer
---@param load fun(path: string): boolean true when the image can be decoded
---@return string|nil path nil when every candidate fails
function Core.pickLoadable(candidates, last_image, rng, load)
    local remaining = {}
    for i, path in ipairs(candidates or {}) do remaining[i] = path end

    while #remaining > 0 do
        local path = Core.pickImage(remaining, last_image, rng)
        if path == nil then return nil end
        local ok, loaded = pcall(load, path)
        if ok and loaded then return path end
        local kept = {}
        for _, p in ipairs(remaining) do
            if p ~= path then kept[#kept + 1] = p end
        end
        remaining = kept
    end
    return nil
end

--- Accepts only numbers that are whole minutes >= 1. Everything else is rejected
--- (nil, strings, NaN, infinity, fractions, values below 1). warn_short is set
--- for accepted values below 60 (random-image-wake 2.5, 2.6, 2.7).
---@param value any
---@return { ok: boolean, minutes: integer|nil, warn_short: boolean }
function Core.validateInterval(value)
    if type(value) ~= "number"
        or value ~= value
        or value == math.huge or value == -math.huge
        or value < Core.MIN_INTERVAL_MINUTES
        or value % 1 ~= 0 then
        return { ok = false, minutes = nil, warn_short = false }
    end
    return { ok = true, minutes = value, warn_short = value < 60 }
end

---@class RandomImageState
---@field supported boolean device can wake on an RTC alarm
---@field enabled boolean timed refresh is switched on
---@field folder string|nil
---@field wallpaper_selected boolean screensaver_type is "randomimage"
---@field battery integer|nil percent, nil when unknown
---@field threshold integer|nil percent
---@field charging boolean

--- True when an RTC alarm must be pending (random-image-wake 1.5, 3.2, 3.3, 7.2 to
--- 7.4, 9.3, 10.5, 10.6).
---@param state RandomImageState
---@return boolean
function Core.shouldSchedule(state)
    if type(state) ~= "table" then return false end
    if not state.supported or not state.enabled or not state.wallpaper_selected then
        return false
    end
    if type(state.folder) ~= "string" or state.folder == "" then return false end
    if state.charging then return true end
    if state.battery == nil then return true end
    return state.battery >= (state.threshold or 0)
end

return Core
