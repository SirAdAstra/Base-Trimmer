local Config = require("config")

local Settings = {}

local function deepCopy(t)
    if type(t) ~= "table" then return t end
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = deepCopy(v)
    end
    return copy
end

local values = deepCopy(Config.USER)

function Settings.get(key)
    return values[key]
end

function Settings.apply_settings(newValues)
    if type(newValues) ~= "table" then return end
    for k, v in pairs(newValues) do
        if values[k] ~= nil then
            values[k] = v
        end
    end
end

function Settings.reload_settings()
    values = deepCopy(Config.USER)
end

return Settings
