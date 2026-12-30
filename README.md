# Kingdom Loader

Kingdom Loader runs Lua mods in **Kingdom Rush 6: Genesis** on Windows. This development build includes four mods, all enabled by default in `KingdomLoaderConfig.lua`.

## Included mods

| Mod | What it does | Controls |
| --- | --- | --- |
| [KR5Towers](#kr5towers) | Adds 21 selectable towers from Kingdom Rush 5: Alliance. Local asset extraction is required. | Equip towers in the five existing Tower Room slots. |
| [EHcamp](#ehcamp) | Expands Campaign to three heroes and Hero Party to six on desktop. | Use the Unequip buttons to remove extra heroes before disabling the mod. |
| [Hero Damage Overlay](#hero-damage-overlay) | Tracks damage and hits by hero and ability. | **H** or middle mouse toggles the panel. **R** resets live counters during an unfinished battle. |
| [Battle cheat](#battle-cheat) (`cheat`) | Adds 300 gold per press during an active battle. | **F11** |

### KR5Towers

Equip up to five of the 21 Alliance towers in the Tower Room alongside your Genesis choices. Still W.I.P., not balanced.

Before your first battle, [extract the Alliance assets](#kr5-asset-extractor). Unequip Alliance towers before disabling the mod.

### EHcamp

- **Campaign** adds a third slot to the Hero Room. The original limit is two heroes.
- **Hero Party** expands the team from four to six. Extra heroes can fill the new slots automatically as you unlock them.

Use the small removal button on an extra slot to unequip a hero. **The change saves immediately without confirmation.** Removing hero 5 from a full party moves hero 6 into slot 5. The party stays at five until you equip another hero.

<img width="1920" height="1080" alt="Hero Room with three campaign slots" src="https://github.com/user-attachments/assets/17f3a54f-94f7-4308-b65b-85afaaaf5a5b" />

<img width="1920" height="1080" alt="Hero Party with six equipped slots" src="https://github.com/user-attachments/assets/97977ce0-6a4b-404c-90b3-2e2b2b11c6ee" />

### Hero Damage Overlay

The panel shows total damage, hit counts and each attack's share of all recorded hero damage. Expand your view by dragging the bottom-right corner, or move the panel by dragging its header.

| Action | Control |
| --- | --- |
| Show or hide the panel | **H** or middle mouse button |
| Reset counters for the current unfinished battle | **R** while viewing Live |
| Browse the current battle and the two previous runs | Click the **←** and **→** buttons in the header |

Damage tracking continues while the panel is hidden. The history shows the level and outcome of each run, including interrupted battles. Closing the game clears the history.

<img width="2559" height="1440" alt="Damage panel showing hits and damage by hero and ability" src="https://github.com/user-attachments/assets/366011b6-fdb2-4473-a316-7845bd31066c" />

### Battle cheat

Press **F11** once for each 300 gold you want to add to the current battle.

## Install on Windows

1. Close Genesis and back up `%APPDATA%\kingdom_rush_genesis`.
2. Unpack the development ZIP into that folder. Keep `KingdomLoader.lua` and `KingdomLoaderConfig.lua` beside `settings.lua`.
3. In the `obj1` table of `settings.lua`, keep a single `["custom_script"] = "KingdomLoader";` entry. Save any previous value for uninstalling.
4. Set `enabled = false` for any unwanted mods in `KingdomLoaderConfig.lua`. If you skip asset extraction, disable `KR5Towers` before launching Genesis.

### Enable or disable mods

Each mod works independently. Close Genesis, edit `KingdomLoaderConfig.lua`, save the file and restart. This example enables EHcamp and Hero Damage Overlay without the cheat or Alliance assets.

```lua
return {
    { name = "cheat", enabled = false },
    { name = "EHcamp", enabled = true },
    { name = "hero_damage_overlay", enabled = true },
    { name = "KR5Towers", enabled = false },
}
```

EHcamp saves team changes immediately. To restore the original team sizes, remove hero 3 in Campaign and heroes 6 and 5 in that order in Hero Party on each affected save before disabling EHcamp.

## KR5 asset extractor

To use KR5Towers, install both games and extract resources from your own copy of KR5 Alliance.

1. Run `KR5_Asset_extractor\KR5Extractor.exe` and select `Kingdom Rush Alliance.exe` as the source.
2. Confirm the destination is the Genesis data folder, normally `%APPDATA%\kingdom_rush_genesis`.
3. Choose **Verify**, then **Extract resources**. The extractor skips identical files and asks before replacing different files. It saves backups under `mods\KR5Towers\.backup`.