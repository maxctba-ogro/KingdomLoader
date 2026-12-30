local M={}
local E,U,S=require("entity_db"),require("utils"),require("script_utils")
local art=require("mods.KR5Towers.core.more_combat_art")
local function copy(t)
  local r={}
  for k,v in pairs(t) do r[k]=v end
  return r
end
local function fx(w,p,prefix,clip,life)
  if not E.entities.controller_kr5_demon_fx then return end
  local c=E:create_entity("controller_kr5_demon_fx")
  c.pos.x,c.pos.y=p.x,p.y
  local s=c.render.sprites[1]
  s.prefix,s.name,s.animated,s.loop,s.ts="kr5_rocket_gunners_tower_"..prefix,clip,true,false,w.tick_ts
  c.kr5_until=w.tick_ts+math.max(life or 0.3,art.duration(s,clip))
  simulation:queue_insert_entity(c)
  return c
end
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerRocketGunners"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function deal(w,source,e,amount,kind)
  local d=E:create_entity("damage")
  d.source_id,d.target_id,d.xp_dest_id=source,e.id,source
  d.damage_type,d.value,d.track_damage=kind,amount,true
  w.damage_queue[#w.damage_queue+1]=d
end
local function reduce(e,value)
  if not e.health or not e.health.armor or e.health.armor<=0 then return end
  local h=e.health
  h.raw_armor=(h.raw_armor or h.armor)-value
  h.armor=math.max(0,math.min(1,h.raw_armor))
end
local function splash(s,w,e,rank)
  local owner=s.soldier and w.entities[s.soldier.tower_id]
  local p=owner and owner.powers and owner.powers.phosphoric
  if not p or rank<=0 then return end
  local a=p.kr5_stats
  reduce(e,a.armor_reduction[rank])
  local low,high=a.damage_area_min[rank],a.damage_area_max[rank]
  for _,v in ipairs(U.find_enemies_in_range(w.entities,e.pos,0,a.damage_radius,F_AREA,F_NIGHTMARE) or {}) do
    if v.id~=e.id then
      local f=U.dist_factor_inside_ellipse(v.pos,e.pos,a.damage_radius)
      deal(w,s.id,v,math.floor(high-(high-low)*f),DAMAGE_PHYSICAL)
    end
  end
  -- Impact effects are rendered by the attack.
end
local function eligible(rank)
  return function(target)
    return rank>0 and target.health and target.health.hp_max<=({300,600,900})[rank] and not target.kr5_rocket_mark
  end
end
function M.configure(db,e,level,scripts)
  db:add_comps(e,"ranged")
  local militia=db.entities.soldier_militia.main_script
  e.main_script.insert,e.main_script.remove=militia.insert,militia.remove
  e.main_script.update=scripts.soldier(militia.update)
  e.kr5_rocket,e.kr5_rocket_level=true,level
  local shadow=db:clone_c("sprite")
  shadow.name,shadow.animated,shadow.loop,shadow.ignore_start,shadow.hidden=
    "kr5_rocket_gunners_tower_gunner_shadow",true,true,true,true
  shadow.offset={x=0,y=0}
  shadow.z=Z_DECALS or 0
  e.render.sprites[2]=shadow
  e.kr5_flight_speed,e.kr5_ground_speed=250,75
  e.melee.range=72
  local m=e.melee.attacks[1]
  m.animation,m.hit_time,m.cooldown="attack_floor",10/30,2
  local m2=copy(m)
  m2.animation,m2.disabled="phosphoric_coating_floor",true
  e.melee.attacks[2]=m2
  local a=e.ranged.attacks[1]
  local function bullet(kind)
    local name="bullet_rocket_gunners_"..kind.."_kr5_lvl"..level
    if not db.entities[name] then
      local b=db:register_t(name,"bullet_archers_lvl1")
      b.main_script.insert,b.main_script.remove,b.main_script.update=nil,nil,kind=="missile" and M.missile or M.shot
      b.kr5_rocket_kind=kind
      b.bullet.damage_min=({5,12,22,38})[level]
      b.bullet.damage_max=({7,18,34,58})[level]
      b.bullet.damage_type=DAMAGE_PHYSICAL
      b.render.sprites={}
      if kind=="phosphoric" then
        local sprite=db:clone_c("sprite")
        sprite.prefix,sprite.name,sprite.animated,sprite.loop="kr5_rocket_gunners_tower_phosphoric_coating_trace","idle",true,false
        sprite.anchor={x=0.2,y=0.5}
        sprite.scale={x=1,y=1}
        sprite.z=Z_BULLETS
        b.render.sprites={sprite}
      end
      if kind=="missile" then
        local sprite=db:clone_c("sprite")
        sprite.prefix,sprite.name,sprite.animated,sprite.loop="kr5_rocket_gunners_tower_sting_missiles_projectile","idle",true,true
        sprite.z=Z_BULLETS
        b.render.sprites={sprite}
      end
    end
    return name
  end
  a.bullet,a.cooldown,a.min_range,a.max_range=bullet("basic"),2,10,150
  a.shoot_time,a.vis_flags,a.vis_bans=6/30,F_RANGED,F_NIGHTMARE
  a.animation,a.bullet_start_offset="attack_air",{{x=0,y=65+15},{x=0,y=65+15},{x=0,y=65+15}}
  local p=copy(a)
  p.bullet,p.animation,p.shoot_time,p.disabled=bullet("phosphoric"),"phosphoric_coating_air",7/30,true
  local missile=copy(a)
  missile.bullet,missile.animation,missile.shoot_time=bullet("missile"),"sting_missiles_air",12/30
  missile.min_range,missile.max_range,missile.cooldown,missile.disabled=20,200,0,true
  missile.vis_flags=(F_RANGED or 0)+(F_INSTAKILL or 0)+(F_CUSTOM or 0)
  missile.vis_bans=(F_BOSS or 0)+(F_MINIBOSS or 0)+(F_NIGHTMARE or 0)
  missile.filter_fn=eligible(0)
  e.ranged.attacks={a,p,missile}
  e.ranged.order={3,2,1}
end
function M.update(s,w)
  if not s.kr5_rocket then return end
  local owner=s.soldier and w.entities[s.soldier.tower_id]
  if not owner or not owner.tower_upgrade_persistent_data then return end
  if s.health and (s.health.dead or (s.health.hp or 1)<=0) then
    if s.kr5_rocket_transition then
      s.kr5_rocket_transition=nil
      s.kr5_rocket_restart=true
    end
    return
  end
  local mode=owner.tower_upgrade_persistent_data.current_mode or 0
  local air=mode==0
  local sprite=s.render.sprites[1]
  sprite.prefix="kr5_rocket_gunners_tower_lvl"..s.kr5_rocket_level.."_gunner"
  sprite.offset=sprite.offset or {x=0,y=0}
  sprite.angles=sprite.angles or {}
  for _,key in ipairs({"attack_air","attack_floor","idle_air","idle_floor"}) do
    sprite.angles[key]={key,key.."_back",key}
  end
  sprite.angles_flip_vertical={attack_air=true,attack_floor=true,idle_air=true,idle_floor=true}
  sprite.angles.walk=air and {"idle_air","idle_air_back","idle_air"} or {"walk","walk","walk"}
  local p=owner.powers and owner.powers.phosphoric
  local rank=p and p.level or 0
  if s.kr5_rocket_mode~=mode then
    local initial=s.kr5_rocket_mode==nil
    if s.soldier.target_id then U.unblock_target(w,s) end
    s.kr5_rocket_mode=mode
    s.kr5_rocket_applied_mode=nil
    if not initial or air then
      s.kr5_rocket_transition={from=sprite.offset.y or 0,to=air and 65 or 0,start=w.tick_ts,
        duration=0.45,air=air}
      s.kr5_rocket_restart=true
      U.animation_start(s,air and "take_off" or "landing",nil,w.tick_ts,false,1,true)
      fx(w,s.pos,air and "take_off_fx" or "landing_fx","idle",0.3)
      if air then sound("Takeoff") end
    end
  end
  local shadow=s.render.sprites[2]
  if shadow then shadow.hidden=not air end
  local tr=s.kr5_rocket_transition
  if tr then
    local k=math.min(1,(w.tick_ts-tr.start)/tr.duration)
    sprite.offset.y=tr.from+(tr.to-tr.from)*k
    if k<1 then
      for _,a in ipairs(s.melee.attacks) do a.disabled=true end
      for _,a in ipairs(s.ranged.attacks) do a.disabled=true end
      return
    end
    s.kr5_rocket_transition=nil
    U.animation_start(s,air and "idle_air" or "idle_floor",nil,w.tick_ts,true,1,true)
  end
  if s.kr5_rocket_applied_mode~=mode or s.kr5_rocket_phosphoric_rank~=rank then
    s.kr5_rocket_applied_mode,s.kr5_rocket_phosphoric_rank=mode,rank
    s.motion.max_speed=air and 250 or 75
    if air then s.vis.flags=bit.bor(s.vis.flags,F_FLYING)
    else s.vis.flags=bit.band(s.vis.flags,bit.bnot(F_FLYING)) end
    if s.unit then
      s.unit.hit_offset={x=0,y=(air and 65 or 0)+12}
      s.unit.mod_offset={x=0,y=(air and 65 or 0)+13}
      s.unit.death_animation=air and "death_air" or "death_floor"
    end
    if s.idle_flip then
      s.idle_flip.last_animation=air and "idle_air" or "idle_floor"
      s.idle_flip.animations={s.idle_flip.last_animation}
    end
    local melee=s.melee.attacks
    melee[1].disabled=air or rank>0
    melee[2].disabled=air or rank==0
    melee[2].level=rank
    s.melee.fn_can_pick=air and function() return false end or nil
    local ranged=s.ranged.attacks
    ranged[1].disabled=rank>0
    ranged[2].disabled=rank==0
    ranged[2].level=rank
    ranged[1].animation=air and "attack_air" or "attack_floor"
    ranged[2].animation=air and "phosphoric_coating_air" or "phosphoric_coating_floor"
    ranged[3].animation=air and "sting_missiles_air" or "sting_missiles_floor"
    for _,a in ipairs(ranged) do
      local y=(air and 65 or 0)+(a==ranged[3] and 45 or 15)
      a.bullet_start_offset={{x=0,y=y},{x=0,y=y},{x=0,y=y}}
    end
    s.kr5_rocket_melee_ts=melee[2].ts or 0
    s.kr5_rocket_melee_target=nil
  end
  if s.unit then s.unit.damage_factor=owner.tower.damage_factor or 1 end
  local missile=owner.powers and owner.powers.sting_missiles
  local missile_rank=missile and missile.level or 0
  if s.kr5_rocket_missile_rank~=missile_rank then
    s.kr5_rocket_missile_rank=missile_rank
    s.ranged.attacks[3].filter_fn=eligible(missile_rank)
  end
  if rank>0 then
    local a=s.melee.attacks[2]
    if s.soldier.target_id then s.kr5_rocket_melee_target=s.soldier.target_id end
    local ts=a.ts or 0
    if ts~=s.kr5_rocket_melee_ts then
      local e=w.entities[s.kr5_rocket_melee_target]
      if e and e.health and not e.health.dead then
        local off=e.unit and e.unit.hit_offset or {x=0,y=0}
        fx(w,{x=e.pos.x+off.x,y=e.pos.y+off.y},"phosphoric_coating_hit_fx","idle",0.2)
        fx(w,e.pos,"phosphoric_coating_hit_fx_floor","idle",0.2)
        splash(s,w,e,rank)
      end
    end
    s.kr5_rocket_melee_ts=ts
  end
end
function M.tower(t,w)
  local p=t.powers and t.powers.sting_missiles
  if not p or p.level<=0 then return end
  if t.kr5_rocket_missile_rank~=p.level then
    t.kr5_rocket_missile_rank=p.level
    t.kr5_rocket_next=-math.huge
    t.kr5_rocket_selected_id=nil
  end
  local soldiers=t.barrack.soldiers
  local selected=t.kr5_rocket_selected_id and w.entities[t.kr5_rocket_selected_id]
  if selected and (not selected.health or selected.health.dead or selected.kr5_rocket_transition) then selected=nil end
  if not selected and w.tick_ts>(t.kr5_rocket_next or -math.huge) then
    local candidates={}
    for _,s in ipairs(soldiers) do
      if s.id and w.entities[s.id]==s and s.health and not s.health.dead and not s.kr5_rocket_transition then
        candidates[#candidates+1]=s
      end
    end
    if #candidates>0 then selected=candidates[math.random(#candidates)] end
  end
  t.kr5_rocket_selected_id=selected and selected.id or nil
  for _,s in ipairs(soldiers) do
    if s.ranged and s.ranged.attacks[3] then
      local a=s.ranged.attacks[3]
      a.disabled=s~=selected or s.kr5_rocket_transition~=nil
      a.level=p.level
    end
  end
end

function M.shot(c,w)
  local b=c.bullet
  local start=w.tick_ts
  local ray=c.kr5_rocket_kind=="phosphoric" and c.render.sprites[1]
  if ray then
    U.animation_start(c,"idle",nil,start,false,1,true)
    sound("PhosphoricCoating")
  end
  while w.tick_ts-start<2/30 do
    local e=w.entities[b.target_id]
    if ray and e and e.health and not e.health.dead then
      local off=e.unit and e.unit.hit_offset or {x=0,y=0}
      local dx,dy=e.pos.x+off.x-b.from.x,e.pos.y+off.y-b.from.y
      c.pos.x,c.pos.y=b.from.x,b.from.y
      ray.r=math.atan2(dy,dx)
      ray.scale={x=math.sqrt(dx*dx+dy*dy)/70,y=1}
    end
    coroutine.yield()
  end
  local e=w.entities[b.target_id]
  local s=w.entities[b.source_id]
  local owner=s and s.soldier and w.entities[s.soldier.tower_id]
  if e and e.health and not e.health.dead then
    b.damage_factor=owner and owner.tower.damage_factor or 1
    local d=S.create_bullet_damage(b,e.id,c.id)
    w.damage_queue[#w.damage_queue+1]=d
    local air=e.vis and bit.band(e.vis.flags or 0,F_FLYING)~=0
    local hit=e.unit and e.unit.hit_offset or {x=0,y=0}
    local point={x=e.pos.x+hit.x,y=e.pos.y+hit.y}
    if c.kr5_rocket_kind=="phosphoric" then
      fx(w,point,"phosphoric_coating_hit_fx","idle",0.2)
      if not air then fx(w,e.pos,"phosphoric_coating_hit_fx_floor","idle",0.2) end
      if owner then
        local p=owner.powers.phosphoric
        if p and p.level>0 then splash(s,w,e,p.level) end
      end
    else
      fx(w,point,"hit_fx","idle",0.2)
      if not air then fx(w,e.pos,"hit_fx_floor","idle",0.2) end
    end
  end
  simulation:queue_remove_entity(c)
end
function M.mark(c,w)
  while true do
    local e=w.entities[c.target_id]
    local missile=w.entities[c.missile_id]
    if c.kr5_done or not e or not e.health or e.health.dead or not missile or missile.pending_removal then
      if e and e.kr5_rocket_mark==c.id then e.kr5_rocket_mark=nil end
      break
    end
    if c.kr5_start and w.tick_ts>=c.kr5_start then
      U.animation_start(c,"idle",nil,w.tick_ts,true,1,true)
      c.kr5_start=nil
    end
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    local off=e.unit and e.unit.mod_offset
    if off then c.pos.x,c.pos.y=c.pos.x+off.x,c.pos.y+off.y end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
local function mark(w,c,e)
  if not e or not E.entities.controller_kr5_rocket_mark then return end
  local m=E:create_entity("controller_kr5_rocket_mark")
  m.target_id,m.missile_id,m.pos.x,m.pos.y=e.id,c.id,e.pos.x,e.pos.y
  local s=m.render.sprites[1]
  s.prefix,s.name,s.animated,s.loop,s.ts="kr5_rocket_gunners_tower_reticle","start",true,false,w.tick_ts
  m.kr5_start=w.tick_ts+math.max(1/30,art.duration(s,"start"))
  e.kr5_rocket_mark=m.id
  c.kr5_mark_id=m.id
  simulation:queue_insert_entity(m)
end
local function unmark(c,w)
  local m=c.kr5_mark_id and w.entities[c.kr5_mark_id]
  if m then
    local e=w.entities[m.target_id]
    if e and e.kr5_rocket_mark==m.id then e.kr5_rocket_mark=nil end
    m.kr5_done=true
  end
  c.kr5_mark_id=nil
end

function M.missile(c,w)
  local b=c.bullet
  local soldier=w.entities[b.source_id]
  local owner=soldier and soldier.soldier and w.entities[soldier.soldier.tower_id]
  local power=owner and owner.powers and owner.powers.sting_missiles
  if owner and power and power.level>0 then
    if owner.kr5_rocket_selected_id==b.source_id then owner.kr5_rocket_selected_id=nil end
    owner.kr5_rocket_next=w.tick_ts+(power.cooldown[power.level] or 24)
    if soldier.ranged and soldier.ranged.attacks[3] then soldier.ranged.attacks[3].disabled=true end
  end
  local rank=b.level or (power and power.level) or 1
  local target=w.entities[b.target_id]
  mark(w,c,target)
  sound("StingMissileCast")
  local sprite=c.render.sprites[1]
  U.animation_start(c,"idle",nil,w.tick_ts,true,1,true)
  local next_trail=w.tick_ts
  local function trail()
    if w.tick_ts<next_trail then return end
    next_trail=w.tick_ts+0.08
    local puff=fx(w,c.pos,"sting_missiles_particles","idle",0.2)
    if puff then
      puff.kr5_until=w.tick_ts+0.25
      local sprite=puff.render.sprites[1]
      sprite.scale={x=0.45,y=0.45}
      sprite.z=(Z_BULLETS or 0)-1
    end
  end
  local function move(p,speed)
    while true do
      local dx,dy=p.x-c.pos.x,p.y-c.pos.y
      local d=math.sqrt(dx*dx+dy*dy)
      local step=speed*(w.tick_length or 1/30)
      if d<=step then c.pos.x,c.pos.y=p.x,p.y; return end
      c.pos.x,c.pos.y=c.pos.x+dx/d*step,c.pos.y+dy/d*step
      sprite.r=math.atan2(dy,dx)
      trail()
      coroutine.yield()
    end
  end
  local base=soldier and {x=soldier.pos.x,y=soldier.pos.y+((soldier.render.sprites[1].offset or {}).y or 0)}
    or {x=c.pos.x,y=c.pos.y}
  local sign=target and target.pos.x<base.x and -1 or 1
  for _,p in ipairs({{x=base.x,y=base.y+130},{x=base.x+70*sign,y=base.y+130},
    {x=base.x+35*sign,y=base.y+100},{x=base.x,y=base.y+130},{x=base.x,y=base.y+180}}) do move(p,450) end
  if not target or not target.health or target.health.dead then
    unmark(c,w)
    local stats=power and power.kr5_stats
    if soldier and stats then
      target=U.find_foremost_enemy(w.entities,soldier.pos,20,200,false,
        (F_RANGED or 0)+(F_INSTAKILL or 0)+(F_CUSTOM or 0),(F_BOSS or 0)+(F_MINIBOSS or 0)+(F_NIGHTMARE or 0),
        function(e) return e.health and e.health.hp_max<=stats.hp_max_target[rank] and not e.kr5_rocket_mark end)
    else target=nil end
    if target then b.target_id=target.id; mark(w,c,target) end
  end
  while target and target.health and not target.health.dead do
    local dx,dy=target.pos.x-c.pos.x,target.pos.y-c.pos.y
    local d=math.sqrt(dx*dx+dy*dy)
    local step=900*(w.tick_length or 1/30)
    if d<=step then
      local air=target.vis and bit.band(target.vis.flags or 0,F_FLYING)~=0
      deal(w,c.id,target,10,(DAMAGE_INSTAKILL or 0)+(DAMAGE_NO_SPAWNS or 0))
      fx(w,target.pos,air and "phosphoric_coating_explosion_air" or "phosphoric_coating_explosion","idle",0.3)
      if not air then fx(w,target.pos,"sting_missiles_floor_decal_smoke","idle",0.3) end
      sound("StingMissileExplosion")
      break
    end
    c.pos.x,c.pos.y=c.pos.x+dx/d*step,c.pos.y+dy/d*step
    sprite.r=math.atan2(dy,dx)
    trail()
    coroutine.yield()
  end
  unmark(c,w)
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.controller_kr5_rocket_mark then return end
  local c=db:register_t("controller_kr5_rocket_mark","controller_kr5_demon_fx")
  c.main_script.update=M.mark
end
return M
