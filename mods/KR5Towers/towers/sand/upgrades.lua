local M = {}

-- Join only the shared archer patches. Never inherit individual Archer
-- Garrison skills or change their template data.
function M.register(upgrades)
	for _,upgrade in pairs(upgrades.list) do
		if upgrade.class=="archers" and upgrade.id~="ulti" and type(upgrade.patches)=="table" then
			for _,patch in ipairs(upgrade.patches) do
				local list=patch.templates
				local extra,seen={},{}
				for _,name in ipairs(list or {}) do
					seen[name]=true
					local base,level=name:match("^(%a+)_archers_lvl([1-4])$")
					if base=="tower" or base=="bullet" then
						local prefix=base=="tower" and "tower_" or "bullet_tower_"
						table.insert(extra,prefix.."sand_kr5_lvl"..level)
					end
				end
				for _,name in ipairs(extra) do
					if not seen[name] then table.insert(list,name) end
				end
			end
		end
	end
end

function M.disabled(store,enemy)
	local blockers=enemy.enemy and enemy.enemy.blockers
	if blockers and #blockers>0 then return true end
	for _,e in pairs(store.entities) do
		if e.modifier and e.modifier.target_id==enemy.id and e.modifier.type==MOD_TYPE_STUN then return true end
	end
	return false
end

return M
