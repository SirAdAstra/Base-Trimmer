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

local transformErrOnce = false
local function instanceXY(hism, idx)
    local x, y
    local ok, err = pcall(function()
        local t = {}
        local _, r2 = hism:GetInstanceTransform(idx, t, true)
        local tr = t.Translation
        if not (tr and tr.X) and (type(r2) == "table" or type(r2) == "userdata") then
            tr = r2.Translation
        end
        if tr and tr.X then x, y = tr.X, tr.Y end
    end)
    if not x and not transformErrOnce then
        transformErrOnce = true
        log("[tri] GetInstanceTransform unreadable - triangle filter off, circle used ("
            .. tostring(ok and "no Translation" or err) .. ")")
    end
    return x, y
end

local function filterTriangle(hism, indices, tri, pad)
    local out = {}
    for _, idx in ipairs(indices) do
        local x, y = instanceXY(hism, idx)
        if not x or Util.triContains(tri, x, y, pad) then out[#out + 1] = idx end
    end
    return out
end

local lastComponentEditMs = {}

local function componentKey(hism)
    local ok, k = pcall(function() return hism:GetFullName() end)
    return ok and k or nil
end

function Foliage.resetEditCooldowns()
    lastComponentEditMs = {}
end

local function meshNameOf(hism)
    local name = "?"
    pcall(function() name = hism.StaticMesh:GetFName():ToString() end)
    return name
end

function Foliage.removeAroundBatch(areas)
    local perKey, deferred = {}, {}
    for _, a in ipairs(areas) do perKey[a.key] = 0 end

    local cooldown = Settings.get("COMPONENT_EDIT_COOLDOWN_MS") or 0
    local now = nowMs()

    for _, hism in ipairs(getFoliageComponents()) do
        if hism:IsValid() then
            local ckey = cooldown > 0 and componentKey(hism) or nil
            local last = ckey and lastComponentEditMs[ckey]
            local cooling = last and (now - last) < cooldown

            local union, unionCount = {}, 0
            local hitKeys = {}
            for _, a in ipairs(areas) do
                local indices = collectIndicesInRadius(hism, a.center, a.radius)
                if a.tri and #indices > 0 then
                    indices = filterTriangle(hism, indices, a.tri, a.pad)
                end
                if #indices > 0 then
                    hitKeys[#hitKeys + 1] = { key = a.key, n = #indices }
                    for _, idx in ipairs(indices) do
                        if not union[idx] then
                            union[idx] = true
                            unionCount = unionCount + 1
                        end
                    end
                end
            end

            if unionCount > 0 then
                if cooling then
                    for _, h in ipairs(hitKeys) do deferred[h.key] = true end
                else
                    local list = {}
                    for idx in pairs(union) do list[#list + 1] = idx end
                    table.sort(list, function(x, y) return x > y end)

                    local okBefore, countBefore = pcall(function() return hism:GetInstanceCount() end)

                    local okBatch = pcall(function() hism:RemoveInstances(list) end)
                    if not okBatch then
                        for _, idx in ipairs(list) do
                            pcall(function() hism:RemoveInstance(idx) end)
                        end
                    end
                    if ckey then lastComponentEditMs[ckey] = nowMs() end

                    for _, h in ipairs(hitKeys) do
                        perKey[h.key] = (perKey[h.key] or 0) + h.n
                    end

                    local okAfter, countAfter = pcall(function() return hism:GetInstanceCount() end)
                    if okBefore and okAfter and type(countBefore) == "number"
                            and type(countAfter) == "number" then
                        local actual = countBefore - countAfter
                        if actual ~= unionCount then
                            log(string.format("[verify] MISMATCH mesh=%s asked=%d removed=%d (count %d -> %d)",
                                meshNameOf(hism), unionCount, actual, countBefore, countAfter))
                        end
                    end
                end
            end
        end
    end

    return perKey, deferred
end

return Foliage
