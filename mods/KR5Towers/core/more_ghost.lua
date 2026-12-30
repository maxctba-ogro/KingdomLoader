-- Grim Wraiths combat bonuses, death souls and their projectile.
local M={}
local E,U=require("entity_db"),require("utils")
local art=require("mods.KR5Towers.core.more_combat_art")
local value=require("mods.KR5Towers.core.more_skills").value
local yield=coroutine.yield
local function alive(e) return e and e.health and not e.health.dead and (e.health.hp or 1)>0 end
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerGhost"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function modifier(w,e,kind,factor,duration,owner)
  local field=kind=="combat" and "kr5_ghost_combat" or "kr5_ghost_weak"
  local old=e[field]
  if old then
    old.modifier.ts=w.tick_ts
    if old.kr5_factor~=factor then
      if old.kr5_applied then e.unit.damage_factor=(e.unit.damage_factor or 1)/old.kr5_factor*factor end
      old.kr5_factor=factor
    end
    return old
  end
  local c=E:create_entity("modifier_kr5_ghost_"..kind)
  c.modifier.source_id,c.modifier.target_id,c.modifier.ts,c.modifier.duration=owner,e.id,w.tick_ts,duration
  c.kr5_target,c.kr5_factor,c.kr5_field=e,factor,field
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  e[field]=c
  simulation:queue_insert_entity(c)
  return c
end
function M.mod_insert(c,w)
  local e=c.kr5_target
  if not alive(e) or not e.unit or (c.kr5_field=="kr5_ghost_weak" and e.vis and bit.band(e.vis.bans or 0,F_MOD)~=0) then
    if e and e[c.kr5_field]==c then e[c.kr5_field]=nil end
    return false
  end
  e.unit.damage_factor=(e.unit.damage_factor or 1)*c.kr5_factor
  c.kr5_applied=true
  c.modifier.ts=w.tick_ts
  if c.render then
    for _,s in ipairs(c.render.sprites) do
      s.ts=w.tick_ts
      if s.size_names and e.unit.size then s.name=s.size_names[e.unit.size] or s.name end
    end
  end
  return true
end
function M.mod_update(c,w)
  local e=c.kr5_target
  while alive(e) and w.entities[e.id]==e and w.tick_ts-c.modifier.ts<c.modifier.duration do
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    yield()
  end
  simulation:queue_remove_entity(c)
end
function M.mod_remove(c,w)
  local e=c.kr5_target
  if e and e.unit and c.kr5_applied then e.unit.damage_factor=(e.unit.damage_factor or 1)/c.kr5_factor end
  if e and e[c.kr5_field]==c then e[c.kr5_field]=nil end
  c.kr5_applied=nil
  return true
end
function M.tower(t,w)
  local b=t.barrack
  local last=w.tick_ts-0.5
  local fx_until
  local signal=require("hump.signal")
  local function rally(s,i)
    local pos,center=U.rally_formation_position(i,b,b.max_soldiers,b.rally_angle_offset)
    s.nav_rally.pos,s.nav_rally.center,s.nav_rally.new=pos,center,true
  end
  while true do
    local now=w.tick_ts
    if fx_until and now>=fx_until then t.render.sprites[4].hidden=true;fx_until=nil end
    if not b.rally_pos then
      local p=t.tower.default_rally_pos or t.pos
      b.rally_pos={x=p.x,y=p.y}
    end
    if b.rally_new then
      b.rally_new=false
      signal.emit("rally-point-changed",t)
      for i,s in ipairs(b.soldiers) do if not s.health.dead then rally(s,i) end end
    end
    if not t.tower.blocked and not fx_until and now-last>=0.5 then
      for i=1,b.max_soldiers do
        local s=b.soldiers[i]
        if not s or (s.health.dead and not w.entities[s.id]) then
          s=E:create_entity(b.soldier_type)
          s.soldier.tower_id,s.soldier.tower_soldier_idx=t.id,i
          s.kr5_ghost_spawn=true
          local o=b.respawn_offset or {x=0,y=0}
          s.pos.x,s.pos.y=t.pos.x+o.x,t.pos.y+o.y
          rally(s,i)
          b.soldiers[i]=s
          simulation:queue_insert_entity(s)
          signal.emit("tower-spawn",t,s)
          sound("SpawnUnit")
          local fx=t.render.sprites[4]
          fx.hidden=false
          U.animation_start(t,"idle",nil,now,false,4,true)
          fx_until=now+math.max(0.1,art.duration(fx,"idle"))
          last=now
          break
        end
      end
    end
    yield()
  end
end
function M.trail(c,w)
  local s=c.render.sprites[1]
  U.animation_start(c,"idle",nil,w.tick_ts,true,1,true)
  while c.kr5_target and w.entities[c.kr5_target.id]==c.kr5_target and not c.kr5_landed do
    c.pos.x,c.pos.y=c.kr5_target.pos.x,c.kr5_target.pos.y
    yield()
  end
  local finish=w.tick_ts+0.4
  while w.tick_ts<finish do
    s.alpha=math.max(0,255*(finish-w.tick_ts)/0.4)
    yield()
  end
  simulation:queue_remove_entity(c)
end
function M.spawn(s,w)
  if not s.kr5_ghost_spawn then return end
  s.kr5_ghost_spawn=nil
  if not s.nav_rally or not s.nav_rally.pos then return end
  local from={x=s.pos.x,y=s.pos.y}
  local dest={x=s.nav_rally.pos.x,y=s.nav_rally.pos.y}
  local sp=s.render.sprites[1]
  local bans=s.vis and s.vis.bans
  local click=s.ui and s.ui.can_click
  sp.hidden=true
  if s.vis then s.vis.bans=F_ALL end
  if s.ui then s.ui.can_click=false end
  local trail=E:create_entity("controller_kr5_ghost_trail")
  trail.kr5_target=s
  trail.pos.x,trail.pos.y=from.x,from.y
  simulation:queue_insert_entity(trail)
  local start=w.tick_ts
  while w.tick_ts-start<1 do
    local k=math.min(1,w.tick_ts-start)
    s.pos.x=from.x+(dest.x-from.x)*k
    s.pos.y=from.y+(dest.y-from.y)*k+315*k*(1-k)
    yield()
  end
  s.pos.x,s.pos.y=dest.x,dest.y
  trail.kr5_landed=true
  local fx=E:create_entity("controller_kr5_ghost_spawn")
  fx.pos.x,fx.pos.y=dest.x,dest.y
  simulation:queue_insert_entity(fx)
  local reveal=w.tick_ts+8/30
  while w.tick_ts<reveal do yield() end
  sp.hidden=false
  if s.vis then s.vis.bans=bans end
  if s.ui then s.ui.can_click=click end
  U.animation_start(s,"spawn",nil,w.tick_ts,false,1,true)
  local finish=w.tick_ts+math.max(0.1,art.duration(sp,"spawn"))
  while w.tick_ts<finish do yield() end
end
function M.soldier(s,w)
  if not s.soldier then return end
  local owner=w.entities[s.soldier.tower_id]
  local attack=s.melee and s.melee.attacks[1]
  if owner and owner.tower and attack then
    local base=s.kr5_ghost_base_attack
    if not base then base={attack.damage_min,attack.damage_max};s.kr5_ghost_base_attack=base end
    local factor=owner.tower.damage_factor or 1
    attack.damage_min,attack.damage_max=base[1]*factor,base[2]*factor
  end
  local p=owner and owner.powers and owner.powers.extra_damage
  local now=w.tick_ts
  s.kr5_ghost_idle_ts=s.kr5_ghost_idle_ts or now
  if not s.soldier.target_id then
    s.kr5_ghost_idle_ts=now
  elseif p and p.level>0 and now-s.kr5_ghost_idle_ts>=value(p.kr5_stats,{"cooldown_start"},p.level,5) then
    local first=not s.kr5_ghost_combat
    modifier(w,s,"combat",value(p.kr5_stats,{"damage_factor"},p.level,1.5),
      value(p.kr5_stats,{"duration"},p.level,8),s.id)
    if first then sound("ExtraDamageCast") end
  end
  local soul=owner and owner.powers and owner.powers.soul_attack
  if not alive(s) and not s.kr5_ghost_soul_sent then
    s.kr5_ghost_soul_sent=true
    if soul and soul.level>0 then
      local c=E:create_entity("controller_kr5_ghost_soul")
      c.pos.x,c.pos.y=s.pos.x,s.pos.y
      c.kr5_rank,c.kr5_stats,c.kr5_owner=soul.level,soul.kr5_stats,owner.id
      simulation:queue_insert_entity(c)
      sound("SoulAttackTravel")
    end
  end
end
function M.soul(c,w)
  local sprite=c.render.sprites[1]
  sprite.hidden=true
  local start=w.tick_ts+16/30
  while w.tick_ts<start do yield() end
  sprite.hidden=false
  U.animation_start(c,"idle",nil,w.tick_ts,false,1,true)
  local finish=w.tick_ts+math.max(0.1,art.duration(sprite,"idle"))
  while w.tick_ts<finish do yield() end
  local enemy=U.find_random_enemy(w.entities,c.pos,0,2*value(c.kr5_stats,{"range"},c.kr5_rank,120),F_ENEMY,F_FLYING)
  if enemy then
    local b=E:create_entity("bullet_kr5_ghost_soul")
    b.pos.x,b.pos.y=c.pos.x,c.pos.y+75
    b.bullet.from={x=b.pos.x,y=b.pos.y}
    b.bullet.to={x=enemy.pos.x,y=enemy.pos.y}
    b.bullet.target_id=enemy.id
    b.kr5_rank,b.kr5_stats,b.kr5_owner=c.kr5_rank,c.kr5_stats,c.kr5_owner
    simulation:queue_insert_entity(b)
    sound("SoulAttackCast")
  end
  simulation:queue_remove_entity(c)
end
function M.projectile(b,w)
  local shot,s=b.bullet,b.render.sprites[1]
  local speed=30
  local target=shot.target_id
  local end_ts=w.tick_ts+8
  while w.tick_ts<end_ts do
    local e=target and w.entities[target]
    if not alive(e) or not e.vis or bit.band(e.vis.bans or 0,F_RANGED or 0)~=0 then
      target=nil
    elseif e then
      local off=e.unit and e.unit.hit_offset
      local x,y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
      local d=math.max(math.abs(x-shot.to.x),math.abs(y-shot.to.y))
      if d>(shot.max_track_distance or (REF_H or 768)/12) then target=nil
      else shot.to.x,shot.to.y=x,y end
    end
    local dx,dy=shot.to.x-b.pos.x,shot.to.y-b.pos.y
    local dist=math.sqrt(dx*dx+dy*dy)
    local dt=w.tick_length or 1/30
    if dist<=math.max(1,speed*dt) then
      if target and alive(e) then
        local d=E:create_entity("damage")
        d.source_id,d.target_id,d.xp_dest_id=b.id,e.id,b.kr5_owner
        d.value,d.damage_type,d.track_damage=value(b.kr5_stats,{"damage_min"},b.kr5_rank,60),DAMAGE_TRUE,true
        w.damage_queue[#w.damage_queue+1]=d
        if not e.vis.bans or bit.band(e.vis.bans,F_MOD)==0 then
          modifier(w,e,"weak",value(b.kr5_stats,{"damage_factor"},b.kr5_rank,0.5),
            value(b.kr5_stats,{"damage_factor_duration"},b.kr5_rank,5),b.kr5_owner)
          if E.entities.mod_slow then
            local slow=E:create_entity("mod_slow")
            slow.modifier.source_id,slow.modifier.target_id,slow.modifier.duration=b.kr5_owner,e.id,
              value(b.kr5_stats,{"slow_duration"},b.kr5_rank,5)
            slow.slow.factor=value(b.kr5_stats,{"slow_factor"},b.kr5_rank,0.6)
            simulation:queue_insert_entity(slow)
          end
        end
        local fx=E:create_entity("controller_kr5_ghost_hit")
        fx.pos.x,fx.pos.y=e.pos.x,e.pos.y
        simulation:queue_insert_entity(fx)
        sound("SoulAttackImpact")
      end
      break
    end
    speed=math.min(300,speed+30*math.ceil(speed/30*0.1)*dt*30)
    local step=math.min(dist,speed*dt)
    b.pos.x,b.pos.y=b.pos.x+dx/dist*step,b.pos.y+dy/dist*step
    s.r=math.atan2(dy,dx)
    yield()
  end
  simulation:queue_remove_entity(b)
end
function M.hit(c,w)
  U.animation_start(c,"idle",nil,w.tick_ts,false,1,true)
  local finish=w.tick_ts+math.max(0.1,art.duration(c.render.sprites[1],"idle"))
  while w.tick_ts<finish do yield() end
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.controller_kr5_ghost_soul then return end
  local soul=db:register_t("controller_kr5_ghost_soul","controller_kr5_more_buff")
  db:add_comps(soul,"render")
  local s=db:clone_c("sprite")
  s.prefix,s.name,s.animated,s.loop="kr5_ghost_tower_soul_skill","idle",true,false
  soul.render.sprites={s}
  soul.main_script.update=M.soul
  local shot=db:register_t("bullet_kr5_ghost_soul","bullet_archers_lvl1")
  shot.main_script.insert,shot.main_script.remove,shot.main_script.update=nil,nil,M.projectile
  local sp=db:clone_c("sprite")
  sp.name,sp.animated,sp.z="kr5_ghost_tower_soul_skill_projectile",false,Z_BULLETS
  shot.render.sprites={sp}
  local hit=db:register_t("controller_kr5_ghost_hit","controller_kr5_more_buff")
  db:add_comps(hit,"render")
  local fx=db:clone_c("sprite")
  fx.prefix,fx.name,fx.animated="kr5_ghost_tower_soul_skill_hit_fx","idle",true
  hit.render.sprites={fx}
  hit.main_script.update=M.hit
  local melee=db:register_t("controller_kr5_ghost_melee_hit","controller_kr5_ghost_hit")
  melee.render.sprites[1].prefix="kr5_ghost_tower_hit_fx"
  local spawn=db:register_t("controller_kr5_ghost_spawn","controller_kr5_ghost_hit")
  spawn.render.sprites[1].prefix="kr5_ghost_tower_unit_spawn_fx"
  local trail=db:register_t("controller_kr5_ghost_trail","controller_kr5_more_buff")
  db:add_comps(trail,"render")
  local ts=db:clone_c("sprite")
  ts.prefix,ts.name,ts.animated,ts.loop="kr5_ghost_tower_spawn_trail_particle","idle",true,true
  trail.render.sprites={ts}
  trail.main_script.update=M.trail
  for _,kind in ipairs({"combat","weak"}) do
    local mod=db:register_t("modifier_kr5_ghost_"..kind,"modifier")
    db:add_comps(mod,"render")
    mod.modifier.vis_flags=kind=="weak" and F_MOD or 0
    mod.main_script.insert,mod.main_script.update,mod.main_script.remove=M.mod_insert,M.mod_update,M.mod_remove
    local a=db:clone_c("sprite")
    if kind=="combat" then
      local z=db:clone_c("sprite")
      a.prefix,a.name,a.animated,a.loop,a.z="kr5_ghost_tower_buff_skill_back","loop",true,true,Z_OBJECTS-1
      z.prefix,z.name,z.animated,z.loop,z.z="kr5_ghost_tower_buff_skill_front","loop",true,true,Z_OBJECTS
      mod.render.sprites={a,z}
    else
      a.prefix,a.name,a.animated,a.loop="kr5_ghost_tower_soul_skill_enemy_fx","small",true,true
      a.size_names={"small","medium","large"}
      mod.render.sprites={a}
    end
  end
end
return M