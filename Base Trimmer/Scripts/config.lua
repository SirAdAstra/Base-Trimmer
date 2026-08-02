local Config = {}

Config.BUILD_PATH_MATCH = "/MapObject/BuildObject/BP_BuildObject_"

Config.NOTIFY_CLASS = "/Script/Pal.PalBuildObjectBasicBase"

Config.BUILD_COMPLETE_FN = "/Script/Pal.PalBuildObject:PlayBuildCompleteFX_ToALL"

Config.DISMANTLE_MODEL_FN = "/Script/Pal.PalUIDismantlingModel:DismantleObject"

-- Grass removal radius
Config.DEFAULT_RADIUS = 250.0   -- fallback radius (uu) if bounds can't be read
Config.EXTRA_MARGIN   = 30.0    -- margin added to the structure bounds
Config.USE_BOUNDS     = true    -- derive radius from the build collision box
Config.MAX_RADIUS     = 1500.0  -- safety cap

Config.USE_OVERLAP_QUERY = true

Config.FOLIAGE_COMPONENT_CLASS = "HierarchicalInstancedStaticMeshComponent"

-- Remove ONLY foliage whose mesh name contains a whitelist substring and no
-- blacklist substring (case-insensitive)
Config.MESH_WHITELIST = {
    "grass", "flower", "weed", "mushroom", "plant", "fern", "clover", "reed",
    "lavender", "meadow", "petal", "dandelion", "daisy", "bush",
}
Config.MESH_BLACKLIST = {
    "rock", "stone", "log", "berry", "trunk", "wood",
    "cliff", "boulder", "stump", "pine",
}

-- Log rejected meshes
Config.LOG_REJECTED_MESHES = false

-- Timings
Config.INIT_DELAY_MS    = 8000    -- delay after entering world before processing
Config.INIT_DEBOUNCE_MS = 30000   -- ignore duplicate world-enter within this window
Config.CACHE_TTL_MS     = 5000    -- foliage component cache TTL
Config.RESWEEP_DELAYS_MS = { 20000, 45000, 90000 }  -- extra passes for late tiles

Config.PERIODIC_SWEEP_MS        = 30000
Config.PERIODIC_SWEEP_MOVE_DIST = 12800.0 

-- Teleport / fast-travel handling
Config.TELEPORT_DIST     = 10000.0
Config.TELEPORT_DELAY_MS = 4000

-- Throttle: process BATCH_SIZE builds per tick every THROTTLE_MS
Config.THROTTLE_MS = 200
Config.BATCH_SIZE  = 2

Config.MPC_MASK_ENABLED   = true  -- master flag for the whole mask path

Config.MPC_PATH           = "/Game/Pal/Material/Stage/bush_grass/b00/MPC_FoliageMask.MPC_FoliageMask"
Config.MPC_RTORIGIN_PARAM = "RTOrigin"   -- Vector: R=MinX, G=MinY (window lower-left, uu)
Config.MPC_RTSIZE_PARAM   = "RTSize"     -- Scalar: window side in uu

Config.RT_PATH            = "/Game/Pal/Material/Stage/bush_grass/b00/RT_FoliageMask.RT_FoliageMask"
Config.RT_BRUSH_PATH      = "/Game/Pal/Material/Stage/bush_grass/b00/T_StampBrush.T_StampBrush"
Config.RT_RESOLUTION      = 2048      -- MUST match the RT asset size (px)
Config.RT_WORLD_SIZE      = 25600.0   -- window side in uu (256 m)
Config.RT_RECENTER_THRESHOLD = 6400.0 -- redraw when player moves this far from center (uu)
Config.RT_BRUSH_PAD       = 50.0      -- padding added to footprint per stamp (uu)
Config.RT_TICK_MS         = 2000      -- how often to check player movement (recenter)

Config.RT_STAMP_ROT_SIGN  = 1.0

Config.MPC_BUILDING_HALFSIZE = 150.0  -- fallback half-size if bounds can't be read

-- Logging: key events and errors go to ue4ss.log
Config.DEBUG   = true
Config.PREFIX  = "[Trimmer]"


-- Debug tool: F7 scans nearby meshes (static + instanced + landscape) and
-- logs their mesh/tile name + materials
Config.DEBUG_SCAN_ENABLED = false
Config.DEBUG_SCAN_RADIUS  = 800.0
Config.DEBUG_SCAN_LANDSCAPE_RADIUS = 4000.0

return Config
