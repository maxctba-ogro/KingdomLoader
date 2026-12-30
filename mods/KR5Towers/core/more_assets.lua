local M = {}
local active = {}
local function path(id)
  return "mods/KR5Towers/towers/" .. id .. "/"
end
local function exists(file)
  local fs = love and love.filesystem
  return fs and ((fs.getInfo and fs.getInfo(file, "file")) or (fs.isFile and fs.isFile(file)))
end
function M.available(id)
  return require("mods.KR5Towers.core.installation").available(id)
end
local function animations(id)
  local A = require("klove.animation_db")
  local groups = {require("mods.KR5Towers.towers." .. id .. ".animations")}
  if id == "paladin_covenant" then
    groups[#groups+1] = require("mods.KR5Towers.towers." .. id .. ".animations_soldiers")
  end
  local loaded = {}
  local group = "kr5_more_" .. id
  local function add(key, animation)
    key = "kr5_" .. key
    animation.group = group
    if not animation.frames then A:expand_frames(animation) end
    loaded[key], A.db[key] = animation, animation
  end
  for _, definitions in ipairs(groups) do
    for key, animation in pairs(definitions) do
      if animation.layer_from and animation.layer_to and animation.layer_prefix then
        for i=animation.layer_from, animation.layer_to do
          local layer = {}
          for k,v in pairs(animation) do
            if k ~= "layer_from" and k ~= "layer_to" and k ~= "layer_prefix" then layer[k]=v end
          end
          layer.prefix = string.format(animation.layer_prefix, i)
          add((key:gsub("layerX", "layer" .. i)), layer)
        end
      else
        add(key, animation)
      end
    end
  end
  require("mods.KR5Towers.core.more_soldiers").aliases(id, loaded, add)
  if KR_NATIVE then require("krn").ani_db_load(loaded) end
  return loaded, group
end
local function images(id, db)
  local I = require("klove.image_db")
  local formats = love.graphics and (love.graphics.getCompressedImageFormats or love.graphics.getImageFormats)
  local supported = formats and formats() or {}
  local name = "go_towers_" .. id
  local function load(folder, ext, height)
    local dir = path(id) .. "images/" .. folder
    if not exists(dir .. "/" .. name .. ".lua") or not exists(dir .. "/" .. name .. "-1." .. ext) then return nil end
    local scale = (REF_H or 768) / height
    if not I.atlas_uses[string.format("%s-%.6f", name, scale)] then I:load_atlas(scale, dir, name) end
    return I.db_images[name .. "-1"] and scale or nil
  end
  local scale
  if supported.DXT5 or supported.dxt5 then
    local ok, result = pcall(load, "hd", "dds", 1536)
    if ok then scale=result end
  end
  scale = scale or load("sd", "png", 768)
  if not scale then return end
  local state = active[id] or {}
  active[id] = state
  state.scale = scale
  if not state.animations then state.animations, state.group = animations(id) end
  local profile = require("mods.KR5Towers.core.profiles")[id]
  local build=db.entities["tower_build_" .. id .. "_kr5"]
  if build and build.render and (profile.build or profile.preview) then
    local sprite=db:clone_c("sprite")
    sprite.name,sprite.animated=profile.build or profile.preview,false
    sprite.offset=build.render.sprites[2] and build.render.sprites[2].offset or {x=0,y=12}
    build.render.sprites[2]=sprite
  end
  for _, holder in pairs(db.entities) do
    local ids=holder.tower_holder and holder.tower_holder.preview_ids
    local sprites=holder.render and holder.render.sprites
    if ids and ids[id .. "_kr5"] and sprites and profile.preview then
      local s=sprites[ids[id .. "_kr5"]]
      if s then s.name,s.prefix,s.animated=profile.preview,nil,false end
    end
  end
  for level=1,4 do
    local tower = db.entities["tower_" .. id .. "_kr5_lvl" .. level]
    if tower then
      local sprites = {tower.render.sprites[1]}
      for _, spec in ipairs(profile.sprites[level]) do
        local sprite = db:clone_c("sprite")
        sprite.offset = {x=spec.x or 0,y=spec.y or 0}
        sprite.sort_y_offset = spec.sort_y_offset
        sprite.loop, sprite.fps = spec.loop ~= false, spec.fps or sprite.fps
        sprite.hidden = spec.hidden or false
        if spec.prefix then
          sprite.prefix, sprite.name, sprite.animated = "kr5_" .. spec.prefix, spec.name, true
          sprite.angles = spec.angles
        else
          sprite.name, sprite.animated = spec.name, false
        end
        if spec.group then sprite.group=spec.group end
        sprites[#sprites+1] = sprite
      end
      if id=="ghost" then
        local spawn=db:clone_c("sprite")
        spawn.prefix,spawn.name,spawn.animated,spawn.loop,spawn.hidden="kr5_ghost_tower_lvl"..level.."_tower_spawn_fx","idle",true,false,true
        spawn.offset={x=level==1 and 2 or 0,y=({15,19,20,18})[level]}
        sprites[#sprites+1]=spawn
      end
      if id=="necromancer" then
        local scale=level==4 and 0.9 or 1.1
        for i=2,#sprites do
          sprites[i].scale={x=scale,y=scale}
          sprites[i].sort_y_offset=10
        end
        sprites[3].anchor={x=0.5,y=0.5175}
        local fx=db:clone_c("sprite")
        fx.prefix,fx.name,fx.animated,fx.loop="kr5_necromancer_tower_lvl4_tower","FX_tower_FX_attack",true,true
        fx.scale,fx.sort_y_offset,fx.hidden={x=0.9,y=0.9},10,level~=4
        sprites[#sprites+1]=fx
      end
      if id=="sparking_geode" then
        local scale=({0.8,0.9,1,1})[level]
        sprites[2].scale,sprites[3].scale={x=scale,y=scale},{x=scale,y=scale}
        sprites[3].name="on_loop"
        sprites[4].hidden=level>1
        local fx=db:clone_c("sprite")
        fx.prefix,fx.name,fx.animated,fx.hidden="kr5_sparking_geode_tower_attack_fx","attack_in",true,true
        local fs=({0.92,1.05,1,1})[level]
        fx.offset,fx.scale={x=0,y=({24,15,10,10})[level]},{x=fs,y=fs}
        sprites[#sprites+1]=fx
      end
      if id=="elven_stargazers" then
        local scales={1.1,1.1,1.05,1}
        for i=2,#sprites do sprites[i].scale={x=scales[level],y=scales[level]} end
        local moon=db:clone_c("sprite")
        moon.prefix=level==4 and "kr5_elven_stargazers_tower_ray_start_lvl4" or "kr5_elven_stargazers_tower_ray_start_lvl3_lvl2_lvl1"
        moon.name,moon.animated,moon.hidden,moon.z="start",true,true,Z_BULLETS+1
        local origins={{3.3,71.5},{3.63,80.3},{3.465,86.1},{3,85.7}}
        local origin=origins[level]
        moon.offset={x=origin[1],y=origin[2]}
        moon.scale={x=scales[level],y=scales[level]}
        sprites[#sprites+1]=moon
        tower.kr5_stargazer_moon=#sprites
        tower.kr5_stargazer_origin={x=origin[1],y=origin[2]}
      end
      if id=="elven_stargazers" and level==4 then
        local fx=db:clone_c("sprite")
        fx.prefix,fx.name,fx.animated,fx.hidden="kr5_elven_stargazers_tower_event_horizon_tower_fx","idle",true,true
        fx.offset={x=3,y=85.7}
        sprites[#sprites+1]=fx
        tower.kr5_stargazer_fx=#sprites
      end
      if id=="flamespitter" and level==4 then
        local fire=db:clone_c("sprite")
        fire.prefix,fire.name,fire.animated,fire.hidden="kr5_dwarven_flamespitter_tower_lvl4_stove_fire_fx","blazing_trail",true,true
        fire.offset={x=0,y=15}
        sprites[#sprites+1]=fire
        tower.kr5_flame_fire_sprite=#sprites
      end
      if id=="hermit_toad" and level==4 then
        local action=table.deepclone(sprites[3])
        action.hidden=true
        sprites[#sprites+1]=action
        tower.kr5_hermit_action_sprite=#sprites
      end
      tower.render.sprites, tower.kr5_more_art = sprites, true
    end
  end
end
local function audio(id, db, voices)
  local S = package.loaded.sound_db
  if not S or not S.sources or not S.sounds or not love or not love.audio then return end
  local events = require("mods.KR5Towers.towers." .. id .. ".events")
  local state = active[id] or {}
  active[id] = state
  state.audio = state.audio or {}
  local ids = {}
  for event, options in pairs(events) do
    if not voices or event:find("TauntSelect", 1, true) then
      local files = {}
      for _, filename in ipairs(options.files or {}) do
        local file = path(id) .. "sounds/" .. filename
        if exists(file) then
          if not S.sources[file] then
            S.sources[file] = {love.audio.newSource(file, "static")}
            S.source_uses[file] = 1
          end
          files[#files+1] = file
        end
      end
      if #files > 0 then
        local key = "KR5More" .. event
        local opts = {}
        for k,v in pairs(options) do opts[k]=v end
        opts.files, opts.mode = files, opts.mode or "random"
        S.sounds[key], S.sound_extras[key] = opts, S.sound_extras[key] or {}
        ids[event], state.audio[key] = key, files
      end
    end
  end
  local prefix = "Tower" .. id:gsub("_(%w)", function(c) return c:upper() end):gsub("^%l", string.upper)
  for level=1,4 do
    local tower = db.entities["tower_" .. id .. "_kr5_lvl" .. level]
    if tower then
      tower.sound_events.room_select = ids[prefix .. "TauntSelect"] or tower.sound_events.room_select
      if not voices then
        tower.sound_events.insert = ids[prefix .. "Taunt"] or tower.sound_events.insert
        tower.kr5_more_sounds = ids[prefix .. "BasicAttack"] or ids[prefix .. "Attack"]
        if id=="paladin_covenant" then
          tower.sound_events.change_rally_point=ids[prefix.."Taunt"]
          tower.kr5_paladin_sounds={heal=ids[prefix.."HealingPrayer"],lead=ids[prefix.."LeadByExample"],lead_taunt=ids[prefix.."SkillATaunt"]}
          local soldier=db.entities["soldier_paladin_covenant_kr5_lvl"..level]
          if soldier then soldier.sound_events.death=ids[prefix.."UnitDeath"] end
        end
        if id=="arcane_wizard" then tower.kr5_arcane_sounds={disintegrate=ids[prefix.."Disintegrate"],empowerment=ids[prefix.."Empowerment"]} end
        if id=="royal_archers" then tower.kr5_royal_sounds={pierce_shot=ids[prefix.."ArmorPiercerShot"],pierce_hit=ids[prefix.."ArmorPiercerHit"],
          hunter_takeoff=ids[prefix.."RapaciousHunterTakeOff"],hunter_descend=ids[prefix.."RapaciousHunterDescend"],hunter_hit=ids[prefix.."RapaciousHunterHit"]} end
        if id=="ballista" then tower.kr5_ballista_sounds={basic=ids[prefix.."BasicAttack"],final=ids[prefix.."FinalNail"],bomb=ids[prefix.."ScrapBombCast"],impact=ids[prefix.."ScrapBombExplosion"]} end
        if id=="tricannon" then
          tower.kr5_tricannon_sounds={basic=ids[prefix.."BasicAttackFire"],impact=ids[prefix.."BasicAttackImpact"],heat=ids[prefix.."Overheat"],
            bomb1=ids[prefix.."BombardmentLvl1"],bomb2=ids[prefix.."BombardmentLvl2"],bomb3=ids[prefix.."BombardmentLvl3"]}
        end
        if id=="dragons" then tower.kr5_dragon_sounds={screech=ids[prefix.."Screech"],spit_out=ids[prefix.."SpitOut"],spit_impact=ids[prefix.."SpitImpact"]} end
      end
    end
  end
end
function M.load(id, db, voices)
  if not voices then images(id, db) end
  audio(id, db, voices)
end
function M.release(id)
  local state = active[id]
  if not state then return end
  if state.scale then require("klove.image_db"):unload_atlas("go_towers_" .. id, state.scale) end
  if state.animations then
    require("mods.KR5Towers.core.assets").release_animations(require("klove.animation_db"), state.animations, state.group)
  end
  local S = package.loaded.sound_db
  local voices={}
  if S and state.audio then
    for key, files in pairs(state.audio) do
      if key:find("TauntSelect",1,true) then
        voices[key]=files
      else
        for _, file in ipairs(files) do
          for _, source in pairs(S.sources[file] or {}) do source:stop() end
          S.sources[file], S.source_uses[file] = nil, nil
        end
        S.sounds[key], S.sound_extras[key] = nil, nil
      end
    end
  end
  active[id] = next(voices) and {audio=voices} or nil
end
return M
