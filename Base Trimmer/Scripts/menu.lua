local Settings = require("settings")
local Util     = require("util")

local Menu = {}

local SCHEMA_VERSION = 2

local OPTIONS = {
    { key = "section_trim", type = "section" },
    { key = "TRIM_FOUNDATION", type = "boolean" },
    { key = "TRIM_WALLS", type = "boolean" },
    { key = "TRIM_FENCE", type = "boolean" },
    { key = "TRIM_DEFENSE_WALL", type = "boolean" },
    { key = "TRIM_PRODUCTION", type = "boolean" },
    { key = "TRIM_FARM", type = "boolean" },
    { key = "TRIM_PALS", type = "boolean" },
    { key = "TRIM_DEFENSE", type = "boolean" },
    { key = "TRIM_LIGHT", type = "boolean" },
    { key = "TRIM_FURNITURE", type = "boolean" },
    { key = "TRIM_OTHER", type = "boolean" },
    { key = "section_exclude", type = "section" },
    { key = "BUILDING_EXCLUDE_TEXT", type = "text", max_length = 256, hint = "Torch, Wood_Fence" },
    { key = "section_debug", type = "section" },
    { key = "DEBUG", type = "boolean" },
    { key = "LOG_BUILDING_CLASSES", type = "boolean" },
}

local log = Util.log

local okTexts, Texts = pcall(require, "menu_text")
if not okTexts or type(Texts) ~= "table" or type(Texts.en) ~= "table" then
    Texts = { en = { title = "Base Trimmer", options = {} } }
end

local function textOf(lang, key)
    local t = Texts[lang]
    return t and type(t.options) == "table" and t.options[key] or nil
end

function Menu.schema()
    local en = Texts.en
    local s = {
        id = "BaseTrimmer",
        mod_folder = "BaseTrimmer",
        version = SCHEMA_VERSION,
        apply_mode = "event",
        title = en.title or "Base Trimmer",
        description = en.description,
        titles = {},
        descriptions = {},
        options = {},
    }
    for lang, t in pairs(Texts) do
        if lang ~= "en" and type(t) == "table" then
            s.titles[lang] = t.title
            s.descriptions[lang] = t.description
        end
    end
    for _, def in ipairs(OPTIONS) do
        local o = {}
        for k, v in pairs(def) do o[k] = v end
        local e = textOf("en", def.key) or {}
        o.label = e.label or def.key
        o.description = e.description
        o.labels, o.descriptions = {}, {}
        for lang in pairs(Texts) do
            local tr = lang ~= "en" and textOf(lang, def.key) or nil
            if tr then
                o.labels[lang] = tr.label
                o.descriptions[lang] = tr.description
            end
        end
        if def.type ~= "section" then o.default = Settings.get(def.key) end
        s.options[#s.options + 1] = o
    end
    return s
end

local function apply(values)
    if type(values) ~= "table" then return end
    local pick = {}
    for _, def in ipairs(OPTIONS) do
        if def.type ~= "section" and values[def.key] ~= nil then
            pick[def.key] = values[def.key]
        end
    end
    Settings.apply_settings(pick)
end

local sdk
local generation = 0

function Menu.start()
    local okSdk, client = pcall(require, "PalModOptionsClient")
    if not okSdk or type(client) ~= "table" then
        log("[menu] Mod Options SDK not loaded, using config.lua (" .. tostring(client) .. ")")
        return
    end
    local okReg, err = pcall(client.register_when_ready, Menu.schema(), function(values, regErr)
        if values == nil then
            log("[menu] Mod Options unavailable, using config.lua: " .. tostring(regErr))
            return
        end
        sdk = client
        generation = client.generation()
        apply(values)
        log("[menu] Mod Options page registered")
    end)
    if not okReg then log("[menu] registration error: " .. tostring(err)) end
end

function Menu.sync()
    if not sdk then return false end
    local changed = false
    local ok, err = pcall(function()
        local gen, did = sdk.sync(generation, function(values) apply(values) end)
        generation = gen
        changed = did == true
    end)
    if not ok then log("[menu] sync error: " .. tostring(err)) end
    return changed
end

return Menu
