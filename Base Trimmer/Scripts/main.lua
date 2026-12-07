local Config   = require("config")
local Settings = require("settings")
local Util     = require("util")
local Foliage  = require("foliage")
local Mpc      = require("mpcmask")
local Menu     = require("menu")
require("meshscan")

local mpcPending = false
local teleportPending = false

local queue        = {}
local queued       = {}
local processed    = {}
local zeroAttempts = {}
local knownBuilds  = {}
local lastSeenCount = -1

local hooksBound    = false
local workerBound   = false
local maskTickBound = false

local sweepExisting, scheduleSweeps

local worldActive = false

local log = Util.log

local function nowMs() return os.clock() * 1000 end

local function resetTracking()
    queue = {}; queued = {}; processed = {}; zeroAttempts = {}
    knownBuilds = {}; lastSeenCount = -1
end

local function getBuildArea(actor)
    local loc = actor:K2_GetActorLocation()
    local center = { X = loc.X, Y = loc.Y, Z = loc.Z }
    local radius = Settings.get("DEFAULT_RADIUS")
    local tri

    if Settings.get("USE_BOUNDS") then
        local cx, cy, hx, hy, _, source, t = Util.buildFootprint(actor)
        center.X, center.Y = cx, cy
        if source == "triangle" then
            tri = t
            radius = math.sqrt(t.ax * t.ax + t.ay * t.ay) + Settings.get("EXTRA_MARGIN")
        elseif source == "box" then
            if Settings.get("COVER_CORNERS") then
                radius = math.sqrt(hx * hx + hy * hy)
            else
                radius = math.max(hx, hy)
            end
            radius = radius + Settings.get("EXTRA_MARGIN")
        end
    end

    local cap = Settings.get("MAX_RADIUS")
    if radius > cap then radius = cap end
    return { center = center, radius = radius, tri = tri,
             pad = tri and Settings.get("EXTRA_MARGIN") or nil }
end

local isBuildActor = Util.isBuildActor

local function enqueue(actor, toFront, key)
    if not actor or not actor:IsValid() then return end
    if Util.isExcludedBuilding(actor) then return end
    key = key or actor:GetFullName()
    if processed[key] or queued[key] then return end
    queued[key] = true
    local item = { actor = actor, key = key }
    if toFront then
        table.insert(queue, 1, item)
    else
        table.insert(queue, item)
    end
end

local function sortQueueByPlayerDistance()
    local px, py = Mpc.playerXY()
    if not px then return end
    local alive = {}
    for _, item in ipairs(queue) do
        if item.actor:IsValid() then
            local ok, loc = pcall(function() return item.actor:K2_GetActorLocation() end)
            if ok and loc then
                local dx, dy = loc.X - px, loc.Y - py
                item.distSq = dx * dx + dy * dy
            else
                item.distSq = math.huge
            end
            alive[#alive + 1] = item
        else
            queued[item.key] = nil
        end
    end
    table.sort(alive, function(a, b) return (a.distSq or math.huge) < (b.distSq or math.huge) end)
    queue = alive
end

local function workerStep()
    if not worldActive then return end

    local batch = {}
    local wanted = Settings.get("BATCH_SIZE") or 1
    while #batch < wanted do
        local item = table.remove(queue, 1)
        if not item then break end
        queued[item.key] = nil
        if not processed[item.key] and item.actor:IsValid() then
            batch[#batch + 1] = item
        end
    end
    if #batch == 0 then return end

    local t0 = nowMs()
    local areas, byKey = {}, {}
    for _, item in ipairs(batch) do
        local ok, area = pcall(getBuildArea, item.actor)
        if ok and area then
            area.key = item.key
            areas[#areas + 1] = area
            byKey[item.key] = item
        end
    end
    if #areas == 0 then return end

    local perKey, deferred = Foliage.removeAroundBatch(areas)

    local removedTotal, deferredCount = 0, 0
    local maxZero = Settings.get("MAX_ZERO_ATTEMPTS") or 5
    for key, item in pairs(byKey) do
        local removed = perKey[key] or 0
        removedTotal = removedTotal + removed
        if deferred[key] then
            deferredCount = deferredCount + 1
            if not queued[key] then
                queued[key] = true
                queue[#queue + 1] = item
            end
        elseif removed > 0 then
            processed[key] = true
            zeroAttempts[key] = nil
        else
            local attempts = (zeroAttempts[key] or 0) + 1
            zeroAttempts[key] = attempts
            if attempts >= maxZero then
                processed[key] = true
                zeroAttempts[key] = nil
            end
        end
    end

    log(string.format("batch: %d build(s), removed %d, deferred %d, %.1f ms, queue %d",
        #areas, removedTotal, deferredCount, nowMs() - t0, #queue))
end

local function startWorker()
    if workerBound then return end
    workerBound = true
    local how = Util.loopGameThread(Settings.get("THROTTLE_MS") or 500, "worker", workerStep)
    log(string.format("worker started (every %dms, batch %d, coalesced, %s)",
        Settings.get("THROTTLE_MS") or 500, Settings.get("BATCH_SIZE") or 1, how))
end

local lastPX, lastPY
local movingUntilMs = 0
local lastSweepX, lastSweepY
local lastSweepMs = -1e12

local function resetMaskTickState()
    lastPX, lastPY = nil, nil
    movingUntilMs = 0
    lastSweepX, lastSweepY = nil, nil
    lastSweepMs = -1e12
end

local function onSettingsChanged()
    log("[menu] settings applied")
    Foliage.resetCache()
    lastSeenCount = -1
    sweepExisting("settings")
end

local function maskTickStep()
    if not worldActive then return end
    if Menu.sync() then onSettingsChanged() end
    local now = nowMs()
    local px, py = Mpc.playerXY()
    if not px then return end

    if lastPX then
        local dx, dy = px - lastPX, py - lastPY
        local movedSq = dx * dx + dy * dy

        local tp = Settings.get("TELEPORT_DIST") or 10000.0
        if movedSq > (tp * tp) then
            log(string.format("teleport detected (%.0f uu) - reprocessing destination",
                math.sqrt(movedSq)))
            if not teleportPending then
                teleportPending = true
                Util.delayGameThread(Settings.get("TELEPORT_DELAY_MS") or 4000, "teleport", function()
                    teleportPending = false
                    scheduleSweeps("teleport", true)
                end)
            end
        end

        local eps = Settings.get("SETTLE_MOVE_EPSILON") or 400.0
        if movedSq > (eps * eps) then
            movingUntilMs = now + (Settings.get("SETTLE_DELAY_MS") or 2000)
        end
    end
    lastPX, lastPY = px, py

    local settled = now >= movingUntilMs

    local dist = Settings.get("MASK_RECENTER_DIST") or 12800.0
    local movedFar = true
    if lastSweepX then
        local sx, sy = px - lastSweepX, py - lastSweepY
        movedFar = (sx * sx + sy * sy) > (dist * dist)
    end
    local interval = Settings.get("SWEEP_INTERVAL_MS") or 20000
    local tag
    if settled and movedFar then
        tag = "area"
    elseif now - lastSweepMs >= interval then
        tag = "interval"
    end
    if tag then
        Foliage.resetCache()
        sweepExisting(tag)
    end

    if settled then Mpc.tick() end
end

local function startMaskTick()
    if maskTickBound then return end
    maskTickBound = true
    local how = Util.loopGameThread(Settings.get("RT_TICK_MS") or 2000, "mask tick", maskTickStep)
    log(string.format("mask tick started (every %dms, settle %dms, sweep every %dms, %s)",
        Settings.get("RT_TICK_MS") or 2000, Settings.get("SETTLE_DELAY_MS") or 2000,
        Settings.get("SWEEP_INTERVAL_MS") or 20000, how))
end

function sweepExisting(tag)
    if not worldActive then return end

    local short = Config.INTERNAL.NOTIFY_CLASS_SHORT
    local list = (short ~= "" and FindAllOf(short)) or {}
    local source = short
    if #list == 0 then
        list = FindAllOf(Config.INTERNAL.NOTIFY_CLASS) or {}
        source = Config.INTERNAL.NOTIFY_CLASS
    end
    if #list == 0 then
        list = FindAllOf("Actor") or {}
        source = "Actor+filter"
    end

    local px, py = Mpc.playerXY()
    lastSweepMs = nowMs()
    if px then lastSweepX, lastSweepY = px, py end
    local maxDist = Settings.get("ENQUEUE_RADIUS") or 12800.0
    local maxDistSq = maxDist * maxDist

    local seen, newBuilds, skipped = 0, 0, 0
    local before = #queue
    for _, a in ipairs(list) do
        if isBuildActor(a) then
            local okKey, key = pcall(function() return a:GetFullName() end)
            if okKey and key then
                seen = seen + 1
                if not knownBuilds[key] then
                    knownBuilds[key] = true
                    newBuilds = newBuilds + 1
                end
                local inRange = true
                if px then
                    local ok, loc = pcall(function() return a:K2_GetActorLocation() end)
                    if ok and loc then
                        local dx, dy = loc.X - px, loc.Y - py
                        inRange = (dx * dx + dy * dy) <= maxDistSq
                    end
                end
                if inRange then enqueue(a, false, key) else skipped = skipped + 1 end
            end
        end
    end
    local queuedNow = #queue - before

    sortQueueByPlayerDistance()
    log(string.format("sweep [%s/%s]: builds %d (of %d), %d new, +%d queued, %d out of range, queue %d",
        tag, source, seen, #list, newBuilds, queuedNow, skipped, #queue))

    if newBuilds > 0 or seen ~= lastSeenCount then
        lastSeenCount = seen
        Mpc.rebuild()
    end
end

function scheduleSweeps(tag, fresh)
    if not worldActive then return end
    if fresh then resetTracking() end
    Foliage.resetCache()
    sweepExisting(tag)
end

local function scheduleMaskRebuild()
    if not Settings.get("MPC_MASK_ENABLED") or mpcPending then return end
    mpcPending = true
    local delays = Settings.get("MASK_REBUILD_DELAYS_MS") or { 2500 }
    for i, delay in ipairs(delays) do
        Util.delayGameThread(delay, "mask rebuild", function()
            if i == #delays then mpcPending = false end
            Mpc.rebuild()
        end)
    end
end

local function bindHooks()
    if hooksBound then return end
    hooksBound = true
    RegisterHook(Config.INTERNAL.BUILD_COMPLETE_FN, function(Context)
        local ok, actor = pcall(function() return Context:get() end)
        if ok and actor and isBuildActor(actor) then
            pcall(Mpc.applyOptOut, actor)
            enqueue(actor, true)
            scheduleMaskRebuild()
        end
    end)
    log("build-complete hook registered: " .. Config.INTERNAL.BUILD_COMPLETE_FN)

    local okModel, errModel = pcall(function()
        RegisterHook(Config.INTERNAL.DISMANTLE_MODEL_FN, function(Context)
            log("dismantle model fired")
            scheduleMaskRebuild()
        end)
    end)
    if okModel then
        log("dismantle-model hook registered: " .. Config.INTERNAL.DISMANTLE_MODEL_FN)
    else
        log("dismantle-model hook FAILED: " .. tostring(errModel))
    end
end

local lastInitMs = -1e12

local function onEnterWorld()
    local now = nowMs()
    if now - lastInitMs < Settings.get("INIT_DEBOUNCE_MS") then return end
    lastInitMs = now

    Foliage.resetCache()
    Foliage.resetEditCooldowns()
    Mpc.reset()
    Mpc.setActive(true)
    worldActive = true
    resetTracking()
    resetMaskTickState()

    Util.delayGameThread(Settings.get("INIT_DELAY_MS"), "init", function()
        local function safeCall(name, fn)
            local ok, err = pcall(fn)
            if not ok then log("init step '" .. name .. "' failed: " .. tostring(err)) end
        end
        safeCall("startWorker", startWorker)
        safeCall("bindHooks", bindHooks)
        safeCall("scheduleSweeps", function() scheduleSweeps("init") end)
        safeCall("startMaskTick", startMaskTick)
    end)
end

RegisterHook("/Script/Engine.PlayerController:ServerAcknowledgePossession", function()
    onEnterWorld()
end)
RegisterHook("/Script/Engine.PlayerController:ClientRestart", function()
    onEnterWorld()
end)

local function onExitWorld(tag)
    worldActive = false
    lastInitMs = -1e12
    Mpc.setActive(false)
    pcall(function() Mpc.reset() end)
    queue = {}; queued = {}
    log("world exit (" .. tostring(tag) .. "): mask feeder stopped")
end

pcall(function()
    RegisterHook("/Script/Engine.PlayerController:ClientReturnToMainMenuWithTextReason", function()
        onExitWorld("ClientReturnToMainMenu")
    end)
end)
pcall(function()
    RegisterHook("/Script/Engine.GameInstance:ReturnToMainMenu", function()
        onExitWorld("ReturnToMainMenu")
    end)
end)

Menu.start()

log("v" .. Config.INTERNAL.VERSION .. " loaded")
