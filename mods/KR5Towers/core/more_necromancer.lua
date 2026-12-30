-- Necromancer stockpiles skulls and raises soldiers from cursed enemies.
local M={}
local E,U,P=require("entity_db"),require("utils"),require("path_db")
local art=require("mods.KR5Towers.core.more_combat_art")
local value=require("mods.KR5Towers.core.more_skills").value
local yield=coroutine.yield
local excluded={
  enemy_acolyte_tentacle=true,enemy_lesser_sister_nightmare=true,enemy_spiderling=true,
  enemy_armored_nightmare=true,enemy_glareling=true,enemy_specter=true,
  enemy_animated_armor=true,enemy_darksteel_shielder=true,enemy_surveillance_sentry=true
}
local offsets={
  {{20,63},{-20,63},{-36,38},{36,38}},
  {{20,68},{-20,68},{-36,43},{36,43}},
  {{20,80},{-20,80},{-36,58},{36,58}},
  {{20,95},{-20,95},{-36,75},{36,75}}
}
local starts={{-15,75},{-15,85},{-15,92},{-15,105}}
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerNecromancer"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function dist(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
local function alive(e) return e and e.health and not e.health.dead and (e.health.hp or 1)>0 end
local function emit(w,kind,pos,flip)
  local c=E:create_entity("controller_kr5_necro_fx")
  c.pos.x,c.pos.y=pos.x,pos.y
  c.kr5_kind=kind
  c.kr5_flip=flip
  simulation:queue_insert_entity(c)
end
function M.fx(c,w)
  local s=c.render.sprites[1]
  s.prefix="kr5_necromancer_tower_"..(c.kr5_kind=="spawn" and "skull_projectile_spawn_FX" or
    c.kr5_kind=="hit" and "skull_projectile_hit_FX" or
    c.kr5_kind=="rider_side" and "death_rider_start_walk_FX_side" or
    c.kr5_kind=="rider_front" and "death_rider_start_walk_FX_front" or
    c.kr5_kind=="rider_back" and "death_rider_start_walk_FX_back" or "skull_projectile_hit_FX")
  s.z=c.kr5_kind:find("rider",1,true) and Z_OBJECTS or Z_BULLETS
  U.animation_start(c,"idle",c.kr5_flip,w.tick_ts,false,1,true)
  local until_ts=w.tick_ts+math.max(0.15,art.duration(s,"idle"))
  while w.tick_ts<until_ts do yield() end
  simulation:queue_remove_entity(c)
end
local function curse_eligible(e)
  return e and e.unit and e.vis and e.health and not excluded[e.template_name] and
    bit.band(e.vis.flags,bit.bor(F_FLYING,F_NIGHTMARE))==0 and bit.band(e.vis.bans or 0,F_MOD)==0
end
function M.curse(t,w,e)
  if not curse_eligible(e) then return end
  local old=e.kr5_necro_curse
  if old and old.modifier then
    old.modifier.ts=w.tick_ts
    return
  end
  local c=E:create_entity("modifier_kr5_necro_curse")
  c.modifier.source_id,c.modifier.target_id,c.modifier.duration=t.id,e.id,3
  c.kr5_level=t.tower.level
  c.kr5_target=e
  c.kr5_duration=3
  e.kr5_necro_curse=c
  simulation:queue_insert_entity(c)
end
function M.curse_insert(c,w)
  local e=c.kr5_target or w.entities[c.modifier.target_id]
  if not curse_eligible(e) then
    if e and e.kr5_necro_curse==c then e.kr5_necro_curse=nil end
    return false
  end
  c.kr5_target=e
  e.kr5_necro_curse=c
  c.modifier.duration=c.kr5_duration or c.modifier.duration or 3
  c.modifier.ts=w.tick_ts
  if c.kr5_silence and e.enemy then
    if not c.kr5_prev_can_do_magic_set then
      c.kr5_prev_can_do_magic=e.enemy.can_do_magic
      c.kr5_prev_can_do_magic_set=true
    end
    e.enemy.can_do_magic=false
  end
  local big=e.unit.size==UNIT_SIZE_MEDIUM or e.unit.size==UNIT_SIZE_LARGE
  local s,d=c.render.sprites[1],c.render.sprites[2]
  s.prefix,s.name="kr5_necromancer_tower_curse"..(big and "_big" or ""),"idle"
  s.animated,s.loop=true,true
  d.name,d.animated="kr5_necromancer_tower_curse_decal"..(big and "_big" or ""),true
  d.z=Z_DECALS
  s.ts,d.ts=w.tick_ts,w.tick_ts
  c.kr5_inserted=true
  return true
end
function M.curse_update(c,w)
  local e=c.kr5_target
  while e and alive(e) and w.entities[e.id]==e and w.tick_ts-c.modifier.ts<c.modifier.duration do
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    local s=c.render.sprites[1]
    local off=e.unit and e.unit.mod_offset
    if off then s.offset={x=off.x,y=off.y} end
    if e.render and e.render.sprites[1] then s.flip_x=e.render.sprites[1].flip_x end
    yield()
  end
  simulation:queue_remove_entity(c)
end
local function soldiers(w,t,golem)
  local list={}
  for _,s in pairs(w.entities) do
    if s.kr5_necro_skeleton and s.soldier and s.soldier.tower_id==t.id and
      (s.kr5_golem or false)==golem and alive(s) and not s.pending_removal then list[#list+1]=s end
  end
  return list
end
local function oldest(list)
  local best
  for _,s in ipairs(list) do
    if not best or ((best.soldier.target_id and not s.soldier.target_id) or
      ((not best.soldier.target_id)==(not s.soldier.target_id) and (s.kr5_spawn_time or 0)<(best.kr5_spawn_time or 0))) then best=s end
  end
  return best
end
function M.spawn(w,e,level)
  local golem=e.unit.size==UNIT_SIZE_MEDIUM or e.unit.size==UNIT_SIZE_LARGE
  local owner,own_count
  for _,t in pairs(w.entities) do
    if t.kr5_more_id=="necromancer" and t.tower and not t.pending_removal and
      U.is_inside_ellipse(e.pos,t.pos,t.attacks.range*1.1) then
      local count=#soldiers(w,t,golem)
      if not own_count or count<own_count or (count==own_count and t.id<owner.id) then owner,own_count=t,count end
    end
  end
  if not owner then return end
  local cap=golem and 1 or ({2,3,4,5})[owner.tower.level]
  if own_count>=cap then
    local old=oldest(soldiers(w,owner,golem))
    if old then old.health.hp=0 end
  end
  if not golem then
    local all={}
    for _,s in pairs(w.entities) do
      if s.kr5_necro_skeleton and not s.kr5_golem and alive(s) and s.soldier then all[#all+1]=s end
    end
    if #all>=30 and own_count<cap then local old=oldest(all);if old then old.health.hp=0 end end
  end
  local kind=golem and "necromancer_golem" or "necromancer"
  local s=E:create_entity("soldier_"..kind.."_kr5_lvl"..(level or owner.tower.level))
  s.pos.x,s.pos.y=e.pos.x,e.pos.y
  s.soldier.tower_id=owner.id
  s.kr5_necro_owner_data=owner.tower_upgrade_persistent_data
  s.kr5_necro_skeleton,s.kr5_golem,s.kr5_spawn_time=true,golem,w.tick_ts
  s.kr5_spawn_at=w.tick_ts+((e.health and e.health.dead_lifetime) or 1)+((e.unit and e.unit.fade_time_after_death) or 0)
  simulation:queue_insert_entity(s)
  return s
end
function M.curse_remove(c,w)
  local e=c.kr5_target
  if c.kr5_silence and e and e.enemy and c.kr5_prev_can_do_magic_set then
    e.enemy.can_do_magic=c.kr5_prev_can_do_magic
  end
  if e and e.kr5_necro_curse==c then e.kr5_necro_curse=nil end
  if e and e.health and e.health.dead and e.unit and
    bit.band(e.health.last_damage_types or 0,bit.bor(DAMAGE_EAT or 0,DAMAGE_NO_SPAWNS or 0))==0 then
    if not c.kr5_resolved then c.kr5_resolved=true;M.spawn(w,e,c.kr5_level) end
  end
  return true
end
function M.silence(t,w,e)
  if not curse_eligible(e) or not e.enemy then return end
  local c=e.kr5_necro_curse
  if not c or not c.modifier then
    M.curse(t,w,e)
    c=e.kr5_necro_curse
  end
  if not c then return end
  c.kr5_silence=true
  c.kr5_duration=1
  c.modifier.duration=1
  c.modifier.ts=w.tick_ts
  if c.render then
    if not c.kr5_inserted then return end
  end
  if not c.kr5_prev_can_do_magic_set then
    c.kr5_prev_can_do_magic=e.enemy.can_do_magic
    c.kr5_prev_can_do_magic_set=true
  end
  e.enemy.can_do_magic=false
end
function M.empower(w,e,factor)
  local old=e.kr5_necro_empower
  if old then
    if old.kr5_factor~=factor then
      if old.kr5_applied then e.unit.damage_factor=(e.unit.damage_factor or 1)/old.kr5_factor*factor end
      old.kr5_factor=factor
    end
    old.modifier.ts=w.tick_ts
    return
  end
  local c=E:create_entity("modifier_kr5_necro_empower")
  c.modifier.target_id,c.modifier.duration,c.modifier.ts=e.id,1,w.tick_ts
  c.kr5_target,c.kr5_factor=e,factor
  e.kr5_necro_empower=c
  simulation:queue_insert_entity(c)
end
function M.empower_insert(c,w)
  local e=c.kr5_target
  if not alive(e) or not e.unit then if e and e.kr5_necro_empower==c then e.kr5_necro_empower=nil end;return false end
  e.unit.damage_factor=(e.unit.damage_factor or 1)*c.kr5_factor
  c.kr5_applied=true
  c.modifier.ts=w.tick_ts
  return true
end
function M.empower_update(c,w)
  while alive(c.kr5_target) and w.tick_ts-c.modifier.ts<c.modifier.duration do yield() end
  simulation:queue_remove_entity(c)
end
function M.empower_remove(c)
  local e=c.kr5_target
  if e and e.unit and c.kr5_applied then e.unit.damage_factor=(e.unit.damage_factor or 1)/c.kr5_factor end
  if e and e.kr5_necro_empower==c then e.kr5_necro_empower=nil end
  c.kr5_applied=nil
  return true
end


local function stock_art(t,count,now)
  local sprites=t.render.sprites
  for i=1,4 do
    local index=6+i
    local s=sprites[index]
    if not s then
      s=E:clone_c("sprite")
      s.prefix,s.name,s.animated,s.loop="kr5_necromancer_tower_skull_projectile","idle",true,true
      s.z=Z_OBJECTS
      s.hidden,s.ts=true,now
      sprites[index]=s
    end
    local o=offsets[t.tower.level][i]
    s.offset={x=o[1],y=o[2]}
    s.sort_y_offset=i>=3 and -40*t.tower.level or -40-10*t.tower.level
    s.flip_x=i==2 or i==3
    if i<=count and s.hidden then s.ts=now end
    s.hidden=i>count
  end
end
local function pose(t,name,now,loop,index)
  U.animation_start(t,name,nil,now,loop,index,true)
end
local function aim(e,seconds)
  local p=e.pos
  if e.nav_path and P.predict_enemy_node_advance and P.node_pos then
    local n=e.nav_path
    p=P:node_pos(n.pi,n.spi or 1,n.ni+P:predict_enemy_node_advance(e,seconds)) or p
  end
  local o=e.unit and e.unit.hit_offset or {x=0,y=0}
  return {x=p.x+(o.x or 0),y=p.y+(o.y or 0)}
end
function M.launch(t,w,e,origin)
  local s=E:create_entity(t.attacks.list[1].bullet)
  local b=s.bullet
  local p=aim(e,11/30)
  s.pos.x,s.pos.y=t.pos.x+origin[1],t.pos.y+origin[2]
  b.from,b.to={x=s.pos.x,y=s.pos.y},p
  b.source_id,b.target_id,b.damage_factor=t.id,e.id,t.tower.damage_factor or 1
  s.kr5_roll=math.ceil(b.damage_min+math.random()*(b.damage_max-b.damage_min))
  s.kr5_level=t.tower.level
  s.kr5_origin={x=p.x,y=p.y}
  local d=E:create_entity("damage")
  d.value,d.damage_type=math.max(1,math.ceil(s.kr5_roll*b.damage_factor)),DAMAGE_MAGICAL
  local predicted=U.predict_damage and U.predict_damage(e,d) or d.value
  simulation:queue_insert_entity(s)
  sound("BasicAttack")
  return predicted or d.value
end
function M.skull(s,w)
  local b,sp=s.bullet,s.render.sprites[1]
  local vx,vy=0,90
  local start=w.tick_ts
  local target=b.target_id
  local limit=start+8
  pose(s,"idle",start,true,1)
  while w.tick_ts<limit do
    local e=target and w.entities[target]
    if e and alive(e) and e.vis and bit.band(e.vis.bans or 0,F_RANGED)==0 then
      local p=aim(e,0)
      if math.max(math.abs(p.x-b.to.x),math.abs(p.y-b.to.y))>50 then target=nil end
    else target=nil end
    local dx,dy=b.to.x-s.pos.x,b.to.y-s.pos.y
    local length=math.sqrt(dx*dx+dy*dy)
    local dt=w.tick_length or 1/30
    if length<=math.max(8,360*dt) then
      if target and e and alive(e) then
        local owner=w.entities[b.source_id]
        if owner and owner.tower then M.curse(owner,w,e) end
        local d=E:create_entity("damage")
        d.source_id,d.target_id,d.xp_dest_id=s.id,e.id,b.source_id
        d.value,d.damage_type,d.track_damage=math.max(1,math.ceil(s.kr5_roll*(b.damage_factor or 1))),DAMAGE_MAGICAL,true
        w.damage_queue[#w.damage_queue+1]=d
        sound("BasicAttackHit")
      end
      s.pos.x,s.pos.y=b.to.x,b.to.y
      emit(w,"hit",s.pos)
      simulation:queue_remove_entity(s)
      return
    end
    local wantx,wanty=360*dx/length,360*dy/length
    local ax,ay=wantx-vx,wanty-vy
    local a=math.sqrt(ax*ax+ay*ay)
    local step=math.min(1,3000*dt/math.max(a,0.001))
    vx,vy=vx+ax*step,vy+ay*step
    if w.tick_ts-start<0.1 then vy=vy+3000*dt*(1-(w.tick_ts-start)) end
    local speed=math.sqrt(vx*vx+vy*vy)
    if speed>360 then vx,vy=vx*360/speed,vy*360/speed end
    s.pos.x,s.pos.y=s.pos.x+vx*dt,s.pos.y+vy*dt
    sp.r=math.atan2(vy,vx)
    yield()
  end
  simulation:queue_remove_entity(s)
end
local function find(t,w,range,pred,bans,filter)
  return U.find_foremost_enemy(w.entities,t.pos,0,range,pred,F_RANGED,bans or F_NIGHTMARE,filter)
end
local function ground_path(e,seconds,check_terrain)
  local n=e and e.nav_path
  if not n or not P.predict_enemy_node_advance or not P.node_pos then return e and e.pos end
  return P:node_pos(n.pi,check_terrain and n.spi or 1,n.ni+P:predict_enemy_node_advance(e,seconds)) or e.pos
end
local function skill_target(t,w,name)
  local p=t.powers and t.powers[name]
  if not p or p.level<=0 then return end
  local range=name=="skill_debuff" and 200 or 180
  local bans=name=="skill_debuff" and F_NIGHTMARE or bit.bor(F_FLYING,F_NIGHTMARE)
  local function terrain(e)
    if name~="skill_debuff" then return true end
    local grid=package.loaded.grid_db
    local pos=ground_path(e,2.9,true)
    if not grid or not grid.cell_type or not pos then return true end
    return bit.band(grid:cell_type(pos.x,pos.y),bit.bor(TERRAIN_CLIFF or 0,TERRAIN_WATER or 0))==0
  end
  local e,list=find(t,w,range,2+(name=="skill_debuff" and 27/30 or 0),bans,terrain)
  if e and list and #list>=2 then return e end
end
local function begin_skill(t,w,state,name,e)
  local clip=name=="skill_debuff" and "mark_of_silence" or "call_death_rider"
  pose(t,clip,w.tick_ts,false,3)
  t.render.sprites[5].hidden=false
  pose(t,clip,w.tick_ts,false,5)
  state.last_power=w.tick_ts
  state.power_ts[name]=w.tick_ts
  t.kr5_necro_action={kind=name,target=e,at=w.tick_ts+27/30,
    done=w.tick_ts+math.max(27/30,art.duration(t.render.sprites[3],clip))}
end
local function release_skill(t,w,a)
  local e=a.target
  local pos=ground_path(e,2)
  if not pos then return end
  local c=E:create_entity(a.kind=="skill_debuff" and "controller_kr5_necro_totem" or "controller_kr5_necro_rider")
  c.pos.x,c.pos.y=pos.x,pos.y
  local p=t.powers[a.kind]
  c.kr5_owner,c.kr5_rank,c.kr5_stats=t.id,p.level,p.kr5_stats
  c.kr5_until=w.tick_ts+value(p.kr5_stats,{"aura_duration","duration"},p.level,a.kind=="skill_debuff" and 10 or 5)
  if e.nav_path then c.kr5_path={pi=e.nav_path.pi,spi=1,ni=e.nav_path.ni+P:predict_enemy_node_advance(e,2)} end
  simulation:queue_insert_entity(c)
  sound(a.kind=="skill_debuff" and "SigilOfSilence" or "DeathRider")
end
function M.tower(t,w)
  local persist=t.tower_upgrade_persistent_data
  local state=persist.kr5_necro
  if not state then
    state={stock=0,last_basic=w.tick_ts-1.5+5/30,last_power=w.tick_ts-2,power_ts={}}
    persist.kr5_necro=state
  end
  state.owner=t.id
  for _,s in pairs(w.entities) do
    if s.kr5_necro_owner_data==persist and s.soldier then s.soldier.tower_id=t.id end
  end
  stock_art(t,state.stock,w.tick_ts)
  pose(t,"idle",w.tick_ts,true,3)
  t.render.sprites[5].hidden=true
  t.render.sprites[4].alpha=0
  while state.owner==t.id do
    local now=w.tick_ts
    local a=t.kr5_necro_action
    local e=find(t,w,t.attacks.range,11/30)
    local back=e and e.pos.y>=t.pos.y+50
    local smoke=t.render.sprites[4]
    smoke.alpha=math.max(0,math.min(255,(smoke.alpha or 0)+(e and 1 or -1)*255*(w.tick_length or 1/30)*3))
    if t.tower.blocked then
      t.kr5_necro_action=nil
      t.render.sprites[5].hidden=true
    elseif a then
      if not a.released and now>=a.at then
        a.released=true
        if a.kind=="basic" then
          local target=find(t,w,t.attacks.range,11/30)
          if target then
            local total,count=0,math.max(1,state.stock)
            for i=1,count do
              local o=state.stock>0 and offsets[t.tower.level][i] or starts[t.tower.level]
              if state.stock>0 then state.stock=state.stock-1 end
              total=total+M.launch(t,w,target,o)
              if total>=(target.health.hp or math.huge) then break end
            end
          elseif state.stock<4 then
            state.stock=state.stock+1

            local o=offsets[t.tower.level][state.stock]
            emit(w,"spawn",{x=t.pos.x+o[1],y=t.pos.y+o[2]})
            sound("BasicAttackSummon")
          end
          stock_art(t,state.stock,w.tick_ts)
        else release_skill(t,w,a) end
      end
      if now>=a.done then
        t.kr5_necro_action=nil
        t.render.sprites[5].hidden=true
        pose(t,back and "idle_back" or "idle",now,true,3)
      end
    else
      local started=false
      if t.powers and now-state.last_power>=2 then
        for _,name in ipairs({"skill_debuff","skill_rider"}) do
          local p=t.powers[name]
          if p and p.level>0 and (not state.power_ts[name] or now-state.power_ts[name]>=p.cooldown[p.level]) then
            local target=skill_target(t,w,name)
            if target then begin_skill(t,w,state,name,target);started=true;break end
            state.power_ts[name]=now-p.cooldown[p.level]+10/30-1e-6
          end
        end
      end
      if not started and now-state.last_basic>=1.5 and (e or state.stock<4) then
        state.last_basic=now
        local clip=back and "attack_back" or "attack"
        pose(t,clip,now,false,3)
        if t.tower.level>1 then
          t.render.sprites[5].hidden=false
          pose(t,"skull_spawn",now,false,5)
        end
        t.kr5_necro_action={kind="basic",at=now+10/30,done=now+math.max(10/30,art.duration(t.render.sprites[3],clip))}
      elseif not started then
        local clip=back and "idle_back" or "idle"
        if t.render.sprites[3].name~=clip then pose(t,clip,now,true,3) end
      end
    end
    yield()
  end
end


function M.totem(c,w)
  local body,floor=c.render.sprites[1],c.render.sprites[2]
  floor.hidden=false
  floor.alpha=0
  pose(c,"start",w.tick_ts,false,1)
  local start=w.tick_ts
  local idle_at=start+math.max(0.1,art.duration(body,"start"))
  local next_tick=start
  local idle=false
  while w.tick_ts<c.kr5_until do
    if not idle and w.tick_ts>=idle_at then pose(c,"idle",w.tick_ts,true,1);idle=true end
    floor.alpha=math.min(255,255*(w.tick_ts-start)/0.5)
    if w.tick_ts>=next_tick then
      local radius=value(c.kr5_stats,{"radius"},c.kr5_rank,125)
      local owner=w.entities[c.kr5_owner]
      if owner then
        for _,e in ipairs(U.find_enemies_in_range(w.entities,c.pos,0,radius,F_MOD,F_FRIEND) or {}) do
          M.silence(owner,w,e)
        end
      end
      for _,s in pairs(w.entities) do
        if s.kr5_necro_skeleton and alive(s) and dist(s.pos,c.pos)<=radius*radius then
          M.empower(w,s,value(c.kr5_stats,{"damage_factor"},c.kr5_rank,1.5))
        end
      end
      next_tick=w.tick_ts+0.5
    end
    yield()
  end
  floor.hidden=true
  pose(c,"end",w.tick_ts,false,1)
  local finish=w.tick_ts+math.max(0.1,art.duration(body,"end"))
  while w.tick_ts<finish do yield() end
  simulation:queue_remove_entity(c)
end
function M.rider(c,w)
  local s=c.render.sprites[1]
  local path=c.kr5_path
  local ni=path and math.max(1,path.ni-3)
  local start,next_hit=w.tick_ts,w.tick_ts+10/30
  c.kr5_rider_hits={}
  pose(c,"spawn",start,false,1)
  local walking,fade=false,nil
  while w.tick_ts< c.kr5_until+0.5 do
    local now=w.tick_ts
    if now>=start+20/30 and path and P.node_pos and P.is_node_valid and P:is_node_valid(path.pi,ni) then
      local dest=P:node_pos(path.pi,path.spi or 1,ni)
      if dest then
        local dx,dy=dest.x-c.pos.x,dest.y-c.pos.y
        local length=math.sqrt(dx*dx+dy*dy)
        if length<5 then
          ni=ni-3
          if ni<10 and not fade then fade=now end
        elseif length>0 then
          local step=math.min(length,value(c.kr5_stats,{"speed"},c.kr5_rank,150)*(w.tick_length or 1/30))
          c.pos.x,c.pos.y=c.pos.x+dx*step/length,c.pos.y+dy*step/length
          local clip=math.abs(dx)>math.abs(dy) and "walk_side" or (dy<0 and "walk_back" or "walk_front")
          if not walking or s.name~=clip then
            pose(c,clip,now,true,1)
            if not walking then emit(w,clip=="walk_side" and "rider_side" or (clip=="walk_front" and "rider_front" or "rider_back"),c.pos,dx<0) end
            walking=true
          end
          s.flip_x=dx<0
        end
      end
    end
    if now>=c.kr5_until and not fade then fade=now end
    s.alpha=fade and math.max(0,255*(1-(now-fade)/0.5)) or math.min(255,255*(now-start)/0.5)
    if now>=next_hit and not fade then
      local radius=value(c.kr5_stats,{"radius"},c.kr5_rank,75)
      for _,e in ipairs(U.find_enemies_in_range(w.entities,c.pos,0,radius,F_AREA,F_FLYING) or {}) do
        if (c.kr5_rider_hits[e.id] or 0)<=now then
          local d=E:create_entity("damage")
          d.source_id,d.target_id,d.xp_dest_id=c.id,e.id,c.kr5_owner
          d.value,d.damage_type,d.track_damage=value(c.kr5_stats,{"damage_min"},c.kr5_rank,60),DAMAGE_TRUE,true
          w.damage_queue[#w.damage_queue+1]=d
          c.kr5_rider_hits[e.id]=now+3
          emit(w,"hit",e.pos)
        end
      end
      next_hit=now+5/30
    end
    if fade and now>=fade+0.5 then break end
    yield()
  end
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.modifier_kr5_necro_curse then return end
  local fx=db:register_t("controller_kr5_necro_fx","controller_kr5_more_buff")
  db:add_comps(fx,"render")
  fx.render.sprites={db:clone_c("sprite")}
  fx.main_script.update=M.fx
  local curse=db:register_t("modifier_kr5_necro_curse","modifier")
  db:add_comps(curse,"render")
  curse.modifier.vis_flags=F_MOD
  local s,d=db:clone_c("sprite"),db:clone_c("sprite")
  d.z=Z_DECALS
  curse.render.sprites={s,d}
  curse.main_script.insert,curse.main_script.update,curse.main_script.remove=M.curse_insert,M.curse_update,M.curse_remove
  local buff=db:register_t("modifier_kr5_necro_empower","modifier")
  buff.main_script.insert,buff.main_script.update,buff.main_script.remove=M.empower_insert,M.empower_update,M.empower_remove
end
return M
