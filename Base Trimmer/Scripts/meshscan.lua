local Settings = require("settings")
local Util     = require("util")

local MeshScan = {}

local log = Util.log

local function classNameOf(obj)
    local ok, name = pcall(function()
        local cls = obj:GetClass()
        return (cls and cls:IsValid()) and cls:GetFName():ToString() or nil
    end)
    return (ok and name) or "?"
end

local function materialChain(mat)
    local parts = {}
    local cur = mat
    local guard = 0
    while cur and cur:IsValid() and guard < 8 do
        local ok, name = pcall(function() return cur:GetFName():ToString() end)
        parts[#parts + 1] = ok and name or "?"
        local nextMat = nil
        pcall(function()
            local p = cur.Parent
            if p and p:IsValid() then nextMat = p end
        end)
        cur = nextMat
        guard = guard + 1
    end
    if #parts == 0 then return "?" end
    return table.concat(parts, " <- ")
end

local function materialsOf(comp)
    local chains = {}
    pcall(function()
        local n = comp:GetNumMaterials()
        for i = 0, n - 1 do
            local mat = comp:GetMaterial(i)
            chains[#chains + 1] = (mat and mat:IsValid()) and materialChain(mat) or "<none>"
        end
    end)
    if #chains == 0 then return "?" end
    return table.concat(chains, " | ")
end

local function distSq3(ax, ay, az, bx, by, bz)
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return dx * dx + dy * dy + dz * dz
end

local function scanStaticMeshes(loc, r2, seen)
    local list = FindAllOf("StaticMeshComponent") or {}
    local n = 0
    for _, comp in ipairs(list) do
        pcall(function()
            if not comp:IsValid() then return end
            local clsName = classNameOf(comp)
            if clsName:find("InstancedStaticMesh") then return end -- handled below
            local mesh = comp.StaticMesh
            if not mesh or not mesh:IsValid() then return end
            local cl = comp:K2_GetComponentLocation()
            if not cl or distSq3(loc.X, loc.Y, loc.Z, cl.X, cl.Y, cl.Z) > r2 then return end

            local meshName = mesh:GetFName():ToString()
            local key = clsName .. "|" .. meshName
            if seen[key] then return end
            seen[key] = true
            log(string.format("[scan] %s mesh=%s materials=[%s]", clsName, meshName, materialsOf(comp)))
            n = n + 1
        end)
    end
    return n
end

local function scanInstancedMeshes(loc, radius, seen)
    local list = FindAllOf("InstancedStaticMeshComponent") or {}
    local n = 0
    for _, comp in ipairs(list) do
        pcall(function()
            if not comp:IsValid() then return end
            local mesh = comp.StaticMesh
            if not mesh or not mesh:IsValid() then return end
            local arr = comp:GetInstancesOverlappingSphere(loc, radius, true)
            local count = arr and #arr or 0
            if count == 0 then return end

            local clsName = classNameOf(comp)
            local meshName = mesh:GetFName():ToString()
            local key = clsName .. "|" .. meshName
            if seen[key] then return end
            seen[key] = true
            log(string.format("[scan] %s mesh=%s instances_nearby=%d materials=[%s]",
                clsName, meshName, count, materialsOf(comp)))
            n = n + 1
        end)
    end
    return n
end

local function scanLandscape(loc, r2, seen)
    local list = FindAllOf("LandscapeComponent") or {}
    local n = 0
    for _, comp in ipairs(list) do
        pcall(function()
            if not comp:IsValid() then return end
            local cl = comp:K2_GetComponentLocation()
            if not cl or distSq3(loc.X, loc.Y, loc.Z, cl.X, cl.Y, cl.Z) > r2 then return end

            local clsName = classNameOf(comp)
            local owner = ""
            pcall(function()
                local o = comp:GetOwner()
                if o and o:IsValid() then owner = " actor=" .. o:GetFName():ToString() end
            end)
            local key = clsName .. "|" .. owner
            if seen[key] then return end
            seen[key] = true
            log(string.format("[scan] %s%s materials=[%s]", clsName, owner, materialsOf(comp)))
            n = n + 1
        end)
    end
    return n
end

local kslCache

local function kismetSystemLibrary()
    if not kslCache or not kslCache:IsValid() then
        kslCache = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    end
    return kslCache
end

local function actorFromHitResult(hit)
    local ok, actor = pcall(function()
        if UnrealVersion:IsBelow(5, 0) then
            return hit.Actor:Get()
        elseif UnrealVersion:IsBelow(5, 4) then
            return hit.HitObjectHandle.Actor:Get()
        else
            return hit.HitObjectHandle.ReferenceObject:Get()
        end
    end)
    return ok and actor or nil
end

local function findLandscapeRenderComponent(ownerActor)
    if not ownerActor or not ownerActor:IsValid() then return nil end
    local ok, ownerKey = pcall(function() return ownerActor:GetFullName() end)
    if not ok then return nil end
    local list = FindAllOf("LandscapeComponent") or {}
    for _, c in ipairs(list) do
        local match = false
        pcall(function()
            if not c:IsValid() then return end
            local o = c:GetOwner()
            match = o and o:IsValid() and o:GetFullName() == ownerKey
        end)
        if match then return c end
    end
    return nil
end

local function landscapeMaterialObjects(comp, ownerActor)
    local mats = {}
    pcall(function()
        local arr = comp.MaterialInstances
        if arr then
            for i = 1, #arr do
                local mi = arr[i]
                if mi and mi:IsValid() then mats[#mats + 1] = mi end
            end
        end
    end)
    if #mats > 0 then return mats end

    pcall(function()
        local ov = comp.OverrideMaterial
        if ov and ov:IsValid() then mats[1] = ov end
    end)
    if #mats > 0 then return mats end

    pcall(function()
        if ownerActor and ownerActor:IsValid() then
            local m = ownerActor.LandscapeMaterial
            if m and m:IsValid() then mats[1] = m end
        end
    end)
    return mats
end

local function scanGroundTrace(pawn, loc)
    local sys = kismetSystemLibrary()
    if not sys or not sys:IsValid() then return 0 end

    local startV = { X = loc.X, Y = loc.Y, Z = loc.Z + 100.0 }
    local endV   = { X = loc.X, Y = loc.Y, Z = loc.Z - 1000.0 }
    local hit = {}
    local n = 0
    pcall(function()
        local wasHit = sys:LineTraceSingle(
            pawn, startV, endV,
            0,     
            false, {}, 0, hit, true,
            { R = 0, G = 0, B = 0, A = 0 }, { R = 0, G = 0, B = 0, A = 0 }, 0.0
        )
        if not wasHit then
            log("[scan][ground-trace] nothing hit below player")
            return
        end

        local comp = hit.Component and hit.Component:Get()
        if not comp or not comp:IsValid() then
            log("[scan][ground-trace] hit had no valid Component")
            return
        end

        local clsName = classNameOf(comp)
        local meshName = "?"
        pcall(function()
            local mesh = comp.StaticMesh
            if mesh and mesh:IsValid() then meshName = mesh:GetFName():ToString() end
        end)
        local actorName = ""
        local actor = actorFromHitResult(hit)
        if actor and actor:IsValid() then
            pcall(function() actorName = " actor=" .. actor:GetClass():GetFName():ToString() end)
        end

        log(string.format("[scan][ground-trace] %s%s mesh=%s materials=[%s]",
            clsName, actorName, meshName, materialsOf(comp)))

        if clsName:find("HeightfieldCollision") then
            local renderComp = findLandscapeRenderComponent(actor)
            if not renderComp then
                log("[scan][ground-trace] no sibling LandscapeComponent found on that actor")
            else
                local mats = landscapeMaterialObjects(renderComp, actor)
                if #mats == 0 then
                    log("[scan][ground-trace] LandscapeComponent found but no material resolved")
                end
                for _, mat in ipairs(mats) do
                    log(string.format("[scan][ground-trace] LandscapeComponent (render)%s material chain: %s",
                        actorName, materialChain(mat)))
                end
            end
        end
        n = 1
    end)
    return n
end

function MeshScan.run()
    local ok, err = pcall(function()
        local pawn = Util.localPawn()
        if not pawn then
            log("[scan] no local player found")
            return
        end
        local loc = pawn:K2_GetActorLocation()

        local radius = Settings.get("DEBUG_SCAN_RADIUS") or 800.0
        log(string.format("[scan] scanning meshes within %.0f uu of (%.0f, %.0f, %.0f)",
            radius, loc.X, loc.Y, loc.Z))

        local seen = {}
        local nStatic = scanStaticMeshes(loc, radius * radius, seen)
        local nInstanced = scanInstancedMeshes(loc, radius, seen)
        local landscapeRadius = Settings.get("DEBUG_SCAN_LANDSCAPE_RADIUS") or 4000.0
        local nLandscape = scanLandscape(loc, landscapeRadius * landscapeRadius, seen)
        local nGround = scanGroundTrace(pawn, loc)
        log(string.format("[scan] done: %d static + %d instanced + %d landscape + %d ground-trace hit",
            nStatic, nInstanced, nLandscape, nGround))
    end)
    if not ok then log("[scan] error: " .. tostring(err)) end
end

function MeshScan.runAllFoliage()
    local ok, err = pcall(function()
        local list = FindAllOf("InstancedStaticMeshComponent") or {}
        local seen = {}
        local n = 0
        for _, comp in ipairs(list) do
            pcall(function()
                if not comp:IsValid() then return end
                local mesh = comp.StaticMesh
                if not mesh or not mesh:IsValid() then return end
                local meshName = mesh:GetFName():ToString()
                if seen[meshName] then return end
                seen[meshName] = true

                log(string.format("[scan][all-foliage] mesh=%s materials=[%s]",
                    meshName, materialsOf(comp)))
                n = n + 1
            end)
        end
        log(string.format("[scan][all-foliage] done: %d distinct foliage mesh(es) loaded map-wide", n))
    end)
    if not ok then log("[scan][all-foliage] error: " .. tostring(err)) end
end

function MeshScan.dumpDismantleFunctions()
    local ok, err = pcall(function()
        local found = 0
        local total = 0
        ForEachUObject(function(obj)
            local okC, isClass = pcall(function() return obj:IsClass() end)
            if not okC or not isClass then return end
            local okN, clsName = pcall(function() return obj:GetFName():ToString() end)
            if not okN or not clsName or not clsName:lower():find("pal") then return end
            total = total + 1
            pcall(function()
                obj:ForEachFunction(function(fn)
                    local okF, fname = pcall(function() return fn:GetFName():ToString() end)
                    if okF and fname and fname:lower():find("dismantle") then
                        log(string.format("[scan][dismantle-fn] %s::%s", clsName, fname))
                        found = found + 1
                    end
                end)
            end)
        end)
        log(string.format("[scan][dismantle-fn] done: %d matching function(s) across %d Pal-named classes",
            found, total))
    end)
    if not ok then log("[scan][dismantle-fn] error: " .. tostring(err)) end
end

if Settings.get("DEBUG_SCAN_ENABLED") and type(RegisterKeyBind) == "function" and Key then
    if Key.F7 then
        RegisterKeyBind(Key.F7, function() MeshScan.run() end)
        log("debug mesh scan bound to F7")
    end
    if Key.F8 then
        RegisterKeyBind(Key.F8, function() MeshScan.runAllFoliage() end)
        log("debug all-foliage material-chain scan bound to F8")
    end
end

if Settings.get("DEBUG_SCAN_ENABLED") and type(RegisterKeyBind) == "function" and Key and Key.F9 then
    RegisterKeyBind(Key.F9, function() MeshScan.dumpDismantleFunctions() end)
    log("debug dismantle-function dump bound to F9")
end

return MeshScan
