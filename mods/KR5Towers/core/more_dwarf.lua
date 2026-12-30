-- Cannoneer Squad uses individual ranged cooldowns and a growing formation.
local M={}
local E,U,S=require("entity_db"),require("utils"),require("script_utils")
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerDwarf"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function fx(w,pos,clip,duration)
  local c=E:create_entity("controller_kr5_dwarf_fx")
  c.pos.x,c.pos.y=pos.x,pos.y
  c.render.sprites[1].name=clip
  c.kr5_until=w.tick_ts+duration
  simulation:queue_insert_entity(c)
end
function M.fx(c,w)
  c.render.sprites[1].ts=w.tick_ts
  c.kr5_until=c.kr5_until or w.tick_ts+6/30
  while w.tick_ts<c.kr5_until do coroutine.yield() end
  simulation:queue_remove_entity(c)
end
function M.configure(db,e,level)
  db:add_comps(e,"ranged")
  local militia=db.entities.soldier_militia.main_script
  e.main_script.insert,e.main_script.remove=militia.insert,militia.remove
  e.kr5_dwarf,e.kr5_dwarf_level=true,level
  e.melee.range=72
  local melee=e.melee.attacks[1]
  melee.animation,melee.hit_time,melee.damage_type="melee",18/30,DAMAGE_PHYSICAL
  melee.hit_fx,melee.hit_offset="fx_kr5_dwarf_melee_hit",{x=34,y=10}
  e.health.dead_lifetime=8
  if e.unit then e.unit.hit_offset={x=0,y=12};e.unit.mod_offset={x=0,y=13} end
  if e.soldier then
    e.soldier.melee_slot_offset={x=10,y=0}
    e.soldier.melee_slot_spread={x=-10,y=-10}
  end
  local sprite=e.render.sprites[1]
  sprite.scale={x=1.1,y=1.1}
  sprite.angles={attack={"attack_front","attack_up","attack_down"},melee={"melee"},
    skill={"skill"},walk={"walk"},idle={"idle"}}
  local name="bullet_soldier_dwarf_kr5_lvl"..level
  local shot=db:register_t(name,"bullet_archers_lvl1")
  shot.main_script.insert,shot.main_script.remove,shot.main_script.update=nil,nil,M.basic
  shot.bullet.damage_min=({4,10,18,26})[level]
  shot.bullet.damage_max=({6,14,26,38})[level]
  shot.bullet.damage_type=DAMAGE_PHYSICAL
  shot.bullet.damage_min_inc,shot.bullet.damage_max_inc,shot.bullet.damage_inc=nil,nil,nil
  shot.render.sprites={}
  local a=e.ranged.attacks[1]
  a.bullet,a.cooldown,a.min_range,a.max_range=name,1.5,70,180
  a.shoot_time,a.bullet_start_offset=20/30,{{x=15,y=10},{x=15,y=10},{x=15,y=10}}
  a.vis_flags,a.vis_bans,a.animation=F_RANGED,F_NIGHTMARE,"attack"
  if level==4 then
    local inc=db:register_t("bullet_kr5_dwarf_incendiary","bullet_archers_lvl1")
    inc.main_script.insert,inc.main_script.remove,inc.main_script.update=nil,nil,M.incendiary
    inc.bullet.damage_type=DAMAGE_EXPLOSION
    inc.render.sprites={}
    local art=db:clone_c("sprite")
    art.name,art.animated,art.loop,art.z="kr5_tower_dwarf_skill_projectile",true,true,Z_BULLETS
    inc.render.sprites[1]=art
    local skill={}
    for k,v in pairs(a) do skill[k]=v end
    skill.animation,skill.bullet,skill.disabled,skill.cooldown,skill.level="skill","bullet_kr5_dwarf_incendiary",true,12,1
    skill.shoot_time,skill.node_prediction,skill.ignore_hit_offset=35/30,55/30,true
    skill.bullet_start_offset,skill.bullet_start_offset_relative={{x=15,y=14}},{x=15,y=14}
    e.ranged.attacks[2]=skill
  end
end
function M.update(t,w)
  local b=t.barrack
  local p=t.powers and t.powers.formation
  local rank=p and p.level or 0
  if b and b.max_soldiers~=2+rank then
    b.max_soldiers=2+rank
    b.rally_angle_offset=({[0]=math.pi/4,math.pi/4,math.pi,math.pi/4})[rank] or math.pi/4
    b.rally_new=true
  end
end
function M.soldier_update(s,w)
  local t=s.soldier and w.entities[s.soldier.tower_id]
  if not t then return end
  local factor=t.tower and t.tower.damage_factor or 1
  if s.unit then
    s.unit.damage_factor=(s.unit.damage_factor or 1)/(s.kr5_dwarf_factor or 1)*factor
    s.kr5_dwarf_factor=factor
  end
  local a=s.ranged and s.ranged.attacks[2]
  local p=t.powers and t.powers.incendiary_ammo
  if a and p then
    local rank=p.level or 0
    if rank>0 and not s.kr5_dwarf_rank then
      a.ts=w.tick_ts-a.cooldown
    end
    a.disabled=rank==0
    a.level=math.max(1,rank)
    s.kr5_dwarf_rank=rank>0 and rank or nil
  end
end
-- Long rally moves use the dwarf jump after the initial walk.
function M.jump_update(s,w)
  local r=s.nav_rally
  local j=s.kr5_dwarf_jump
  if j then
    local sprite=s.render.sprites[1]
    if not s.health or s.health.dead then
      sprite.prefix,sprite.name,sprite.animated=j.prefix,j.name,j.animated
      s.kr5_dwarf_jump=nil
      return false
    end
    local elapsed=w.tick_ts-j.start
    if elapsed>=1.3 then
      sprite.prefix,sprite.name,sprite.animated=j.prefix,j.name,j.animated
      s.pos.x,s.pos.y=j.to.x,j.to.y
      s.kr5_dwarf_jump,s.kr5_dwarf_jump_done=nil,true
      U.animation_start(s,"walk",nil,w.tick_ts,true,1,true)
      return false
    end
    if elapsed>=1.15 and j.phase~="land" then
      sprite.prefix,sprite.name,sprite.animated=j.prefix,j.name,j.animated
      U.animation_start(s,"jump_out",nil,w.tick_ts,false,1,true)
      j.phase="land"
    elseif elapsed>=0.15 and j.phase=="takeoff" then
      sprite.prefix=nil
      sprite.name=s.kr5_dwarf_level==4 and "kr5_tower_dwarf_dwarf_jump_lvl_4" or "kr5_tower_dwarf_dwarf_jump"
      sprite.animated,sprite.loop=true,true
      j.phase="flight"
    end
    local k=math.max(0,math.min(1,elapsed-0.15))
    s.pos.x=j.from.x+(j.to.x-j.from.x)*k
    s.pos.y=j.from.y+(j.to.y-j.from.y)*k+85*4*k*(1-k)
    return true
  end
  if not r or not s.health or s.health.dead then return false end
  if not r.new then s.kr5_dwarf_jump_done=nil;return false end
  if not s.kr5_dwarf_walked then s.kr5_dwarf_walked=true;return false end
  if s.kr5_dwarf_jump_done or not r.pos then return false end
  local dx,dy=r.pos.x-s.pos.x,r.pos.y-s.pos.y
  if dx*dx+dy*dy<140*140 then return false end
  U.unblock_target(w,s)
  local sprite=s.render.sprites[1]
  s.kr5_dwarf_jump={start=w.tick_ts,phase="takeoff",from={x=s.pos.x,y=s.pos.y},to={x=r.pos.x,y=r.pos.y},
    prefix=sprite.prefix,name=sprite.name,animated=sprite.animated}
  U.animation_start(s,"jump_in",nil,w.tick_ts,false,1,true)
  sound("IncendiaryJump")
  fx(w,s.pos,s.kr5_dwarf_level==4 and "kr5_tower_dwarf_jump_explosion_lvl4_jump_in_fx" or
    "kr5_tower_dwarf_jump_explosion_jump_in_fx",0.5)
  return true
end
local function owner(w,b)
  local s=w.entities[b.source_id]
  return s and s.soldier and w.entities[s.soldier.tower_id]
end
function M.basic(s,w)
  local b=s.bullet
  local target=w.entities[b.target_id]
  local source_tower=owner(w,b)
  local start=w.tick_ts
  sound("BasicAttack")
  while w.tick_ts-start<2/30 do coroutine.yield() end
  if target and target.health and not target.health.dead then
    local t=source_tower
    b.damage_factor=t and t.tower.damage_factor or 1
    w.damage_queue[#w.damage_queue+1]=S.create_bullet_damage(b,target.id,s.id)
    local off=target.unit and target.unit.hit_offset or {x=0,y=0}
    fx(w,{x=target.pos.x+off.x,y=target.pos.y+off.y},"kr5_tower_dwarf_attack_1_hit_hit",0.5)
  end
  simulation:queue_remove_entity(s)
end
local function burn(w,e,rank,source)
  if e.vis and e.vis.bans and F_BURN and bit.band(e.vis.bans,F_BURN)~=0 then return end
  local c=e.kr5_dwarf_burn
  if c and not c.kr5_done then
    c.kr5_until,c.kr5_rank,c.kr5_source=w.tick_ts+2,rank,source
    return
  end
  c=E:create_entity("controller_kr5_dwarf_burn")
  c.kr5_target,c.kr5_rank,c.kr5_source=e.id,rank,source
  c.kr5_until,c.kr5_next=w.tick_ts+2,w.tick_ts
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  e.kr5_dwarf_burn=c
  simulation:queue_insert_entity(c)
end
function M.burn(c,w)
  local e=w.entities[c.kr5_target]
  if e and e.unit then
    local sprite=c.render.sprites[1]
    sprite.name=(e.unit.size or 1)>1 and "kr5_tower_dwarf_fire_modifier_big" or "kr5_tower_dwarf_fire_modifier_small"
    local off=e.unit.mod_offset or {x=0,y=0}
    sprite.offset={x=off.x,y=off.y}
    sprite.ts=w.tick_ts
  end
  while e and w.entities[c.kr5_target]==e and e.health and not e.health.dead do
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    while c.kr5_next<=w.tick_ts and c.kr5_next<c.kr5_until-0.00001 do
      local d=E:create_entity("damage")
      d.source_id,d.target_id,d.xp_dest_id=c.kr5_source,e.id,c.kr5_source
      d.value,d.damage_type,d.track_damage=({3,8,14})[c.kr5_rank],DAMAGE_TRUE,true
      w.damage_queue[#w.damage_queue+1]=d
      c.kr5_next=c.kr5_next+0.25
    end
    if w.tick_ts>=c.kr5_until then break end
    coroutine.yield()
  end
  c.kr5_done=true
  if e and e.kr5_dwarf_burn==c then e.kr5_dwarf_burn=nil end
  simulation:queue_remove_entity(c)
end
function M.incendiary(s,w)
  local b=s.bullet
  local start=w.tick_ts
  while w.tick_ts-start<25/30 do
    local k=math.min(1,(w.tick_ts-start)/(25/30))
    s.pos.x=b.from.x+(b.to.x-b.from.x)*k
    s.pos.y=b.from.y+(b.to.y-b.from.y)*k+100*k*(1-k)
    s.render.sprites[1].r=math.pi*2*25*k*10/360
    coroutine.yield()
  end
  local rank=math.max(1,math.min(3,b.level or 1))
  local t=owner(w,b)
  local factor=t and t.tower.damage_factor or 1
  local source=t and t.id or b.source_id
  local upgrades=package.loaded.upgrades
  local full=upgrades and upgrades.get_upgrade and upgrades:get_upgrade("towers_improved_formulas")
  local low,high=({20,38,52})[rank],({28,58,80})[rank]
  local targets=U.find_enemies_in_range(w.entities,b.to,0,60,F_AREA,bit.bor(F_FLYING,F_NIGHTMARE)) or {}
  for _,e in ipairs(targets) do
    local d=E:create_entity("damage")
    d.source_id,d.target_id,d.xp_dest_id=source,e.id,source
    local amount=full and high or math.floor(high-(high-low)*U.dist_factor_inside_ellipse(e.pos,b.to,60))
    d.value,d.damage_type,d.track_damage=math.ceil(amount*factor),DAMAGE_EXPLOSION,true
    w.damage_queue[#w.damage_queue+1]=d
  end
  for _,e in ipairs(U.find_enemies_in_range(w.entities,b.to,0,50,F_AREA,bit.bor(F_FLYING,F_NIGHTMARE)) or {}) do
    burn(w,e,rank,source)
  end
  sound("IncendiaryAmmo")
  fx(w,b.to,"kr5_tower_dwarf_skill_main_explosion_idle",28/30)
  simulation:queue_remove_entity(s)
end
function M.register(db)
  local hit=db:register_t("fx_kr5_dwarf_melee_hit","controller_kr5_more_buff")
  db:add_comps(hit,"render")
  local hs=db:clone_c("sprite")
  hs.name,hs.animated,hs.loop,hs.z="kr5_tower_dwarf_attack_2_hit",true,false,Z_OBJECTS
  hit.render.sprites[1]=hs
  hit.main_script.update=M.fx
  for _,entry in ipairs({{"controller_kr5_dwarf_fx",M.fx},{"controller_kr5_dwarf_burn",M.burn}}) do
    local c=db:register_t(entry[1],"controller_kr5_more_buff")
    db:add_comps(c,"render")
    local sprite=db:clone_c("sprite")
    sprite.animated,sprite.loop,sprite.z=true,entry[2]==M.burn,Z_OBJECTS
    c.render.sprites[1]=sprite
    c.main_script.update=entry[2]
  end
end
return M