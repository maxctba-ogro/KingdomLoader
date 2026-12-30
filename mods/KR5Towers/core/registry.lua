local registry = {}

function registry.new(names, additional)
	local entries = {}
	for _,name in ipairs(names) do
		local entry = require("mods.KR5Towers.towers." .. name .. ".init")
		entries[#entries+1] = entry
	end
	if additional then entries[#entries+1] = additional end
	local hooks = {}
	for _,event in ipairs({"init","entities_loaded","game_start","game_end","draw"}) do
		local callback = event
		hooks[callback] = function(_, ...)
			for _,entry in ipairs(entries) do
				if entry[callback] then entry[callback](...) end
			end
		end
	end
	return hooks
end

return registry

