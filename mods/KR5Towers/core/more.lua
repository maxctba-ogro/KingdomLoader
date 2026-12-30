local M = {}
local all = {
  "royal_archers","paladin_covenant","arcane_wizard","tricannon","ballista",
  "arborean_emissary","demon_pit","flamespitter","rocket_gunners","barrel",
  "dark_elf","dwarf","elven_stargazers","hermit_toad","sparking_geode",
  "necromancer","ghost","pandas","dragons"
}
local ids = {}
local assets=require("mods.KR5Towers.core.more_assets")
function M.init()
  ids={}
  for _,id in ipairs(all) do if assets.available(id) then ids[#ids+1]=id end end
  require("mods.KR5Towers.core.more_roster").install(ids,require("mods.KR5Towers.core.profiles"))
end
function M.entities_loaded(db)
  if #ids==0 then return end
  require("mods.KR5Towers.core.more_templates").register(db,ids,require("mods.KR5Towers.core.profiles"))
  local upgrades=package.loaded.upgrades
  if upgrades and upgrades.list then
    require("mods.KR5Towers.core.more_upgrades").register(upgrades,ids,require("mods.KR5Towers.core.profiles"))
  end
  for _,id in ipairs(ids) do assets.load(id,db,true) end
end
function M.game_start(store)
  local upgrades=package.loaded.upgrades
  if upgrades and upgrades.list then require("mods.KR5Towers.core.more_upgrades").register(upgrades,ids,require("mods.KR5Towers.core.profiles")) end
  local selected
  if store and store.loaded_towers then
    selected={}
    for _,tag in ipairs(store.loaded_towers) do selected[tag]=true end
  end
  for _,id in ipairs(ids) do
    if not selected or selected[id .. "_kr5"] then assets.load(id,require("entity_db"),false) end
  end
  if (not selected or selected.ghost_kr5) and game and game.game_gui then
    require("mods.KR5Towers.core.more_modes").install_gui(game.game_gui)
  end
end
function M.game_end()
  require("mods.KR5Towers.core.more_modes").uninstall_gui()
  for _,id in ipairs(ids) do assets.release(id) end
end
return M
