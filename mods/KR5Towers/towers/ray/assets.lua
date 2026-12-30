local M={}
local events=require("mods.KR5Towers.towers.ray.events")
local owned={}
local function register(S,event,options)
	local files={}
	for _,name in ipairs(options.files) do
		local path="mods/KR5Towers/towers/ray/sounds/"..name
		local fs=love.filesystem
		if (fs.getInfo and fs.getInfo(path,"file")) or (not fs.getInfo and fs.isFile and fs.isFile(path)) then
			if not S.sources[path] then
				local ok,source=pcall(love.audio.newSource,path,"static")
				if ok then
					S.sources[path],S.source_uses[path]={source},1
					if not name:find("_select_",1,true) then owned[path]="KR5"..event end
				end
			end
			if S.sources[path] then files[#files+1]=path end
		end
	end
	if #files==0 then return end
	local id="KR5"..event
	local opts={}
	for k,v in pairs(options) do opts[k]=v end
	opts.files,opts.mode=files,opts.mode or "random"
	S.sounds[id],S.sound_extras[id]=opts,S.sound_extras[id] or {}
	return id
end
local scale,animations
local function images(db)
	if not db.entities.tower_ray_kr5_lvl4 or not love or not love.filesystem then return end
	local I=require("klove.image_db")
	local fs=love.filesystem
	local formats=love.graphics and (love.graphics.getCompressedImageFormats or love.graphics.getImageFormats)
	local supported=formats and formats() or {}
	local name="go_towers_ray"
	local function load(folder,ext,height)
		local path="mods/KR5Towers/towers/ray/images/"..folder
		local check=fs.getInfo or fs.isFile
		if not check or not check(path.."/"..name.."-1."..ext) then return false end
		local factor=(REF_H or 768)/height
		if not I.atlas_uses[string.format("%s-%.6f",name,factor)] then
			I:load_atlas(factor,path,name)
			scale=factor
		end
		return I.db_atlas.channeler_tower_lvl1_tower~=nil
	end
	local ok,loaded=false,false
	if supported.DXT5 or supported.dxt5 then ok,loaded=pcall(load,"hd","dds",1536) end
	if not (ok and loaded) and not load("sd","png",768) then return end
	local A=require("klove.animation_db")
	animations=require("mods.KR5Towers.towers.ray.animations")
	A.db=A.db or {}
	for key,anim in pairs(animations) do
		anim.group="kr5_ray"
		if not anim.frames then A:expand_frames(anim) end
		A.db[key]=anim
	end
	if KR_NATIVE then require("krn").ani_db_load(animations) end
	require("mods.KR5Towers.towers.ray.visuals").install(db)
end
function M.load(db,voices_only)
	if not voices_only then
		local ok,err=pcall(images,db)
		if not ok then require('klua.log'):new('KR5Towers').error('%s',tostring(err)) end
	end
	local S=package.loaded.sound_db
	if not db.entities.tower_ray_kr5_lvl4 or not love or not love.audio or not love.filesystem
		or not S or not S.sources or not S.source_uses or not S.sounds or not S.sound_extras then return end
	local ids={}
	for event,options in pairs(events) do
		if not voices_only or event=="TowerRayTauntSelect" then ids[event]=register(S,event,options) end
	end
	for i=1,4 do
		local t=db.entities["tower_ray_kr5_lvl"..i]
		t.sound_events.room_select=ids.TowerRayTauntSelect or t.sound_events.room_select
		if not voices_only then
			t.sound_events.insert=ids.TowerRayTaunt or t.sound_events.insert
			t.ray_sounds=ids
			if i==4 then
				t.powers.chain.sound=ids.TowerRaySkillATaunt
				t.powers.sheep.sound=ids.TowerRaySkillBTaunt
			end
		end
	end
end
function M.release()
	if scale then
		require("klove.image_db"):unload_atlas("go_towers_ray",scale)
		scale=nil
	end
	if animations then
		require("mods.KR5Towers.core.assets").release_animations(require("klove.animation_db"),animations,"kr5_ray")
		animations=nil
	end
	if next(owned) then require("mods.KR5Towers.core.assets").release_audio(require("sound_db"),owned) end
end
return M

