-- Twilight Longbows: target priority, persistent harassers and soul collection.
local M={}
local E,U=require("entity_db"),require("utils")
local art=require("mods.KR5Towers.core.more_combat_art")
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerDarkElf"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
M.sound=sound
function M.target(t,w,range,minimum,prediction)
  local e,list=U.find_foremost_enemy(w.entities,t.pos,minimum or 0,range or t.attacks.range,
    prediction or 75/30,F_RANGED,F_NIGHTMARE)
  local mode=t.tower_upgrade_persistent_data and t.tower_upgrade_persistent_data.current_mode
  if mode==1 then
    for _,v in ipairs(list or {}) do
      if v.health and (not e or v.health.hp_max>e.health.hp_max) then e=v end
    end
  end
  return e
end
local function facing(t,e)
  local p=e.__ffe_pos or e.pos
  local back=p.y>t.pos.y+20
  local flip=p.x<t.pos.x
  local prep=back and "shootbackstart" or "shootstart"
  local shot=back and "shootbackhigher" or p.y<t.pos.y-25 and "shootlower" or "shoothigher"
  local ending=back and "transitionback" or "transition"
  return prep,shot,ending,flip
end
local function mark(t,w,e)
  local old=t.kr5_dark_marker
  if not e or not t.tower_upgrade_persistent_data or t.tower_upgrade_persistent_data.current_mode~=1 then
    if old and not old.kr5_done then old.kr5_done=true;simulation:queue_remove_entity(old) end
    t.kr5_dark_marker=nil
    return
  end
  if old and not old.kr5_done then old.kr5_target=e.id;return end
  local c=E:create_entity("controller_kr5_dark_marker")
  c.kr5_owner,c.kr5_target,c.kr5_until=t.id,e.id,w.tick_ts+75/30
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  t.kr5_dark_marker=c
  simulation:queue_insert_entity(c)
end
function M.marker(c,w)
  while not c.kr5_done and w.tick_ts<c.kr5_until do
    local t,e=w.entities[c.kr5_owner],w.entities[c.kr5_target]
    if not t or not e or not e.health or e.health.dead or
       not t.tower_upgrade_persistent_data or t.tower_upgrade_persistent_data.current_mode~=1 then break end
    local off=e.unit and e.unit.mod_offset
    c.pos.x,c.pos.y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
    coroutine.yield()
  end
  c.kr5_done=true
  simulation:queue_remove_entity(c)
end
function M.animate(t,e,now,windup,w)
  local s=t.render.sprites[3]
  local prep,shot,ending,flip=facing(t,e)
  local begin_time=math.max(1/30,art.duration(s,prep.."_begin"))
  local prep_end=math.max(3/30,art.duration(s,prep.."_end"))
  local shot_time=math.max(windup+2/30,art.duration(s,shot))
  local end_time=math.max(0.15,art.duration(s,ending))
  t.kr5_poses={[3]={name=s.name,loop=s.loop,flip=s.flip_x}}
  t.kr5_dark_animation={phase="begin",at=now+begin_time,windup=windup,
    prep=prep,shot=shot,ending=ending,flip=flip,prep_end=prep_end,shot_time=shot_time,end_time=end_time}
  U.animation_start(t,prep.."_begin",flip,now,false,3,true)
  if w then mark(t,w,e) end
  return begin_time+prep_end+shot_time+end_time,begin_time+prep_end+windup
end
function M.pose_update(t,w)
  local a=t.kr5_dark_animation
  if not a then return end
  local now=w.tick_ts
  local attack=t.kr5_attack
  if not attack or t.tower.blocked then
    mark(t,w,nil)
    t.kr5_dark_animation=nil
    return
  end
  if a.phase=="begin" and now>=a.at then
    local e=M.target(t,w,nil,nil,18/30)
    if not e then
      U.animation_start(t,a.prep.."_loop",a.flip,now,true,3,true)
      a.phase,a.at="wait",now+1/30
    else
      attack.target=e.id
      a.prep,a.shot,a.ending,a.flip=facing(t,e)
      mark(t,w,e)
      U.animation_start(t,a.prep.."_end",a.flip,now,false,3,true)
      a.phase,a.at="prep_end",now+a.prep_end
      attack.release=now+a.prep_end+a.windup
      attack.finish=now+a.prep_end+a.shot_time+a.end_time
    end
  elseif a.phase=="wait" and now>=a.at then
    local e=M.target(t,w,nil,nil,18/30)
    if e then a.phase,a.at="begin",now else
      a.at=now+1/30
      attack.release,attack.finish=now+1,now+2
    end
  elseif a.phase=="prep_end" and now>=a.at then
    local e=M.target(t,w,nil,nil,15/30) or w.entities[attack.target]
    if e and e.health and not e.health.dead then
      attack.target=e.id
      a.prep,a.shot,a.ending,a.flip=facing(t,e)
      mark(t,w,e)
      U.animation_start(t,a.shot,a.flip,now,false,3,true)
      a.phase,a.at="shot",now+a.shot_time
      attack.release,attack.finish=now+a.windup,now+a.shot_time+a.end_time
    else
      attack.fired,attack.finish=true,now
      mark(t,w,nil)
      t.kr5_dark_animation=nil
    end
  elseif a.phase=="shot" then
    if now>=attack.release then mark(t,w,nil) end
    if now>=a.at then
      U.animation_start(t,a.ending,a.flip,now,false,3,true)
      a.phase="end"
    end
  end
end
local function sync(s,rank)
  if s.kr5_dark_rank==rank then return end
  s.kr5_dark_rank=rank
  s.health.hp_max=({60,90,120})[rank]
  s.health.hp=s.health.hp_max
  s.health.armor=0.25
  s.regen.health=({6,9,12})[rank]
  for _,a in ipairs(s.melee.attacks) do
    a.damage_min,a.damage_max=({12,16,22})[rank],({16,24,34})[rank]
  end
  s.dodge.chance=0.6
end
local function rally(t,s,i)
  local b=t.barrack
  local pos,center=U.rally_formation_position(i,b,2,math.pi*0.25)
  s.nav_rally.pos,s.nav_rally.center,s.nav_rally.new=pos,center,true
  s.dest_pos=center
end
function M.update(t,w)
  local b=t.barrack
  local p=t.powers and t.powers.skill_soldiers
  if not b or not p then return end
  local rank=p.level or 0
  t.tower.show_rally=rank>0
  if rank==0 or t.tower.blocked then return end
  b.rally_pos=b.rally_pos or {x=t.tower.default_rally_pos and t.tower.default_rally_pos.x or t.pos.x,
    y=t.tower.default_rally_pos and t.tower.default_rally_pos.y or t.pos.y}
  for i=1,2 do
    local s=b.soldiers[i]
    if s and not s.health.dead then
      sync(s,rank)
      if b.rally_new then rally(t,s,i) end
    end
  end
  b.rally_new=false
  local now=w.tick_ts
  local spawn=t.kr5_dark_spawn
  if spawn then
    if now<spawn.at then return end
    if not spawn.created then
      local i=spawn.slot
      local s=E:create_entity(b.soldier_type)
      sync(s,rank)
      s.soldier.tower_id,s.soldier.tower_soldier_idx=t.id,i
      s.source_id=t.id
      s.pos.x,s.pos.y=t.pos.x,t.pos.y+12
      rally(t,s,i)
      b.soldiers[i]=s
      simulation:queue_insert_entity(s)
      require("hump.signal").emit("tower-spawn",t,s)
      spawn.created=true
      spawn.at=now+1
      return
    end
    t.kr5_dark_spawn=nil
  end
  for i=1,2 do
    local s=b.soldiers[i]
    if not s or (s.health.dead and not w.entities[s.id]) then
      t.kr5_dark_spawn={slot=i,at=now+0.3}
      local fx=E:create_entity("controller_kr5_dark_door")
      fx.pos.x,fx.pos.y=t.pos.x,t.pos.y
      fx.kr5_until=now+1.6
      fx.render.sprites[1].ts=now
      simulation:queue_insert_entity(fx)
      sound("SupportBladesSpawn")
      return
    end
  end
end
function M.on_hit(t,w,e,d)
  local p=t and t.powers and t.powers.skill_buff
  if not p or p.level<=0 or not e.health or e.health.dead then return end
  if e.health.hp>U.predict_damage(e,d) then return end
  t.kr5_dark_marks=t.kr5_dark_marks or {}
  t.kr5_dark_marks[e.id]={enemy=e,until_ts=w.tick_ts+3}
end
function M.collect(t,w)
  for id,mark in pairs(t.kr5_dark_marks or {}) do
    local e=mark.enemy
    if e.health and e.health.dead then
      local soul=E:create_entity("controller_kr5_dark_soul")
      soul.pos.x,soul.pos.y=e.pos.x,e.pos.y+(e.unit and e.unit.hit_offset and e.unit.hit_offset.y or 0)
      soul.kr5_owner=t.id
      soul.kr5_speed=25
      soul.render.sprites[1].ts=w.tick_ts
      simulation:queue_insert_entity(soul)
      sound("ThrillOfTheHuntCast")
      t.kr5_dark_marks[id]=nil
    elseif w.tick_ts>=mark.until_ts then t.kr5_dark_marks[id]=nil end
  end
end
function M.soul(c,w)
  local s=c.render.sprites[1]
  while true do
    local t=w.entities[c.kr5_owner]
    if not t or t.pending_removal then break end
    local dx,dy=t.pos.x-c.pos.x,t.pos.y+35-c.pos.y
    local dist=math.sqrt(dx*dx+dy*dy)
    local step=c.kr5_speed*w.tick_length
    if dist<=step then
      local p=t.powers and t.powers.skill_buff
      if p and p.level>0 and t.tower_upgrade_persistent_data then
        local data=t.tower_upgrade_persistent_data
        data.souls_extra_damage_min=(data.souls_extra_damage_min or 0)+1
        data.souls_extra_damage_max=(data.souls_extra_damage_max or 0)+2
        local fx=E:create_entity("controller_kr5_dark_soul_hit")
        fx.pos.x,fx.pos.y=t.pos.x,t.pos.y
        fx.kr5_until=w.tick_ts+0.6
        fx.render.sprites[1].ts=w.tick_ts
        simulation:queue_insert_entity(fx)
      end
      break
    end
    c.pos.x,c.pos.y=c.pos.x+dx/dist*step,c.pos.y+dy/dist*step
    c.kr5_speed=math.min(450,c.kr5_speed*1.1^(w.tick_length*30))
    if s.name=="travelstart" and U.animation_finished(c,1) then U.animation_start(c,"travel",nil,w.tick_ts,true,1,true) end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.projectile(s,w,hit)
  local b=s.bullet
  local start=w.tick_ts
  U.animation_start(s,"run",nil,start,false,1,true)
  while w.tick_ts-start<23/30 do
    local e=w.entities[b.target_id]
    if e and e.health and not e.health.dead then
      local off=e.unit and e.unit.hit_offset
      local x,y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
      local dx,dy=x-b.to.x,y-b.to.y
      if dx*dx+dy*dy<=300*300 then b.to.x,b.to.y=x,y else b.target_id=nil end
    else b.target_id=nil end
    local k=math.min(1,(w.tick_ts-start)/(23/30))
    s.pos.x,s.pos.y=b.from.x+(b.to.x-b.from.x)*k,b.from.y+(b.to.y-b.from.y)*k
    coroutine.yield()
  end
  local e=w.entities[b.target_id]
  if e and e.health and not e.health.dead then hit(s,w,e) end
  simulation:queue_remove_entity(s)
end
function M.register(db)
  local function fx(name,prefix,clip,update)
    local e=db:register_t(name,"controller_kr5_more_buff")
    db:add_comps(e,"render")
    local s=db:clone_c("sprite")
    s.prefix,s.name,s.animated,s.loop,s.z="kr5_"..prefix,clip,true,false,Z_OBJECTS
    e.render.sprites[1]=s
    e.main_script.update=update
  end
  fx("controller_kr5_dark_soul","soul","travelstart",M.soul)
  fx("controller_kr5_dark_marker","twilight_longbows_tower_mira","run",M.marker)
  db.entities.controller_kr5_dark_marker.render.sprites[1].loop=true
  local hit=db:register_t("controller_kr5_dark_soul_hit","controller_kr5_more_buff")
  db:add_comps(hit,"render")
  local hs=db:clone_c("sprite")
  hs.name,hs.animated,hs.loop,hs.z="kr5_souldrain_run",true,false,Z_OBJECTS
  hs.offset={x=0,y=25}
  hit.render.sprites[1]=hs
  hit.main_script.update=function(c,w)
    while w.tick_ts<c.kr5_until do coroutine.yield() end
    simulation:queue_remove_entity(c)
  end
  fx("controller_kr5_dark_door","Tower_lvl4_door","open",function(c,w)
    local start=w.tick_ts
    local phase=0
    while w.tick_ts<c.kr5_until do
      if phase==0 and U.animation_finished(c,1) then
        U.animation_start(c,"idle",nil,w.tick_ts,true,1,true);phase=1
      end
      if phase==1 and w.tick_ts>=start+1 then
        U.animation_start(c,"close",nil,w.tick_ts,false,1,true);phase=2
      end
      coroutine.yield()
    end
    simulation:queue_remove_entity(c)
  end)
end
return M
