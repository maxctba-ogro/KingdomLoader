# Kingdom Loader

Kingdom Loader loads Lua mods automatically when you start **Kingdom Rush 6: Genesis**. The two included mods work independently, so you can enable either one or both.

**Compatibility** · Windows PC (Steam), game version **3.00.018**. Other versions may change the game files or interfaces the mods rely on.

| Included mod | What changes |
| --- | --- |
| [EHcamp](#ehcamp) | Equip up to 3 heroes in Campaign and 6 in Hero Party. |
| [Hero Damage Overlay](#hero-damage-overlay) | See damage and hit counts by hero and ability during battle. |

## Download and install

1. Open [Releases](https://github.com/maxctba-ogro/KingdomLoader/releases). For v0.1.0, download **KingdomLoader-v0.1.0.zip** under **Assets**. The automatic source archives include extra project files.
2. Close the game. Press **Win + R**, enter `%APPDATA%\kingdom_rush_genesis` and press **Enter**.
3. **Back up the entire folder** somewhere else before installing. It contains your settings and saved games. EHcamp writes team changes to your save.
4. Extract the ZIP directly into that folder. Check that these files sit alongside your existing `settings.lua`.

```text
kingdom_rush_genesis/
├── settings.lua
├── KingdomLoader.lua
├── KingdomLoaderConfig.lua
├── LICENSE
└── mods/
    ├── EHcamp.lua
    └── hero_damage_overlay.lua
```

5. Open `settings.lua` in a text editor. Inside the `obj1` table, replace the existing `custom_script` entry or add it if missing. Keep exactly one entry. If another script was configured, save its previous value for uninstallation.

   ```lua
   ["custom_script"] = "KingdomLoader";
   ```

6. Save the file and launch the game. With both mods enabled, you should see a third slot in the Hero Room and a damage panel during battle.

## Enable or disable mods

Close the game and edit `KingdomLoaderConfig.lua`. Set each mod's `enabled` flag to `true` or `false`, then save and restart. Both mods ship enabled. This example keeps only EHcamp active.

```lua
return {
    { name = "EHcamp", enabled = true },
    { name = "hero_damage_overlay", enabled = false },
}
```

Before disabling EHcamp, [remove extra heroes](#uninstall) if you want to restore the original team sizes. Disabling a mod leaves saved team changes in place.

## EHcamp

- **Campaign** adds a third slot to the Hero Room. The original limit is two heroes.
- **Hero Party** expands the team from four to six. Extra heroes can fill the new slots automatically as you unlock them.

Use the small removal button on an extra slot to unequip a hero. **The change saves immediately without confirmation.** Removing hero 5 from a full party moves hero 6 into slot 5. The party stays at five until you equip another hero.

<img width="1920" height="1080" alt="Hero Room with three campaign slots" src="https://github.com/user-attachments/assets/17f3a54f-94f7-4308-b65b-85afaaaf5a5b" />

<img width="1920" height="1080" alt="Hero Party with six equipped slots" src="https://github.com/user-attachments/assets/97977ce0-6a4b-404c-90b3-2e2b2b11c6ee" />

## Hero Damage Overlay

The panel shows total damage, hit counts and each attack's share of all recorded hero damage. Expand your view by dragging the bottom-right corner, or move the panel by dragging its header.

| Action | Control |
| --- | --- |
| Show or hide the panel | **H** or middle mouse button |
| Reset counters for the current unfinished battle | **R** while viewing Live |
| Browse the current battle and the two previous runs | Click the **←** and **→** buttons in the header |

Damage tracking continues while the panel is hidden. The history shows the level and outcome of each run, including interrupted battles. Closing the game clears the history.

<img width="2559" height="1440" alt="Damage panel showing hits and damage by hero and ability" src="https://github.com/user-attachments/assets/366011b6-fdb2-4473-a316-7845bd31066c" />

## Uninstall

1. While EHcamp is still enabled, open each affected save. In the Hero Room, remove hero 3. In Hero Party, remove hero 6 and then hero 5 if equipped. Skip this step if you never used the extra slots.
2. Close the game.
3. In `settings.lua`, restore the previous `custom_script` value. If there was no entry before installation, remove it.
4. Remove `KingdomLoader.lua`, `KingdomLoaderConfig.lua`, `mods/EHcamp.lua` and `mods/hero_damage_overlay.lua`. Keep any unrelated files in the folder.

## Troubleshooting

- **Neither mod loads.** Check for a nested folder after extraction. Both loader files must be next to `settings.lua`. Verify the single `custom_script` entry and the flags in `KingdomLoaderConfig.lua`.
- **The panel says “Waiting for damage...”** The counters start when a hero deals damage. Press **H** if the panel is hidden.
- **Damage appears under “Other damage” or the wrong hero.** Some effects omit their source. The overlay uses available game data to estimate attribution.

[Report an issue](https://github.com/maxctba-ogro/KingdomLoader/issues/new) with your game version, loader version, enabled mods and steps to reproduce the problem. For damage reports, include the level, heroes and ability involved.

## Add a custom mod

Create `mods/example.lua` with a Lua table that implements the callbacks you need. This example counts battle starts during the current session.

```lua
local M = { battles = 0 }

function M:game_start(store)
    self.battles = self.battles + 1
end

return M
```

Add `{ name = "example", enabled = true },` inside the list in `KingdomLoaderConfig.lua`. Restart the game. The loader calls mods in configuration order. Available callbacks are `init`, `game_start`, `update`, `draw`, `keypressed`, `mousepressed` and `gamepadpressed`.

## License

The original code in Kingdom Loader, EHcamp and Hero Damage Overlay is available under the [MIT License](LICENSE). You may use, modify and redistribute it, including commercially. Keep the copyright and permission notices in all copies or substantial portions of the software.

The license does not cover Kingdom Rush 6: Genesis, its assets or third-party code. Those rights remain with their respective owners.

Kingdom Loader is an independent community project. It is not affiliated with or endorsed by Ironhide Game Studio.
