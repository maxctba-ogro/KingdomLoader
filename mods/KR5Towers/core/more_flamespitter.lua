local M={}
local E,U=require("entity_db"),require("utils")
local art=require("mods.KR5Towers.core.more_combat_art")
local P=require("path_db")
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerFlamespitter"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function pos(x) return {x=x.x,y=x.y} end
local function damage(w,source,e,amount,kind)
  if not e.health or e.health.dead then return end
  local d=E:create_entity("damage")
  d.source_id,d.target_id,d.xp_dest_id=source,e.id,source
  d.damage_type,d.value,d.track_damage=kind,amount,true
  w.damage_queue[#w.damage_queue+1]=d
end
local function fx(w,point,prefix,clip,life,scale)
  local c=E:create_entity("controller_kr5_demon_fx")
  c.pos.x,c.pos.y=point.x,point.y
  local s=c.render.sprites[1]
  s.prefix,s.name,s.animated,s.loop,s.ts="kr5_dwarven_flamespitter_tower_"..prefix,clip,true,false,w.tick_ts
  if scale then s.scale={x=scale,y=scale} end
  c.kr5_until=w.tick_ts+math.max(life or 0,art.duration(s,clip))
  simulation:queue_insert_entity(c)
  return c
end
local function burn(w,source,e,seconds,amount)
  if e.vis and F_BURN and bit.band(e.vis.bans or 0,F_BURN)~=0 then return end
  local c=e.kr5_flame_burn
  if c and c.kr5_until>w.tick_ts then
    c.kr5_until=w.tick_ts+seconds
    c.kr5_damage_min,c.kr5_damage_max=amount,amount
    return
  end
  c=E:create_entity("controller_kr5_demon_burn")
  c.owner_id,c.target_id,c.seconds=source,e.id,seconds
  c.kr5_demon_burn,c.kr5_damage_min,c.kr5_damage_max=true,amount,amount
  c.kr5_until=w.tick_ts+seconds
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  c.render.sprites[1].ts=w.tick_ts
  e.kr5_flame_burn=c
  simulation:queue_insert_entity(c)
end
local function enemies(w,point,inner,outer,flags,bans)
  return U.find_enemies_in_range(w.entities,point,inner,outer,flags or F_AREA,bans or F_FRIEND) or {}
end
local function node(point,paths,subpaths,strict)
  if not P or not P.nearest_nodes then return end
  local nearest=P:nearest_nodes(point.x,point.y,paths,subpaths,strict)
  if nearest and nearest[1] then return nearest[1] end
end
local function node_pos(n,subpath)
  return P:node_pos(n[1],subpath or n[2],n[3])
end
-- The cannon has five facing directions and a different nozzle at each level.
-- KR5 uses a left-facing cannon and a pivot 20 units above the tower.
local function angle(t,p)
  return math.deg(math.atan2(p.y-t.pos.y-20,p.x-t.pos.x))%360
end
local function sector(degrees)
  local octant=math.floor((degrees+22.5)/45)%8
  return ({2,3,4,3,2,1,5,1})[octant+1],octant==0 or octant==1 or octant==7
end
function M.face(t,p,now,phase,lock)
  local goal=angle(t,p)
  local current=t.kr5_flame_angle or 225
  local delta=(goal-current+180)%360-180
  current=lock and goal or (current+math.max(-8,math.min(8,delta)))%360
  t.kr5_flame_angle=current
  local slot,flip=sector(current)
  for i,s in ipairs(t.render.sprites) do
    if s.angles and s.angles.attack and #s.angles.attack==5 and s.angles.idle then
      local name=s.angles[phase][slot]
      if s.name~=name or (not not s.flip_x)~=flip then
        local ts=phase=="attack" and s.name and s.name:match("^attack_") and s.ts
        U.animation_start(t,name,flip,now,phase=="idle",i,true)
        if ts then s.ts=ts end
      end
      if t.kr5_poses then t.kr5_poses[i]={name=s.angles.idle[slot],flip=flip,loop=true} end
      break
    end
  end
  return math.abs((goal-current+180)%360-180)<=0.5
end
function M.start(t,now)
  t.kr5_poses={}
  for i,s in ipairs(t.render.sprites) do
    if s.prefix and s.prefix:match("_dude$") then
      t.kr5_poses[i]={name="idle",flip=false,loop=true}
      U.animation_start(t,"attack",false,now,false,i,true)
    end
  end
end
function M.origin(t,e)
  local i,flip=sector(angle(t,e.pos))
  local offsets={
    {{10,55},{10,55},{10,55},{0,70},{0,45}},
    {{20,50},{20,60},{20,62},{0,75},{0,45}},
    {{20,50},{20,62},{20,62},{0,80},{0,50}},
    {{20,55},{20,62},{20,72},{0,85},{0,50}}
  }
  local o=offsets[t.tower.level][i]
  return {x=t.pos.x+(flip and o[1] or -o[1]),y=t.pos.y+o[2]},i,flip
end
-- The basic attack places a short, stationary aura on the predicted path.
function M.basic(shot,w)
  local b,s=shot.bullet,shot.render.sprites[1]
  local source=w.entities[b.source_id]
  local _,_,pred
  if source then
    _,_,pred=U.find_foremost_enemy(w.entities,source.pos,0,source.attacks and source.attacks.range or 180,0,F_RANGED,F_NIGHTMARE,
      function(e) return e.id==b.target_id end)
  end
  local n=node(pred or b.to)
  local point=n and node_pos(n,1) or pos(b.to)
  s.prefix,s.name,s.animated,s.loop="kr5_dwarven_flamespitter_tower_flamethrower_fx","in",true,false
  shot.pos.x,shot.pos.y=b.from.x,b.from.y
  local pivot=shot.kr5_flame_pivot or b.from
  s.r=math.atan2(pivot.y-b.to.y,pivot.x-b.to.x)
  s.scale={x=({1,0.9,0.8,0.7,1.1})[shot.kr5_flame_facing or 1],y=1}
  local start=w.tick_ts
  U.animation_start(shot,"in",nil,start,false,1,true)
  local loop_at=start+math.max(1/30,art.duration(s,"in"))
  local finish=start+0.5
  local next_hit=0
  while w.tick_ts<finish do
    if w.tick_ts>=loop_at then
      U.animation_start(shot,"loop",nil,w.tick_ts,true,1,true)
      loop_at=math.huge
    end
    while next_hit<0.5 and w.tick_ts-start>=next_hit do
      for _,e in ipairs(enemies(w,point,0,60,(F_RANGED or 0)+(F_AREA or 0),F_FRIEND)) do
        local factor=b.damage_factor or 1
        damage(w,b.source_id,e,math.random(math.ceil(b.damage_min*factor),math.ceil(b.damage_max*factor)),DAMAGE_TRUE)
        burn(w,b.source_id,e,3,shot.kr5_flame_level or 1)
      end
      next_hit=next_hit+0.3
    end
    coroutine.yield()
  end
  U.animation_start(shot,"out",nil,w.tick_ts,false,1,true)
  local stop=w.tick_ts+math.max(1/30,art.duration(s,"out"))
  while w.tick_ts<stop do coroutine.yield() end
  simulation:queue_remove_entity(shot)
end
-- Capture the target and path at cast start, as in the original tower.
function M.prepare(t,w,name,stats,rank)
  local max=stats.max_range
  local min=stats.min_range or 0
  local bans=(F_FRIEND or 0)+(F_FLYING or 0)+(F_NIGHTMARE or 0)+(F_CLIFF or 0)
  if name=="skill_columns" then bans=(F_NIGHTMARE or 0)+(F_CLIFF or 0) end
  local e,list,pred=U.find_foremost_enemy(w.entities,t.pos,min,max,40/30,F_AREA or F_RANGED,bans)
  if not e or not pred or not list or #list<(stats.min_targets or 1) then return end
  local n=node(pred,{e.nav_path and e.nav_path.pi})
  if not n then return end
  local plan={target=e.id,point=pos(node_pos(n,1)),positions={}}
  if name=="skill_columns" then
    local path=e.nav_path and e.nav_path.pi
    if not path then return end
    n=node(pred,{path},{1,2,3},true)
    if not n then return end
    plan.positions[1]=pos(node_pos(n))
    local last=e.nav_path.spi
    for i=2,(stats.columns or 6) do
      local ni=n[3]-(i-1)*6
      if P:is_node_valid(n[1],ni) then
        local spi=math.random(1,3)
        if spi==last then spi=spi%3+1 end
        last=spi
        plan.positions[#plan.positions+1]=pos(P:node_pos(n[1],spi,ni))
      end
    end
  end
  return plan
end
local function spawn(w,template,point)
  local c=E:create_entity(template)
  c.pos.x,c.pos.y=point.x,point.y
  simulation:queue_insert_entity(c)
  return c
end
function M.cast(t,w,name,stats,rank)
  local plan=t.kr5_flame_plan
  t.kr5_flame_plan=nil
  if not plan then return false end
  if name=="skill_bomb" then
    local c=spawn(w,"controller_kr5_flame_bomb",{x=t.pos.x+32,y=t.pos.y+40})
    c.from,c.to=pos(c.pos),pos(plan.point)
    c.source_id,c.amount,c.started=t.id,stats.damage_min[rank],w.tick_ts
    local s=c.render.sprites[1]
    s.prefix,s.name,s.animated,s.loop="kr5_dwarven_flamespitter_tower_blazing_trail_projectile","idle",true,true
    s.ts=w.tick_ts
    sound("BlazingTrailCast")
  elseif name=="skill_columns" then
    for _,point in ipairs(plan.positions) do
      local c=spawn(w,"controller_kr5_flame_column",point)
      c.origin={x=t.pos.x-20,y=t.pos.y}
      c.dest=pos(point)
      c.source_id,c.rank,c.stats,c.started=t.id,rank,stats,w.tick_ts
    end
    sound("ScorchingTorchesCast")
  end
  return true
end
local function trail(w,c)
  local n=node(c.to)
  if not n then return end
  local function patch(spi,ni)
    if not P:is_node_valid(n[1],ni) then return end
    local p=P:node_pos(n[1],spi,ni)
    fx(w,p,"blazing_trail_path_fx","idle",0.5)
    for _,e in ipairs(enemies(w,p,0,30,F_BURN or F_AREA,F_FLYING or 0)) do burn(w,c.source_id,e,5,4) end
  end
  for step=1,3 do
    patch(1,n[3]-3-step*5)
    patch(2,n[3]-3-step*4)
    patch(3,n[3]-3-step*4)
    patch(1,n[3]+3+step*5)
    patch(2,n[3]+3+step*4)
    patch(3,n[3]+3+step*4)
    if step<3 then
      local until_ts=w.tick_ts+3/30
      while w.tick_ts<until_ts do coroutine.yield() end
    end
  end
end
function M.bomb(c,w)
  local start=c.started or w.tick_ts
  local s=c.render.sprites[1]
  U.animation_start(c,"idle",nil,start,true,1,true)
  while w.tick_ts-start<40/30 do
    local k=math.min(1,(w.tick_ts-start)/(40/30))
    c.pos.x=c.from.x+(c.to.x-c.from.x)*k
    c.pos.y=c.from.y+(c.to.y-c.from.y)*k+160*k*(1-k)
    coroutine.yield()
  end
  sound("BlazingTrailImpact")
  fx(w,c.to,"blazing_trail_explosion","idle",0.5)
  for _,e in ipairs(enemies(w,c.to,0,50,F_AREA,F_FRIEND)) do damage(w,c.source_id,e,c.amount,DAMAGE_PHYSICAL) end
  trail(w,c)
  simulation:queue_remove_entity(c)
end
function M.column(c,w)
  local start=c.started or w.tick_ts
  for i=1,6 do
    local k=i/6
    local p={x=c.origin.x+(c.dest.x-c.origin.x)*k,y=c.origin.y+(c.dest.y-c.origin.y)*k}
    fx(w,p,"scorching_torches_particle","idle",10/30)
    local next_ts=start+i*2/30
    while w.tick_ts<next_ts do coroutine.yield() end
  end
  fx(w,c.dest,"scorching_torches_fx","idle",0.8,0.75)
  local hit=w.tick_ts+12/30
  while w.tick_ts<hit do coroutine.yield() end
  sound("ScorchingTorchesFlareUp")
  local a=c.stats
  for _,e in ipairs(enemies(w,c.dest,0,a.radius_in,F_AREA,F_FRIEND)) do
    damage(w,c.source_id,e,math.random(a.damage_in_min[c.rank],a.damage_in_max[c.rank]),DAMAGE_DISINTEGRATE)
    if not (e.vis and bit.band(e.vis.flags or 0,F_BOSS or 0)~=0) and E.entities.mod_stun then
      local m=E:create_entity("mod_stun")
      m.modifier.source_id,m.modifier.target_id,m.modifier.duration=c.source_id,e.id,1
      simulation:queue_insert_entity(m)
    end
  end
  for _,e in ipairs(enemies(w,c.dest,a.radius_in,a.radius_out,F_AREA,F_FRIEND)) do
    damage(w,c.source_id,e,math.random(a.damage_out_min[c.rank],a.damage_out_max[c.rank]),DAMAGE_PHYSICAL)
  end
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.controller_kr5_flame_bomb then return end
  for name,fn in pairs({controller_kr5_flame_bomb=M.bomb,controller_kr5_flame_column=M.column}) do
    local c=db:register_t(name,"controller_kr5_demon_fx")
    c.main_script.update=fn
  end
end
return M
