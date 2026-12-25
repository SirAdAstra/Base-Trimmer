local Config = {}

Config.INTERNAL = {}
Config.USER     = {}

-- ============================================================
-- INTERNAL: game class and asset paths. Do not change.
-- ============================================================

Config.INTERNAL.VERSION = "1.3.2"

Config.INTERNAL.BUILD_PATH_MATCH  = "/Pal/Blueprint/MapObject/BuildObject/"
Config.INTERNAL.BUILD_CLASS_PREFIX = "BP_BuildObject"
Config.INTERNAL.BUILD_CLASS_SKIP   = { "MultiProductVisualActor" }

Config.INTERNAL.NOTIFY_CLASS_SHORT = "PalBuildObject"

Config.INTERNAL.BUILD_COMPLETE_FN = "/Script/Pal.PalBuildObject:PlayBuildCompleteFX_ToALL"

Config.INTERNAL.DISMANTLE_MODEL_FN = "/Script/Pal.PalUIDismantlingModel:DismantleObject"

Config.INTERNAL.FOLIAGE_COMPONENT_CLASS = "HierarchicalInstancedStaticMeshComponent"

Config.INTERNAL.MPC_PATH           = "/Game/Pal/Material/Stage/bush_grass/b00/MPC_FoliageMask.MPC_FoliageMask"
Config.INTERNAL.MPC_RTORIGIN_PARAM = "RTOrigin"
Config.INTERNAL.MPC_RTSIZE_PARAM   = "RTSize"

Config.INTERNAL.RT_PATH       = "/Game/Pal/Material/Stage/bush_grass/b00/RT_FoliageMask.RT_FoliageMask"
Config.INTERNAL.RT_INFO_PATH  = "/Game/Pal/Material/Stage/bush_grass/b00/RT_FoliageMaskInfo.RT_FoliageMaskInfo"
Config.INTERNAL.RT_BRUSH_PATH = "/Game/Pal/Material/Stage/bush_grass/b00/T_StampBrush.T_StampBrush"
Config.INTERNAL.RT_RESOLUTION = 2048

Config.INTERNAL.MESH_NAME_AFTER = { "lodenfel_" }
Config.INTERNAL.MESH_NEVER = {
    "building", "house", "statue", "golem", "mountain", "skillfruit",
    "flowerpot", "arrangement", "foritem", "mushroom_tree",
}

Config.INTERNAL.MASK_OPTOUT_CPD_INDEX = 7
Config.INTERNAL.MASK_OPTOUT_BUILDINGS = {
    "BP_BuildObject_FurnitureBush01_Green",
    "BP_BuildObject_FurnitureTree03_Bamboo",
}

-- ============================================================
-- USER: settings you can change.
-- If Mod Options Framework is installed, the in-game menu
-- (building groups, exclusions, logging) overrides the values below.
-- Distances are in Unreal units: 100 uu = 1 m.
-- ============================================================

-- Trim grass around buildings of this group (true) or leave it (false).
-- Grass already removed comes back only after re-entering the world.
Config.USER.TRIM_FOUNDATION   = true   -- foundations (incl. triangular), stairs, ladder
Config.USER.TRIM_WALLS        = false  -- walls, doors, pillars, roofs, Pal gates
Config.USER.TRIM_FENCE        = false  -- fences from the build menu
Config.USER.TRIM_DEFENSE_WALL = false  -- defensive walls and gates
Config.USER.TRIM_PRODUCTION   = true   -- workbenches, furnaces, mines, logging, crushers, medicine tables
Config.USER.TRIM_FARM         = true   -- plantations, kitchens, feeding boxes
Config.USER.TRIM_PALS         = true   -- Palbox, ranch, incubators, beds, clinics, generators, storage
Config.USER.TRIM_DEFENSE      = true   -- turrets, traps, mines, sandbags, alarm bell
Config.USER.TRIM_LIGHT        = true   -- torches, lamps, lanterns
Config.USER.TRIM_FURNITURE    = true   -- furniture, decorations, statues
Config.USER.TRIM_OTHER        = true   -- signs, fountain, flower bed, markets, ...

-- Buildings to skip entirely: parts of the class name, case-insensitive,
-- e.g. { "Torch", "Wood_Fence" }. Turn on LOG_BUILDING_CLASSES to see
-- the class names in the log.
Config.USER.BUILDING_EXCLUDE = {}
-- The same as one line, entries separated by commas (max 256 characters).
-- Both lists apply.
Config.USER.BUILDING_EXCLUDE_TEXT = ""

-- Removal radius around a building
Config.USER.USE_BOUNDS     = true    -- take the radius from the building's size
Config.USER.EXTRA_MARGIN   = 30.0    -- extra distance added to the building's size
Config.USER.DEFAULT_RADIUS = 250.0   -- radius if the size can't be read
Config.USER.MAX_RADIUS     = 1500.0  -- upper limit of the radius
Config.USER.COVER_CORNERS  = true    -- reach the corners of the building (false = only the sides)

Config.USER.USE_OVERLAP_QUERY = true -- find the building's size from its collision box

-- Only plants whose mesh name contains a whitelist word and no blacklist
-- word are removed (case-insensitive, parts of names). Short words catch
-- unrelated names: "ore" is part of "Rainforest".
Config.USER.MESH_WHITELIST = {
    "grass", "flower", "weed", "mushroom", "plant", "fern", "clover", "reed",
    "lavender", "meadow", "petal", "dandelion", "daisy", "bush",
}
Config.USER.MESH_BLACKLIST = {
    "rock", "stone", "log", "berry", "trunk", "wood",
    "cliff", "boulder", "stump", "pine",
    "longgrass",   -- hidden by the mask, not removed
    "susuki",      -- hidden by the mask, not removed
}

Config.USER.LOG_REJECTED_MESHES = false  -- log meshes skipped by the lists above

-- Timings (ms)
Config.USER.INIT_DELAY_MS    = 8000    -- wait after entering the world
Config.USER.INIT_DEBOUNCE_MS = 30000   -- ignore a repeated world-enter within this time
Config.USER.CACHE_TTL_MS     = 5000    -- how long the list of grass components is reused

Config.USER.ENQUEUE_RADIUS    = 12800.0 -- only buildings this close to the player are processed
Config.USER.SWEEP_INTERVAL_MS = 20000   -- how often to look for newly loaded buildings
Config.USER.MAX_ZERO_ATTEMPTS = 5       -- retries for a building where no grass was found yet

-- Minimum time between two removals from the same patch of grass.
-- Raise it if grass stops updating on screen; lower it if clearing is slow.
Config.USER.COMPONENT_EDIT_COOLDOWN_MS = 2000

-- How often to check for buildings waiting to be cleared, and how many
-- neighbouring buildings are handled together.
Config.USER.THROTTLE_MS = 500
Config.USER.BATCH_SIZE  = 32

-- Teleport / fast travel: a jump longer than TELEPORT_DIST triggers a new
-- sweep after TELEPORT_DELAY_MS.
Config.USER.TELEPORT_DIST     = 10000.0
Config.USER.TELEPORT_DELAY_MS = 4000

-- Mask: hides grass that can't be removed (lavender, long grass)
Config.USER.MPC_MASK_ENABLED = true            -- false = no mask at all
Config.USER.RT_WORLD_SIZE    = 25600.0         -- size of the masked area around the player
Config.USER.RT_BRUSH_PAD     = 50.0            -- extra margin around each building in the mask
Config.USER.RT_TICK_MS       = 2000            -- how often to check whether the player moved
Config.USER.MASK_RECENTER_DIST  = 12800.0      -- move the masked area after the player walks this far...
Config.USER.SETTLE_DELAY_MS     = 2000         -- ...and stands still this long
Config.USER.SETTLE_MOVE_EPSILON = 400.0        -- movement below this counts as standing still
Config.USER.MASK_REBUILD_DELAYS_MS = { 2500 }  -- redraw delay after building or dismantling
Config.USER.MPC_BUILDING_HALFSIZE  = 150.0     -- half-size of a building if its size can't be read
Config.USER.RT_STAMP_ROT_SIGN      = 1.0       -- set -1.0 if rotated buildings get a jagged mask edge

-- Logging to UE4SS.log
Config.USER.DEBUG  = true
Config.USER.PREFIX = "[Trimmer]"
Config.USER.LOG_BUILDING_CLASSES = false  -- log each building class name once (needs DEBUG)

-- Debug keys F7/F8/F9: log nearby meshes and materials
Config.USER.DEBUG_SCAN_ENABLED = false
Config.USER.DEBUG_SCAN_RADIUS  = 800.0
Config.USER.DEBUG_SCAN_LANDSCAPE_RADIUS = 4000.0

return Config
