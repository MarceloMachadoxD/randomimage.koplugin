-- Copyright (C) 2026 Marcelo Machado
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Translation lookup for RandomImage.
-- Pure module: does not require KOReader. The file reader, base directory and
-- language are injected, so it runs on a PC.
--
-- How it works: the English text is the key. The .po file maps an English
-- string to its Portuguese translation, and anything missing falls back to the
-- English key itself. Usage in the shell modules:
--   local _ = I18N.forSettings(G_reader_settings)
--   _("Change image now")  --> "Trocar imagem agora" when the language is pt_BR
local I18N = {}

-- Escape sequences allowed inside .po strings.
local ESCAPES = { n = "\n", t = "\t", r = "\r", ['"'] = '"', ["\\"] = "\\" }

local function unescape(s)
    return (s:gsub("\\(.)", function(c)
        return ESCAPES[c] or ("\\" .. c)
    end))
end

--- Parses the text of a .po file into { [msgid] = msgstr }.
--- Entries with an empty msgstr (and the header entry) are skipped, so the
--- English key is used for them. Entries with msgctxt are keyed by msgid only.
---@param text string|nil
---@return table<string, string>
function I18N.parsePo(text)
    local dict = {}
    if type(text) ~= "string" then
        return dict
    end
    local msgid, msgstr, current
    local function flush()
        if msgid and msgstr and msgid ~= "" and msgstr ~= "" then
            dict[msgid] = msgstr
        end
        msgid, msgstr, current = nil, nil, nil
    end
    for line in (text:gsub("\r\n?", "\n") .. "\n"):gmatch("(.-)\n") do
        line = line:match("^%s*(.-)%s*$")
        if line == "" then
            flush()
        elseif line:sub(1, 1) == "#" then
            -- comment
        elseif line:match("^msgctxt%s") then
            flush()
            current = "ctxt"
        elseif line:match("^msgid%s") then
            if msgid and msgstr then
                flush()
            end
            local v = line:match('^msgid%s+"(.*)"$')
            msgid, msgstr, current = unescape(v or ""), nil, "msgid"
        elseif line:match("^msgstr%s") then
            local v = line:match('^msgstr%s+"(.*)"$')
            msgstr, current = unescape(v or ""), "msgstr"
        elseif line:sub(1, 1) == '"' then
            local v = line:match('^"(.*)"$')
            if v then
                if current == "msgid" then
                    msgid = (msgid or "") .. unescape(v)
                elseif current == "msgstr" then
                    msgstr = (msgstr or "") .. unescape(v)
                end
            end
        end
    end
    flush()
    return dict
end

--- Returns the translation for key, or the key itself (English) when the
--- dictionary is missing or has no non-empty entry (random-image-wake 11.1, 11.5, 11.6).
---@param dict table<string, string>|nil
---@param key string
---@return string
function I18N.translate(dict, key)
    if type(dict) == "table" then
        local v = dict[key]
        if type(v) == "string" and v ~= "" then
            return v
        end
    end
    return key
end

--- Maps a KOReader language code to a translation directory, or nil when the
--- plugin has no translation (English keys are used).
---@param lang string|nil
---@return string|nil dir
function I18N.resolveLang(lang)
    if type(lang) == "string" and (lang:sub(1, 5) == "pt_BR" or lang:sub(1, 5) == "pt-BR") then
        return "pt_BR"
    end
    return nil
end

--- Reads the language from a KOReader-style settings store (G_reader_settings).
---@param store table|nil
---@return string|nil
function I18N.languageFromSettings(store)
    if store and store.readSetting then
        local ok, lang = pcall(store.readSetting, store, "language")
        if ok then
            return lang
        end
    end
    return nil
end

-- Directory of this file, found from the chunk's source path ("@/path/file.lua").
local function defaultBaseDir()
    local src = debug.getinfo(1, "S").source or ""
    local dir = src:match("^@(.*)[/\\][^/\\]*$")
    return dir or "."
end

-- Reads a whole file in binary mode; returns nil when it cannot be opened.
local function defaultRead(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local data = f:read("*a")
    f:close()
    return data
end

--- Loads the dictionary for lang from <base_dir>/l10n/<lang>/koreader.po.
--- Returns an empty dictionary when the language has no file or it is unreadable.
---@param lang string|nil
---@param opts? { read?: fun(path: string): string|nil, base_dir?: string }
---@return table<string, string>
function I18N.load(lang, opts)
    opts = opts or {}
    local dir = I18N.resolveLang(lang)
    if not dir then
        return {}
    end
    local read = opts.read or defaultRead
    local base = opts.base_dir or defaultBaseDir()
    local ok, text = pcall(read, base .. "/l10n/" .. dir .. "/koreader.po")
    if not ok or type(text) ~= "string" then
        return {}
    end
    return I18N.parsePo(text)
end

--- Builds a translate function bound to the language in the settings store.
--- Usage: local _ = I18N.forSettings(G_reader_settings)
---@param store table|nil
---@param opts? table same options as I18N.load
---@return fun(key: string): string
function I18N.forSettings(store, opts)
    local dict = I18N.load(I18N.languageFromSettings(store), opts)
    return function(key)
        return I18N.translate(dict, key)
    end
end

return I18N
