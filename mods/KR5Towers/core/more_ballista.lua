local M={}
local E,U,S=require("entity_db"),require("utils"),require("script_utils")
local art=require("mods.KR5Towers.core.more_combat_art")
local value=require("mods.KR5Towers.core.more_skills").value
local origins={
  {{13,35},{20,42},{20,58},{0,63},{0,28}},
  {{16,43},{20,49},{20,63},{0,68},{2,40}},
  {{16,47},{20,54},{15,70},{0,73},{2,44}},
  {{12,54},{23,59},{15,78},{0,80},{0,47}}
}
local function distance(a,b)
  return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
local function sound(t,key)
  local id=t.kr5_ballista_sounds and t.kr5_ballista_sounds[key]
  if id then require("sound_db"):queue(id) end
end
-- The original has five painted views, with three views mirrored.
function M.facing(degrees)
  local sector=math.floor(((degrees%360)+22.5)/45)%8
  local views={{2,true},{3,true},{4,false},{3,false},{2,false},{1,false},{5,false},{1,true}}
  return views[sector+1][1],views[sector+1][2]
end
function M.turn(current,goal,step)
  local delta=(goal-current+180)%360-180
  local next=(current+math.max(-step,math.min(step,delta)))%360
  return next,math.abs((goal-next+180)%360-180)<=0.5
end
local function sprite_pose(t,index,name,flip,now,loop)
  local s=t.render.sprites[index]
  if not s then return 0 end
  U.animation_start(t,name,flip,now,loop,index,true)
  return art.duration(s,name)
end
local function top_index(t)
  for i,s in ipairs(t.render.sprites) do
    if s.prefix and s.prefix:match("_tower_top$") then return i end
  end
end
local function top(t,name,flip,now,loop)
  local i=top_index(t)
  return i and sprite_pose(t,i,name,flip,now,loop) or 0
end
local function layers(t,name,now)
  local duration=0
  for i,s in ipairs(t.render.sprites) do
    if s.group=="layers_base" and s.prefix then
      duration=math.max(duration,sprite_pose(t,i,name,false,now,false))
    end
  end
  return duration
end
local function goblin(t,name,now,loop)
  for i,s in ipairs(t.render.sprites) do
    if s.prefix and s.prefix:match("_goblin$") then sprite_pose(t,i,name,false,now,loop) end
  end
end
local function aim(t,w,bomb)
  local a=t.attacks.list[1]
  local e,list,p=U.find_foremost_enemy(w.entities,t.pos,bomb and 80 or 0,
    bomb and 250 or t.attacks.range,bomb and 40/30 or a.node_prediction,
    F_RANGED,bomb and bit.bor(F_FLYING,F_NIGHTMARE,F_CLIFF) or F_NIGHTMARE)
  if e and not p then p={x=e.pos.x,y=e.pos.y} end
  return e,list,p
end
local function snap(p,e)
  if not e or not e.nav_path then return p end
  local P=require("path_db")
  if not P.nearest_nodes then return p end
  local nodes=P:nearest_nodes(p.x,p.y,{e.nav_path.pi})
  if nodes and nodes[1] then
    local pi,_,ni=unpack(nodes[1])
    return P:node_pos(pi,1,ni)
  end
  return p
end
function M.burst_target(t,w,last,final)
  local e,_,p=aim(t,w,false)
  local limit=final and 45 or 30
  if not e or not p then return nil,{x=last.x+math.random(-8,8),y=last.y+math.random(-8,8)} end
  if distance(p,last)<=limit then return e,p end
  local nearby=U.find_enemies_in_range(w.entities,last,0,limit,F_RANGED,F_NIGHTMARE) or {}
  local best
  for _,v in ipairs(nearby) do
    if v.health and not v.health.dead and (not best or distance(v.pos,last)<distance(best.pos,last)) then best=v end
  end
  if best then return best,{x=best.pos.x,y=best.pos.y} end
  if e and p then
    local d=distance(p,last)
    if d>0 then return nil,{x=last.x+(p.x-last.x)*limit/d,y=last.y+(p.y-last.y)*limit/d} end
  end
  return nil,{x=last.x+math.random(-8,8),y=last.y+math.random(-8,8)}
end
local function fx(name,p,w,duration,angle,z)
  local e=E:create_entity("controller_kr5_ballista_fx")
  e.pos.x,e.pos.y=p.x,p.y
  local s=e.render.sprites[1]
  s.name,s.animated,s.loop,s.ts="kr5_"..name,true,false,w.tick_ts
  s.r,s.z=angle or 0,z or Z_OBJECTS
  e.kr5_until=w.tick_ts+(duration or 0.5)
  simulation:queue_insert_entity(e)
end
function M.fire(t,w,enemy,point,view,flip,kind,rank)
  local shot=E:create_entity(t.attacks.list[1].bullet)
  local b=shot.bullet
  if shot.sound_events then shot.sound_events.insert=nil end
  local offset=origins[t.tower.level][view]
  local ox=kind=="bomb" and 0 or (flip and offset[1] or -offset[1])
  local oy=kind=="bomb" and 10 or offset[2]
  shot.pos.x,shot.pos.y=t.pos.x+ox,t.pos.y+oy
  b.from={x=shot.pos.x,y=shot.pos.y}
  local hit=enemy and enemy.unit and enemy.unit.hit_offset
  b.to={x=point.x+(hit and hit.x or 0),y=point.y+(hit and hit.y or 0)}
  b.source_id,b.target_id,b.damage_factor=t.id,enemy and enemy.id,t.tower.damage_factor or 1
  shot.kr5_ballista={kind=kind,rank=rank or 0,miss=not enemy}
  local s=shot.render.sprites[1]
  s.hidden=false
  if kind=="bomb" then
    s.prefix,s.name,s.animated,s.loop="kr5_ballista_tower_bomb_projectile","idle",true,true
    s.anchor,s.scale={x=0.5,y=0.5},{x=1,y=1}
    if E.clone_c then
      for i=2,3 do
        local trail=E:clone_c("sprite")
        trail.name,trail.animated,trail.loop,trail.hidden="kr5_ballista_tower_bomb_particle_idle",true,true,true
        trail.z,trail.draw_order=Z_BULLETS,-i
        trail.ts=w.tick_ts
        shot.render.sprites[i]=trail
      end
    end
    b.damage_min=value(t.powers.skill_bomb.kr5_stats,{"damage_min"},rank,82)
    b.damage_max=value(t.powers.skill_bomb.kr5_stats,{"damage_max"},rank,124)
    b.damage_type=DAMAGE_PHYSICAL
    shot.kr5_ballista.impact=t.kr5_ballista_sounds and t.kr5_ballista_sounds.impact
    sound(t,"bomb")
  else
    s.prefix=kind=="final" and "kr5_ballista_tower_special_arrow" or "kr5_ballista_tower_arrow"
    s.name,s.animated,s.loop="idle",true,true
    s.anchor,s.scale={x=kind=="final" and 0.5 or 0.2,y=0.5},{x=1,y=1}
    if kind=="final" then
      b.damage_factor=b.damage_factor*value(t.powers.skill_final_shot.kr5_stats,{"damage_factor"},rank,1.5)
    end
    sound(t,kind=="final" and "final" or "basic")
    local a=math.atan2(b.to.y-b.from.y,b.to.x-b.from.x)
    fx(kind=="final" and "ballista_tower_special_arrow_fx_idle" or "ballista_tower_arrow_fx_idle",
      b.from,w,0.4,a,Z_OBJECTS)
  end
  s.z,s.ts=Z_BULLETS,w.tick_ts
  simulation:queue_insert_entity(shot)
  return shot
end
local function add_field(pos,w,owner)
  local c=E:create_entity("controller_kr5_ballista_scraps")
  c.pos.x,c.pos.y=pos.x,pos.y
  c.kr5_owner=owner
  simulation:queue_insert_entity(c)
end
function M.scraps(center,w,owner)
  for i=0,2 do
    local a=2*math.pi*i/3
    add_field({x=center.x+30*math.cos(a),y=center.y+21*math.sin(a)},w,owner)
  end
end
function M.projectile(shot,w)
  local b,p,s=shot.bullet,shot.kr5_ballista,shot.render.sprites[1]
  local start=w.tick_ts
  if p.kind=="bomb" then
    local flight=31/30
    while w.tick_ts-start<flight do
      local dt=w.tick_ts-start
      local k=dt/flight
      shot.pos.x=b.from.x+(b.to.x-b.from.x)*k
      shot.pos.y=b.from.y+(b.to.y-b.from.y)*k+0.5*(-900)*dt*(dt-flight)
      s.r=dt*20*30*math.pi/180
      for i=2,#shot.render.sprites do
        local trail=shot.render.sprites[i]
        local past=dt-(i-1)*2/30
        trail.hidden=past<0
        if past>=0 then
          local q=past/flight
          trail.offset={x=b.from.x+(b.to.x-b.from.x)*q-shot.pos.x,
            y=b.from.y+(b.to.y-b.from.y)*q+0.5*(-900)*past*(past-flight)-shot.pos.y}
          trail.alpha=255-i*55
        end
      end
      coroutine.yield()
    end
    for _,e in ipairs(U.find_enemies_in_range(w.entities,b.to,0,55,F_AREA,bit.bor(F_FLYING,F_NIGHTMARE,F_CLIFF)) or {}) do
      if e.health and not e.health.dead and U.is_inside_ellipse(e.pos,b.to,55) then
        local f=U.dist_factor_inside_ellipse(e.pos,b.to,55)
        local d=E:create_entity("damage")
        d.source_id,d.target_id,d.damage_type=shot.id,e.id,DAMAGE_PHYSICAL
        d.value=math.ceil((b.damage_factor or 1)*math.floor(b.damage_max-(b.damage_max-b.damage_min)*f))
        w.damage_queue[#w.damage_queue+1]=d
      end
    end
    fx("ballista_tower_bomb_explotion_idle",b.to,w,1)
    if p.impact then require("sound_db"):queue(p.impact) end
    M.scraps(b.to,w,b.source_id)
  else
    local hit=false
    while w.tick_ts-start<11/30 do
      local e=w.entities[b.target_id]
      if e and (not e.health or e.health.dead or (e.vis and U.flag_has(e.vis.bans,F_RANGED))) then e=nil end
      if e then
        local off=e.unit and e.unit.hit_offset
        b.to.x,b.to.y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
      end
      local dx,dy=b.to.x-b.from.x,b.to.y-b.from.y
      s.r,s.scale=math.atan2(dy,dx),{x=math.sqrt(dx*dx+dy*dy)/(p.kind=="final" and 162.5 or 175),y=1}
      s.hidden=w.tick_ts-start<2/30
      if not hit and w.tick_ts-start>=3/30 then
        hit=true
        if e then
          if p.kind=="final" then
            local m=E:create_entity("modifier_kr5_ballista_stun")
            m.modifier.source_id,m.modifier.target_id,m.modifier.duration=b.source_id,e.id,2
            simulation:queue_insert_entity(m)
          end
          local d=S.create_bullet_damage(b,e.id,shot.id)
          w.damage_queue[#w.damage_queue+1]=d
          fx(p.kind=="final" and "ballista_tower_special_hit_idle" or "ballista_tower_hit_2",b.to,w,0.5,
            p.kind=="final" and math.atan2(-dy,-dx) or 0)
        elseif p.miss then
          fx("ballista_tower_missed_arrow",b.to,w,6)
          fx("ballista_tower_missed_arrow_dust",b.to,w,0.4)
          fx("ballista_tower_missed_arrow_decal",b.to,w,6,0,Z_DECALS)
        end
      end
      coroutine.yield()
    end
  end
  simulation:queue_remove_entity(shot)
end
function M.fx(e,w)
  while w.tick_ts<e.kr5_until do
    if e.kr5_until-w.tick_ts<0.5 then
      e.render.sprites[1].alpha=255*math.max(0,(e.kr5_until-w.tick_ts)/0.5)
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(e)
end
function M.field(c,w)
  local start=w.tick_ts
  local next_tick=start
  local s=c.render.sprites[1]
  s.prefix,s.name,s.animated,s.loop="kr5_ballista_tower_bomb_decal","in",true,false
  s.z=Z_DECALS
  s.ts=start
  while w.tick_ts-start<6 do
    local now=w.tick_ts
    if s.name=="in" and U.animation_finished(c,1) then
      U.animation_start(c,"idle",false,now,true,1,true)
    end
    s.alpha=255*math.min(1,(6-(now-start))/0.5)
    if now>=next_tick then
      for _,e in ipairs(U.find_enemies_in_range(w.entities,c.pos,0,35,F_AREA,bit.bor(F_FLYING,F_NIGHTMARE)) or {}) do
        if e.health and not e.health.dead and U.is_inside_ellipse(e.pos,c.pos,35) then
          local m=E:create_entity("mod_slow")
          m.modifier.source_id,m.modifier.target_id,m.modifier.duration=c.id,e.id,0.5
          m.slow.factor=0.5
          simulation:queue_insert_entity(m)
        end
      end
      next_tick=now+5/30
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.tower(t,w)
  local data=t.tower_upgrade_persistent_data or {}
  t.tower_upgrade_persistent_data=data
  data.current_angle=data.current_angle or 235
  local state={basic=w.tick_ts-2.5+5/30,bomb=0,phase="idle",idle_at=w.tick_ts+math.random(4,8)}
  local function idle(now)
    local i,flip=M.facing(data.current_angle)
    top(t,"idle_1_"..i,flip,now,false)
  end
  local function face(p,now)
    local goal=math.atan2(p.y-t.pos.y-20,p.x-t.pos.x)*180/math.pi
    local done
    data.current_angle,done=M.turn(data.current_angle,goal,15)
    idle(now)
    return done
  end
  while true do
    local now=w.tick_ts
    local power=t.powers and t.powers.skill_bomb
    if power and power.level~=(state.bomb_level or 0) then
      state.bomb,state.bomb_level=now,power.level
    end
    if t.tower.blocked or t.pending_removal then
      state.phase="idle"
    elseif state.phase=="bomb" then
      if now>=state.until_ts then
        M.fire(t,w,nil,state.point,2,false,"bomb",state.rank)
        state.bomb=state.started+(power.cooldown[state.rank] or power.cooldown[1])
        state.phase="idle"
      end
    elseif state.phase=="final_windup" then
      if now>=state.until_ts then
        local e,p=M.burst_target(t,w,state.last,true)
        if e then data.current_angle=(math.atan2(p.y-t.pos.y-20,p.x-t.pos.x)*180/math.pi)%360 end
        local i,flip=M.facing(data.current_angle)
        M.fire(t,w,e,p,i,flip,"final",state.rank)
        state.last,state.phase,state.until_ts=p,"last_wait",now+math.max(0.1,art.duration(t.render.sprites[top_index(t)],"ability2_"..i))
        state.basic=now
      end
    elseif state.phase=="burst" then
      if now>=state.until_ts then
        local final=t.powers and t.powers.skill_final_shot
        local last_shot=state.index==5 and final and final.level>0
        local i,flip=M.facing(data.current_angle)
        if last_shot then
          state.phase,state.rank,state.until_ts="final_windup",final.level,now+6/30
          top(t,"ability2_"..i,flip,now,false)
        else
          local e,p=M.burst_target(t,w,state.last,false)
          if e then
            data.current_angle=(math.atan2(p.y-t.pos.y-20,p.x-t.pos.x)*180/math.pi)%360
            i,flip=M.facing(data.current_angle)
          end
          M.fire(t,w,e,p,i,flip,"basic")
          state.last=p
          if state.index<5 then layers(t,"ability"..state.index,now) end
          local dur=top(t,"ability1_loop_1_"..i,flip,now,false)
          state.index=state.index+1
          state.until_ts=now+math.max(1/30,dur)
          if state.index>5 then state.phase="last_wait";state.basic=now end
        end
      end
    elseif state.phase=="last_wait" then
      if now>=state.until_ts then state.phase,state.until_ts="reload_wait",now+15/30 end
    elseif state.phase=="reload_wait" then
      if now>=state.until_ts then
        local i,flip=M.facing(data.current_angle)
        goblin(t,"ability1",now,true)
        local d=math.max(layers(t,"ability5",now),top(t,"ability1_out_1_"..i,flip,now,false))
        state.phase,state.until_ts="reload",now+math.max(d,4/30)
      end
    elseif state.phase=="reload" then
      if now>=state.until_ts then
        goblin(t,t.tower.level==4 and "idle" or "idle_1_1",now,true)
        state.phase="idle"
        idle(now)
      end
    else
      local be,bl,bp
      if power and power.level>0 and now>=state.bomb then be,bl,bp=aim(t,w,true) end
      if be and bl and #bl>=2 then
        state.phase,state.started,state.rank="bomb",now,power.level
        state.point,state.until_ts=snap(bp,be),now+20/30
        goblin(t,"ability1",now,false)
      elseif now-state.basic>=2.5 then
        local e,_,p=aim(t,w,false)
        if not e then state.basic=now-2.5+10/30 end
        if e and p then
          state.idle_at=now+math.random(4,8)
          if face(p,now) then
            state.phase,state.index,state.last,state.until_ts="burst",1,{x=p.x,y=p.y},now
          end
        elseif now>=state.idle_at then
          state.idle_goal=state.idle_goal or (data.current_angle>270 and math.random(180,235) or math.random(305,360))
          local done
          data.current_angle,done=M.turn(data.current_angle,state.idle_goal,15)
          idle(now)
          if done then state.idle_goal=nil;state.idle_at=now+math.random(4,8) end
        end
      end
    end
    coroutine.yield()
  end
end
function M.register(db)
  if db.entities.controller_kr5_ballista_fx then return end
  local fx=db:register_t("controller_kr5_ballista_fx","controller_kr5_more_buff")
  db:add_comps(fx,"render")
  fx.render.sprites={db:clone_c("sprite")}
  fx.main_script.update=M.fx
  local field=db:register_t("controller_kr5_ballista_scraps","controller_kr5_more_buff")
  db:add_comps(field,"render")
  field.render.sprites={db:clone_c("sprite")}
  field.main_script.update=M.field
  if db.entities.mod_stun then
    local stun=db:register_t("modifier_kr5_ballista_stun","mod_stun")
    stun.modifier.vis_flags,stun.modifier.vis_bans=bit.bor(F_MOD,F_STUN),F_BOSS
  end
end
return M
