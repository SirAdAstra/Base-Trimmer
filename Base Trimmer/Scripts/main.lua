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

local WORK_BUDGET_MS = 3
local WORK_STEP_DELAY_MS = 60
local GROUP_HALF_XY = 1000
local GROUP_HALF_Z = 800
local scanJob
local workChained = false
local SWEEP_BUDGET_MS = 2
local SWEEP_STEP_DELAY_MS = 15
local IDLE_SWEEP_FACTOR = 3
local IDLE_SWEEPS_BEFORE = 6
local IDLE_MOVE_UU = 1000
local sweepState
local idleSweeps = 0

local hooksBound    = false
local workerBound   = false
local maskTickBound = false

local sweepExisting, scheduleSweeps

local worldActive = false

local log = Util.log

local function nowMs() return os.clock() * 1000 end

local function resetTracking()
    queue = {}; queued = {}; processed = {}; zeroAttempts = {}
    knownBuilds = {}
    idleSweeps = 0
    scanJob = nil
    Foliage.resetPending()
end

local function getBuildArea(actor, info)
    local center = { X = info.x, Y = info.y, Z = info.z }
    local radius = Settings.get("DEFAULT_RADIUS")
    local tri

    if Settings.get("USE_BOUNDS") then
        local fp = Util.footprintOf(actor, info, true)
        local cx, cy, hx, hy, source, t = fp.cx, fp.cy, fp.hx, fp.hy, fp.source, fp.tri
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

local function enqueue(actor, toFront, key, info)
    if not actor or not actor:IsValid() then return end
    info = info or Util.buildInfo(actor)
    if not info or not info.x then return end
    if Util.isExcludedName(info.name) then return end
    key = key or Util.keyOf(actor, info)
    if not key or processed[key] or queued[key] then return end
    queued[key] = true
    local item = { actor = actor, key = key, info = info }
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
            local info = item.info
            if info and info.x then
                local dx, dy = info.x - px, info.y - py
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

local function takeGroup()
    local limit = Settings.get("BATCH_SIZE") or 32
    local seed, rest, areas = nil, {}, {}
    for _, item in ipairs(queue) do
        local info = item.info
        if not seed or (#areas < limit and math.abs(info.x - seed.x) <= GROUP_HALF_XY
                and math.abs(info.y - seed.y) <= GROUP_HALF_XY
                and math.abs(info.z - seed.z) <= GROUP_HALF_Z) then
            queued[item.key] = nil
            if not processed[item.key] and item.actor:IsValid() then
                local ok, area = pcall(getBuildArea, item.actor, info)
                if ok and area then
                    seed = seed or info
                    area.key = item.key
                    area.info = info
                    area.scannedGen = info.scannedGen
                    areas[#areas + 1] = area
                end
            end
        else
            rest[#rest + 1] = item
        end
    end
    queue = rest
    return areas
end

local function finishScan(job)
    local maxZero = Settings.get("MAX_ZERO_ATTEMPTS") or 5
    local hits = 0
    for _, a in ipairs(job.areas) do
        a.info.scannedGen = a.scannedGen
        if job.hits[a.key] then
            hits = hits + 1
            processed[a.key] = true
            zeroAttempts[a.key] = nil
        else
            zeroAttempts[a.key] = (zeroAttempts[a.key] or 0) + 1
            if zeroAttempts[a.key] >= maxZero then
                processed[a.key] = true
                zeroAttempts[a.key] = nil
            end
        end
    end
    log(string.format("scan: %d build(s), %d queries, %d with grass, %.1f ms, queue %d",
        #job.areas, job.queries, hits, job.ms, #queue))
end

local function hasWork()
    return scanJob ~= nil or #queue > 0 or Foliage.hasPending()
end

local function workOnce()
    if not Foliage.ready(WORK_BUDGET_MS) then return end
    local flushed = Foliage.flushOne(scanJob == nil and #queue == 0)
    if flushed then
        for _, a in ipairs(flushed.lost or {}) do
            processed[a.key] = nil
            a.info.scannedGen = nil
        end
        return
    end
    if not scanJob then
        local areas = takeGroup()
        if #areas == 0 then return end
        scanJob = Foliage.startScan(areas)
    end
    if Foliage.scanStep(scanJob, WORK_BUDGET_MS) then
        local job = scanJob
        scanJob = nil
        finishScan(job)
    end
end

local function workerStep()
    if not worldActive or not hasWork() then return end
    workOnce()
    if hasWork() and not workChained then
        workChained = true
        Util.delayGameThread(WORK_STEP_DELAY_MS, "worker", function()
            workChained = false
            workerStep()
        end)
    end
end

local function startWorker()
    if workerBound then return end
    workerBound = true
    local how = Util.loopGameThread(Settings.get("THROTTLE_MS") or 500, "worker", function()
        if not workChained then workerStep() end
    end)
    log(string.format("worker started (every %dms, group %d, %s)",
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
    if idleSweeps >= IDLE_SWEEPS_BEFORE and #queue == 0 and lastSweepX then
        local sx, sy = px - lastSweepX, py - lastSweepY
        if sx * sx + sy * sy < IDLE_MOVE_UU * IDLE_MOVE_UU then
            interval = interval * IDLE_SWEEP_FACTOR
        end
    end
    local tag
    if settled and movedFar then
        tag = "area"
    elseif now - lastSweepMs >= interval then
        tag = "interval"
    end
    if tag and not teleportPending then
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

local function sweepStep(s)
    if sweepState ~= s then return end
    if not worldActive then sweepState = nil; return end
    local t0 = nowMs()
    while s.i <= #s.list and nowMs() - t0 < SWEEP_BUDGET_MS do
        local a = s.list[s.i]
        s.i = s.i + 1
        pcall(function()
            local info = Util.buildInfo(a)
            if not Util.isBuildInfo(info) then return end
            s.seen = s.seen + 1
            if not knownBuilds[info] then
                knownBuilds[info] = true
                s.newBuilds = s.newBuilds + 1
            end
            local inRange, inReach = true, true
            if s.px and info.x then
                local dx, dy = info.x - s.px, info.y - s.py
                inRange = (dx * dx + dy * dy) <= s.maxDistSq
                inReach = math.abs(dx) <= s.reach and math.abs(dy) <= s.reach
            end
            if inReach then Mpc.applyOptOut(a, info) end
            if not inRange then s.skipped = s.skipped + 1 end
            if not (inRange or inReach) or Util.isExcludedName(info.name) then return end
            Util.footprintOf(a, info)
            if inReach then s.near[#s.near + 1] = { actor = a, info = info } end
            if inRange then
                local n = #queue
                enqueue(a, false, nil, info)
                if #queue > n then s.queued = s.queued + 1 end
            end
        end)
    end
    s.ms = s.ms + (nowMs() - t0)
    if s.i <= #s.list then
        Util.delayGameThread(SWEEP_STEP_DELAY_MS, "sweep", function() sweepStep(s) end)
        return
    end
    sweepState = nil
    idleSweeps = (s.queued == 0 and s.newBuilds == 0) and idleSweeps + 1 or 0
    if s.queued > 0 then sortQueueByPlayerDistance() end
    log(string.format("sweep [%s]: builds %d (of %d), %d new, +%d queued, %d out of range, queue %d, %.1f ms",
        s.tag, s.seen, #s.list, s.newBuilds, s.queued, s.skipped, #queue, s.ms))
    local near = s.near
    Util.delayGameThread(SWEEP_STEP_DELAY_MS, "mask rebuild", function()
        if worldActive then Mpc.rebuild(near) end
    end)
    if s.again then sweepExisting(s.again) end
end

function sweepExisting(tag)
    if not worldActive then return end
    if sweepState then
        sweepState.again = sweepState.again or tag
        return
    end
    local t0 = nowMs()
    local list = FindAllOf(Config.INTERNAL.NOTIFY_CLASS_SHORT) or {}
    local px, py = Mpc.playerXY()
    lastSweepMs = nowMs()
    if px then lastSweepX, lastSweepY = px, py end
    local maxDist = Settings.get("ENQUEUE_RADIUS") or 12800.0
    local s = { tag = tag, list = list, i = 1, px = px, py = py, maxDistSq = maxDist * maxDist,
                reach = Mpc.reach(), seen = 0, newBuilds = 0, queued = 0, skipped = 0, near = {},
                ms = nowMs() - t0 }
    sweepState = s
    Util.delayGameThread(SWEEP_STEP_DELAY_MS, "sweep", function() sweepStep(s) end)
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
            sweepExisting("rebuild")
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

    Foliage.resetWorld()
    Util.resetCaches()
    sweepState = nil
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
