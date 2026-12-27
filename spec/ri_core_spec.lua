-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
local Core = require("ri_core")

describe("Core.validateInterval", function()
    it("accepts whole minutes from 5 up and warns below 60", function()
        local r = Core.validateInterval(5)
        assert.is_true(r.ok)
        assert.is_true(r.warn_short)
        r = Core.validateInterval(60)
        assert.is_true(r.ok)
        assert.is_false(r.warn_short)
    end)

    it("rejects values below 5, fractions and non-numbers", function()
        for _, v in ipairs({ 0, 1, 4, 4.9, 5.5, -10, "10", 0 / 0, math.huge }) do
            assert.is_false(Core.validateInterval(v).ok, tostring(v))
        end
        assert.is_false(Core.validateInterval(nil).ok)
    end)
end)
