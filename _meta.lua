-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Plugin metadata read by KOReader's plugin loader.
-- Strings are wrapped with KOReader's gettext when available; outside KOReader
-- (for example in busted) the English text is used as is.
local ok, gettext = pcall(require, "gettext")
local _ = ok and type(gettext) == "function" and gettext or function(s) return s end

return {
    name = "randomimage",
    fullname = _("Random image"),
    description = _([[Wakes the Kindle on a timer and replaces the sleep screen with a random image from a folder you choose. No network is used.]]),
    version = "1.1.0",
}
