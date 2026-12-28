-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Validates the pet status that MyFriend.PET publishes in KOReader's
-- pluginshare table (pluginshare.myfriendpet, contract version 1).
-- Pure module: does not require KOReader. The share is injected.
--
-- The share is treated as untrusted input: anything wrong gives nil plus an
-- English reason for the log, and nothing here raises. Only the fields the
-- strip uses are copied, so extra fields cannot change the result and the
-- input is never modified (status-strip 6.8, 6.9).
local Pet = {}

Pet.SUPPORTED_VERSION = 1
Pet.MAX_SIDE = 64
Pet.NEEDS = { "fullness", "happiness", "energy", "hygiene" }
Pet.POSE_SYMBOLS = {
    sleeping = "z",
    sad = ":(",
    happy = ":)",
    normal = ":|",
}

local function isInteger(v)
    return type(v) == "number" and v == math.floor(v) and v == v and v ~= math.huge and v ~= -math.huge
end

--- Pose_Symbol for a pose. Unknown values and non-strings give the "normal"
--- symbol (status-strip 5.6).
---@param pose any
---@return string
function Pet.poseSymbol(pose)
    if type(pose) == "string" then
        local symbol = Pet.POSE_SYMBOLS[pose]
        if symbol then
            return symbol
        end
    end
    return Pet.POSE_SYMBOLS.normal
end

-- Copies a drawing { w, h, blocks } when it is valid. Returns the copy, or nil
-- plus the reason. `icon` is not copied here; the caller handles it.
local function copyDrawing(d, what)
    if type(d) ~= "table" then
        return nil, what .. " is not a table"
    end
    local w, h = d.w, d.h
    if not (isInteger(w) and isInteger(h) and w >= 1 and w <= Pet.MAX_SIDE and h >= 1 and h <= Pet.MAX_SIDE) then
        return nil, what .. " size is not a whole number from 1 to " .. Pet.MAX_SIDE
    end
    if type(d.blocks) ~= "table" then
        return nil, what .. " has no block list"
    end
    local blocks = {}
    for i = 1, #d.blocks do
        local b = d.blocks[i]
        if type(b) ~= "table" then
            return nil, what .. " block " .. i .. " is not a table"
        end
        local x, y, bw, color = b.x, b.y, b.w, b.color
        if not (isInteger(x) and isInteger(y) and isInteger(bw) and isInteger(color)) then
            return nil, what .. " block " .. i .. " has a field that is not a whole number"
        end
        if x < 0 or y < 0 or bw < 1 or color < 0 or color > 255 or x + bw > w or y >= h then
            return nil, what .. " block " .. i .. " is outside the drawing or has a bad color"
        end
        blocks[i] = { x = x, y = y, w = bw, color = color }
    end
    return { w = w, h = h, blocks = blocks }
end

-- Sprite plus its optional icon. A bad sprite gives nil and a reason. A bad
-- icon, or one larger than the sprite, is dropped alone (status-strip 5.8).
local function copySprite(s)
    local sprite, reason = copyDrawing(s, "sprite")
    if not sprite then
        return nil, reason
    end
    if s.icon ~= nil then
        local icon, why = copyDrawing(s.icon, "icon")
        if icon and (icon.w > sprite.w or icon.h > sprite.h) then
            icon, why = nil, "icon is larger than the sprite"
        end
        sprite.icon = icon
        if not icon then
            reason = why
        end
    end
    return sprite, reason
end

-- Copies { kind, ready, progress } when valid; remaining, unit and unknown
-- fields are ignored (strip-evolution 4.4). Returns nil plus a reason otherwise.
local function copyEvolution(e)
    if type(e) ~= "table" then
        return nil, "evolution is not a table"
    end
    if e.kind ~= "evolve" and e.kind ~= "new_monster" then
        return nil, "evolution kind is not evolve or new_monster"
    end
    if type(e.ready) ~= "boolean" then
        return nil, "evolution ready is not a boolean"
    end
    local p = e.progress
    if not (isInteger(p) and p >= 0 and p <= 100) then
        return nil, "evolution progress is not a whole number from 0 to 100"
    end
    return { kind = e.kind, ready = e.ready, progress = p }
end

--- Validates a Pet_Status table already obtained.
---@param status any
---@return table|nil pet  { needs, pose, sleeping, needs_care, sprite|nil, evolution|nil }
---@return string|nil reason  English text for the log when pet is nil
---@return string|nil sprite_reason  set when only the sprite or icon was rejected
---@return string|nil evolution_reason  set when only the evolution was rejected
function Pet.normalize(status)
    if type(status) ~= "table" then
        return nil, "pet status is not a table"
    end
    if status.version ~= Pet.SUPPORTED_VERSION then
        return nil, "pet status version is " .. tostring(status.version) .. ", expected " .. Pet.SUPPORTED_VERSION
    end
    if status.departed == true then
        return nil, "the pet has departed"
    end
    local needs = status.needs
    if type(needs) ~= "table" then
        return nil, "pet status has no needs table"
    end
    local copy = {}
    for _, key in ipairs(Pet.NEEDS) do
        local v = needs[key]
        if not (isInteger(v) and v >= 0 and v <= 100) then
            return nil, "need " .. key .. " is missing or not a whole number from 0 to 100"
        end
        copy[key] = v
    end
    local pet = {
        needs = copy,
        pose = type(status.pose) == "string" and status.pose or "normal",
        sleeping = status.sleeping == true,
        needs_care = status.needs_care == true, -- anything else counts as false (6.14)
    }
    local sprite_reason
    if status.sprite ~= nil then
        pet.sprite, sprite_reason = copySprite(status.sprite)
    end
    local evolution_reason
    if status.evolution ~= nil then
        pet.evolution, evolution_reason = copyEvolution(status.evolution)
    end
    return pet, nil, sprite_reason, evolution_reason
end

--- Reads the share and returns a clean pet table. Calls only getStatus, once,
--- inside pcall (status-strip 6.2, 6.8).
---@param share table|nil  pluginshare.myfriendpet
---@return table|nil pet
---@return string|nil reason
---@return string|nil sprite_reason
---@return string|nil evolution_reason  passed through from normalize
function Pet.read(share)
    if type(share) ~= "table" then
        return nil, "MyFriend.PET share is not available"
    end
    local okv, version = pcall(function() return share.version end)
    if not okv or version ~= Pet.SUPPORTED_VERSION then
        return nil, "pet share version is " .. tostring(okv and version or nil) .. ", expected " .. Pet.SUPPORTED_VERSION
    end
    local okg, getStatus = pcall(function() return share.getStatus end)
    if not okg or type(getStatus) ~= "function" then
        return nil, "pet share has no getStatus function"
    end
    local ok, status = pcall(getStatus)
    if not ok then
        return nil, "getStatus raised: " .. tostring(status)
    end
    if status == nil then
        return nil, "getStatus returned nothing"
    end
    return Pet.normalize(status)
end

return Pet
