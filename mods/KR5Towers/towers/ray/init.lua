local enabled=true
local M={}
local root="mods.KR5Towers.towers.ray."
function M.init()
  local installation=require("mods.KR5Towers.core.installation")
  enabled=not installation.can_check() or installation.available('ray')
  if not enabled then return end
	require("mods.KR5Towers.core.roster").install_ray()
end
function M.entities_loaded(db)
  if not enabled then return end
	if not db.entities.tower_wizard_lvl4 or db.entities.tower_ray_kr5_lvl1 then return end
	require(root.."templates").register(db,require(root.."scripts"))
	require(root.."assets").load(db,true)
end
function M.game_start(store)
  if not enabled then return end
	M.store=store
	require(root.."assets").load(require("entity_db"))
end
function M.game_end()
  if not enabled then return end
	M.store=nil
	require(root.."assets").release()
end
function M.draw()
  if not enabled then return end
	if M.store then require(root.."effects").draw(M.store) end
end
return M

