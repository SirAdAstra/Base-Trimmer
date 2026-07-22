local Config = {}

Config.BUILD_PATH_MATCH = "/MapObject/BuildObject/BP_BuildObject_"

Config.NOTIFY_CLASS = "/Script/Pal.PalBuildObjectBasicBase"

Config.BUILD_COMPLETE_FN = "/Script/Pal.PalBuildObject:PlayBuildCompleteFX_ToALL"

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
    "lavender", "meadow", "petal", "dandelion", "daisy",
}
Config.MESH_BLACKLIST = {
    "tree", "rock", "stone", "ore", "log", "bush", "berry", "trunk", "wood",
    "cliff", "boulder", "stump", "palm", "pine",
}

-- Log rejected meshes
Config.LOG_REJECTED_MESHES = false

-- Timings
Config.INIT_DELAY_MS    = 8000    -- delay after entering world before processing
Config.INIT_DEBOUNCE_MS = 30000   -- ignore duplicate world-enter within this window
Config.CACHE_TTL_MS     = 5000    -- foliage component cache TTL
Config.RESWEEP_DELAYS_MS = { 20000, 45000, 90000 }  -- extra passes for late tiles

-- Throttle: process BATCH_SIZE builds per tick every THROTTLE_MS. Kept gentle -
-- mass RemoveInstance during streaming can crash the engine.
Config.THROTTLE_MS = 200
Config.BATCH_SIZE  = 1

-- Lavender mask via RENDER TARGET stamp. The feeder stamps each
-- build footprint into a top-down RT window around the local player; the
-- lavender material samples the RT and clips Opacity Mask under structures.
Config.MPC_MASK_ENABLED   = true  -- master flag for the whole mask path

Config.MPC_PATH           = "/Game/Pal/Material/Stage/bush_grass/b00/MPC_LavenderMask.MPC_LavenderMask"
Config.MPC_RTORIGIN_PARAM = "RTOrigin"   -- Vector: R=MinX, G=MinY (window lower-left, uu)
Config.MPC_RTSIZE_PARAM   = "RTSize"     -- Scalar: window side in uu

Config.RT_PATH            = "/Game/Pal/Material/Stage/bush_grass/b00/RT_LavenderMask.RT_LavenderMask"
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

return Config
