# Changelog

## 1.3.2 — 2026-12-25

- Fixed: stutters near bases and regular fps drops, both standing still and on the move (thanks for the reports!).
- Fixed: the mod could mistake ruins and village houses near your base for grass and remove their walls. If that happened to you, re-enter the world and they come back.
- Fixed: the grass mask could stay missing after entering the world.
- Improved: grass is cleared faster after you load into a large base.
- Changed: ash trees and ivy on ruins next to buildings are no longer removed.

## 1.3.1 — 2026-12-24 (GitHub only)

- Fixed: regular fps drops every couple of seconds while standing still (thanks for the reports!).
- Fixed: the grass mask could stay missing after entering the world.

## 1.3 — 2026-12-08

- Added: in-game settings menu (English and Russian). Requires [Mod Options Framework](https://steamcommunity.com/sharedfiles/filedetails/?id=3771664251) — optional, without it the mod works as before from `config.lua`.
- Added: choose which kinds of buildings trim grass around them — foundations, walls, fences, production, farms, Pal buildings, turrets, lighting, furniture and more.
- Changed: grass is no longer trimmed along walls, doors, pillars, roofs, fences and defensive walls by default (switch them on in the menu or `config.lua` if you liked it before).
- Added: a list of buildings to never trim around.
- Fixed: grass wasn't trimmed around furniture, decorations and statues (e.g. the Frostallion and Jetragon statues) and around turrets.
- Fixed: triangular foundations — grass is now trimmed in the shape of the triangle.
- Fixed: grass poking through the corners of foundations.
- Fixed: buildable bushes ("Bush model", "Bamboo model C") were cut off next to foundations.
- Fixed: a crash after fast travel.
- Fixed: grass patches sometimes stopped updating until you re-entered the world.
- Fixed: bases that load slowly after entering the world now get trimmed too.
- Improved: grass near your base now looks like vanilla (lighting, wind), and fewer conflicts with other mods that change grass.
- Improved: performance on large bases.

## 1.2 — 2026-08-02

- Fixed: some valid plants near jungle/rainforest areas weren't being cleared.
- Fixed: grass could take a long time to clear after fast-traveling into a large base.
- Fixed: newly built structures sometimes waited behind a long backlog before nearby grass cleared.
- Added: grass now also clears around bases you simply walk into, not just ones you teleport to.
- Fixed: grass hidden by the visual mask (e.g. lavender) now reappears immediately after you dismantle a building.
- Fixed: a rare crash when teleporting into very large bases.
- General stability and performance improvements.

## 1.1

- Grass is actually removed now, plus more bushes (the purple lavender at least).
- Fixed lag when moving fast.
- Fixed a crash on exit.
