-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Gen = require("helpers.gen")

describe("seeded generator helper", function()
    it("produces the same sequence for the same seed", function()
        local a, b = Gen.new(42), Gen.new(42)
        for _ = 1, 50 do
            assert.are.equal(a:int(1, 1000), b:int(1, 1000))
        end
    end)

    it("keeps ints inside the requested range", function()
        local g = Gen.new(7)
        for _ = 1, 500 do
            local n = g:int(3, 9)
            assert.is_true(n >= 3 and n <= 9)
        end
    end)

    it("runs at least 100 iterations", function()
        local runs = 0
        Gen.property("helper self-test", function() runs = runs + 1 end, 5)
        assert.is_true(runs >= 100)
    end)

    it("reports the seed when a property fails", function()
        local ok, err = pcall(Gen.property, "failing", function() error("boom") end)
        assert.is_false(ok)
        assert.is_truthy(err:find("seed=%d+"))
    end)
end)
