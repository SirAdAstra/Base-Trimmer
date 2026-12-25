# Base Trimmer

*A Palworld mod that keeps your base tidy by trimming grass, flowers and other decorative plants around your buildings.*

![NoMoreGrass](images/NoMoreGrass.png)

> Tired of grass and flowers poking through your foundations and clipping into
> your walls? **Base Trimmer** automatically trims the decorative plants around
> your buildings, so your base always looks clean and tidy.
>
> I made this mod for my girlfriend - she couldn't stand the lavender sticking up
> through our base, it looked messy. So the mod simply mows it all down around
> anything you build.

## Compatibility

- ✔️ Singleplayer
- ✔️ Multiplayer - client-side, no server install required (purely visual, no desync)
- ✔️ Palworld 1.0

## Features

- Removes grass, flowers, mushrooms and other decorative foliage around structures.
- Cleans **existing bases** on load and **newly placed** buildings instantly.
- Works with every kind of building: foundations (triangular ones too), production,
  farms, Pal buildings, turrets, lighting, furniture, decorations and statues.
- Choose which kinds of buildings trim grass around them. By default grass stays
  along walls, fences and defensive walls.
- Precise **grass mask**: a runtime material mask hides dense lavender and tall grass
  exactly under your buildings - follows the shape and rotation of each structure,
  and the grass keeps its vanilla look (lighting, wind).
- Optional **in-game settings menu** (English and Russian).
- Gentle, throttled processing - safe even on huge bases.
- Purely cosmetic - nothing is written to your save; disable the mod and the plants come back.

## Demo

![Demo-1](images/1.png)

![Demo-2](images/2.png)

![Demo-3](images/3.png)

![Demo-4](images/4.png)

![Demo-5](images/5.png)

![Demo-6](images/6.png)

## Requirements

- [UE4SS for Palworld](https://github.com/Okaetsu/RE-UE4SS/releases) (the `experimental-palworld` build)
- Optional: [Mod Options Framework](https://steamcommunity.com/sharedfiles/filedetails/?id=3771664251) for the in-game settings menu

## Installation

0. **Install UE4SS** — download `UE4SS-Palworld.zip` and extract it into
   `...\Palworld\Pal\Binaries\Win64\`.
1. Copy the **Base Trimmer** folder into
   `...\Palworld\Pal\Binaries\Win64\ue4ss\Mods\`
   (it already contains `enabled.txt`, so the mod is enabled automatically).
2. Copy the **~mods** folder into
   `...\Palworld\Pal\Content\Paks\`
   (it contains the grass-mask pak; without it lavender and tall grass stay under your buildings).
3. Launch the game and enjoy a tidy base!

> Also on [Nexus Mods](https://www.nexusmods.com/palworld/mods/6188).
>
> Installing from Steam Workshop instead? Just **Subscribe** and enable both
> **UE4SS** and **Base Trimmer** in **Options → Mod Management**.

Updating from 1.2: replace the whole `Scripts` folder and the pak.

## Configuration (optional)

With [Mod Options Framework](https://steamcommunity.com/sharedfiles/filedetails/?id=3771664251)
installed, the main settings are in the game: Esc → Mod Options → Base Trimmer.
Changes apply right away. Without it the mod works the same and reads `config.lua`.
Once you press Apply in the menu, the menu's saved values win over `config.lua`
for the settings shown there.

All settings are in `Base Trimmer/Scripts/config.lua`, section `USER`, each with a short note:

- `TRIM_*` — one switch per building group: trim grass around this kind of
  building or not. Off by default: `TRIM_WALLS` (walls, doors, pillars,
  roofs), `TRIM_FENCE` (fences) and `TRIM_DEFENSE_WALL` (defensive walls and
  gates). On: foundations and stairs, production, farms and kitchens, Pals /
  beds / power / storage, turrets and traps, lighting, furniture and
  decoration (statues included), other. Grass of a group you switch off comes
  back after re-entering the world.
- `BUILDING_EXCLUDE` / `BUILDING_EXCLUDE_TEXT` — buildings to leave completely
  alone (no grass removal, no mask). Each entry is a part of the building's
  class name, case-insensitive. `BUILDING_EXCLUDE_TEXT` is the same as one
  comma-separated line (the menu's "Never trim around" field), e.g.
  `"Torch, Wood_WallGate"`.

  To find the right name: turn on `DEBUG` and `LOG_BUILDING_CLASSES` ("Write log"
  and "Log building classes" in the menu), then build (or load a base with) the
  structure. `ue4ss.log` gets a line like
  `[Trimmer] [exclude] class=BP_BuildObject_TorchStand group=light` — copy the name
  after `class=`.
- `DEFAULT_RADIUS` / `MAX_RADIUS` / `EXTRA_MARGIN` — grass removal radius around buildings.
- `MESH_WHITELIST` / `MESH_BLACKLIST` — which plants get removed / kept.
- `RT_WORLD_SIZE`, `RT_BRUSH_PAD`, `RT_STAMP_ROT_SIGN` — grass-mask tuning.
- `DEBUG` — logging to `ue4ss.log`.

## Notes

- Client-side only; safe to add or remove at any time. Nothing is baked into your save.
- Use at your own risk and back up your save, as with any mod.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Credits & License

Made by SirAdAstra. Built with UE4SS.
The in-game menu uses the Mod Options Framework client SDK (MIT, see
`Scripts/PalModOptions_LICENSE.txt`).

Licensed under the [MIT License](LICENSE). Palworld and its original assets are
property of Pocketpair, Inc.
