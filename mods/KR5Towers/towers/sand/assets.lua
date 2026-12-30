local M = {}
local owned, active_scale, registered = {}, nil, false
local root = "mods/KR5Towers/towers/sand/"
local function exists(file)
	local fs = love.filesystem
	if fs.getInfo then return fs.getInfo(file, "file") end
	return fs.isFile(file)
end

local function atlas(I, folder, extension, height)
	local path = root .. "images/" .. folder
	local name = "go_towers_sand"
	if not exists(path .. "/" .. name .. ".lua") or not exists(path .. "/" .. name .. "-1." .. extension) then return false end
	local scale = (REF_H or 768) / height
	if not I.atlas_uses[string.format("%s-%.6f", name, scale)] then
		I:load_atlas(scale, path, name)
		active_scale = scale
	end
	return I.db_atlas.tower_sand_lvl1_tower ~= nil
end

local function sprite(db, prefix, x, y, animated)
	local s = db:clone_c("sprite")
	s.offset = {x=x, y=y}
	s.animated = animated
	if animated then
		s.prefix, s.name = prefix, "idle"
	else
		s.name = prefix
	end
	return s
end

local function images(db)
	local I = require("klove.image_db")
	local formatsForDevice = love.graphics and (love.graphics.getCompressedImageFormats or love.graphics.getImageFormats)
	local formats = formatsForDevice and formatsForDevice()
	local hd = formats and (formats.DXT5 or formats.dxt5)
	local ok, loaded
	if hd then ok, loaded = pcall(atlas, I, "hd", "dds", 1536) end
	if not (ok and loaded) and not atlas(I, "sd", "png", 768) then return end
	local build = db.entities.tower_build_sand_kr5
	if build.render and I.db_atlas.tower_sand_build then
		build.render.sprites[2] = sprite(db, "tower_sand_build", 0, 12, false)
	end
	local A = require("klove.animation_db")
	local animations = require("mods.KR5Towers.towers.sand.animations")
	A.db = A.db or {}
	for key, animation in pairs(animations) do
		animation.group = "kr5_sand"
		if not animation.frames then A:expand_frames(animation) end
		A.db[key] = animation
	end
	if KR_NATIVE then require("krn").ani_db_load(animations) end
	registered = true
	for level = 1, 4 do
		local suffix = "sand_kr5_lvl" .. level
		local prefix = "tower_sand_lvl" .. level
		local tower = db.entities["tower_" .. suffix]
		local height = ({48,53,56,61})[level]
		local sprites = {tower.render.sprites[1],
			sprite(db, prefix .. "_tower", 2, 14, level == 4),
			sprite(db, prefix .. "_sentinel", -7, height, true),
			sprite(db, prefix .. "_sentinel", 10, height - 5, true)}
		if level==4 then
			sprites[2].offset={x=1,y=13}
			sprites[3].offset.x=-9
		end
		for i=3,4 do
			sprites[i].angles={idle={"idle_back","idle"},shoot={"attack_back","attack"},skill1={"skill1"}}
			sprites[i].angles_flip_horizontal={true,false}
		end
		if I.db_atlas[prefix .. "_tower_front"] then
			sprites[5] = sprite(db, prefix .. "_tower_front", sprites[2].offset.x, sprites[2].offset.y, false)
		end
		tower.render.sprites, tower.sand_art = sprites, true
		local shot = db.entities["bullet_tower_" .. suffix]
		local projectile = level == 4 and prefix or "tower_sand_lvl1"
		shot.render.sprites = {sprite(db, projectile .. "_projectile", 0, 0, true)}
	end
end

local function sounds(db, voices_only)
	local S = require("sound_db")
	local ids = {}
	for event, options in pairs(require("mods.KR5Towers.towers.sand.events")) do
		local files = {}
		if not voices_only or event == "TowerSandTauntSelect" then
		for _, name in ipairs(options.files) do
			local file = root .. "sounds/" .. name
			if exists(file) then
				if not S.sources[file] then
					S.sources[file] = {love.audio.newSource(file, "static")}
					S.source_uses[file] = 1
					if not name:find("_select_",1,true) then owned[file] = "KR5" .. event end
				end
				table.insert(files, file)
			end
		end
		end
		if #files > 0 then
			local id = "KR5" .. event
			local opts = {}
			for k,v in pairs(options) do opts[k] = v end
			opts.files, opts.mode = files, opts.mode or "random"
			S.sounds[id], S.sound_extras[id] = opts, S.sound_extras[id] or {}
			ids[event] = id
		end
	end
	for level = 1, 4 do
		local suffix = "sand_kr5_lvl" .. level
		local tower = db.entities["tower_" .. suffix]
		local shot = db.entities["bullet_tower_" .. suffix]
		if not voices_only then tower.sound_events.insert = ids.TowerSandTaunt or tower.sound_events.insert end
		tower.sound_events.room_select = ids.TowerSandTauntSelect or tower.sound_events.room_select
		if not voices_only then
		if ids.TowerSandBasicAttackHit then shot.sound_events.insert = nil end
		shot.sand_hit_sound = ids.TowerSandBasicAttackHit
		tower.sand_gold_sound, tower.sand_blade_sound = ids.TowerSandSkillGoldCast, ids.TowerSandSkillBigBladeCast
		if level == 4 then
			tower.powers.skill_gold.sound = ids.TowerSandSkillATaunt
			tower.powers.skill_big_blade.sound = ids.TowerSandSkillBTaunt
		end
		end
	end
end

function M.load_voices(db)
	local ok,err=pcall(sounds,db,true)
	if not ok then require("klua.log"):new("KR5Towers").error("%s",tostring(err)) end
end

function M.release()
	local core = require("mods.KR5Towers.core.assets")
	if active_scale then
		require("klove.image_db"):unload_atlas("go_towers_sand",active_scale)
		active_scale = nil
	end
	core.release_audio(require("sound_db"),owned)
	if registered then
		core.release_animations(require("klove.animation_db"),require("mods.KR5Towers.towers.sand.animations"),"kr5_sand")
		registered=false
	end
end

function M.load(db)
	for _, load in ipairs({images, sounds}) do
		local ok, err = pcall(load, db)
		if not ok then require("klua.log"):new("KR5Towers").error("%s", tostring(err)) end
	end
end

return M


