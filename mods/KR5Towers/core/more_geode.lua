-- Sparking Geode channels repeated rays and applies crystal and spike effects.
local M={}
local E,U,S,P=require("entity_db"),require("utils"),require("script_utils"),require("path_db")
local art=require("mods.KR5Towers.core.more_combat_art")
local value=require("mods.KR5Towers.core.more_skills").value
local yield=coroutine.yield
local function band(a,b) return bit.band(a or 0,b or 0) end
local function flags(...) return bit.bor(...) end
local function sound(name)
  local db=package.loaded.sound_db
  local key="TowerSparkingGeode"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function damage(w,source,e,n,kind)
  if not e.health or e.health.dead then return end
  local d=E:create_entity("damage")
  d.source_id,d.target_id,d.xp_dest_id=source,e.id,source
  d.value,d.damage_type,d.track_damage=n,kind,true
  w.damage_queue[#w.damage_queue+1]=d
end
local function ground(w,pos,radius,flag)
  return U.find_enemies_in_range(w.entities,pos,0,radius,flag,flags(F_FRIEND or 0,F_FLYING or 0)) or {}
end
local function point(e,dt)
  local p=e.pos
  if P and P.predict_enemy_node_advance and P.node_pos and e.nav_path then
    local n=e.nav_path
    local advance=P:predict_enemy_node_advance(e,dt)
    p=P:node_pos(n.pi,n.spi,n.ni+advance) or p
  end
  local off=e.unit and e.unit.hit_offset or {x=0,y=0}
  return {x=p.x+(off.x or 0),y=p.y+(off.y or 0)}
end
local function pose(t,clip,now,loop)
  U.animation_start(t,clip,nil,now,loop,5,true)
end
local function fxpose(t,clip,now,loop,hidden)
  local s=t.render.sprites[6]
  if not s then return end
  s.hidden=hidden or false
  if clip then U.animation_start(t,clip,nil,now,loop,6,true) end
end
local function crystal_targets(t,w)
  return U.find_enemies_in_range(w.entities,t.pos,0,t.attacks.range,
    flags(F_STUN,F_MOD,F_CUSTOM),flags(F_BOSS,F_MINIBOSS,F_NIGHTMARE,F_FLYING)) or {}
end
local function burst_targets(t,w)
  return ground(w,t.pos,200,F_MOD)
end
local function power_ready(t,w,name)
  local p=t.powers and t.powers[name]
  if not p or p.level<=0 then return false end
  local last=t.kr5_geode_last and t.kr5_geode_last[name]
  local retry=t.kr5_geode_retry and t.kr5_geode_retry[name] or 0
  return w.tick_ts>=retry and (not last or w.tick_ts>=last+p.cooldown[p.level])
end
local function ready_power(t,w)
  if w.tick_ts<(t.kr5_geode_action_ready or 0) then return nil end
  if power_ready(t,w,"crystalize") and #crystal_targets(t,w)>0 then return "crystalize" end
  if power_ready(t,w,"spike_burst") and #burst_targets(t,w)>0 then return "spike_burst" end
end
local function idle(t,w)
  pose(t,"idleup",w.tick_ts,true)
  fxpose(t,nil,w.tick_ts,false,true)
  t.kr5_geode_action=nil
end
local function begin_power(t,w,name)
  t.kr5_geode_last=t.kr5_geode_last or {}
  t.kr5_geode_retry=t.kr5_geode_retry or {}
  t.kr5_geode_last[name]=w.tick_ts
  t.kr5_geode_action_ready=w.tick_ts+(t.attacks.min_cooldown or 2)
  local clip=name=="crystalize" and "hability_2" or "hability_1"
  pose(t,clip,w.tick_ts,false)
  fxpose(t,nil,w.tick_ts,false,true)
  sound(name=="crystalize" and "CristalizeCast" or "SpikeCast")
  local delay=name=="crystalize" and 16/30 or 26/30
  local length=math.max(delay+0.1,art.duration(t.render.sprites[5],clip))
  t.kr5_geode_action={kind=name,phase="cast",at=w.tick_ts+delay,done=w.tick_ts+length}
end
local function begin_basic(t,w)
  pose(t,"attack_in",w.tick_ts,false)
  fxpose(t,"attack_in",w.tick_ts,false,false)
  local length=math.max(0.1,art.duration(t.render.sprites[6],"attack_in"))
  local cooldown=t.attacks.list[1].cooldown or 2
  t.kr5_geode_action={kind="basic",phase="enter",at=w.tick_ts+length,started=w.tick_ts,shots=0}
  t.kr5_geode_basic_at=w.tick_ts+cooldown
  t.kr5_geode_action_ready=w.tick_ts+(t.attacks.min_cooldown or 2)
end
local function end_basic(t,w)
  local a=t.kr5_geode_action
  if a and a.started then
    t.kr5_geode_basic_at=a.started+(t.attacks.list[1].cooldown or 2)
  end
  pose(t,"attack_out",w.tick_ts,false)
  fxpose(t,"attack_out",w.tick_ts,false,false)
  local length=math.max(0.1,art.duration(t.render.sprites[5],"attack_out"))
  t.kr5_geode_action={kind="basic",phase="out",at=w.tick_ts+length,started=a and a.started}
end
local function candidates(t,w,pred)
  local e,list=U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,pred,F_RANGED,F_NIGHTMARE)
  return e and (list or {e}) or {}
end
function M.fire(t,w,e)
  if not e or not e.health or e.health.dead then return end
  local level=t.tower.level
  local offsets={
    {{-20,52},{-10,60},{10,60},{20,52}},
    {{-20,52},{-10,69},{10,69},{20,52}},
    {{-26,76},{-10,69},{10,69},{26,65}},
    {{-30,90},{-15,105},{15,105},{30,90}}
  }
  local list=offsets[level]
  local o=list[math.random(#list)]
  local to=point(e,3/30)
  local from={x=t.pos.x+o[1],y=t.pos.y+o[2]}
  local function dist(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
  if dist(from,to)<4900 then
    local safe={x=t.pos.x,y=t.pos.y+(level==4 and 60 or 43)}
    if dist(safe,to)>dist(from,to) then from=safe end
  end
  local s=E:create_entity(t.attacks.list[1].bullet)
  local b=s.bullet
  s.pos.x,s.pos.y=from.x,from.y
  b.from,b.to=from,to
  b.source_id,b.target_id,b.damage_factor=t.id,e.id,t.tower.damage_factor or 1
  s.kr5_geode_left=level
  s.kr5_geode_started=w.tick_ts
  s.kr5_geode_factor=({1.05,1.1,1.15,1.25})[level]
  s.kr5_geode_seen={}
  s.kr5_geode_width,s.kr5_geode_life,s.kr5_geode_scale=174,16/30,1
  sound("Ray")
  simulation:queue_insert_entity(s)
end
function M.tower(t,w)
  t.kr5_geode_basic_at=w.tick_ts+5/30
  U.animation_start(t,"on_loop",nil,w.tick_ts,true,3,true)
  idle(t,w)
  while true do
    local now=w.tick_ts
    local a=t.kr5_geode_action
    if t.tower.blocked then
      if a then idle(t,w) end
    else
      if a and a.kind=="basic" and a.phase~="out" and ready_power(t,w) then
        end_basic(t,w); a=t.kr5_geode_action
      end
      if not a then
        local name=ready_power(t,w)
        if name then begin_power(t,w,name)
        elseif now>=t.kr5_geode_basic_at then
          local initial=candidates(t,w,23/30)
          if #initial>0 then
            begin_basic(t,w)
            t.kr5_geode_action.initial=initial
          else t.kr5_geode_basic_at=now+10/30 end
        end
      elseif a.kind=="basic" then
        if a.phase=="enter" and now>=a.at then
          pose(t,"attack_loop",now,true);fxpose(t,"attack_loop",now,true,false)
          a.phase,a.at="loop",now
        elseif a.phase=="loop" and now>=a.at then
          local list=candidates(t,w,a.shots==0 and 9/30 or 3/30)
        if #list==0 and a.initial then
          for _,e in ipairs(a.initial) do
            if w.entities[e.id]==e and not e.health.dead then list[#list+1]=e end
          end
        end
        a.initial=nil
          if #list==0 then end_basic(t,w)
          else
            M.fire(t,w,list[math.random(#list)])
            a.shots=a.shots+1
            local p=t.attacks.list[1]
            local lo=value(p.kr5_stats,{"ray_timing_min"},t.tower.level,({1.05,0.95,0.75,0.55})[t.tower.level])
            local hi=value(p.kr5_stats,{"ray_timing_max"},t.tower.level,lo+0.1)
            a.at=now+lo+math.random()*(hi-lo)
          end
        end
      elseif a.kind=="crystalize" then
        if a.phase=="cast" and now>=a.at then
          M.fx(w,{x=t.pos.x,y=t.pos.y+70},"up")
          a.phase,a.at="select",now+11/30
        elseif a.phase=="select" and now>=a.at then
          a.targets=crystal_targets(t,w)
          for i=#a.targets,2,-1 do
            local j=math.random(i);a.targets[i],a.targets[j]=a.targets[j],a.targets[i]
          end
          local p=t.powers.crystalize
          a.count=math.min(#a.targets,value(p.kr5_stats,{"max_targets"},p.level,2))
          a.index,a.phase,a.at=1,"apply",now
          if a.count==0 then
            t.kr5_geode_last.crystalize=nil
            t.kr5_geode_retry.crystalize=now+value(p.kr5_stats,{"cooldown"},p.level,25)*0.2
            a.done=now+0.2
          end
        elseif a.phase=="apply" and a.index<=a.count and now>=a.at then
          local e=a.targets[a.index]
          local p=t.powers.crystalize
          if e and e.health and not e.health.dead then
            local c=E:create_entity("modifier_kr5_geode_crystal")
            c.modifier.source_id,c.modifier.target_id,c.modifier.duration=t.id,e.id,
              value(p.kr5_stats,{"duration"},p.level,5)
            c.kr5_factor=value(p.kr5_stats,{"received_damage_factor"},p.level,1.3)
            simulation:queue_insert_entity(c);sound("CristalizeBolt")
          end
          a.index,a.at=a.index+1,now+2/30
        end
        if now>=a.done and a.phase=="apply" and a.index>a.count then idle(t,w) end
      elseif a.kind=="spike_burst" then
        if a.phase=="cast" and now>=a.at then
          local p=t.powers.spike_burst
          if #burst_targets(t,w)>0 then
            local c=E:create_entity("controller_kr5_geode_burst")
            c.pos.x,c.pos.y=t.pos.x,t.pos.y
            c.kr5_owner,c.kr5_stats,c.kr5_rank=t.id,p.kr5_stats,p.level
            c.kr5_until=now+value(p.kr5_stats,{"duration"},p.level,6)
            simulation:queue_insert_entity(c);sound("SpikeLoop")
          else
            t.kr5_geode_last.spike_burst=nil
            t.kr5_geode_retry.spike_burst=now+value(p.kr5_stats,{"cooldown"},p.level,30)*0.2
          end
          a.phase="recover"
        end
        if now>=a.done and a.phase=="recover" then idle(t,w) end
      end
    end
    yield()
  end
end
function M.fx(w,pos,kind)
  local c=E:create_entity("controller_kr5_geode_fx")
  c.pos.x,c.pos.y=pos.x,pos.y
  local s=c.render.sprites[1]
  c.render.sprites[2].hidden=kind~="up"
  s.z=Z_OBJECTS
  if kind=="up" then
    s.prefix,s.name,s.scale="kr5_sparking_geode_longray_ray","up",{x=2,y=2}
    s.anchor={x=0.5,y=0.5}
    local d=c.render.sprites[2]
    d.prefix,d.name,d.animated="kr5_sparking_geode_longray_decal_up","run",true
  elseif kind=="death" then s.prefix,s.name="kr5_sparking_geode_cystal_fx","death"
  else s.name="kr5_sparking_geode_ray_rebote_hit" end
  s.animated,s.loop,s.ts=true,false,w.tick_ts
  c.kr5_until=w.tick_ts+0.7
  simulation:queue_insert_entity(c)
end
function M.fx_update(c,w)
  while w.tick_ts<c.kr5_until do yield() end
  simulation:queue_remove_entity(c)
end
function M.ray(s,w)
  local b,sp=s.bullet,s.render.sprites[1]
  local start,hit,bounced=w.tick_ts,false,false
  local origin={x=b.from.x,y=b.from.y}
  local x,y=b.to.x,b.to.y
  U.animation_start(s,"run",nil,start,false,1,true)
  while w.tick_ts-start<(s.kr5_geode_life or 16/30) do
    local e=w.entities[b.target_id]
    if not e or not e.health or e.health.dead or band(e.vis and e.vis.bans,F_RANGED)~=0 then e=nil end
    local dx,dy=x-origin.x,y-origin.y
    s.pos.x,s.pos.y=(x+origin.x)/2,(y+origin.y)/2
    sp.r=math.atan2(dy,dx)
    sp.scale={x=math.sqrt(dx*dx+dy*dy)/(s.kr5_geode_width or 174),y=s.kr5_geode_scale or 1}
    local elapsed=w.tick_ts-start
    if not hit and elapsed>=3/30 then
      hit=true
      if e then
        local amount=math.ceil((b.damage_min+math.random()*(b.damage_max-b.damage_min))*(b.damage_factor or 1))
        damage(w,b.source_id,e,amount,DAMAGE_TRUE)
        if (s.kr5_geode_width or 174)==174 then M.fx(w,{x=x,y=y},"hit") end
      end
    end
    if hit and not bounced and elapsed>=5/30 then
      bounced=true
      if e and (s.kr5_geode_left or 0)>0 then
        local seen=s.kr5_geode_seen or {}
        seen[e.id]=true
        local best,dist
        for _,v in ipairs(U.find_enemies_in_range(w.entities,{x=x,y=y},0,140,F_RANGED,0) or {}) do
          local d=(v.pos.x-x)^2+(v.pos.y-y)^2
          if not seen[v.id] and (not dist or d<dist) then best,dist=v,d end
        end
        if best then
          local child=E:create_entity(s.template_name)
          local cb=child.bullet
          local p=point(best,5/30)
          local dx,dy=p.x-x,p.y-y
          local d=math.max(1,math.sqrt(dx*dx+dy*dy))
          cb.from={x=x-10*dx/d,y=y-10*dy/d}
          cb.to,cb.target_id,cb.source_id=p,best.id,e.id
          cb.damage_min,cb.damage_max=b.damage_min*(s.kr5_geode_factor or 1),b.damage_max*(s.kr5_geode_factor or 1)
          cb.damage_factor=b.damage_factor
          child.pos.x,child.pos.y=cb.from.x,cb.from.y
          child.kr5_geode_left,child.kr5_geode_factor=s.kr5_geode_left-1,s.kr5_geode_factor
          child.kr5_geode_seen=seen
          child.kr5_geode_width,child.kr5_geode_life,child.kr5_geode_scale=76.56,12/30,(s.kr5_geode_scale or 1)*0.92
          local sp2=child.render.sprites[1]
          sp2.prefix,sp2.name="kr5_sparking_geode_ray_rebote","run"
          simulation:queue_insert_entity(child)
        end
      end
    end
    yield()
  end
  simulation:queue_remove_entity(s)
end
function M.crystal_insert(c,w)
  local e=w.entities[c.modifier.target_id]
  if not e or not e.health or e.health.dead or not e.vis or not e.unit or
    band(e.vis.flags,flags(F_BOSS,F_MINIBOSS,F_FLYING,F_NIGHTMARE))~=0 or
    band(e.vis.bans,flags(F_STUN,F_MOD,F_CUSTOM))~=0 then return false end
  c.kr5_target=e
  c.modifier.ts=w.tick_ts
  c.kr5_ban=U.push_bans(e.vis,F_CUSTOM)
  S.stun_inc(e)
  e.health.damage_factor=(e.health.damage_factor or 1)*(c.kr5_factor or 1.3)
  c.kr5_applied=true
  if e.health_bar and e.health_bar.offset then
    c.kr5_bar_offset={x=e.health_bar.offset.x,y=e.health_bar.offset.y}
    local y=({40,60,78})[e.unit.size] or 40
    e.health_bar.offset={x=0,y=y}
  end
  local sprites=c.render.sprites
  local size=({[1]="small",[2]="mid",[3]="big"})[e.unit.size] or "small"
  sprites[1].prefix,sprites[1].name="kr5_sparking_geode_longray_ray","down"
  sprites[2].prefix,sprites[2].name="kr5_sparking_geode_longray_decal_down","run"
  sprites[3].prefix,sprites[3].name="kr5_sparking_geode_crystal_"..size,"in"
  sprites[4].prefix,sprites[4].name="kr5_sparking_geode_cystal_fx","in"
  for _,s in ipairs(sprites) do s.animated=true;s.loop=false;s.ts=w.tick_ts end
  sprites[1].scale={x=2,y=2}
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  return true
end
function M.crystal_update(c,w)
  local e=c.kr5_target
  local m=c.modifier
  while e and e.health and not e.health.dead and w.entities[m.target_id]==e and w.tick_ts-m.ts<m.duration do
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    local elapsed=w.tick_ts-m.ts
    if not c.kr5_hidden and elapsed>=19/30 then
      if e.ui then c.kr5_click=e.ui.can_click;e.ui.can_click=false end
      if e.health_bar then c.kr5_bar_hidden=e.health_bar.hidden;e.health_bar.hidden=true end
      U.sprites_hide(e,nil,nil,true)
      if S.hide_modifiers then S.hide_modifiers(w,e,true,c) end
      if S.hide_auras then S.hide_auras(w,e,true) end
      c.kr5_hidden=true
      U.animation_start(c,"idle",nil,w.tick_ts,true,3,true)
      U.animation_start(c,"idle",nil,w.tick_ts,true,4,true)
    end
    if elapsed>=15/30 then c.render.sprites[1].hidden=true;c.render.sprites[2].hidden=true end
    local off=e.unit and e.unit.mod_offset
    if off then
      c.render.sprites[3].offset={x=off.x,y=off.y}
      c.render.sprites[4].offset={x=off.x,y=off.y}
    end
    yield()
  end
  simulation:queue_remove_entity(c)
end
function M.crystal_remove(c,w)
  local e=c.kr5_target
  if not e or not c.kr5_applied then return true end
  if c.kr5_bar_offset and e.health_bar then e.health_bar.offset=c.kr5_bar_offset end
  if c.kr5_hidden then
    if e.ui then e.ui.can_click=c.kr5_click end
    if e.health_bar then e.health_bar.hidden=c.kr5_bar_hidden end
    U.sprites_show(e,nil,nil,true)
    if S.show_modifiers then S.show_modifiers(w,e,true,c) end
    if S.show_auras then S.show_auras(w,e,true) end
  end
  if c.kr5_ban then U.pop_bans(e.vis,c.kr5_ban) end
  S.stun_dec(e)
  e.health.damage_factor=(e.health.damage_factor or 1)/(c.kr5_factor or 1.3)
  M.fx(w,e.pos,"death")
  c.kr5_applied=nil
  return true
end
function M.dot_update(c,w)
  local e=c.kr5_target
  while e and e.health and not e.health.dead and w.entities[e.id]==e and w.tick_ts<c.kr5_until do
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    if w.tick_ts>=c.kr5_next then
      damage(w,c.kr5_owner,e,c.kr5_damage,DAMAGE_TRUE)
      c.kr5_next=c.kr5_next+0.5
    end
    yield()
  end
  simulation:queue_remove_entity(c)
end
function M.dot_remove(c)
  local e=c.kr5_target
  if e and e.kr5_geode_dot==c then e.kr5_geode_dot=nil end
  return true
end
local function dot(c,w,e,amount)
  if e.vis and band(e.vis.flags,F_BOSS)~=0 then return end
  local old=e.kr5_geode_dot
  if old and old.kr5_until>w.tick_ts then old.kr5_until=w.tick_ts+1.5;old.kr5_damage=amount;old.kr5_owner=c.kr5_owner;return end
  local d=E:create_entity("controller_kr5_geode_dot")
  d.kr5_target,d.kr5_owner,d.kr5_damage=e,c.kr5_owner,amount
  d.kr5_until,d.kr5_next=w.tick_ts+1.5,w.tick_ts
  d.pos.x,d.pos.y=e.pos.x,e.pos.y
  d.render.sprites[1].ts=w.tick_ts
  e.kr5_geode_dot=d
  simulation:queue_insert_entity(d)
end
function M.burst(c,w)
  local particles={}
  local max_lifetime=0
  for i=1,2 do
    local p=E:create_entity("ps_kr5_geode_sparks_"..i)
    p.pos.x,p.pos.y=c.pos.x,c.pos.y
    p.particle_system.emit=true
    p.particle_system.track_id=c.id
    local life=p.particle_system.particle_lifetime
    if life then max_lifetime=math.max(max_lifetime,life[2] or life[1] or 0) end
    particles[#particles+1]=p
    simulation:queue_insert_entity(p)
  end
  local next_tick=w.tick_ts
  while w.tick_ts<c.kr5_until do
    if w.tick_ts>=next_tick then
      local p,n=c.kr5_stats,c.kr5_rank
      for _,e in ipairs(ground(w,c.pos,200,F_MOD)) do
        if E.entities.modifier_kr5_geode_slow then
          local old=e.kr5_geode_slow
          local factor=value(p,{"speed_factor"},n,0.7)
          if old and old.modifier and w.tick_ts-old.modifier.ts<old.modifier.duration then
            old.modifier.ts=w.tick_ts
            if old.slow.factor~=factor and e.motion then
              e.motion.max_speed=e.motion.max_speed/old.slow.factor*factor
              old.slow.factor=factor
            end
          else
            local m=E:create_entity("modifier_kr5_geode_slow")
            m.modifier.source_id,m.modifier.target_id,m.modifier.duration,m.modifier.ts=c.kr5_owner,e.id,1.5,w.tick_ts
            m.slow.factor=factor
            m.kr5_target=e
            e.kr5_geode_slow=m
            simulation:queue_insert_entity(m)
          end
        end
        dot(c,w,e,value(p,{"damage_min"},n,3))
      end
      next_tick=next_tick+0.5
    end
    yield()
  end
  local db=package.loaded.sound_db
  if db and db.stop then db:stop("TowerSparkingGeodeSpikeLoop") end
  for _,p in ipairs(particles) do p.particle_system.emit=false end
  local stop=w.tick_ts+max_lifetime
  while w.tick_ts<stop do yield() end
  for _,p in ipairs(particles) do simulation:queue_remove_entity(p) end
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.controller_kr5_geode_fx then return end
  local fx=db:register_t("controller_kr5_geode_fx","controller_kr5_more_buff")
  db:add_comps(fx,"render")
  fx.render.sprites={db:clone_c("sprite"),db:clone_c("sprite")}
  fx.main_script.update=M.fx_update
  local crystal=db:register_t("modifier_kr5_geode_crystal","modifier")
  db:add_comps(crystal,"render")
  crystal.render.sprites={}
  for i=1,4 do
    local s=db:clone_c("sprite");s.z=i==2 and Z_DECALS or Z_OBJECTS
    crystal.render.sprites[i]=s
  end
  crystal.main_script.insert,crystal.main_script.update,crystal.main_script.remove=M.crystal_insert,M.crystal_update,M.crystal_remove
  local ps1=db:register_t("ps_kr5_geode_sparks_1","particle_system_kr6")
  local ps=ps1.particle_system
  ps.name,ps.animated,ps.loop="sparking_geode_electric_decal_1_idle",true,false
  ps.emission_rate,ps.emit_direction,ps.emit_spread,ps.emit_speed=6,0,0,{0,0}
  ps.scale_var,ps.emit_rotation_spread={0.5,1.1},0
  ps.particle_lifetime,ps.emit_area_spread={42/30,42/30},{x=70,y=70}
  ps.emit_offset,ps.z={x=0,y=20},Z_OBJECTS
  local ps2=db:register_t("ps_kr5_geode_sparks_2","ps_kr5_geode_sparks_1").particle_system
  ps2.name,ps2.particle_lifetime="sparking_geode_electric_decal_2_idle",{34/30,34/30}
  local burst=db:register_t("controller_kr5_geode_burst","controller_kr5_more_buff")
  burst.main_script.update=M.burst
  if db.entities.mod_slow then
    local slow=db:register_t("modifier_kr5_geode_slow","mod_slow")
    local insert,remove=slow.main_script.insert,slow.main_script.remove
    slow.main_script.insert=function(c,w,...)
      local ok=insert(c,w,...)
      if not ok and c.kr5_target and c.kr5_target.kr5_geode_slow==c then c.kr5_target.kr5_geode_slow=nil end
      return ok
    end
    slow.main_script.remove=function(c,w,...)
      if c.kr5_target and c.kr5_target.kr5_geode_slow==c then c.kr5_target.kr5_geode_slow=nil end
      return remove(c,w,...)
    end
  end
  local dotc=db:register_t("controller_kr5_geode_dot","controller_kr5_geode_fx")
  local s=dotc.render.sprites[1]
  s.prefix,s.name,s.animated,s.loop="kr5_sparking_geode_modifier","run",true,true
  dotc.render.sprites={s}
  dotc.main_script.update,dotc.main_script.remove=M.dot_update,M.dot_remove
end
return M