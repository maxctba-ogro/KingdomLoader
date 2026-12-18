# EHcamp — Extra Hero Slots for Campaign and Hero Party (Kingdom Rush Genesis / KR6, PC-Steam)

Single-file `custom_script` mod for Kingdom Rush 6: Genesis, desktop-only 3.00.018** 

## What it does

- **Campaign mode**: increases the hero limit from 2 to 3 (adds a 3rd slot in the Hero Room).
- **Hero Party mode**: increases the hero limit from 4 to 6 (adds slots 05 and 06 to the equipped heroes).
- Works on desktop (PC-Steam) only.

<img width="1920" height="1080" alt="HeroRoom" src="https://github.com/user-attachments/assets/17f3a54f-94f7-4308-b65b-85afaaaf5a5b" />

<img width="1920" height="1080" alt="HeroParty" src="https://github.com/user-attachments/assets/97977ce0-6a4b-404c-90b3-2e2b2b11c6ee" />

## General Info

- https://github.com/maxctba-ogro/EHcamp
- Developed for game version 3.00.018

## 📥 How to install

1. Close the game.
2. Press `Win+R`, type `%APPDATA%\kingdom_rush_genesis` and press Enter.
3. Copy **`EHcamp.lua`** to that folder.
4. In the same folder, open `settings.lua` in a text editor and add the `custom_script` line inside the `obj1` table:

```lua
local obj1 = {
	["custom_script"] = "EHcamp";
	...
}
```

   If a `["custom_script"] = "...";` line already exists, change its value to `"EHcamp"` — only one is allowed. If you see duplicate `custom_script` lines (for example from an old setup), remove the extras.
5. Save `settings.lua` and launch the game.

Final structure:

```
%APPDATA%\kingdom_rush_genesis\
|   EHcamp.lua
|   settings.lua   (with ["custom_script"] = "EHcamp";)
```

## 🗑️ How to uninstall

1. Close the game.
2. **Clean the save files first** (recommended): the vanilla game cannot unequip extra heroes, so saves created with EHcamp keep the 3rd campaign hero and the 5th/6th Hero Party heroes unless trimmed:
   1. Back up `slot_*.lua` files in `%APPDATA%\kingdom_rush_genesis\`.
   2. Copy `EHcamp_cleanup.lua` to `%APPDATA%\kingdom_rush_genesis\`.
   3. In `settings.lua`, change the line to `["custom_script"] = "EHcamp_cleanup";`.
   4. Launch the game once, wait for the map/title screen to load, then close it. The helper trims each existing slot to 2 campaign heroes and 4 Hero Party heroes and writes `EHcamp_cleanup_report.txt`.
3. In `settings.lua`, **remove the `["custom_script"] = "...";` line**.
4. Delete from `%APPDATA%\kingdom_rush_genesis\`:
   - `EHcamp.lua`
   - `EHcamp_cleanup.lua`
   - `EHcamp_cleanup_report.txt`
5. Launch the game — returns to the original 2-hero campaign / 4-hero Hero Party behavior.

## 🐛 Troubleshooting & Support

- Mod not loading? Make sure `EHcamp.lua` is directly in `%APPDATA%\kingdom_rush_genesis\`, that `settings.lua` has exactly one `["custom_script"] = "EHcamp";` line inside `obj1`, and that there is no leftover `kr6\` folder with old overrides.
- Hero Party slots 05/06 showing locked while the hero is not unlocked yet is expected; they are filled automatically once the hero is unlocked.
- Found a bug or game update incompatibility? Submit an Issue with your game version and a description of the problem.
