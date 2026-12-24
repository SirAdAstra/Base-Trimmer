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
local nextSearchMs = 0
local searchDelayMs = 0

local BLEND_ADDITIVE = 3
local SEARCH_DELAY_MIN_MS = 2000
local SEARCH_DELAY_MAX_MS = 60000
local RECENTER_FRACTION = 0.05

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

local isBuildActor = Util.isBuildActor

local function actorBox(a)
    local cx, cy, hx, hy, yaw, _, tri = Util.buildFootprint(a)
    return cx, cy, hx, hy, yaw, tri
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

local function drawStamps(wc, minx, miny, size, stamps)
  runGameThread(function()
    if not active then return end
    if not (wc and wc:IsValid()) then return end
    if not (krl and krl:IsValid() and rtObj and rtObj:IsValid()
            and brushObj and brushObj:IsValid()) then return end

    local res   = Config.INTERNAL.RT_RESOLUTION
    local scale = res / size
    local pad   = Settings.get("RT_BRUSH_PAD") or 0.0

    local okClear, errClear = pcall(function()
        krl:ClearRenderTarget2D(wc, rtObj, { R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
    end)
    if not okClear and not clearErrOnce then
        clearErrOnce = true
        log("[RT][clear] ClearRenderTarget2D error: " .. tostring(errClear))
    end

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
    local drawn, tris = 0, 0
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
                drawn = drawn + 1
                tris = tris + 1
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
            drawn = drawn + 1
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
    log(string.format("[RT] stamps drawn: %d, triangles %d (window %.0f uu @ %.0f,%.0f)",
        drawn, tris, size, minx + size * 0.5, miny + size * 0.5))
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

function Mpc.applyOptOut(a)
    local ok, name = pcall(Util.buildClassName, a)
    if not ok or not name or not optOutClasses()[name] then return end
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

local function refreshFootprints()
    local short = Config.INTERNAL.NOTIFY_CLASS_SHORT
    local list = (short ~= "" and FindAllOf(short)) or {}
    if #list == 0 then list = FindAllOf(Config.INTERNAL.NOTIFY_CLASS) or {} end
    if #list == 0 then list = FindAllOf("Actor") or {} end
    local fp = {}
    for _, a in ipairs(list) do
        pcall(function()
            if not isBuildActor(a) then return end
            Mpc.applyOptOut(a)
            if Util.isExcludedBuilding(a) then return end
            local cx, cy, hx, hy, yaw, tri = actorBox(a)
            fp[#fp + 1] = { cx = cx, cy = cy, hx = hx, hy = hy, yaw = yaw, tri = tri }
        end)
    end
    footprints = fp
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

local function redrawAt(cx, cy)
    local wc = worldCtx()
    if not wc then return end
    local size = Settings.get("RT_WORLD_SIZE")
    local minx, miny = cx - size * 0.5, cy - size * 0.5
    writeWindow(wc, minx, miny, size)
    drawStamps(wc, minx, miny, size, footprints)
    winCX, winCY = cx, cy
    haveWindow = true
end

function Mpc.rebuild()
    if not Settings.get("MPC_MASK_ENABLED") or not active then return end
    local ok, err = pcall(function()
        rebuildWanted = true
        if not resolve() then return end
        local px, py = playerXY()
        if not px then return end
        refreshFootprints()
        redrawAt(px, py)
        rebuildWanted = false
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
