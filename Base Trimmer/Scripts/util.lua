local Config   = require("config")
local Settings = require("settings")

local Util = {}

local loggedBuildClasses = {}

local okGroups, BuildGroups = pcall(require, "buildgroups")
if not okGroups or type(BuildGroups) ~= "table" then BuildGroups = {} end

function Util.log(msg)
    if Settings.get("DEBUG") then print(Settings.get("PREFIX") .. " " .. msg .. "\n") end
end

local function haveFn(name) return type(_G[name]) == "function" end

function Util.runGameThread(fn)
    if haveFn("ExecuteInGameThread") then
        ExecuteInGameThread(fn)
    else
        fn()
    end
end

local function guarded(tag, fn)
    return function()
        local ok, err = pcall(fn)
        if not ok then Util.log(tag .. " error: " .. tostring(err)) end
    end
end

function Util.loopGameThread(ms, tag, fn)
    local body = guarded(tag, fn)
    if haveFn("LoopInGameThreadWithDelay") then
        LoopInGameThreadWithDelay(ms, body)
        return "LoopInGameThreadWithDelay"
    end
    LoopAsync(ms, function()
        Util.runGameThread(body)
        return false
    end)
    return "LoopAsync+ExecuteInGameThread"
end

function Util.delayGameThread(ms, tag, fn)
    local body = guarded(tag, fn)
    if haveFn("ExecuteInGameThreadWithDelay") then
        ExecuteInGameThreadWithDelay(ms, body)
        return
    end
    ExecuteWithDelay(ms, function() Util.runGameThread(body) end)
end

function Util.buildClassName(actor)
    local cls = actor:GetClass()
    if not cls or not cls:IsValid() then return nil end
    local ok, name = pcall(function() return cls:GetFName():ToString() end)
    if not ok or not name then return nil end
    return (name:gsub("_C$", ""))
end

local function isBuildClassPath(full)
    local I = Config.INTERNAL
    if not full or not full:find(I.BUILD_PATH_MATCH, 1, true) then return false end
    local short = full:match("/([^/]+)%.[^/]*$")
    if not short or short:sub(1, #I.BUILD_CLASS_PREFIX) ~= I.BUILD_CLASS_PREFIX then return false end
    for _, s in ipairs(I.BUILD_CLASS_SKIP or {}) do
        if short:find(s, 1, true) then return false end
    end
    return true
end

function Util.isBuildActor(actor)
    if not actor or not actor:IsValid() then return false end
    local cls = actor:GetClass()
    if not cls or not cls:IsValid() then return false end
    local isBuild = isBuildClassPath(cls:GetFullName())
    if isBuild and Settings.get("LOG_BUILDING_CLASSES") then
        local name = Util.buildClassName(actor)
        if name and not loggedBuildClasses[name] then
            loggedBuildClasses[name] = true
            Util.log("[exclude] class=" .. name .. " group=" .. tostring(BuildGroups[name] or "-"))
        end
    end
    return isBuild
end

local excludeTextSrc, excludeTextList = nil, {}
local function excludeTextEntries()
    local s = tostring(Settings.get("BUILDING_EXCLUDE_TEXT") or "")
    if s ~= excludeTextSrc then
        excludeTextSrc, excludeTextList = s, {}
        for part in s:gmatch("[^,;]+") do
            local p = part:match("^%s*(.-)%s*$"):lower()
            if p ~= "" then excludeTextList[#excludeTextList + 1] = p end
        end
    end
    return excludeTextList
end

function Util.isExcludedBuilding(actor)
    local name = Util.buildClassName(actor)
    if not name then return false end
    local g = BuildGroups[name]
    if g and Settings.get("TRIM_" .. g:upper()) == false then return true end
    local list = Settings.get("BUILDING_EXCLUDE") or {}
    local fromText = excludeTextEntries()
    if #list == 0 and #fromText == 0 then return false end
    name = name:lower()
    for _, pattern in ipairs(list) do
        local p = tostring(pattern):lower():match("^%s*(.-)%s*$")
        if p ~= "" and name:find(p, 1, true) then return true end
    end
    for _, p in ipairs(fromText) do
        if name:find(p, 1, true) then return true end
    end
    return false
end

local function rotate(x, y, yawDeg)
    local r = math.rad(yawDeg)
    local c, s = math.cos(r), math.sin(r)
    return x * c - y * s, x * s + y * c
end

local TRIANGLE_CLASS = "TriangleFoundation"

function Util.triContains(t, x, y, pad)
    pad = pad or 0.0
    local lx, ly = rotate(x - t.px, y - t.py, -t.yaw)
    local a, b = math.abs(t.ax), math.abs(t.ay)
    local u = (t.ax < 0) and -lx or lx
    local v = (t.ay < 0) and -ly or ly
    if u > a + pad or v > b + pad or u < -a - pad or v < -b - pad then return false end
    return (b * u + a * v) / math.sqrt(a * a + b * b) >= -pad
end

function Util.triStrips(t, pad, step)
    pad = pad or 0.0
    local a, b = math.abs(t.ax), math.abs(t.ay)
    local sx = (t.ax < 0) and -1 or 1
    local sy = (t.ay < 0) and -1 or 1
    local hyp = math.sqrt(a * a + b * b)
    local top = b + pad
    local u0, u1 = -a - pad, a + pad
    local n = math.max(1, math.ceil((u1 - u0) / step))
    local w = (u1 - u0) / n
    local out = {}
    for i = 0, n - 1 do
        local uc = u0 + (i + 0.5) * w
        local vmin = math.max(-b - pad, (-pad * hyp - b * uc) / a)
        if vmin < top then
            local vc = (vmin + top) * 0.5
            local wx, wy = rotate(uc * sx, vc * sy, t.yaw)
            out[#out + 1] = { cx = t.px + wx, cy = t.py + wy, w = w, h = top - vmin }
        end
    end
    return out
end

function Util.buildFootprint(a)
    local cx, cy, yaw = nil, nil, 0.0
    local px, py
    pcall(function()
        local l = a:K2_GetActorLocation()
        cx, cy = l.X, l.Y
        px, py = cx, cy
    end)
    pcall(function()
        local r = a:K2_GetActorRotation()
        if r and r.Yaw then yaw = r.Yaw end
    end)

    local hx, hy
    pcall(function()
        local box = a.CheckOverlapCollision
        if box and box:IsValid() then
            local ext = box.BoxExtent
            if ext and ext.X then hx, hy = math.abs(ext.X), math.abs(ext.Y) end
            local bl = box:K2_GetComponentLocation()
            if bl and bl.X then cx, cy = bl.X, bl.Y end
        end
    end)
    if hx and hx > 1 and cx then
        if px then
            local okName, name = pcall(Util.buildClassName, a)
            if okName and name and name:find(TRIANGLE_CLASS, 1, true) then
                local ox, oy = rotate(cx - px, cy - py, -yaw)
                if math.abs(ox) > 1 and math.abs(oy) > 1 then
                    local t = { px = px, py = py, yaw = yaw, ax = 2 * ox, ay = 2 * oy }
                    local h = math.max(math.abs(t.ax), math.abs(t.ay))
                    return px, py, h, h, yaw, "triangle", t
                end
            end
        end
        return cx, cy, hx, hy, yaw, "box"
    end

    local ox, oy, ex, ey
    local ok = pcall(function()
        local origin, extent = {}, {}
        a:GetActorBounds(false, origin, extent)
        if origin.X and extent.X then
            ox, oy = origin.X, origin.Y
            ex, ey = math.abs(extent.X), math.abs(extent.Y)
        end
    end)
    if ok and ox and ex and ex > 1 then return ox, oy, ex, ey, 0.0, "bounds" end

    local h = Settings.get("MPC_BUILDING_HALFSIZE") or 150.0
    return cx or 0.0, cy or 0.0, h, h, 0.0, "pivot"
end

function Util.localPawn()
    local ctx = FindFirstOf("PlayerController") or FindFirstOf("PalPlayerCharacter")
    if ctx and ctx:IsValid() then
        local gps = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        if gps and gps:IsValid() then
            local pawn
            pcall(function() pawn = gps:GetPlayerPawn(ctx, 0) end)
            if pawn and pawn:IsValid() then return pawn end
        end
    end
    local pc = FindFirstOf("PalPlayerCharacter")
    if pc and pc:IsValid() then return pc end
    return nil
end

return Util
