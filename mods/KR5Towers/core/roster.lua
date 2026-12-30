local M = {}
local function create(ray)
	local M={}
	local id = ray and "ray_kr5" or "sand_kr5"
	local base=ray and "wizard" or "archers"
	local art=ray and "kr5_ray_" or "kr5_sand_"
	local first,second=ray and "chain" or "gold",ray and "sheep" or "blade"
	local key = "tower_" .. id
	local locale = require("mods.KR5Towers.towers."..(ray and "ray" or "sand")..".localization")
	local text, strings = locale.text, locale.strings
	local balance = require("mods.KR5Towers.towers.sand.balance")

	local function add_to_list(order, data)
		if not order or not data then return end
		data[id] = data[id] or {icon_idx = data[base].icon_idx}
		for _, name in ipairs(order) do if name == id then return end end
		table.insert(order, id)
	end

	local function register_room()
		local map = require("data.map_data")
		for _, mode in ipairs({"free", "iap"}) do
			add_to_list(map["tower_order_" .. mode], map["tower_data_" .. mode])
		end
		local screen = package.loaded.screen_map
		if type(screen) == "table" and not require("features").demo then
			add_to_list(screen.tower_order, screen.tower_data)
		end
		local upgrades = table.deepclone(map.data_upgrades.tower_archers)
		for name, slot in pairs(map.tower_info_panel_upgrade_show) do
			local entry=upgrades[name]
			entry.enc_icon=slot
			if slot<=2 then
				local prefix=key:upper().."_4_" .. name:upper()
				entry.title_key,entry.description_key=prefix.."_NAME",prefix.."_DESCRIPTION"
				entry.img=art.."room_"..(slot==1 and first or second)
			else
				-- Omit unused upgrades so the encyclopedia also hides their slots.
				-- Filled with localized read-only entries below.
			end
		end
		upgrades.origin.img = "icon_room_tower_"..id
		require("mods.KR5Towers.core.room").decorate(upgrades,map.tower_info_panel_upgrade_show,key:upper().."_4","icon_room_tower_"..id,2)
		map.data_upgrades[key] = upgrades
		local i18n = require("i18n")
		for locale, messages in pairs(i18n.msgs) do strings(messages, locale) end
		local load_locale = i18n.load_locale
		function i18n.load_locale(locale)
			load_locale(locale)
			strings(i18n.msgs[locale], locale)
		end
	end

	local function register_slot(slot)
		slot.towers.status[id] = slot.towers.status[id] or {xp = 0}
		if slot.upgrades_trees then slot.upgrades_trees[key] = slot.upgrades_trees[key] or {} end
	end

	local function menu(data)
		if data[id] then return data end
		local title = locale.title_for(require("i18n").current_locale)
		local description, skills = text(require("i18n").current_locale)
		local holders = data.holder[1]
		local build
		for _, item in ipairs(holders) do
			if item.type == "archers" then build = table.deepclone(item) break end
		end
		assert(build, "KR5Towers requires the KR6 archers build button")
		build.type, build.action_arg = id, "tower_build_" .. id
		build.image, build.preview = art.."build", id
		build.tt_title, build.tt_desc = title, description
		local levels = table.deepclone(data.archers)
		for level, buttons in ipairs(levels) do
			local keep = {}
			for _, item in ipairs(buttons) do
				if item.action == "tw_upgrade" then
					item.action_arg = key .. "_lvl" .. (level + 1)
					item.tt_title, item.tt_desc = title .. " " .. (level + 1), description
				elseif item.action == "upgrade_power" then
					local skill = skills[item.action_arg]
					if skill and skill[3] then
						item.image = item.action_arg == "skill_a" and art..first or art..second
						item.place = item.action_arg == "skill_a" and 6 or 7
						item.action_arg, item.shared_places = skill[3], nil
						item.sounds, item.tt_phrase = nil, ""
						if item.action_arg=="sheep" then item.tt_list={item.tt_list[1]} end
						for rank, tip in ipairs(item.tt_list) do
							tip.tt_title, tip.tt_desc = skill[1], skill[2]
							if ray then
								tip.tt_desc=skill[4] and string.format(skill[4],rank*25) or skill[2]
							elseif item.action_arg == "skill_big_blade" then
								local stats = balance.blade
								tip.tt_desc = string.format(skill[4], stats.duration[rank], stats.damage_min[rank], stats.damage_max[rank])
							else
								tip.tt_desc = string.format(skill[4], balance.gold.damage[rank], balance.gold.reward[rank])
							end
						end
					else
						item = nil
					end
				end
				if item then table.insert(keep, item) end
			end
			levels[level] = keep
		end
		data[id] = levels
		table.insert(holders, build)
		return data
	end

	-- game_gui clears package.loaded before each battle. Keep the original
	-- module loader so the localized menu is rebuilt on every require.
	local function install_menu()
		local name = "data.tower_menus_data"
		for _, search in ipairs(package.searchers or package.loaders) do
			local loader, path = search(name)
			if type(loader) == "function" then
				package.preload[name] = function()
					return menu(loader(name, path))
				end
				if package.loaded[name] then menu(package.loaded[name]) end
				return
			end
		end
		error("KR6 tower menu module unavailable")
	end

	local function register_art()
		local images = require("klove.image_db")
		local ui=require("mods.KR5Towers.core.interface")
		if ray then ui.install_ray(images) else ui.install(images) end
		-- The build animation and fallback art use the native resource group.
		-- Balance each redirected load with its matching unload.
		local director = require("director")
		for _, method in ipairs({"load_texture_groups", "unload_texture_groups", "load_sound_groups"}) do
			local previous = director[method]
			director[method] = function(self, groups, ...)
				local mapped
				for i, group in ipairs(groups or {}) do
					if group == "go_towers_" .. id or group == key then
						mapped = mapped or table.deepclone(groups)
						mapped[i] = group == key and "tower_"..base or "go_towers_"..base
					end
				end
				return previous(self, mapped or groups, ...)
			end
		end
	end

	function M.install()
		if M.installed then return end
		install_menu()
		register_room()
		local order = require("game_settings").tower_order
		-- Some development builds already list the four templates separately.
		-- A regular KR6 entry expands to all four levels in the encyclopedia.
		for i=#order,1,-1 do
			if order[i].name and order[i].name:match("^"..key.."_lvl[1-4]$") then
				table.remove(order,i)
			end
		end
		local index
		for i,item in ipairs(order) do
			if item.name==key then index=false break end
			if not index and item.empty then index=i end
		end
		if index~=false then
			order[index or (#order+1)]={name=key,always_shown=true}
		end
		register_slot(require("data.slot_template"))
		if DEBUG then register_slot(require("data.slot_template_debug")) end
		register_art()
		M.installed = true
	end

	return M.install
end
M.install=create(false)
M.install_ray=create(true)
return M




