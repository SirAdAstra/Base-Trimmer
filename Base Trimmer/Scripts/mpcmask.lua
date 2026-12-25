local Config   = require("config")
local Settings = require("settings")
local Util     = require("util")
local Mpc = {}

local kml, mpcObj, krl, rtObj, brushObj, gps
local infoObj
local diagOnce = false
local resolvedOnce = false
local drawErrOnce = false
local endErrOnce = false
local clearErrOnce = false
local winCX, winCY
local haveWindow = false
local footprints = {}
local active = true
local ctrlObj
local rebuildWanted = false
local lastBuilds
local drawnKeys
local drawJob
local nextSearchMs = 0
local searchDelayMs = 0

local BLEND_ADDITIVE = 3
local SEARCH_DELAY_MIN_MS = 2000
local SEARCH_DELAY_MAX_MS = 60000
local RECENTER_FRACTION = 0.15
local STAMPS_PER_STEP = 40
local STAMP_STEP_DELAY_MS = 15
local CONTAIN_TOLERANCE = 2.0
local CONTAIN_CELL = 800.0

local log = Util.log

local function findByName(cls, wantName, out)
    local all = FindAllOf(cls) or {}
    for _, c in ipairs(all) do
        pcall(function()
            if c:IsValid() and c:GetFName():ToString() == wantName then out.v = c end
        end)
    end
end

local function pkgOf(p) return (p:match("^(.-)%.[^%./]+$")) or p end

local function ensureLoaded(fullPath)
    pcall(function()
        if type(LoadAsset) == "function" then
            LoadAsset(pkgOf(fullPath))
            LoadAsset(fullPath)
        end
    end)
end

local function alive(o) return o and o:IsValid() end

local function nowMs() return os.clock() * 1000 end

local function assetsReady()
    return alive(kml) and alive(krl) and (alive(mpcObj) or alive(infoObj))
        and alive(rtObj) and alive(brushObj)
end

local function searchAssets()
    if not kml or not kml:IsValid() then
        kml = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
    end
    if not krl or not krl:IsValid() then
        krl = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    end
    if not mpcObj or not mpcObj:IsValid() then
        mpcObj = StaticFindObject(Config.INTERNAL.MPC_PATH)
        if not mpcObj or not mpcObj:IsValid() then
            ensureLoaded(Config.INTERNAL.MPC_PATH)
            mpcObj = StaticFindObject(Config.INTERNAL.MPC_PATH)
        end
        if not mpcObj or not mpcObj:IsValid() then
            local want = Config.INTERNAL.MPC_PATH:match("([^/.]+)%.") or "MPC_FoliageMask"
            local o = {}; findByName("MaterialParameterCollection", want, o); mpcObj = o.v
        end
    end
    if not rtObj or not rtObj:IsValid() then
        rtObj = StaticFindObject(Config.INTERNAL.RT_PATH)
        if not rtObj or not rtObj:IsValid() then
            ensureLoaded(Config.INTERNAL.RT_PATH)
            rtObj = StaticFindObject(Config.INTERNAL.RT_PATH)
        end
        if not rtObj or not rtObj:IsValid() then
            local want = Config.INTERNAL.RT_PATH:match("([^/.]+)%.") or "RT_FoliageMask"
            local o = {}; findByName("TextureRenderTarget2D", want, o); rtObj = o.v
        end
    end
    if not infoObj or not infoObj:IsValid() then
        infoObj = StaticFindObject(Config.INTERNAL.RT_INFO_PATH)
        if not infoObj or not infoObj:IsValid() then
            ensureLoaded(Config.INTERNAL.RT_INFO_PATH)
            infoObj = StaticFindObject(Config.INTERNAL.RT_INFO_PATH)
        end
    end
    if not brushObj or not brushObj:IsValid() then
        brushObj = StaticFindObject(Config.INTERNAL.RT_BRUSH_PATH)
        if not brushObj or not brushObj:IsValid() then
            ensureLoaded(Config.INTERNAL.RT_BRUSH_PATH)
            brushObj = StaticFindObject(Config.INTERNAL.RT_BRUSH_PATH)
        end
        if not brushObj or not brushObj:IsValid() then
            local want = Config.INTERNAL.RT_BRUSH_PATH:match("([^/.]+)%.") or "T_StampBrush"
            local o = {}; findByName("Texture2D", want, o); brushObj = o.v
        end
    end

    local haveMpc  = mpcObj and mpcObj:IsValid()
    local haveInfo = infoObj and infoObj:IsValid()
    local ok = kml and kml:IsValid() and krl and krl:IsValid()
        and (haveMpc or haveInfo) and rtObj and rtObj:IsValid()
        and brushObj and brushObj:IsValid()
    if ok then
        if not resolvedOnce then
            resolvedOnce = true
            log("[RT] all assets found - stamping active")
        end
    elseif not diagOnce then
        diagOnce = true
        log("[RT][diag] LoadAsset available: " .. tostring(type(LoadAsset) == "function"))
        log("[RT][diag] KismetMaterialLibrary=" .. tostring(kml and kml:IsValid()))
        log("[RT][diag] KismetRenderingLibrary=" .. tostring(krl and krl:IsValid()))
        log("[RT][diag] MPC=" .. tostring(mpcObj and mpcObj:IsValid()) .. " (" .. Config.INTERNAL.MPC_PATH .. ")")
        log("[RT][diag] RenderTarget=" .. tostring(rtObj and rtObj:IsValid()) .. " (" .. Config.INTERNAL.RT_PATH .. ")")
        log("[RT][diag] WindowRT=" .. tostring(infoObj and infoObj:IsValid()) .. " (" .. Config.INTERNAL.RT_INFO_PATH .. ")")
        log("[RT][diag] BrushTexture=" .. tostring(brushObj and brushObj:IsValid()) .. " (" .. Config.INTERNAL.RT_BRUSH_PATH .. ")")
    end
    return ok
end

local function resolve()
    if assetsReady() and alive(mpcObj) and alive(infoObj) then return true end
    local now = nowMs()
    if now < nextSearchMs then return assetsReady() end
    local ok = searchAssets()
    if ok and alive(mpcObj) and alive(infoObj) then
        nextSearchMs, searchDelayMs = 0, 0
    else
        searchDelayMs = math.min(math.max(searchDelayMs * 2, SEARCH_DELAY_MIN_MS), SEARCH_DELAY_MAX_MS)
        nextSearchMs = now + searchDelayMs
    end
    return ok
end

local function localPawn()
    if not alive(ctrlObj) then
        ctrlObj = FindFirstOf("PlayerController") or FindFirstOf("PalPlayerCharacter")
    end
    local ctx = ctrlObj
    if ctx and ctx:IsValid() then
        if not gps or not gps:IsValid() then
            gps = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        end
        if gps and gps:IsValid() then
            local pawn
            pcall(function() pawn = gps:GetPlayerPawn(ctx, 0) end)
            if pawn and pawn:IsValid() then return pawn end
        end
    end
    ctrlObj = nil
    local pc = FindFirstOf("PalPlayerCharacter")
    if pc and pc:IsValid() then return pc end
    return nil
end

local function worldCtx()
    local p = localPawn()
    if p then return p end
    return FindFirstOf("PalPlayerController") or FindFirstOf("PlayerController")
end

local function playerXY()
    local p = localPawn()
    if p then
        local l = p:K2_GetActorLocation()
        return l.X, l.Y
    end
    return nil
end


local TRI_STRIP_UU = 25.0
local SOLID_UV0, SOLID_UVS = { X = 0.4, Y = 0.4 }, { X = 0.2, Y = 0.2 }

local function runGameThread(fn)
    if type(ExecuteInGameThread) == "function" then
        ExecuteInGameThread(fn)
    else
        fn()
    end
end

local function writeWindow(wc, minx, miny, size)
    runGameThread(function()
        if not (wc and wc:IsValid()) then return end
        if mpcObj and mpcObj:IsValid() and kml and kml:IsValid() then
            pcall(function()
                kml:SetVectorParameterValue(wc, mpcObj, FName(Config.INTERNAL.MPC_RTORIGIN_PARAM),
                    { R = minx, G = miny, B = 0.0, A = 0.0 })
            end)
            pcall(function()
                kml:SetScalarParameterValue(wc, mpcObj, FName(Config.INTERNAL.MPC_RTSIZE_PARAM), size)
            end)
        end
        if infoObj and infoObj:IsValid() and krl and krl:IsValid() then
            pcall(function()
                krl:ClearRenderTarget2D(wc, infoObj, { R = minx, G = miny, B = size, A = 1.0 })
            end)
        end
    end)
end

local function drawStamps(wc, minx, miny, size, stamps, clear)
  runGameThread(function()
    if not active then return end
    if not (wc and wc:IsValid()) then return end
    if not (krl and krl:IsValid() and rtObj and rtObj:IsValid()
            and brushObj and brushObj:IsValid()) then return end

    local res   = Config.INTERNAL.RT_RESOLUTION
    local scale = res / size
    local pad   = Settings.get("RT_BRUSH_PAD") or 0.0

    if clear then
        local okClear, errClear = pcall(function()
            krl:ClearRenderTarget2D(wc, rtObj, { R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
        end)
        if not okClear and not clearErrOnce then
            clearErrOnce = true
            log("[RT][clear] ClearRenderTarget2D error: " .. tostring(errClear))
        end
    end
    if #stamps == 0 then return end

    local Canvas, Ctx
    local pC, pS, pX = {}, {}, {}
    local okBegin, errBegin = pcall(function()
        local r1, _, r3 = krl:BeginDrawCanvasToRenderTarget(wc, rtObj, pC, pS, pX)
        Canvas = (type(pC) == "table" and type(pC.Canvas) == "userdata") and pC.Canvas
              or (type(r1) == "userdata" and r1) or nil
        Ctx = (type(pX) == "table" and pX.Context ~= nil) and pX.Context
           or (r3 ~= nil and r3) or pX
    end)
    if not okBegin or Canvas == nil then
        log("[RT] BeginDrawCanvasToRenderTarget returned no Canvas - skipped (error: "
            .. tostring(errBegin) .. ")")
        return
    end

    local maxx, maxy = minx + size, miny + size
    local rotSign = Settings.get("RT_STAMP_ROT_SIGN") or 1.0
    for _, f in ipairs(stamps) do
        local okDraw, errDraw = pcall(function()
            local cx, cy, hx, hy, yaw = f.cx, f.cy, f.hx, f.hy, f.yaw
            local rr = math.max(hx, hy) + pad
            if cx + rr < minx or cx - rr > maxx or cy + rr < miny or cy - rr > maxy then
                return
            end
            if f.tri then
                for _, s in ipairs(Util.triStrips(f.tri, pad, TRI_STRIP_UU)) do
                    local sw, sh = s.w * scale + 1.0, s.h * scale
                    Canvas:K2_DrawTexture(
                        brushObj,
                        { X = (s.cx - minx) * scale - sw * 0.5, Y = (s.cy - miny) * scale - sh * 0.5 },
                        { X = sw, Y = sh },
                        SOLID_UV0, SOLID_UVS,
                        { R = 1.0, G = 1.0, B = 1.0, A = 1.0 },
                        BLEND_ADDITIVE, yaw * rotSign, { X = 0.5, Y = 0.5 })
                end
                return
            end
            local pw = (2 * hx + 2 * pad) * scale
            local ph = (2 * hy + 2 * pad) * scale
            local pxc = (cx - minx) * scale
            local pyc = (cy - miny) * scale
            local px = pxc - pw * 0.5
            local py = pyc - ph * 0.5
            Canvas:K2_DrawTexture(
                brushObj,
                { X = px, Y = py }, { X = pw, Y = ph },
                { X = 0.0, Y = 0.0 }, { X = 1.0, Y = 1.0 },
                { R = 1.0, G = 1.0, B = 1.0, A = 1.0 },
                BLEND_ADDITIVE, yaw * rotSign, { X = 0.5, Y = 0.5 })
        end)
        if not okDraw and not drawErrOnce then
            drawErrOnce = true
            log("[RT][draw] K2_DrawTexture error: " .. tostring(errDraw))
        end
    end

    local okEnd, errEnd = pcall(function() krl:EndDrawCanvasToRenderTarget(wc, Ctx) end)
    if not okEnd and not endErrOnce then
        endErrOnce = true
        log("[RT][end] EndDrawCanvasToRenderTarget error: " .. tostring(errEnd))
    end
  end)
end

local optOutSet
local optOutLogged = {}

local function optOutClasses()
    if not optOutSet then
        optOutSet = {}
        for _, n in ipairs(Config.INTERNAL.MASK_OPTOUT_BUILDINGS or {}) do optOutSet[n] = true end
    end
    return optOutSet
end

local function meshComponentsOf(a)
    local out = {}
    pcall(function()
        local c = a.StaticMesh
        if c and c:IsValid() then out[1] = c end
    end)
    if #out > 0 then return out end
    pcall(function()
        local cls = StaticFindObject("/Script/Engine.StaticMeshComponent")
        if not (cls and cls:IsValid()) then return end
        local arr = a:K2_GetComponentsByClass(cls)
        arr:ForEach(function(_, e)
            local c = e:get()
            if c and c:IsValid() then out[#out + 1] = c end
        end)
    end)
    return out
end

function Mpc.applyOptOut(a, info)
    info = info or Util.buildInfo(a)
    if not info or info.optOut then return end
    info.optOut = true
    local name = info.name
    if not name or not optOutClasses()[name] then return end
    local idx = Config.INTERNAL.MASK_OPTOUT_CPD_INDEX
    local set = 0
    for _, c in ipairs(meshComponentsOf(a)) do
        if pcall(function() c:SetCustomPrimitiveDataFloat(idx, 1.0) end) then set = set + 1 end
    end
    if not optOutLogged[name] then
        optOutLogged[name] = true
        log(string.format("[RT] mask opt-out: %s, %d component(s)", name, set))
    end
end

function Mpc.reach()
    return Settings.get("RT_WORLD_SIZE") + Settings.get("MAX_RADIUS")
end

local function refreshFootprints(builds, px, py)
    local reach = Mpc.reach()
    local fp = {}
    for _, b in ipairs(builds) do
        pcall(function()
            local a, info = b.actor, b.info
            if not (info and info.x and a:IsValid()) then return end
            if math.abs(info.x - px) > reach or math.abs(info.y - py) > reach then return end
            if Util.isExcludedName(info.name) then return end
            fp[#fp + 1] = Util.footprintOf(a, info, true)
        end)
    end
    footprints = fp
end

local function inWindow(f, cx, cy, half)
    local r = math.max(f.hx, f.hy) + (Settings.get("RT_BRUSH_PAD") or 0.0)
    return math.abs(f.cx - cx) <= half + r and math.abs(f.cy - cy) <= half + r
end

local function corners(f)
    local r = math.rad(f.yaw or 0.0)
    local c, s = math.cos(r), math.sin(r)
    local out = {}
    for i = 0, 3 do
        local x = (i % 2 == 0) and f.hx or -f.hx
        local y = (i < 2) and f.hy or -f.hy
        out[#out + 1] = { f.cx + x * c - y * s, f.cy + x * s + y * c }
    end
    return out
end

local function covers(big, pts)
    local r = math.rad(-(big.yaw or 0.0))
    local c, s = math.cos(r), math.sin(r)
    for _, p in ipairs(pts) do
        local dx, dy = p[1] - big.cx, p[2] - big.cy
        if math.abs(dx * c - dy * s) > big.hx + CONTAIN_TOLERANCE
            or math.abs(dx * s + dy * c) > big.hy + CONTAIN_TOLERANCE then return false end
    end
    return true
end

local function dropCovered(stamps)
    local order = {}
    for i, f in ipairs(stamps) do order[i] = { f = f, i = i, area = f.hx * f.hy } end
    table.sort(order, function(a, b)
        if a.area ~= b.area then return a.area > b.area end
        return a.i < b.i
    end)
    local grid, out = {}, {}
    local function cellOf(x, y)
        return math.floor(x / CONTAIN_CELL) .. ":" .. math.floor(y / CONTAIN_CELL)
    end
    for _, o in ipairs(order) do
        local f = o.f
        if f.tri then
            out[#out + 1] = f
        else
            local pts, hidden = corners(f), false
            for _, big in ipairs(grid[cellOf(f.cx, f.cy)] or {}) do
                if covers(big, pts) then hidden = true; break end
            end
            if not hidden then
                out[#out + 1] = f
                local r = math.sqrt(f.hx * f.hx + f.hy * f.hy)
                for gx = math.floor((f.cx - r) / CONTAIN_CELL), math.floor((f.cx + r) / CONTAIN_CELL) do
                    for gy = math.floor((f.cy - r) / CONTAIN_CELL), math.floor((f.cy + r) / CONTAIN_CELL) do
                        local k = gx .. ":" .. gy
                        grid[k] = grid[k] or {}
                        table.insert(grid[k], f)
                    end
                end
            end
        end
    end
    return out
end

local function needRedraw(px, py, size)
    local half = size * 0.5
    if not haveWindow then
        for _, f in ipairs(footprints) do
            if math.abs(f.cx - px) <= half and math.abs(f.cy - py) <= half then
                return true
            end
        end
        return false
    end
    local dx, dy = px - winCX, py - winCY
    local minMove = size * RECENTER_FRACTION
    if dx * dx + dy * dy < minMove * minMove then return false end
    local wmnx, wmny = winCX - half, winCY - half
    local wmxx, wmxy = winCX + half, winCY + half
    for _, f in ipairs(footprints) do
        if math.abs(f.cx - px) <= half and math.abs(f.cy - py) <= half then
            local m = math.max(f.hx, f.hy) + (Settings.get("RT_BRUSH_PAD") or 0.0)
            if f.cx - m < wmnx or f.cx + m > wmxx or f.cy - m < wmny or f.cy + m > wmxy then
                return true
            end
        end
    end
    return false
end

local function finishDrawJob()
    local job = drawJob
    if not job then return end
    drawJob = nil
    local rest = {}
    for i = job.i, #job.stamps do rest[#rest + 1] = job.stamps[i] end
    if #rest > 0 then drawStamps(job.wc, job.minx, job.miny, job.size, rest, false) end
end

local function drawJobStep(job)
    if drawJob ~= job or not active then return end
    local part = {}
    for i = job.i, math.min(#job.stamps, job.i + STAMPS_PER_STEP - 1) do part[#part + 1] = job.stamps[i] end
    drawStamps(job.wc, job.minx, job.miny, job.size, part, job.i == 1)
    job.i = job.i + #part
    if job.i > #job.stamps then drawJob = nil; return end
    Util.delayGameThread(STAMP_STEP_DELAY_MS, "mask draw", function() drawJobStep(job) end)
end

local function windowStamps(cx, cy, size)
    local list, keys = {}, {}
    for _, f in ipairs(footprints) do
        if inWindow(f, cx, cy, size * 0.5) then
            list[#list + 1] = f
            keys[tostring(f.key)] = f
        end
    end
    return list, keys
end

local function redrawAt(cx, cy)
    local wc = worldCtx()
    if not wc then return end
    local size = Settings.get("RT_WORLD_SIZE")
    local minx, miny = cx - size * 0.5, cy - size * 0.5
    local fresh = not haveWindow or math.abs(cx - winCX) > size * 0.5 or math.abs(cy - winCY) > size * 0.5
    local all, keys = windowStamps(cx, cy, size)
    local stamps = dropCovered(all)
    drawJob = nil
    writeWindow(wc, minx, miny, size)
    if fresh and #stamps > STAMPS_PER_STEP then
        for _, f in ipairs(stamps) do f.d = (f.cx - cx) ^ 2 + (f.cy - cy) ^ 2 end
        table.sort(stamps, function(a, b) return a.d < b.d end)
        drawJob = { wc = wc, minx = minx, miny = miny, size = size, stamps = stamps, i = 1 }
        drawJobStep(drawJob)
    else
        drawStamps(wc, minx, miny, size, stamps, true)
    end
    winCX, winCY = cx, cy
    haveWindow = true
    drawnKeys = keys
    log(string.format("[RT] mask redrawn: %d stamps for %d buildings (window %.0f uu @ %.0f,%.0f)",
        #stamps, #all, size, cx, cy))
end

local function sameShape(a, b)
    return a == b or (a.hx == b.hx and a.hy == b.hy and a.cx == b.cx and a.cy == b.cy and a.yaw == b.yaw)
end

local function updateWindow()
    local size = Settings.get("RT_WORLD_SIZE")
    local all, keys = windowStamps(winCX, winCY, size)
    for k, f in pairs(drawnKeys or {}) do
        if not keys[k] or not sameShape(f, keys[k]) then return false end
    end
    local added = {}
    for _, f in ipairs(all) do
        if not (drawnKeys and drawnKeys[tostring(f.key)]) then added[#added + 1] = f end
    end
    if #added == 0 then return true end
    if #added > STAMPS_PER_STEP then return false end
    local wc = worldCtx()
    if not wc then return true end
    finishDrawJob()
    drawStamps(wc, winCX - size * 0.5, winCY - size * 0.5, size, added, false)
    drawnKeys = keys
    log(string.format("[RT] mask: %d building(s) added", #added))
    return true
end

function Mpc.rebuild(builds)
    if not Settings.get("MPC_MASK_ENABLED") or not active then return end
    local ok, err = pcall(function()
        if builds then lastBuilds = builds end
        rebuildWanted = true
        if not resolve() then return end
        local px, py = playerXY()
        if not px or not lastBuilds then return end
        local size = Settings.get("RT_WORLD_SIZE")
        refreshFootprints(lastBuilds, px, py)
        rebuildWanted = false
        if haveWindow and not needRedraw(px, py, size) and updateWindow() then return end
        redrawAt(px, py)
    end)
    if not ok then log("[RT] error: " .. tostring(err)) end
end

function Mpc.tick()
    if not Settings.get("MPC_MASK_ENABLED") or not active then return end
    local ok, err = pcall(function()
        if not resolve() then return end
        local px, py = playerXY()
        if not px then return end
        if rebuildWanted then
            Mpc.rebuild()
            return
        end
        local size = Settings.get("RT_WORLD_SIZE")
        if needRedraw(px, py, size) then
            redrawAt(px, py)
        end
    end)
    if not ok then log("[RT] error: " .. tostring(err)) end
end

function Mpc.setActive(v)
    active = v and true or false
end

function Mpc.playerXY()
    return playerXY()
end

function Mpc.windowCenter()
    return winCX, winCY, haveWindow
end

function Mpc.reset()
    kml, mpcObj, krl, rtObj, brushObj, gps, infoObj = nil, nil, nil, nil, nil, nil, nil
    ctrlObj = nil
    rebuildWanted = false
    lastBuilds, drawnKeys, drawJob = nil, nil, nil
    nextSearchMs, searchDelayMs = 0, 0
    diagOnce = false
    resolvedOnce = false
    drawErrOnce = false
    endErrOnce = false
    clearErrOnce = false
    haveWindow = false
    winCX, winCY = nil, nil
    footprints = {}
end

return Mpc
