-- Load the local UI atlas on first use, including before a battle starts.
local M = {}
local function create(ray)
	local references = {
		tower_portraits_big_sand_kr5 = "tower_portraits_big_archers",
		tower_portraits_small_sand_kr5 = "tower_portraits_small_archers",
		icon_room_tower_sand_kr5 = "icon_room_tower_archers",
		icon_room_sand_kr5 = "icon_room_archers",
		kr5_sand_room_gold = "tower_archers_special_icon_03",
		kr5_sand_room_blade = "tower_archers_special_icon_02",
		kr5_sand_info = "gui_bottom_info_image_towers_0003",
	}
	for _, suffix in ipairs({"", "_disabled", "_turn_off", "_disabled_turn_off"}) do
		references["kr5_sand_build" .. suffix] = "quickmenu_main_icon_archers" .. suffix
		references["kr5_sand_gold" .. suffix] = "quickmenu_special_icons_archers_0001" .. suffix
		references["kr5_sand_blade" .. suffix] = "quickmenu_special_icons_archers_0002" .. suffix
	end

	local aliases={icon_room_tower_sand_kr5="tower_portraits_small_sand_kr5"}
	for n=1,2 do
		local key="kr5_sand_passive_"..n
		references[key]="tower_archers_special_icon_03"
		aliases[key]="tower_portraits_small_sand_kr5"
	end
	for level=1,4 do
		local thumb="encyclopedia_towers_thumb_"..(9400+level)
		local photo="polaroids_towers_"..(9400+level)
		aliases[thumb],aliases[photo]="tower_portraits_small_sand_kr5","tower_portraits_big_sand_kr5"
		references[thumb]=string.format("encyclopedia_towers_thumb_%04d",level)
		references[photo]=string.format("polaroids_towers_%04d",level)
		local skill=string.format("room_encyclopedia_image_skill_sand_kr5_%04d",level)
		aliases[skill]=({"kr5_sand_room_gold","kr5_sand_room_blade","kr5_sand_passive_1","kr5_sand_passive_2"})[level]
		references[skill]=string.format("room_encyclopedia_image_skill_archers_%04d",level)
	end

	if ray then
		local function adapt(s)
			return (s:gsub("sand","ray"):gsub("gold","chain"):gsub("blade","sheep"):gsub("_940","_950"))
		end
		local refs,links={},{}
		for k,v in pairs(references) do refs[adapt(k)]=v end
		for k,v in pairs(aliases) do links[adapt(k)]=adapt(v) end
		references,aliases=refs,links
	end
	local function load(images)
		local formatsForDevice = love.graphics and (love.graphics.getCompressedImageFormats or love.graphics.getImageFormats)
		local formats = formatsForDevice and formatsForDevice()
		local hd = formats and (formats.DXT5 or formats.dxt5)
		local root = ray and "mods/KR5Towers/towers/ray/images/" or "mods/KR5Towers/towers/sand/images/"
		local atlas = ray and "kr5_ray_ui" or "kr5_sand_ui"
		local function attempt(folder, height)
			local scale = (REF_H or 768) / height
			images:load_atlas(scale, root .. folder, atlas)
			local page = images.db_images[atlas.."-1"]
			return page and page[1]
		end
		if hd then
			local ok, page = pcall(attempt, "hd", 1536)
			if ok and page then return end
		end
		assert(attempt("sd", 768), "KR5 interface atlas missing")
	end

	-- Match the reference widget's logical size without stretching the artwork.
	local function fit(source, target)
		if not target or not target.size then return source end
		local w, h = source.size[1], source.size[2]
		local factor = math.min(target.size[1] / w, target.size[2] / h)
		local dx, dy = (target.size[1] / factor - w) / 2, (target.size[2] / factor - h) / 2
		local frame = {}
		for k,v in pairs(source) do frame[k] = v end
		frame.size = {w + 2*dx, h + 2*dy}
		local t = source.trim
		frame.trim = {t[1]+dx,t[2]+dy,t[3]+dx,t[4]+dy}
		frame.ref_scale = (target.ref_scale or 1) * factor
		return frame
	end

	return function(images)
		local original, failed = images.s, false
		function images:s(name, ...)
			local reference = references[name]
			if not reference then return original(self, name, ...) end
			name = aliases[name] or name
			local passive=name:match("_passive_%d+$")
			name = aliases[name] or name
			if not failed and not self.db_atlas[name] and self.load_atlas then
				local ok, err = pcall(load, self)
				if not ok then
					failed = true
					require("klua.log"):new("KR5Towers").error("%s", tostring(err))
				end
			end
			local frame = self.db_atlas[name]
			if failed or not frame then return original(self, reference, ...) end
			if passive then return require("mods.KR5Towers.core.room").center_passive(frame,self.db_atlas[reference]) end
			return fit(frame, self.db_atlas[reference])
		end
	end
end
M.install=create(false)
M.install_ray=create(true)
return M




