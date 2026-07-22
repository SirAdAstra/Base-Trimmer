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
- ✔️ Multiplayer - client-side, no server install required.
- ✔️ Palworld 1.0

## Features

- Automatically removes flowers and other decorative foliage around structures.
- Cleans **existing bases** on load and **newly placed** buildings instantly.
- Precise **lavender mask**: a runtime material mask hides the dense lavender exactly under your buildings.
- Gentle, throttled processing - safe even on huge bases.
- Simple config file (radius, plant types, mask window, etc.).

## Demo

![Demo-1](images/1.png)

![Demo-2](images/2.png)

![Demo-3](images/3.png)

![Demo-4](images/4.png)

![Demo-5](images/5.png)

![Demo-6](images/6.png)

## Requirements

- [UE4SS for Palworld](https://github.com/Okaetsu/RE-UE4SS/releases) (the `experimental-palworld` build)

## Installation & Usage

0. **Install UE4SS** — download `UE4SS-Palworld.zip` and extract it into
   `...\Palworld\Pal\Binaries\Win64\`.
1. Copy the **BaseTrimmer** folder into
   `...\Palworld\Pal\Binaries\Win64\ue4ss\Mods\`
2. Copy the **~mods** folder into
   `...\Palworld\Pal\Content\Paks\`
3. Enjoy!

## Configuration (optional)

Edit `BaseTrimmer/Scripts/config.lua`:

- `DEFAULT_RADIUS` / `MAX_RADIUS` — grass removal radius around builds.
- `MESH_WHITELIST` / `MESH_BLACKLIST` — which plants get removed / kept.
- `RT_WORLD_SIZE`, `RT_BRUSH_PAD`, `RT_STAMP_ROT_SIGN` — lavender-mask tuning.
- `DEBUG` — toggle logging to `ue4ss.log`.

## Credits & License

Made by SirAdAstra. Built with UE4SS.  
License: MIT.
