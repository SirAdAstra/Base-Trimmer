local Config   = require("config")
local Settings = require("settings")

local Util = {}

function Util.log(msg)
    if Settings.get("DEBUG") then print(Settings.get("PREFIX") .. " " .. msg .. "\n") end
end

function Util.isBuildActor(actor)
    if not actor:IsValid() then return false end
    local cls = actor:GetClass()
    if not cls or not cls:IsValid() then return false end
    return cls:GetFullName():find(Config.INTERNAL.BUILD_PATH_MATCH, 1, true) ~= nil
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
