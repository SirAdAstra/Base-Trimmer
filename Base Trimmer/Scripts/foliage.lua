local Config   = require("config")
local Settings = require("settings")
local Util     = require("util")

local Foliage = {}

local comps = nil
local compsTime = 0
local compsGen = 0
local refresh
local infoByAddr = {}
local meshAllowCache = {}
local boundsOk = nil
local pending = {}
local lastEditMs = {}
local BOUNDS_PAD = 300.0
local FLUSH_MAX_AREAS = 60
local FLUSH_MAX_INSTANCES = 1000
local FLUSH_MIN_AGE_MS = 1000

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
    for _, prefix in ipairs(Config.INTERNAL.MESH_NAME_AFTER) do
        local _, last = n:find(prefix, 1, true)
        if last then n = n:sub(last + 1) end
    end
    local allow = matchesAny(n, Settings.get("MESH_WHITELIST"))
                  and not matchesAny(n, Settings.get("MESH_BLACKLIST"))
                  and not matchesAny(lower(key), Config.INTERNAL.MESH_NEVER)
    meshAllowCache[key] = allow
    if allow then
        log("foliage mesh allowed: " .. key)
    elseif Settings.get("LOG_REJECTED_MESHES") then
        log("foliage mesh rejected: " .. key)
    end
    return allow
end

local function addressOf(o)
    local ok, a = pcall(function() return o:GetAddress() end)
    if ok and a then return a end
    return nil
end

local ksl

local function worldBounds(hism)
    if not (ksl and ksl:IsValid()) then
        ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    end
    local o, e = {}, {}
    local ok = pcall(function() ksl:GetComponentBounds(hism, o, e, {}) end)
    if not (ok and o.X and e.X) or e.X <= 0 or e.Y <= 0 then return nil end
    return { minx = o.X - e.X - BOUNDS_PAD, miny = o.Y - e.Y - BOUNDS_PAD,
             maxx = o.X + e.X + BOUNDS_PAD, maxy = o.Y + e.Y + BOUNDS_PAD }
end

local instanceXY

local function checkBounds(entries)
    local tested = 0
    for _, e in ipairs(entries) do
        if tested >= 3 then break end
        if e.b then
            local okN, n = pcall(function() return e.h:GetInstanceCount() end)
            if okN and type(n) == "number" and n > 0 then
                local x, y = instanceXY(e.h, n - 1)
                if not x then return nil end
                tested = tested + 1
                if x < e.b.minx or x > e.b.maxx or y < e.b.miny or y > e.b.maxy then
                    log(string.format("bounds check: instance at %.0f,%.0f, bounds %.0f..%.0f, %.0f..%.0f",
                        x, y, e.b.minx, e.b.maxx, e.b.miny, e.b.maxy))
                    return false
                end
            end
        end
    end
    if tested == 0 then return nil end
    return true
end

local function addComponent(r, hism)
    if not hism:IsValid() then return end
    local addr = addressOf(hism)
    local mesh = hism.StaticMesh
    local maddr = mesh and addressOf(mesh)
    local info = addr and infoByAddr[addr]
    if not info or not maddr or info.mesh ~= maddr then
        info = { mesh = maddr, allow = isTargetFoliage(hism) }
    end
    if addr then r.info[addr] = info end
    if not info.allow then return end
    local okN, n = pcall(function() return hism:GetInstanceCount() end)
    if not okN or type(n) ~= "number" then n = nil end
    if n == nil or n ~= info.n then
        if not (n and info.n and n < info.n) then info.since = r.gen end
        info.n = n
        info.b = boundsOk ~= false and worldBounds(hism) or nil
    end
    if n ~= 0 then
        r.list[#r.list + 1] = { h = hism, addr = addr, b = info.b, since = info.since }
    end
end

function Foliage.ready(budgetMs)
    if comps and (nowMs() - compsTime) < Settings.get("CACHE_TTL_MS") then return true end
    local t0 = nowMs()
    if not refresh then
        compsGen = compsGen + 1
        refresh = { all = FindAllOf(Config.INTERNAL.FOLIAGE_COMPONENT_CLASS) or {}, i = 1,
                    list = {}, info = {}, gen = compsGen }
        return false
    end
    local r = refresh
    while r.i <= #r.all and nowMs() - t0 < budgetMs do
        pcall(addComponent, r, r.all[r.i])
        r.i = r.i + 1
    end
    if r.i <= #r.all then return false end
    refresh = nil
    infoByAddr = r.info
    if boundsOk == nil then
        boundsOk = checkBounds(r.list)
        if boundsOk ~= nil then
            log("foliage component bounds " .. (boundsOk and "usable - queries only near buildings"
                or "do not match instances - every component is queried"))
        end
    end
    comps, compsTime = r.list, nowMs()
    log(string.format("foliage components after filter: %d of %d", #comps, #r.all))
    return false
end

local function touches(e, a)
    if not (boundsOk and e.b) then return true end
    local r = a.radius
    return a.center.X + r >= e.b.minx and a.center.X - r <= e.b.maxx
       and a.center.Y + r >= e.b.miny and a.center.Y - r <= e.b.maxy
end

function Foliage.resetCache()
    comps, refresh = nil, nil
end

function Foliage.resetWorld()
    comps, refresh = nil, nil
    infoByAddr = {}
    boundsOk = nil
    pending = {}
    lastEditMs = {}
end

function Foliage.resetPending()
    for _, p in pairs(pending) do
        for _, a in pairs(p.areas) do a.info.scannedGen = nil end
    end
    pending = {}
end

function Foliage.clearMeshAllowCache()
    meshAllowCache = {}
end

local function collectIndicesInRadius(hism, center, radius, limit)
    local indices = {}
    if not Settings.get("USE_OVERLAP_QUERY") then return indices end

    local ok, arr = pcall(function()
        return hism:GetInstancesOverlappingSphere(center, radius, true)
    end)
    if not ok or not arr then return indices end

    local n = 0
    local okLen = pcall(function() n = #arr end)
    if not okLen or n == 0 then return indices end

    local take = math.min(n, limit or n)
    for i = 1, take do
        local idx = toInt(arr[i])
        if idx then indices[#indices + 1] = idx end
    end
    table.sort(indices, function(a, b) return a > b end)
    return indices, take < n
end

local transformErrOnce = false
function instanceXY(hism, idx)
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

local function indicesFor(hism, a)
    local indices = collectIndicesInRadius(hism, a.center, a.radius)
    if a.tri and #indices > 0 then indices = filterTriangle(hism, indices, a.tri, a.pad) end
    return indices
end

local function mayHaveInstances(hism, center, radius)
    local ok, n = pcall(function() return #hism:GetInstancesOverlappingSphere(center, radius, true) end)
    return not ok or n > 0
end

local function hasGrass(hism, a)
    if a.tri then return #indicesFor(hism, a) > 0 end
    return mayHaveInstances(hism, a.center, a.radius)
end

local function enclosing(areas)
    local minx, miny, minz = math.huge, math.huge, math.huge
    local maxx, maxy, maxz = -math.huge, -math.huge, -math.huge
    for _, a in ipairs(areas) do
        local c, r = a.center, a.radius
        minx, miny, minz = math.min(minx, c.X - r), math.min(miny, c.Y - r), math.min(minz, c.Z - r)
        maxx, maxy, maxz = math.max(maxx, c.X + r), math.max(maxy, c.Y + r), math.max(maxz, c.Z + r)
    end
    local center = { X = (minx + maxx) * 0.5, Y = (miny + maxy) * 0.5, Z = (minz + maxz) * 0.5 }
    local radius = 0
    for _, a in ipairs(areas) do
        local dx, dy, dz = a.center.X - center.X, a.center.Y - center.Y, a.center.Z - center.Z
        radius = math.max(radius, math.sqrt(dx * dx + dy * dy + dz * dz) + a.radius)
    end
    return { center = center, radius = radius }
end

function Foliage.startScan(areas)
    return { areas = areas, all = enclosing(areas), list = comps or {}, gen = compsGen, i = 1,
             hits = {}, queries = 0, ms = 0 }
end

local function scanComponent(job, e)
    if not e.h:IsValid() or not touches(e, job.all) then return end
    local near = {}
    for _, a in ipairs(job.areas) do
        if e.since > (a.scannedGen or 0) and touches(e, a) then near[#near + 1] = a end
    end
    if #near == 0 then return end
    if #near > 2 then
        job.queries = job.queries + 1
        if not mayHaveInstances(e.h, job.all.center, job.all.radius) then return end
    end
    for _, a in ipairs(near) do
        job.queries = job.queries + 1
        if hasGrass(e.h, a) then
            job.hits[a.key] = true
            local id = e.addr or e
            local p = pending[id]
            if not p then
                p = { h = e.h, areas = {}, order = {}, n = 0, at = nowMs() }
                pending[id] = p
            end
            if not p.areas[a.key] then
                p.areas[a.key] = a
                p.order[#p.order + 1] = a.key
                p.n = p.n + 1
            end
        end
    end
end

function Foliage.scanStep(job, budgetMs)
    local t0 = nowMs()
    while job.i <= #job.list and nowMs() - t0 < budgetMs do
        pcall(scanComponent, job, job.list[job.i])
        job.i = job.i + 1
    end
    job.ms = job.ms + (nowMs() - t0)
    if job.i <= #job.list then return false end
    for _, a in ipairs(job.areas) do a.scannedGen = job.gen end
    return true
end

function Foliage.hasPending()
    return next(pending) ~= nil
end

local function meshNameOf(hism)
    local name = "?"
    pcall(function() name = hism.StaticMesh:GetFName():ToString() end)
    return name
end

local function removeFrom(hism, areas)
    local list, seen, used = {}, {}, 0
    for _, a in ipairs(areas) do
        if #list >= FLUSH_MAX_INSTANCES then break end
        local indices, partial
        if a.tri then
            indices = indicesFor(hism, a)
        else
            indices, partial = collectIndicesInRadius(hism, a.center, a.radius, FLUSH_MAX_INSTANCES - #list)
        end
        for _, idx in ipairs(indices) do
            if not seen[idx] then
                if #list >= FLUSH_MAX_INSTANCES then
                    partial = true
                    break
                end
                seen[idx] = true
                list[#list + 1] = idx
            end
        end
        if partial then break end
        used = used + 1
    end
    if #list == 0 then return 0, used end
    table.sort(list, function(x, y) return x > y end)

    local okBefore, before = pcall(function() return hism:GetInstanceCount() end)
    if not pcall(function() hism:RemoveInstances(list) end) then
        for _, idx in ipairs(list) do
            pcall(function() hism:RemoveInstance(idx) end)
        end
    end
    local okAfter, after = pcall(function() return hism:GetInstanceCount() end)
    if okBefore and okAfter and type(before) == "number" and type(after) == "number"
            and before - after ~= #list then
        log(string.format("[verify] MISMATCH mesh=%s asked=%d removed=%d (count %d -> %d)",
            meshNameOf(hism), #list, before - after, before, after))
    end
    return #list, used
end

function Foliage.flushOne(force)
    local now = nowMs()
    local cooldown = Settings.get("COMPONENT_EDIT_COOLDOWN_MS") or 0
    local best, bestId
    for id, p in pairs(pending) do
        local last = lastEditMs[id]
        if (force or p.n >= FLUSH_MAX_AREAS or now - p.at >= FLUSH_MIN_AGE_MS)
                and not (last and now - last < cooldown) and (not best or p.n > best.n) then
            best, bestId = p, id
        end
    end
    if not best then return nil end

    local areas = {}
    for _, key in ipairs(best.order) do
        if #areas >= FLUSH_MAX_AREAS then break end
        areas[#areas + 1] = best.areas[key]
    end

    local ok, valid = pcall(function() return best.h:IsValid() and isTargetFoliage(best.h) end)
    if not (ok and valid) then
        pending[bestId] = nil
        local lost = {}
        for _, a in pairs(best.areas) do lost[#lost + 1] = a end
        return { lost = lost }
    end
    local removed, used = removeFrom(best.h, areas)
    for i = 1, used do best.areas[areas[i].key] = nil end
    table.move(best.order, used + 1, #best.order + used, 1)
    best.n = best.n - used
    if best.n <= 0 then pending[bestId] = nil end
    if removed > 0 then lastEditMs[bestId] = nowMs() end
    log(string.format("removed %d instance(s) around %d build(s), %.1f ms", removed, used, nowMs() - now))
    return {}
end

return Foliage
