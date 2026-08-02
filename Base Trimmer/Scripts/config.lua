local Config = {}

Config.INTERNAL = {}
Config.USER     = {}

-- ============================================================
-- INTERNAL: engine/asset identity. Editing these will break the mod.
-- ============================================================

Config.INTERNAL.BUILD_PATH_MATCH = "/MapObject/BuildObject/BP_BuildObject_"

Config.INTERNAL.NOTIFY_CLASS = "/Script/Pal.PalBuildObjectBasicBase"

Config.INTERNAL.BUILD_COMPLETE_FN = "/Script/Pal.PalBuildObject:PlayBuildCompleteFX_ToALL"

Config.INTERNAL.DISMANTLE_MODEL_FN = "/Script/Pal.PalUIDismantlingModel:DismantleObject"

Config.INTERNAL.FOLIAGE_COMPONENT_CLASS = "HierarchicalInstancedStaticMeshComponent"

Config.INTERNAL.MPC_PATH           = "/Game/Pal/Material/Stage/bush_grass/b00/MPC_FoliageMask.MPC_FoliageMask"
Config.INTERNAL.MPC_RTORIGIN_PARAM = "RTOrigin"   -- Vector: R=MinX, G=MinY (window lower-left, uu)
Config.INTERNAL.MPC_RTSIZE_PARAM   = "RTSize"     -- Scalar: window side in uu

Config.INTERNAL.RT_PATH       = "/Game/Pal/Material/Stage/bush_grass/b00/RT_FoliageMask.RT_FoliageMask"
Config.INTERNAL.RT_BRUSH_PATH = "/Game/Pal/Material/Stage/bush_grass/b00/T_StampBrush.T_StampBrush"
Config.INTERNAL.RT_RESOLUTION = 2048   -- MUST match the RT asset size (px)

-- ============================================================
-- USER: safe to expose to a settings UI - nothing here can break
-- asset resolution. Read via settings.lua's Settings.get("X").
--
-- NOTE: not all of these take effect immediately. THROTTLE_MS,
-- PERIODIC_SWEEP_MS, RT_TICK_MS, and DEBUG_SCAN_ENABLED are read 
-- exactly once (as LoopAsync intervals / a module-load-time
-- RegisterKeyBind guard) and never re-read after that.
-- See settings.lua for the full LIVE/BAKED classification.
-- ============================================================

-- Grass removal radius
Config.USER.DEFAULT_RADIUS = 250.0   -- fallback radius (uu) if bounds can't be read
Config.USER.EXTRA_MARGIN   = 30.0    -- margin added to the structure bounds
Config.USER.USE_BOUNDS     = true    -- derive radius from the build collision box
Config.USER.MAX_RADIUS     = 1500.0  -- safety cap

Config.USER.USE_OVERLAP_QUERY = true

-- Remove ONLY foliage whose mesh name contains a whitelist substring and no
-- blacklist substring (case-insensitive)
Config.USER.MESH_WHITELIST = {
    "grass", "flower", "weed", "mushroom", "plant", "fern", "clover", "reed",
    "lavender", "meadow", "petal", "dandelion", "daisy", "bush",
}
Config.USER.MESH_BLACKLIST = {
    "rock", "stone", "log", "berry", "trunk", "wood", "cliff", "boulder",
    "stump", "pine",
}

-- Log rejected meshes
Config.USER.LOG_REJECTED_MESHES = false

-- Timings
Config.USER.INIT_DELAY_MS    = 8000    -- delay after entering world before processing
Config.USER.INIT_DEBOUNCE_MS = 30000   -- ignore duplicate world-enter within this window
Config.USER.CACHE_TTL_MS     = 5000    -- foliage component cache TTL

Config.USER.PERIODIC_SWEEP_MS        = 30000
Config.USER.PERIODIC_SWEEP_MOVE_DIST = 12800.0

-- Teleport / fast-travel handling
Config.USER.TELEPORT_DIST     = 10000.0
Config.USER.TELEPORT_DELAY_MS = 4000

-- Throttle: process BATCH_SIZE builds per tick every THROTTLE_MS
Config.USER.THROTTLE_MS = 200
Config.USER.BATCH_SIZE  = 2

Config.USER.MPC_MASK_ENABLED = true  -- master flag for the whole mask path

Config.USER.MASK_REBUILD_DELAYS_MS = { 2500 }

Config.USER.RT_WORLD_SIZE  = 25600.0  -- window side in uu (256 m)
Config.USER.RT_BRUSH_PAD   = 50.0     -- padding added to footprint per stamp (uu)
Config.USER.RT_TICK_MS     = 2000     -- how often to check player movement (recenter)

Config.USER.RT_STAMP_ROT_SIGN = 1.0

Config.USER.MPC_BUILDING_HALFSIZE = 150.0  -- fallback half-size if bounds can't be read

-- Logging: key events and errors go to ue4ss.log
Config.USER.DEBUG  = true
Config.USER.PREFIX = "[Trimmer]"

-- Debug tool: F7/F8/F9 scan nearby meshes (static + instanced + landscape)
-- and log their mesh/tile name + materials, or dump dismantle-related
-- function names by keyword
Config.USER.DEBUG_SCAN_ENABLED = false
Config.USER.DEBUG_SCAN_RADIUS  = 800.0
Config.USER.DEBUG_SCAN_LANDSCAPE_RADIUS = 4000.0

return Config
