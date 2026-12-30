-- Battle Brewmasters: ground-targeted barrels and the persistent berserker.
local M={}
local E,U=require("entity_db"),require("utils")
local art=require("mods.KR5Towers.core.more_combat_art")
function M.sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerBarrel"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function deal(w,source,e,value,kind)
  local d=E:create_entity("damage")
  d.source_id,d.target_id,d.xp_dest_id=source,e.id,source
  d.value,d.damage_type,d.track_damage=value,kind,true
  w.damage_queue[#w.damage_queue+1]=d
end
local function enemies(w,p,r)
  return U.find_enemies_in_range(w.entities,p,0,r,F_AREA,bit.bor(F_FLYING,F_NIGHTMARE)) or {}
end
local function effect(w,e,kind)
  local key=kind=="weak" and "kr5_barrel_weak" or "kr5_barrel_poison"
  local c=e[key]
  local duration=kind=="weak" and 3 or 5
  if c and not c.kr5_done then
    c.kr5_until=w.tick_ts+duration
    return c
  end
  c=E:create_entity("controller_kr5_barrel_effect")
  c.kr5_kind,c.target_id,c.owner_id=kind,e.id,nil
  c.kr5_until=w.tick_ts+duration
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  e[key]=c
  simulation:queue_insert_entity(c)
  return c
end
function M.effect_insert(c,w)
  local e=w.entities[c.target_id]
  if not e or not e.health or e.health.dead then
    if e then
      local key=c.kr5_kind=="weak" and "kr5_barrel_weak" or "kr5_barrel_poison"
      if e[key]==c then e[key]=nil end
    end
    c.kr5_done=true
    return false
  end
  c.kr5_target=e
  if c.kr5_kind=="weak" and e.unit then
    e.unit.damage_factor=(e.unit.damage_factor or 1)*0.5
    c.kr5_applied=true
  end
  local s=c.render.sprites[1]
  s.prefix="kr5_barrel_tower_projectile_mod"..((e.unit and e.unit.size==UNIT_SIZE_LARGE) and "_big" or "")
  s.name,s.animated,s.loop="idle",true,true
  s.hidden=c.kr5_kind~="weak"
  c.kr5_next=w.tick_ts+0.25
  return true
end
function M.effect_remove(c)
  local e=c.kr5_target
  if e then
    if c.kr5_applied and e.unit then e.unit.damage_factor=(e.unit.damage_factor or 1)/0.5 end
    local key=c.kr5_kind=="weak" and "kr5_barrel_weak" or "kr5_barrel_poison"
    if e[key]==c then e[key]=nil end
  end
  c.kr5_done=true
  return true
end
function M.effect_update(c,w)
  local e=c.kr5_target
  while e and w.entities[c.target_id]==e and e.health and not e.health.dead do
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    if c.kr5_kind=="poison" then
      while c.kr5_next<=w.tick_ts and c.kr5_next<=c.kr5_until do
        deal(w,c.owner_id or c.id,e,1,DAMAGE_POISON)
        c.kr5_next=c.kr5_next+0.25
      end
    end
    if w.tick_ts>=c.kr5_until then break end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
local function blast(w,source,pos,r,lo,hi,kind,weak,factor)
  for _,e in ipairs(enemies(w,pos,r)) do
    local f=U.dist_factor_inside_ellipse(e.pos,pos,r)
    deal(w,source,e,math.ceil((factor or 1)*math.floor(hi-(hi-lo)*f)),kind)
    if weak then effect(w,e,"weak") end
  end
end
function M.aim(t,w,e,delay)
  local _,_,pos=U.find_foremost_enemy(w.entities,t.pos,0,240,delay,F_RANGED,
    bit.bor(F_NIGHTMARE,F_FLYING,F_CLIFF),function(v) return v==e end)
  pos=pos or e.pos
  return {x=pos.x,y=pos.y}
end
function M.target(t,w)
  local best,count
  for _,e in ipairs(enemies(w,t.pos,180)) do
    local n=#enemies(w,e.pos,80)
    if n>=3 and (not count or n>count) then best,count=e,n end
  end
  return best
end
function M.release(t,w,attack)
  local p=t.powers.skill_barrel
  local pos=attack.barrel_pos
  if not pos then return end
  local paths=require("path_db")
  local nodes=paths:nearest_nodes(pos.x,pos.y)
  if nodes and nodes[1] then
    local pi,_,ni=unpack(nodes[1])
    local snapped=paths:node_pos(pi,1,ni)
    if snapped then pos=snapped end
  end
  local s=E:create_entity("bullet_kr5_barrel_bad")
  s.pos.x,s.pos.y=t.pos.x-3,t.pos.y+85
  s.bullet.source_id,s.bullet.from,s.bullet.to=t.id,{x=s.pos.x,y=s.pos.y},{x=pos.x,y=pos.y}
  s.kr5_rank=p.level
  simulation:queue_insert_entity(s)
end
function M.projectile(s,w)
  local b=s.bullet
  local start=w.tick_ts
  local duration=25/30
  while w.tick_ts-start<duration do
    local k=math.min(1,(w.tick_ts-start)/duration)
    s.pos.x=b.from.x+(b.to.x-b.from.x)*k
    s.pos.y=b.from.y+(b.to.y-b.from.y)*k+100*k*(1-k)
    coroutine.yield()
  end
  s.pos.x,s.pos.y=b.to.x,b.to.y
  if s.kr5_rank then
    M.sound("BadBatchRattle")
    local aura=E:create_entity("controller_kr5_barrel_aura")
    aura.pos.x,aura.pos.y=s.pos.x,s.pos.y
    aura.kr5_rank,aura.kr5_owner=s.kr5_rank,b.source_id
    simulation:queue_insert_entity(aura)
  else
    blast(w,b.source_id,b.to,60,b.damage_min,b.damage_max,DAMAGE_EXPLOSION,true,b.damage_factor)
    M.sound("BasicAttackImpact")
  end
  simulation:queue_remove_entity(s)
end
function M.aura(c,w)
  local start,next_tick=w.tick_ts,w.tick_ts
  local sprites=c.render.sprites
  for _,s in ipairs(sprites) do s.ts=start end
  local body=sprites[2]
  while w.tick_ts-start<4 do
    if body.name=="start" and U.animation_finished(c,2) then
      U.animation_start(c,"loop",nil,w.tick_ts,true,2,true)
    end
    while next_tick<=w.tick_ts and next_tick<start+4 do
      for _,e in ipairs(enemies(w,c.pos,80)) do
        local poison=effect(w,e,"poison")
        poison.owner_id=c.kr5_owner
        if E.entities.mod_slow then
          local m=E:create_entity("mod_slow")
          m.modifier.source_id,m.modifier.target_id,m.modifier.duration=c.kr5_owner,e.id,1
          m.slow.factor=0.5
          simulation:queue_insert_entity(m)
        end
      end
      next_tick=next_tick+10/30
    end
    coroutine.yield()
  end
  local rank=c.kr5_rank
  blast(w,c.kr5_owner,c.pos,60,({80,176,288})[rank],({120,264,432})[rank],DAMAGE_PHYSICAL,false)
  M.sound("BadBatchExplosion")
  U.animation_start(c,"explosion",nil,w.tick_ts,false,2,true)
  local until_ts=w.tick_ts+math.max(0.4,art.duration(body,"explosion"))
  sprites[1].hidden=true
  sprites[3].hidden=true
  while w.tick_ts<until_ts do coroutine.yield() end
  simulation:queue_remove_entity(c)
end
local function sync(s,rank)
  if s.kr5_barrel_rank==rank then return end
  s.kr5_barrel_rank=rank
  s.health.hp_max=({100,140,180})[rank]
  s.health.hp=s.health.hp_max
  s.health.armor=0
  for _,a in ipairs(s.melee.attacks) do
    a.damage_min,a.damage_max=({26,37,48})[rank],({38,55,72})[rank]
  end
end
function M.update(t,w)
  local b=t.barrack
  if not b then return end
  local p=t.powers and t.powers.skill_warrior
  t.tower.show_rally=p and p.level>0 or false
  -- KR5 resets the warrior clock on death, independently of corpse removal.
  local warrior=b.soldiers[1] or t.kr5_barrel_warrior_ref
  if warrior and warrior.health.dead and not t.kr5_barrel_dead_at then
    t.kr5_barrel_dead_at=w.tick_ts
    t.kr5_barrel_warrior_ref=nil
  end
  if not p or p.level<=0 or t.tower.blocked then return end
  local now=w.tick_ts
  if t.kr5_barrel_fx_at and now>=t.kr5_barrel_fx_at then
    local fx=E:create_entity("controller_kr5_barrel_spawn")
    fx.pos.x,fx.pos.y=t.pos.x,t.pos.y
    fx.render.sprites[1].ts=now
    fx.kr5_until=now+58/30
    simulation:queue_insert_entity(fx)
    t.kr5_barrel_fx_at=nil
  end
  b.rally_pos=b.rally_pos or {x=t.tower.default_rally_pos and t.tower.default_rally_pos.x or t.pos.x,
    y=t.tower.default_rally_pos and t.tower.default_rally_pos.y or t.pos.y}
  local s=b.soldiers[1]
  if s and not s.health.dead then
    sync(s,p.level)
    if b.rally_new then
      b.rally_new=false
      local pos,center=U.rally_formation_position(1,b,1,b.rally_angle_offset)
      s.nav_rally.pos,s.nav_rally.center,s.nav_rally.new=pos,center,true
    end
    return
  end
  if s and w.entities[s.id] then return end
  if t.kr5_barrel_dead_at and now-t.kr5_barrel_dead_at<=12 then return end
  if not t.kr5_barrel_spawn_at then
    if t.kr5_attack then return false end
    t.kr5_barrel_spawn_at=now+76/30
    t.kr5_barrel_fx_at=now+18/30
    U.animation_start(t,"berserker",nil,now,false,2,true)
    M.sound("ElixirOfMightEvict")
    M.sound("ElixirOfMightDrink")
    return true
  end
  if now<t.kr5_barrel_spawn_at then return true end
  t.kr5_barrel_spawn_at=nil
  U.animation_start(t,"idle",nil,now,true,2,true)
  s=E:create_entity("soldier_barrel_kr5_lvl4")
  sync(s,p.level)
  s.soldier.tower_id,s.soldier.tower_soldier_idx=t.id,1
  s.source_id=t.id
  s.pos.x,s.pos.y=t.pos.x-35,t.pos.y-17
  local pos,center=U.rally_formation_position(1,b,1,b.rally_angle_offset)
  s.nav_rally.pos,s.nav_rally.center,s.nav_rally.new=pos,center,true
  s.dest_pos=center
  s.kr5_spawn_at=now
  b.soldiers[1]=s
  t.kr5_barrel_warrior_ref,t.kr5_barrel_dead_at=s,nil
  simulation:queue_insert_entity(s)
  require("hump.signal").emit("tower-spawn",t,s)
end
function M.register(db)
  local spawn=db:register_t("controller_kr5_barrel_spawn","controller_kr5_more_buff")
  db:add_comps(spawn,"render")
  local sprite=db:clone_c("sprite")
  sprite.name,sprite.animated,sprite.loop,sprite.z="kr5_barrel_tower_lvl4_tower_berserker_spawn_fx_idle",true,true,Z_OBJECTS
  spawn.render.sprites[1]=sprite
  spawn.main_script.update=function(c,w)
    while w.tick_ts<c.kr5_until do coroutine.yield() end
    simulation:queue_remove_entity(c)
  end
  local effect_t=db:register_t("controller_kr5_barrel_effect","controller_kr5_more_buff")
  db:add_comps(effect_t,"render")
  effect_t.render.sprites[1]=db:clone_c("sprite")
  effect_t.main_script.insert,effect_t.main_script.update,effect_t.main_script.remove=M.effect_insert,M.effect_update,M.effect_remove
  local aura=db:register_t("controller_kr5_barrel_aura","controller_kr5_more_buff")
  db:add_comps(aura,"render")
  aura.render.sprites={}
  for i,prefix in ipairs({"barrel_tower_lvl4_bad_barrel_decal","barrel_tower_lvl4_bad_barrel","barrel_tower_lvl4_bad_barrel_bubbles_fx"}) do
    local s=db:clone_c("sprite")
    s.prefix,s.name,s.animated,s.loop="kr5_"..prefix,({"idle","start","loop"})[i],true,i==3
    s.z=({Z_DECALS,Z_OBJECTS,Z_EFFECTS or Z_OBJECTS})[i]
    aura.render.sprites[i]=s
  end
  aura.main_script.update=M.aura
  local shot=db:register_t("bullet_kr5_barrel_bad","bullet_archers_lvl1")
  shot.main_script.insert,shot.main_script.remove,shot.main_script.update=nil,nil,M.projectile
  local s=db:clone_c("sprite")
  s.name,s.animated,s.z="barrel_tower_lvl4_bad_barrel_projectile",false,Z_BULLETS
  shot.render.sprites={s}
end
return M
