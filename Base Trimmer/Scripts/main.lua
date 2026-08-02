local Config  = require("config")
local Util    = require("util")
local Foliage = require("foliage")
local Mpc     = require("mpcmask")
require("meshscan")

local mpcPending = false
local teleportPending = false

local queue        = {}
local queued       = {}
local processed     = {}
local hooksBound   = false
local workerBound  = false
local maskTickBound = false
local periodicSweepBound = false

local sweepExisting, scheduleSweeps

local worldActive = false

local log = Util.log

local function getBuildRadius(actor)
    local radius = Config.DEFAULT_RADIUS
    if Config.USE_BOUNDS then
        local ok = pcall(function()
            local box = actor.CheckOverlapCollision
            if box and box:IsValid() then
                local ext = box.BoxExtent
                if ext then radius = math.max(ext.X, ext.Y) + Config.EXTRA_MARGIN end
            end
        end)
        if not ok then radius = Config.DEFAULT_RADIUS end
    end
    if radius > Config.MAX_RADIUS then radius = Config.MAX_RADIUS end
    return radius
end

local function doRemoval(actor, key)
    local ok, err = pcall(function()
        if not actor:IsValid() then return end
        local loc = actor:K2_GetActorLocation()
        local radius = getBuildRadius(actor)
        local removed = Foliage.removeAround(loc, radius)
        if removed > 0 then
            log(string.format("'%s': removed %d (radius %.0f)", key, removed, radius))
        end
    end)
    if not ok then log("removal error: " .. tostring(err)) end
end

local isBuildActor = Util.isBuildActor

local function enqueue(actor, toFront)
    if not actor or not actor:IsValid() then return end
    local key = actor:GetFullName()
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

local function startWorker()
    if workerBound then return end
    workerBound = true
    LoopAsync(Config.THROTTLE_MS, function()
        if not worldActive then return false end
        for _ = 1, (Config.BATCH_SIZE or 1) do
            local item = table.remove(queue, 1)
            if not item then break end
            queued[item.key] = nil
            if not processed[item.key] and item.actor:IsValid() then
                processed[item.key] = true
                doRemoval(item.actor, item.key)
            end
        end
        return false
    end)
    log(string.format("worker started (throttle %dms x%d)",
        Config.THROTTLE_MS, Config.BATCH_SIZE or 1))
end

local function startPeriodicSweep()
    if periodicSweepBound then return end
    periodicSweepBound = true
    LoopAsync(Config.PERIODIC_SWEEP_MS or 30000, function()
        if not worldActive then return false end
        local px, py = Mpc.playerXY()
        if not px then return false end

        local wcx, wcy, haveWindow = Mpc.windowCenter()
        local dueToDistance = true
        if haveWindow then
            local dx, dy = px - wcx, py - wcy
            local dist = Config.PERIODIC_SWEEP_MOVE_DIST or 12800.0
            dueToDistance = (dx * dx + dy * dy) > (dist * dist)
        end

        if dueToDistance then
            Foliage.resetCache()
            sweepExisting("periodic")
        end
        return false
    end)
    log(string.format("periodic sweep started (every %dms, move-dist %.0f)",
        Config.PERIODIC_SWEEP_MS or 30000, Config.PERIODIC_SWEEP_MOVE_DIST or 12800.0))
end

local function startMaskTick()
    if maskTickBound then return end
    maskTickBound = true
    local lastPX, lastPY
    LoopAsync(Config.RT_TICK_MS or 2000, function()
        if not worldActive then return false end
        pcall(function()
            local px, py = Mpc.playerXY()
            if px then
                if lastPX then
                    local dx, dy = px - lastPX, py - lastPY
                    local tp = Config.TELEPORT_DIST or 10000.0
                    if (dx * dx + dy * dy) > (tp * tp) then
                        log(string.format("teleport detected (%.0f uu) - reprocessing destination",
                            math.sqrt(dx * dx + dy * dy)))
                        if not teleportPending then
                            teleportPending = true
                            ExecuteWithDelay(Config.TELEPORT_DELAY_MS or 4000, function()
                                teleportPending = false
                                scheduleSweeps("teleport", true)
                            end)
                        end
                    end
                end
                lastPX, lastPY = px, py
            end
            Mpc.tick()
        end)
        return false
    end)
    log(string.format("mask tick started (every %dms)", Config.RT_TICK_MS or 2000))
end

function sweepExisting(tag)
    if not worldActive then return end
    local list = FindAllOf(Config.NOTIFY_CLASS) or {}
    local source = Config.NOTIFY_CLASS
    if #list == 0 then
        list = FindAllOf("Actor") or {}
        source = "Actor+filter"
    end
    local n = 0
    for _, a in ipairs(list) do
        if isBuildActor(a) then enqueue(a); n = n + 1 end
    end
    sortQueueByPlayerDistance()
    log(string.format("sweep [%s/%s]: builds %d (of %d), queued %d",
        tag, source, n, #list, #queue))

    Mpc.rebuild()
end

function scheduleSweeps(tag, fresh)
    local function pass(t, resetFirst)
        if not worldActive then return end
        if resetFirst then processed = {}; queued = {}; queue = {} end
        Foliage.resetCache()
        sweepExisting(t)
    end
    pass(tag, fresh)
    for _, delay in ipairs(Config.RESWEEP_DELAYS_MS or {}) do
        ExecuteWithDelay(delay, function() pass(tag .. "-resweep", false) end)
    end
end

local function bindHooks()
    if hooksBound then return end
    hooksBound = true
    RegisterHook(Config.BUILD_COMPLETE_FN, function(Context)
        local ok, actor = pcall(function() return Context:get() end)
        if ok and actor and isBuildActor(actor) then
            enqueue(actor, true)
            if Config.MPC_MASK_ENABLED and not mpcPending then
                mpcPending = true
                ExecuteWithDelay(2500, function() mpcPending = false; Mpc.rebuild() end)
            end
        end
    end)
    log("build-complete hook registered: " .. Config.BUILD_COMPLETE_FN)

    local okModel, errModel = pcall(function()
        RegisterHook(Config.DISMANTLE_MODEL_FN, function(Context)
            log("dismantle model fired")
            if Config.MPC_MASK_ENABLED and not mpcPending then
                mpcPending = true
                ExecuteWithDelay(2500, function() mpcPending = false; Mpc.rebuild() end)
            end
        end)
    end)
    if okModel then
        log("dismantle-model hook registered: " .. Config.DISMANTLE_MODEL_FN)
    else
        log("dismantle-model hook FAILED: " .. tostring(errModel))
    end
end

local lastInitMs = -1e9

local function onEnterWorld()
    local now = os.clock() * 1000
    if now - lastInitMs < Config.INIT_DEBOUNCE_MS then return end
    lastInitMs = now

    Foliage.resetCache()
    Mpc.reset()
    Mpc.setActive(true)
    worldActive = true
    queue = {}; queued = {}; processed = {}

    ExecuteWithDelay(Config.INIT_DELAY_MS, function()
        local function safeCall(name, fn)
            local ok, err = pcall(fn)
            if not ok then log("init step '" .. name .. "' failed: " .. tostring(err)) end
        end
        safeCall("startWorker", startWorker)
        safeCall("bindHooks", bindHooks)
        safeCall("scheduleSweeps", function() scheduleSweeps("init") end)
        safeCall("startMaskTick", startMaskTick)
        safeCall("startPeriodicSweep", startPeriodicSweep)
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

log("loaded")
