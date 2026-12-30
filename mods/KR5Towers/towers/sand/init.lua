local enabled=true
local M = {}
local root = "mods.KR5Towers.towers.sand."

function M.init()
  local installation=require("mods.KR5Towers.core.installation")
  enabled=not installation.can_check() or installation.available('sand')
  if not enabled then return end
	require("mods.KR5Towers.core.roster").install()
end

function M.entities_loaded(db)
  if not enabled then return end
	require(root.."templates").register(db,require(root.."scripts"))
	local upgrades = package.loaded.upgrades
	if type(upgrades)=="table" and upgrades.list then
		require(root.."upgrades").register(upgrades)
	end
	local sound = package.loaded.sound_db
	if type(sound)=="table" and sound.sources and sound.sounds and love and love.audio then
		require(root.."assets").load_voices(db)
	end
end

function M.game_start(store)
  if not enabled then return end
	local upgrades=package.loaded.upgrades
	if type(upgrades)=="table" and upgrades.list then require(root.."upgrades").register(upgrades) end
	require(root.."assets").load(require("entity_db"))
end

function M.game_end()
  if not enabled then return end
	require(root.."assets").release()
end

return M
