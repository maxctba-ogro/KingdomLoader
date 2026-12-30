-- Bamboo Masters deployment and the three tower attacks.
local M={}
local E,U=require("entity_db"),require("utils")
local art=require("mods.KR5Towers.core.more_combat_art")
local colors={"blue","red","green"}
local timings={blue=8,red=10,green=15}
local projectile={blue="ray",red="fire",green="air"}
local function alive(s)
  return s and s.health and not s.health.dead and (s.health.hp or 1)>0
end
local function sound(key)
  local db=package.loaded.sound_db
  key="KR5More"..key
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
function M.configure_shot(db,shot,color)
  local s=db:clone_c("sprite")
  s.prefix="kr5_tower_pandas_projectile_"..projectile[color]
  s.name=color=="blue" and "run" or color=="red" and "run" or "Run"
  s.animated,s.loop=true,true
  s.z=Z_BULLETS
  shot.render.sprites={s}
  if color=="blue" then shot.kr5_combat_art={beam=104,hit=3,life=8} end
  local b=shot.bullet
  b.fixed_speed=color=="red" and 90 or 360
  shot.kr5_panda_color=color
  shot.kr5_panda_hit_fx="fx_kr5_panda_"..color.."_hit"
  if color=="red" then b.particles_name="ps_kr5_panda_fire" end
  if color=="green" then b.particles_name="ps_kr5_panda_air" end
  if color~="blue" then
    shot.kr5_panda_motion={min=color=="red" and 90 or 360,max=color=="red" and 600 or 480}
    shot.kr5_panda_rotate=color=="red"
    shot.kr5_hit_offset=true
  end
end
local function rally(t,s,i)
  local b=t.barrack
  local pos,center=U.rally_formation_position(i,b,3,math.pi*0.25)
  s.nav_rally.pos,s.nav_rally.center,s.nav_rally.new=pos,center,true
end
local function init(t,w)
  local state={slots={},last_shot=w.tick_ts,next_spawn=w.tick_ts,fast=3,shot_index=math.random(1,#colors),spawn_index=0}
  for i,color in ipairs(colors) do
    local slot={color=color,index=i,sprite=i+2,status="tower"}
    state.slots[i]=slot
    for _,s in ipairs(t.barrack.soldiers or {}) do
      if s.kr5_panda_color==color and alive(s) then slot.status="floor";slot.soldier=s;break end
    end
    t.render.sprites[slot.sprite].hidden=slot.status=="floor"
  end
  t.kr5_pandas=state
  return state
end
local function set_pose(t,slot,name,now,loop,flip)
  U.animation_start(t,name,flip,now,loop,slot.sprite,true)
end
local function duration(t,slot,name)
  return math.max(0.1,art.duration(t.render.sprites[slot.sprite],name))
end
local function launch(t,w,slot,enemy)
  local color=slot.color
  local shot=E:create_entity("bullet_tower_pandas_"..color.."_kr5_lvl"..t.tower.level)
  local b=shot.bullet
  local level=t.tower.level
  local offset=t.render.sprites[slot.sprite].offset or {x=0,y=0}
  local sx=color=="blue" and (level>=3 and -2 or 0) or
    color=="red" and (level==1 and 25 or 27) or (level==1 and -24 or -27)
  local bx=(color=="blue" or level==4) and 0 or 5
  local by=color=="blue" and (level==3 and 55 or 50) or
    color=="red" and (level==4 and 15 or 8) or (level==4 and 5 or 0)
  local sign=enemy.pos.x<t.pos.x and -1 or 1
  shot.pos.x=t.pos.x+sx+bx*sign
  shot.pos.y=t.pos.y+offset.y+(color=="green" and 3 or 6)+by
  b.from={x=shot.pos.x,y=shot.pos.y}
  local hit=enemy.unit and enemy.unit.hit_offset or {x=0,y=0}
  b.to={x=enemy.pos.x+hit.x,y=enemy.pos.y+hit.y}
  b.source_id,b.target_id,b.damage_factor=t.id,enemy.id,t.tower.damage_factor or 1
  sound(({blue="TowerPandasRangedBolt",red="TowerPandasRangedFire",green="TowerPandasRangedHat"})[color])
  simulation:queue_insert_entity(shot)
end
function M.step(t,w)
  local state=t.kr5_pandas or init(t,w)
  local b=t.barrack
  local now=w.tick_ts
  local selection=t.user_selection
  if selection and selection.in_progress and selection.arg=="pandas_retreat" then
    selection.in_progress,selection.arg=nil,nil
    state.retreat_until=now+10
    state.next_retreat_kill=now
    for _,slot in ipairs(state.slots) do
      if slot.status=="deploying" then
        slot.status,slot.deploy_at="tower",nil
        set_pose(t,slot,t.render.sprites[slot.sprite].angles.idle[1],now,true)
      end
    end
  end
  if state.retreat_until and now<state.retreat_until and now>=state.next_retreat_kill then
    for _,slot in ipairs(state.slots) do
      if slot.status=="floor" and alive(slot.soldier) then
        slot.soldier.health.hp=0
        state.next_retreat_kill=now+0.2
        break
      end
    end
  end
  if selection and selection.actions and selection.actions.tw_free_action then
    local active=false
    for _,slot in ipairs(state.slots) do if slot.status=="floor" and alive(slot.soldier) then active=true end end
    selection.actions.tw_free_action.allowed=active and (not state.retreat_until or now>=state.retreat_until)
  end
  if not b.rally_pos then
    local p=t.tower.default_rally_pos or t.pos
    b.rally_pos={x=p.x,y=p.y}
  end
  if b.rally_new then
    b.rally_new=false
    require("hump.signal").emit("rally-point-changed",t)
    for _,slot in ipairs(state.slots) do
      if alive(slot.soldier) then rally(t,slot.soldier,slot.index) end
    end
  end
  for _,slot in ipairs(state.slots) do
    local sprite=t.render.sprites[slot.sprite]
    if slot.status=="floor" and not alive(slot.soldier) then
      slot.status="returning"
      slot.return_at=now+(({blue=22,red=12,green=t.tower.level==4 and 15 or 25})[slot.color])/30
      for i,s in ipairs(b.soldiers) do
        if s==slot.soldier then table.remove(b.soldiers,i);break end
      end
      slot.soldier=nil
    end
    if slot.status=="returning" and now>=slot.return_at then
      slot.status="tower"
      sprite.hidden=false
      set_pose(t,slot,"spawn_end",now,false)
      slot.busy_until=now+duration(t,slot,"spawn_end")
      slot.after="idle"
    end
    if slot.after and now>=slot.busy_until then
      slot.after=nil
      local idle=sprite.angles.idle[1]
      set_pose(t,slot,idle,now,true)
    end
    if slot.release_at and now>=slot.release_at then
      local enemy=U.find_foremost_enemy(w.entities,t.pos,0,195,false,F_RANGED,F_NIGHTMARE)
      if alive(enemy) then launch(t,w,slot,enemy) end
      slot.release_at,slot.target=nil,nil
    end
    if slot.deploy_at and now>=slot.deploy_at then
      slot.deploy_at=nil
      local s=E:create_entity("soldier_pandas_"..slot.color.."_kr5_lvl"..t.tower.level)
      s.soldier.tower_id,s.soldier.tower_soldier_idx=t.id,slot.index
      rally(t,s,slot.index)
      local p=s.nav_rally.pos
      s.pos.x,s.pos.y=p.x,p.y
      s.kr5_spawn_at=now+26/30
      local flight=E:create_entity("controller_kr5_panda_flight")
      local off=sprite.offset or {x=0,y=30}
      flight.kr5_from={x=t.pos.x+off.x,y=t.pos.y+off.y+20}
      flight.kr5_to={x=p.x,y=p.y}
      flight.kr5_color,flight.kr5_level,flight.kr5_owner=slot.color,t.tower.level,t.id
      flight.pos.x,flight.pos.y=flight.kr5_from.x,flight.kr5_from.y
      simulation:queue_insert_entity(flight)
      slot.status,slot.soldier="floor",s
      b.soldiers[#b.soldiers+1]=s
      sprite.hidden=true
      simulation:queue_insert_entity(s)
      require("hump.signal").emit("tower-spawn",t,s)
    end
  end
  if t.tower.blocked then return end
  local floor_count=0
  for _,slot in ipairs(state.slots) do if slot.status=="floor" then floor_count=floor_count+1 end end
  if now>=state.next_spawn and floor_count<3 and (not state.retreat_until or now>=state.retreat_until) then
    for n=1,3 do
      local i=(state.spawn_index+n-1)%3+1
      local slot=state.slots[i]
      if slot.status=="tower" and not slot.after and not slot.release_at then
        slot.status="deploying"
        set_pose(t,slot,"spawn_in",now,false)
        slot.deploy_at=now+duration(t,slot,"spawn_in")
        state.spawn_index=i
        state.next_spawn=now+(state.fast>0 and 0.2 or 5)
        state.fast=math.max(0,state.fast-1)
        sound("TowerPandasArrival")
        break
      end
    end
  end
  local available=0
  for _,slot in ipairs(state.slots) do if slot.status=="tower" then available=available+1 end end
  -- KR5 scales the full trio cooldown by the number not deployed.
  local remaining=#state.slots-#b.soldiers
  if available>0 and remaining>0 and now-state.last_shot>=0.5*#state.slots/remaining then
    local enemy=U.find_foremost_enemy(w.entities,t.pos,0,180,17/30,F_RANGED,F_NIGHTMARE)
    if enemy then
      for n=1,3 do
        local i=(state.shot_index+n-1)%3+1
        local slot=state.slots[i]
        if slot.status=="tower" and not slot.after and not slot.release_at then
          local _,flip=U.animation_name_facing_point(t,"shoot",enemy.pos,slot.sprite)
          if slot.color=="green" and t.tower.level==4 then flip=not flip end
          set_pose(t,slot,"spell",now,false,flip)
          slot.release_at,slot.target=now+timings[slot.color]/30,enemy.id
          slot.busy_until=now+duration(t,slot,"spell")
          slot.after="idle"
          state.shot_index,state.last_shot=i,now
          break
        end
      end
    end
  end
end
function M.tower(t,w)
  while true do M.step(t,w);coroutine.yield() end
end
local skill={blue="thunder",green="hat",red="teleport"}
local sound_key={blue="TowerPandasSkillBolt",green="TowerPandasSkillHat",red="TowerPandasSkillFire"}
local function val(stats,key,rank,fallback)
  local v=stats and stats[key]
  if type(v)=="table" then v=v[rank] end
  return v or fallback
end
local function dist(a,b)
  local x,y=a.x-b.x,a.y-b.y
  return x*x+y*y
end
local function eligible_teleport(e)
  local n=e.enemy and e.enemy.counts
  return e.nav_path and (not n or (n.mod_teleport or 0)<3)
end
local function candidates(s,w,color,rank)
  local range=color=="blue" and 180 or color=="green" and (rank==1 and 180 or 200) or 200
  local flags=color=="red" and bit.bor(F_MOD,F_TELEPORT) or F_RANGED
  local bans=color=="red" and F_BOSS or F_NIGHTMARE
  local list=U.find_enemies_in_range(w.entities,s.pos,0,range,flags,bans,
    color=="red" and eligible_teleport or nil) or {}
  if color~="blue" then table.sort(list,function(a,b) return dist(s.pos,a.pos)<dist(s.pos,b.pos) end) end
  return list
end
local function crowded(list,center,range,grid_size,min_targets)
  local cells,best,max_count={},nil,0
  local min_x,min_y=center.x-range,center.y-range
  for _,enemy in ipairs(list) do
    local x=math.floor((enemy.pos.x-min_x)/grid_size)
    local y=math.floor((enemy.pos.y-min_y)/grid_size)
    local key=x..","..y
    local cell=cells[key] or {x=0,y=0,count=0}
    cell.x,cell.y,cell.count=cell.x+enemy.pos.x,cell.y+enemy.pos.y,cell.count+1
    cells[key]=cell
    if cell.count>max_count then
      max_count=cell.count
      best={x=cell.x/cell.count,y=cell.y/cell.count}
    end
  end
  if max_count>=(min_targets or 2) then return best end
end
local function damage(s,w,e,stats,rank,owner)
  if not alive(e) then return end
  local d=E:create_entity("damage")
  d.source_id,d.target_id,d.xp_dest_id=s.id,e.id,owner.id
  d.value=math.random(val(stats,"damage_min",rank,1),val(stats,"damage_max",rank,1))
  d.damage_type,d.track_damage=DAMAGE_TRUE,true
  w.damage_queue[#w.damage_queue+1]=d
end
local fx
local function thunder_strike(s,w,owner,cast,index)
  local p={x=cast.pos.x,y=cast.pos.y}
  if index>1 then p.x,p.y=p.x+math.random(-30,30),p.y+math.random(-30,30) end
  fx("blue",p)
  if index~=2 then return end
  local enemies=U.find_enemies_in_range(w.entities,cast.pos,0,val(cast.stats,"damage_area",cast.rank,100),F_RANGED,F_NIGHTMARE) or {}
  for _,e in ipairs(enemies) do
    if alive(e) then
      damage(s,w,e,cast.stats,cast.rank,owner)
      local m=E:create_entity("mod_kr5_panda_stun")
      m.modifier.source_id,m.modifier.target_id=s.id,e.id
      simulation:queue_insert_entity(m)
    end
  end
end
fx=function(kind,pos)
  local f=E:create_entity("controller_kr5_panda_"..kind.."_fx")
  f.pos.x,f.pos.y=pos.x,pos.y
  simulation:queue_insert_entity(f)
end
function M.fx(c,w)
  local sprites=c.render.sprites
  for i,s in ipairs(sprites) do
    s.ts=w.tick_ts+(i==2 and 6/30 or 0)
    s.hidden=i==2
  end
  local start=w.tick_ts
  while w.tick_ts-start<20/30 do
    if sprites[2] and w.tick_ts-start>=6/30 then sprites[2].hidden=false end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.flight(c,w)
  local sp=c.render.sprites[1]
  sp.prefix="kr5_tower_pandas_panda_"..c.kr5_color.."_lvl"..c.kr5_level
  sp.flip_x=c.kr5_to.x<c.kr5_from.x
  U.animation_start(c,"scape_loop",sp.flip_x,w.tick_ts,true,1,true)
  local start,T=w.tick_ts,26/30
  while w.tick_ts-start<T and w.entities[c.kr5_owner] do
    local t=math.min(T,w.tick_ts-start)
    local k=t/T
    c.pos.x=c.kr5_from.x+(c.kr5_to.x-c.kr5_from.x)*k
    c.pos.y=c.kr5_from.y+(c.kr5_to.y-c.kr5_from.y)*k+450*t*(T-t)
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.mod_kr5_panda_teleport then return end
  for color,clip in pairs({blue="tower_pandas_projectile_ray_hit_run",red="tower_pandas_projectile_fire_hit_run",green="tower_pandas_projectile_air_hit_run"}) do
    local name="fx_kr5_panda_"..color.."_hit"
    local hit=db:register_t(name,db.entities.fx and "fx" or nil)
    if not hit.pos then db:add_comps(hit,"pos") end
    if not hit.render then db:add_comps(hit,"render") end
    hit.render.sprites[1].name="kr5_"..clip
    hit.render.sprites[1].fps=15
    hit.render.sprites[1].scale={x=1.2,y=1.2}
  end
  for color,def in pairs({
    air={name="tower_pandas_projectile_air_flying",rate=24,life=8/30,rotation=false},
    fire={name="tower_pandas_trail_fire_trail",rate=24,life=15/30,rotation=true}
  }) do
    local trail=db:register_t("ps_kr5_panda_"..color,db.entities.particle_system_kr6 and "particle_system_kr6" or nil)
    if not trail.pos then db:add_comps(trail,"pos") end
    if not trail.particle_system then db:add_comps(trail,"particle_system") end
    local ps=trail.particle_system
    ps.name,ps.animated,ps.loop,ps.emission_rate="kr5_"..def.name,true,color=="air",def.rate
    ps.particle_lifetime={def.life,def.life}
    ps.track_rotation=def.rotation
    ps.z=Z_BULLET_PARTICLES
  end
  local flight=db:register_t("controller_kr5_panda_flight","controller_kr5_more_buff")
  db:add_comps(flight,"render")
  flight.render.sprites={db:clone_c("sprite")}
  flight.main_script.update=M.flight
  for kind,clips in pairs({
    blue={"kr5_tower_pandas_lighting_sky_run","kr5_tower_pandas_target_ray_run"},
    fire={"kr5_tower_pandas_red_lvl4_tp_decal_enemy_run"},
    floor={"kr5_tower_pandas_red_lvl4_tp_decal_run"},
    melee_blue={"kr5_tower_pandas_projectile_ray_hit_run"},
    melee_red={"kr5_tower_pandas_projectile_fire_hit_run"},
    melee_green={"kr5_tower_pandas_projectile_air_hit_run"}
  }) do
    local f=db:register_t("controller_kr5_panda_"..kind.."_fx","controller_kr5_more_buff")
    db:add_comps(f,"render")
    f.render.sprites={}
    for i,clip in ipairs(clips) do
      local sp=db:clone_c("sprite")
      sp.name,sp.animated,sp.loop,sp.z=clip,true,false,kind=="floor" and Z_DECALS or Z_OBJECTS
      local scale=kind:find("melee_",1,true) and 1 or 2
      sp.scale={x=scale,y=scale}
      if scale==1 then sp.fps=15 end
      f.render.sprites[i]=sp
    end
    f.main_script.update=M.fx
  end
  local m=db:register_t("mod_kr5_panda_stun","mod_stun")
  m.modifier.duration,m.modifier.vis_bans=1.5,F_BOSS
  local tp=db:register_t("mod_kr5_panda_teleport","mod_teleport")
  tp.modifier.vis_flags,tp.modifier.vis_bans=bit.bor(F_MOD,F_TELEPORT),F_BOSS
  tp.max_times_applied,tp.dest_valid_node=3,true
  tp.nodes_offset_min,tp.nodes_offset_max=-24,-20
  tp.delay_start,tp.hold_time,tp.delay_end=2/30,0.34,4/30
  tp.modifier.use_mod_offset=false
  tp.fx_start,tp.fx_end="controller_kr5_panda_fire_fx","controller_kr5_panda_fire_fx"
end
local function cast_effect(s,w,owner,cast)
  local color,rank,stats=cast.color,cast.rank,cast.stats
  if color=="blue" then
    local p=cast.pos
    fx("blue",p)
    local enemies=U.find_enemies_in_range(w.entities,p,0,100,F_RANGED,F_NIGHTMARE) or {}
    for _,e in ipairs(enemies) do
      if alive(e) then
        damage(s,w,e,stats,rank,owner)
        local m=E:create_entity("mod_kr5_panda_stun")
        m.modifier.source_id,m.modifier.target_id=s.id,e.id
        simulation:queue_insert_entity(m)
      end
    end
  elseif color=="green" then
    local e=candidates(s,w,color,rank)[1]
    if e then
      local shot=E:create_entity("bullet_tower_pandas_green_kr5_lvl"..owner.tower.level)
      local b=shot.bullet
      shot.pos.x,shot.pos.y=s.pos.x+(e.pos.x<s.pos.x and -40 or 40),s.pos.y+20
      b.from,b.to={x=shot.pos.x,y=shot.pos.y},{x=e.pos.x,y=e.pos.y}
      b.source_id,b.target_id,b.damage_factor=s.id,e.id,owner.tower.damage_factor or 1
      b.damage_min,b.damage_max=val(stats,"damage_min",rank,20),val(stats,"damage_max",rank,25)
      b.fixed_speed=360
      shot.kr5_bounces=val(stats,"max_bounces",rank,2)
      shot.kr5_bounce_range,shot.kr5_bounce_factor=200,1
      shot.kr5_bounce_speed=1.25
      simulation:queue_insert_entity(shot)
    end
  else
    local list=candidates(s,w,color,rank)
    if #list>0 then fx("floor",s.pos) end
    for i=1,math.min(5,#list) do
      local e=list[i]
      damage(s,w,e,stats,rank,owner)
      local m=E:create_entity("mod_kr5_panda_teleport")
      m.modifier.source_id,m.modifier.target_id=s.id,e.id
      m.begin_wait=math.random()*0.2
      simulation:queue_insert_entity(m)
    end
  end
end
function M.soldier(s,w)
  local owner=s.soldier and w.entities[s.soldier.tower_id]
  local cast=s.kr5_panda_cast
  if not alive(s) or not owner or owner.pending_removal then
    s.kr5_panda_cast=nil
    return
  end
  if s.unit then
    local previous=s.kr5_panda_owner_factor or 1
    local factor=owner.tower.damage_factor or 1
    s.unit.damage_factor=(s.unit.damage_factor or 1)/previous*factor
    s.kr5_panda_owner_factor=factor
  end
  local now=w.tick_ts
  if cast then
    if s.unit and s.unit.is_stunned then
      s.kr5_panda_cast=nil
      return
    end
    if cast.color=="blue" then
      while cast.next_strike<=#cast.shoot_times and now+1e-6>=cast.started+cast.shoot_times[cast.next_strike] do
        thunder_strike(s,w,owner,cast,cast.next_strike)
        cast.next_strike=cast.next_strike+1
      end
    elseif not cast.fired and now>=cast.release then
      cast_effect(s,w,owner,cast)
      cast.fired=true
    end
    if now>=cast.finish then
      s.kr5_panda_cast=nil
      U.animation_start(s,"idle",nil,now,true,1,true)
    end
    return
  end
  local color=s.kr5_panda_color
  local p=color and owner.powers and owner.powers[skill[color]]
  if not p or p.level<1 or owner.tower.blocked or (s.unit and s.unit.is_stunned) then return end
  if s.kr5_panda_rank~=p.level then s.kr5_panda_rank=p.level;s.kr5_panda_ready=now end
  if now<(s.kr5_panda_ready or 0) then return end
  local list=candidates(s,w,color,p.level)
  local target
  if color=="blue" then
    local stats=p.kr5_stats
    target=crowded(list,s.pos,val(stats,"range",p.level,180),val(stats,"damage_area",p.level,100)*0.8,
      val(stats,"min_targets",p.level,2))
  else target=list[1] end
  if not target then s.kr5_panda_ready=now+10/30;return end
  local delay=({blue=15,green=15,red=17})[color]/30
  local target_pos=target.pos or target
  U.animation_start(s,"skill",target_pos.x<s.pos.x,now,false,1,true)
  local sp=s.render.sprites[1]
  local finish=now+math.max(delay+0.1,art.duration(sp,"skill"))
  local cast={color=color,rank=p.level,stats=p.kr5_stats,pos={x=target_pos.x,y=target_pos.y},
    started=now,release=now+delay,finish=finish}
  if color=="blue" then cast.shoot_times={15/30,19/30,23/30};cast.next_strike=1;cast.finish=math.max(finish,now+23/30) end
  s.kr5_panda_cast=cast
  s.kr5_panda_ready=now+val(p.kr5_stats,"cooldown",p.level,15)
  sound(sound_key[color])
end
return M
