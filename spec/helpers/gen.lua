-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Seeded generator helper for property tests (busted).
--
-- Usage:
--   local Gen = require("helpers.gen")   -- or require("gen") via lpath
--   Gen.property("Feature: random-image-wake, Property N", function(g, i)
--       local n = g:int(1, 10)
--       assert(n >= 1 and n <= 10)
--   end)
--
-- The seed comes from the RI_SEED environment variable, otherwise from the
-- clock. On failure the error message contains the seed and iteration, so the
-- run can be reproduced with: RI_SEED=<seed> busted
-- Iterations default to 100 and can be raised with RI_ITERATIONS.
-- The PRNG is Park-Miller (minimal standard); the product stays below 2^46, so
-- it is exact in Lua 5.1/LuaJIT doubles and gives the same sequence everywhere.

local Gen = {}
Gen.__index = Gen

local MOD = 2147483647
local MUL = 16807

Gen.MIN_ITERATIONS = 100

function Gen.new(seed)
    seed = math.floor(tonumber(seed) or 1) % MOD
    if seed == 0 then seed = 1 end
    return setmetatable({ seed = seed, state = seed }, Gen)
end

-- Next raw value in 1..MOD-1.
function Gen:next()
    self.state = (self.state * MUL) % MOD
    return self.state
end

-- Float in [0, 1).
function Gen:float()
    return (self:next() - 1) / (MOD - 1)
end

-- Integer in lo..hi inclusive.
function Gen:int(lo, hi)
    if hi == nil then lo, hi = 1, lo end
    assert(hi >= lo, "Gen:int: empty range")
    return lo + math.floor(self:float() * (hi - lo + 1))
end

function Gen:bool()
    return self:int(0, 1) == 1
end

-- Random element of a non-empty array.
function Gen:pick(list)
    assert(#list > 0, "Gen:pick: empty list")
    return list[self:int(1, #list)]
end

-- String of length lo..hi drawn from `alphabet` (default a-z, 0-9).
function Gen:string(lo, hi, alphabet)
    alphabet = alphabet or "abcdefghijklmnopqrstuvwxyz0123456789"
    local n = self:int(lo or 0, hi or 12)
    local out = {}
    for i = 1, n do
        local k = self:int(1, #alphabet)
        out[i] = alphabet:sub(k, k)
    end
    return table.concat(out)
end

-- Array of lo..hi items produced by fn(gen, index).
function Gen:list(lo, hi, fn)
    local n = self:int(lo, hi)
    local out = {}
    for i = 1, n do out[i] = fn(self, i) end
    return out
end

-- Fisher-Yates shuffle returning a new array.
function Gen:shuffle(list)
    local out = {}
    for i, v in ipairs(list) do out[i] = v end
    for i = #out, 2, -1 do
        local j = self:int(1, i)
        out[i], out[j] = out[j], out[i]
    end
    return out
end

-- A function rng(n) -> integer in 1..n, usable as the injected rng of the core.
function Gen:rng()
    return function(n) return self:int(1, n) end
end

local function resolveSeed()
    local env = tonumber(os.getenv("RI_SEED") or "")
    if env then return env end
    return os.time() % MOD
end

local function resolveIterations(requested)
    local n = requested or tonumber(os.getenv("RI_ITERATIONS") or "") or Gen.MIN_ITERATIONS
    if n < Gen.MIN_ITERATIONS then n = Gen.MIN_ITERATIONS end
    return n
end

-- Runs fn(gen, iteration) `iterations` times (at least 100). Each iteration gets
-- a generator derived from the base seed, so a failing iteration can be
-- replayed. Any error is re-raised with the seed, iteration and tag.
function Gen.property(tag, fn, iterations)
    local base = resolveSeed()
    local count = resolveIterations(iterations)
    for i = 1, count do
        local g = Gen.new(base + i)
        local ok, err = pcall(fn, g, i)
        if not ok then
            error(string.format(
                "Property failed: %s\n  seed=%d iteration=%d (reproduce with RI_SEED=%d)\n  %s",
                tostring(tag), base, i, base, tostring(err)), 0)
        end
    end
    return count
end

return Gen
