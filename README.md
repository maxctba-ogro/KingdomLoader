# Kingdom Loader

**Kingdom Loader** is a *modloader* for **Kingdom Rush 6: Genesis (PC)** — game version 3.00.018.

- Works on desktop (PC-Steam) only.
- Developed for Kingdom Rush 6: Genesis 3.00.018**


It is a single package that you install once in the game's folder, and it automatically loads its mods every time the game starts. Without it, each mod would need to be installed and managed separately.

Kingdom Loader comes **bundled with 2 mods**:

| Mod | What it does |
|---|---|
| **EHcamp** | Increases the hero limit: 2 → 3 in Campaign and 4 → 6 in Hero Party. |
| **Hero Damage Overlay** | Shows an on-screen panel with the damage dealt by each hero and ability, in real time. |

---

## 📥 Installation

1. Close the game.
2. Press `Win+R`, type `%APPDATA%\kingdom_rush_genesis` and press Enter.
3. **Make a copy of `settings.lua`** (you will use it to uninstall later).
4. Extract the Kingdom Loader package into that folder. When done, `KingdomLoader.lua`, `KingdomLoaderConfig.lua` and the `mods` folder must sit next to `settings.lua`:

```
%APPDATA%\kingdom_rush_genesis\
├── mods
│   ├── EHcamp.lua
│   └── hero_damage_overlay.lua
├── KingdomLoader.lua
├── KingdomLoaderConfig.lua
├── settings.lua
└── Other files.*
```

5. Open `settings.lua` in a text editor and find the `custom_script` line:
   - If it already exists, change its value to `"KingdomLoader"`.
   - If it doesn't, add `["custom_script"] = "KingdomLoader";` inside the `obj1` table.
   - There must be **exactly one** `custom_script` line.
6. Launch the game. That's it — both mods are now active.
7. Enjoy

## ⚙️ Enabling and disabling individual mods

Open `KingdomLoaderConfig.lua` and change `enabled = true` to `false` for the mod you want to turn off. Save and restart the game.
```
-- Array order determines initialization and callback order.
return {
    {name="EHcamp", enabled=true},
    {name="hero_damage_overlay", enabled=false},
}
```


## 🎮 Additional Mod Information

### EHcamp

- **Campaign mode**: increases the hero limit from 2 to 3 (adds a 3rd slot in the Hero Room).
- **Hero Party mode**: increases the hero limit from 4 to 6 (adds slots 05 and 06 to the equipped heroes).
- Hero Party slots 05/06 showing locked while the hero is not unlocked yet is expected; they are filled automatically once the hero is unlocked.

<img width="1920" height="1080" alt="HeroRoom" src="https://github.com/user-attachments/assets/17f3a54f-94f7-4308-b65b-85afaaaf5a5b" />

<img width="1920" height="1080" alt="HeroParty" src="https://github.com/user-attachments/assets/97977ce0-6a4b-404c-90b3-2e2b2b11c6ee" />

### Hero Damage Overlay

Shows a panel during battles with the **damage dealt by each hero**, broken down by ability:

- **Real time**: tracks the current match as it happens ("Live").
- **History**: keeps the last matches — the current one + the 2 previous ones. Use the **← → arrows** at the top of the panel to browse them. Each match is labeled with the level and its outcome (victory, defeat or interrupted).
- **By ability**: splits damage between auto-attack, skills, ultimate, talents and other damage.
- **Columns**: hits, total damage and percentage of overall damage.

The panel appears automatically during battles. It can be **dragged** by its top bar and **resized** by its bottom-right corner.

| Action | How |
|---|---|
| Hide / show the panel | **H** key or **right-click** |
| Reset the current match's counters | **R** key (only on the "Live" tab) |
| Browse previous matches | **← →** arrows at the top of the panel |
<img width="2559" height="1440" alt="image" src="https://github.com/user-attachments/assets/366011b6-fdb2-4473-a316-7845bd31066c" />

> **Note:** the history only exists while the game is open. Closing the game clears it.

## 🗑️ Uninstallation

1. Close the game.
2. In `settings.lua`, restore the `custom_script` line to its previous value (or remove the line if the game had none).
3. Delete from the `%APPDATA%\kingdom_rush_genesis\` folder:
   - `KingdomLoader.lua`
   - `KingdomLoaderConfig.lua`
   - the `mods\` folder

> **Important/Troubleshooting (EHcamp):** saves created with EHcamp may keep the 3rd campaign hero and the 5th/6th Hero Party heroes, which the vanilla game cannot unequip. To trim the saves back to 2 campaign heroes / 4 Hero Party heroes, follow the cleanup steps(use its `EHcamp_cleanup.lua` helper).: 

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
5. Launch the game — returns to the original 2-hero campaign / 4-hero Hero Party behavior.

## 🐛 Troubleshooting

- Mod not loading? Make sure the files are directly in `%APPDATA%\kingdom_rush_genesis\` and that `settings.lua` has exactly **one** `custom_script` line.
- Damage panel stuck on "Waiting for damage..."? That is normal until some hero deals damage.
- Some damage shows under "Other damage" or is credited to the wrong hero? Some game effects don't report their source; the mod makes the best possible guess in those cases. Open an Issue with the level and the heroes used to help fix it.
- Found a bug or a game-update incompatibility? Open an Issue with your game version and a description of the problem.
