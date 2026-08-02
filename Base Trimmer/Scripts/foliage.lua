local Config   = require("config")
local Settings = require("settings")
local Util     = require("util")

local Foliage = {}

local hismCache = nil
local hismCacheTime = 0
local meshAllowCache = {}

local function nowMs() return os.clock() * 1000 end

local log = Util.log

local function lower(s) return string.lower(s or "") end

local function toInt(v)
    if type(v) == "number" then return v end
    if type(v) == "userdata" or type(v) == "table" then
        local ok, r = pcall(function() return v:get() end)
        if ok and type(r) == "number" then return r end
    end
    return nil
end

local function matchesAny(name, list)
    for _, sub in ipairs(list) do
        if string.find(name, sub, 1, true) then return true end
    end
    return false
end

local function isTargetFoliage(hism)
    local mesh = hism.StaticMesh
    if not mesh or not mesh:IsValid() then return false end

    local key = mesh:GetFName():ToString()
    local cached = meshAllowCache[key]
    if cached ~= nil then return cached end

    local n = lower(key)
    local allow = matchesAny(n, Settings.get("MESH_WHITELIST"))
                  and not matchesAny(n, Settings.get("MESH_BLACKLIST"))
    meshAllowCache[key] = allow
    if allow then
        log("foliage mesh allowed: " .. key)
    elseif Settings.get("LOG_REJECTED_MESHES") then
        log("foliage mesh rejected: " .. key)
    end
    return allow
end

local function getFoliageComponents()
    if hismCache and (nowMs() - hismCacheTime) < Settings.get("CACHE_TTL_MS") then
        return hismCache
    end

    local list = {}
    local all = FindAllOf(Config.INTERNAL.FOLIAGE_COMPONENT_CLASS) or {}
    for _, hism in ipairs(all) do
        if hism:IsValid() and isTargetFoliage(hism) then
            list[#list + 1] = hism
        end
    end
    hismCache = list
    hismCacheTime = nowMs()
    log(string.format("foliage components after filter: %d of %d", #hismCache, #all))
    return hismCache
end

function Foliage.resetCache()
    hismCache = nil
    hismCacheTime = 0
end

function Foliage.clearMeshAllowCache()
    meshAllowCache = {}
end

local function collectIndicesInRadius(hism, center, radius)
    local indices = {}
    if not Settings.get("USE_OVERLAP_QUERY") then return indices end

    local ok, arr = pcall(function()
        return hism:GetInstancesOverlappingSphere(center, radius, true)
    end)
    if not ok or not arr then return indices end

    local n = 0
    local okLen = pcall(function() n = #arr end)
    if not okLen or n == 0 then return indices end

    for i = 1, n do
        local idx = toInt(arr[i])
        if idx then indices[#indices + 1] = idx end
    end
    table.sort(indices, function(a, b) return a > b end)
    return indices
end

function Foliage.removeAround(center, radius)
    local removed = 0
    for _, hism in ipairs(getFoliageComponents()) do
        if hism:IsValid() then
            local indices = collectIndicesInRadius(hism, center, radius)
            local cnt = #indices
            if cnt > 0 then
                local okBatch = pcall(function() hism:RemoveInstances(indices) end)
                if okBatch then
                    removed = removed + cnt
                else
                    for _, idx in ipairs(indices) do
                        pcall(function() hism:RemoveInstance(idx) end)
                        removed = removed + 1
                    end
                end
            end
        end
    end
    return removed
end

return Foliage
