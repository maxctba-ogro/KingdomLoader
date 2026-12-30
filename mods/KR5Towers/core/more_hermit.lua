-- Hermit Toad's tongue and path jump follow the KR5 animation sequence.
local M={}
local U=require("utils")
local skills=require("mods.KR5Towers.core.more_skills")
local art=require("mods.KR5Towers.core.more_combat_art")
local function ground(e)
  return not e.vis or bit.band(e.vis.flags,F_FLYING or 0)==0
end
local function edible(e)
  return e and e.health and not e.health.dead and not e.kr5_hermit_mark and
    (not e.vis or (bit.band(e.vis.flags,(F_BOSS or 0)+(F_MINIBOSS or 0))==0 and
      bit.band(e.vis.bans or 0,F_EAT or 0)==0))
end
local function cluster(t,w,stats,rank,require_count)
  local range=skills.value(stats,{"range"},rank,220)
  local need=skills.value(stats,{"min_targets"},rank,2)
  local e,list,point=U.find_foremost_enemy(w.entities,t.pos,0,range,19/30,F_RANGED,
    bit.bor(F_NIGHTMARE or 0,F_FLYING or 0))
  if e and (not require_count or (list and #list>=need)) then return e,point or e.pos end
end
local function snapshot(s)
  local copy={}
  for _,key in ipairs({"prefix","name","animated","loop","flip_x","hidden","pos","offset","scale","r"}) do copy[key]=s[key] end
  return copy
end
local function restore(s,copy)
  for _,key in ipairs({"prefix","name","animated","loop","flip_x","hidden","pos","offset","scale","r"}) do s[key]=copy[key] end
end
local function pose(t,index,name,now,loop,flip)
  U.animation_start(t,name,flip,now,loop,index,true)
end
local function finish(t,w)
  local a=t.kr5_hermit_action
  if not a then return end
  local sprites=t.render.sprites
  restore(sprites[3],a.frog)
  if a.leaf then restore(sprites[5],a.leaf) end
  restore(sprites[t.kr5_hermit_action_sprite],a.extra)
  local e=a.marked or w.entities[a.target]
  if e and e.kr5_hermit_mark==t.id then e.kr5_hermit_mark=nil end
  if e and e.vis and a.ban_ref then U.pop_bans(e.vis,a.ban_ref) end
  t.kr5_hermit_action=nil
end
function M.start(t,w,name,stats,rank)
  if t.kr5_hermit_action or t.kr5_attack or not t.kr5_hermit_action_sprite then return false end
  local enemy
  local point
  if name=="jump" then enemy,point=cluster(t,w,stats,rank,true)
  else
    local range=skills.value(stats,{"range"},rank,240)
    enemy=U.find_foremost_enemy(w.entities,t.pos,0,range,8/30,bit.bor(F_RANGED,F_EAT or 0),
      bit.bor(F_NIGHTMARE,F_MINIBOSS or 0,F_BOSS or 0),edible)
  end
  if not enemy then return false end
  local sprites=t.render.sprites
  local mode=t.tower_upgrade_persistent_data.current_mode or 1
  local a={name=name,stats=stats,rank=rank,target=enemy.id,mode=mode,
    point=point and {x=point.x,y=point.y},frog=snapshot(sprites[3]),leaf=sprites[5] and snapshot(sprites[5]),
    extra=snapshot(sprites[t.kr5_hermit_action_sprite])}
  t.kr5_hermit_action=a
  local flip=enemy.pos.x<t.pos.x
  if name=="jump" then
    M.sound("SkillATaunt")
    local clip=mode==0 and "pathjumpbgin2" or "pathjumpbgin"
    pose(t,3,clip,w.tick_ts,false,flip)
    if sprites[5] then pose(t,5,"pathjumpbgin",w.tick_ts,false,flip) end
    a.phase,a.at="begin",w.tick_ts+math.max(0.3,art.duration(sprites[3],clip))
  else
    M.sound("SkillBTaunt")
    enemy.kr5_hermit_mark=t.id
    a.marked=enemy
    if enemy.vis and F_EAT then a.ban_ref=U.push_bans(enemy.vis,F_EAT) end
    local clip=mode==0 and "eat2" or "eat"
    pose(t,3,clip,w.tick_ts,false,flip)
    a.phase,a.at="tongue",w.tick_ts+8/30
  end
  return true
end
function M.update(t,w)
  local a=t.kr5_hermit_action
  if not a then return false end
  local mode=t.tower_upgrade_persistent_data.current_mode or 1
  if t.tower.blocked or mode~=a.mode then finish(t,w); return false end
  local now,sprites=w.tick_ts,t.render.sprites
  local extra=sprites[t.kr5_hermit_action_sprite]
  local enemy=w.entities[a.target]
  local suffix=a.mode==0 and "2" or ""
  if a.phase=="begin" and now>=a.at then
    pose(t,3,"pathjumpbgidle"..suffix,now,true)
    a.phase,a.at="launch",now+0.3
  elseif a.phase=="launch" and now>=a.at then
    local next_point
    enemy,next_point=cluster(t,w,a.stats,a.rank,false)
    if next_point then a.point={x=next_point.x,y=next_point.y} end
    -- Keep the original predicted landing if the target disappears.
    a.landing={x=a.point.x,y=a.point.y}
    extra.hidden,extra.pos=false,{x=a.landing.x,y=a.landing.y}
    extra.flip_x=sprites[3].flip_x
    M.sound("Jump")
    pose(t,t.kr5_hermit_action_sprite,"pathjump"..suffix,now,false)
    a.phase,a.at="land",now+3/30
  elseif a.phase=="land" and now>=a.at then
    M.sound("Fall")
    M.land(t,w,a.stats,a.rank,a.landing)
    a.phase,a.at="land_end",now+math.max(0.3,art.duration(extra,"pathjump"..suffix))
  elseif a.phase=="land_end" and now>=a.at then
    a.phase,a.at="return_wait",now+0.3
  elseif a.phase=="return_wait" and now>=a.at then
    M.sound("BackToPond")
    a.shadow=M.fx(w,a.landing,"shadow","")
    pose(t,t.kr5_hermit_action_sprite,"pathjumpup"..suffix,now,false)
    a.phase,a.start,a.at="return",now,now+12/30
  elseif a.phase=="return" then
    local k=math.min(1,(now-a.start)/(12/30))
    extra.pos={x=a.landing.x+(t.pos.x-a.landing.x)*k,
      y=a.landing.y+(t.pos.y-a.landing.y)*k+240*k*(1-k)}
    if a.shadow then
      a.shadow.pos.x=a.landing.x+(t.pos.x-a.landing.x)*k
      a.shadow.pos.y=a.landing.y+(t.pos.y-a.landing.y)*k
    end
    if k>=0.5 and not a.down then
      a.down=true
      pose(t,t.kr5_hermit_action_sprite,"pathjumpdown"..suffix,now,true)
    end
    if k>=1 then
      extra.hidden=true
      pose(t,3,"pathjumpbgout"..suffix,now,false)
      if sprites[5] then pose(t,5,"pathjumpbgout",now,false) end
      a.phase,a.at="end",now+math.max(0.3,art.duration(sprites[3],"pathjumpbgout"..suffix))
    end
  elseif a.phase=="tongue" and now>=a.at then
    if not enemy or not enemy.health or enemy.health.dead then finish(t,w); return false end
    M.sound("Tongue")
    extra.prefix,extra.name,extra.animated,extra.hidden="kr5_hermit_toad_tower_tongue","run",true,false
    extra.offset,extra.scale={x=0,y=0},{x=1,y=1}
    pose(t,t.kr5_hermit_action_sprite,"run",now,false)
    a.phase,a.start,a.at="extend",now,now+11/30
  elseif a.phase=="extend" then
    if enemy and enemy.health and not enemy.health.dead then
      local off=enemy.unit and enemy.unit.hit_offset or {x=0,y=0}
      local x,y=enemy.pos.x+off.x,enemy.pos.y+off.y
      local ox,oy=t.pos.x,t.pos.y+27
      local dx,dy=x-ox,y-oy
      extra.pos={x=(x+ox)/2,y=(y+oy)/2}
      extra.r=math.atan2(dy,dx)
      extra.scale.x=math.sqrt(dx*dx+dy*dy)/137.5
      if not a.hit and now>=a.start+1/30 then
        skills.hermit_eat(t,w,enemy)
        M.fx(w,{x=x,y=y},"tonguehit","run")
        a.hit=true
      end
    end
    if now>=a.at then
      extra.hidden=true
      a.phase,a.at="end",now+0.2
    end
  elseif a.phase=="end" and now>=a.at then finish(t,w); return false end
  return t.kr5_hermit_action~=nil
end
-- Basic attacks use different target filters and projectile physics in each mode.
function M.origin(t,left)
  local engineer=t.tower_upgrade_persistent_data.current_mode==0
  local offsets={{30,30},{25,56},{33,60},{33,65}}
  local o=engineer and offsets[t.tower.level] or {13,60}
  return {x=left and -o[1] or o[1],y=o[2]}
end
function M.basic_target(t,w,prediction,scale)
  local mode=t.tower_upgrade_persistent_data.current_mode
  local flags=mode==0 and bit.bor(F_RANGED,F_AREA) or F_RANGED
  local bans=mode==0 and bit.bor(F_NIGHTMARE,F_FLYING) or F_NIGHTMARE
  return U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range*(scale or 1),
    prediction or 35/30,flags,bans)
end
function M.sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerHermitToad"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local E=require("entity_db")
local function damage(w,source,e,amount,kind)
  if not e.health or e.health.dead then return end
  local d=E:create_entity("damage")
  d.source_id,d.target_id,d.xp_dest_id=source,e.id,source
  d.value,d.damage_type,d.track_damage=amount,kind,true
  w.damage_queue[#w.damage_queue+1]=d
end
function M.fx(w,point,kind,clip)
  local c=E:create_entity("controller_kr5_hermit_fx")
  c.pos.x,c.pos.y=point.x,point.y
  local s=c.render.sprites[1]
  if kind=="jumpdecal" or kind=="shadow" then
    s.name,s.animated= "hermit_toad_tower_"..kind,false
    if kind=="jumpdecal" then s.anchor={x=0.70175,y=0.31364} end
  else
    s.prefix,s.name,s.animated,s.loop="kr5_hermit_toad_tower_"..kind,clip,true,false
  end
  s.z=(kind=="jumpdecal" or kind=="shadow") and Z_DECALS or Z_OBJECTS
  if kind=="splash" then s.anchor={x=0.712,y=0.15}; s.scale={x=1.4,y=1.4} end
  s.ts=w.tick_ts
  c.kr5_until=w.tick_ts+(kind=="jumpdecal" and 63/30 or kind=="shadow" and 12/30 or math.max(0.2,art.duration(s,clip)))
  simulation:queue_insert_entity(c)
  return c
end
function M.land(t,w,stats,rank,point)
  local radius=skills.value(stats,{"radius"},rank,100)
  local power=skills.value(stats,{"damage_min"},rank,80)
  local stun=skills.value(stats,{"stun_duration"},rank,2)
  M.fx(w,point,"jumpdecal","")
  for _,e in ipairs(U.find_enemies_in_range(w.entities,point,0,radius,F_AREA,
    bit.bor(F_FRIEND or 0,F_FLYING or 0)) or {}) do
    damage(w,t.id,e,math.ceil(power*(t.tower.damage_factor or 1)),DAMAGE_PHYSICAL)
    if E.entities.mod_stun and (not e.vis or
      (bit.band(e.vis.flags or 0,F_BOSS or 0)==0 and bit.band(e.vis.bans or 0,F_STUN or 0)==0)) then
      local m=E:create_entity("mod_stun")
      m.modifier.source_id,m.modifier.target_id,m.modifier.duration=t.id,e.id,stun
      simulation:queue_insert_entity(m)
    end
  end
end
function M.zone(c,w)
  local start,next_tick=w.tick_ts,w.tick_ts
  while w.tick_ts<start+1.75 do
    if w.tick_ts>=next_tick then
      for _,e in ipairs(U.find_enemies_in_range(w.entities,c.pos,0,60,F_AREA,
        bit.bor(F_FRIEND or 0,F_FLYING or 0)) or {}) do
        if E.entities.mod_slow then
          local m=E:create_entity("mod_slow")
          m.modifier.source_id,m.modifier.target_id,m.modifier.duration=c.kr5_owner,e.id,0.2
          m.slow.factor=c.kr5_slow
          simulation:queue_insert_entity(m)
        end
      end
      next_tick=w.tick_ts+5/30
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.fx_update(c,w)
  while w.tick_ts<c.kr5_until do coroutine.yield() end
  simulation:queue_remove_entity(c)
end
local function splash(shot,w)
  local b=shot.bullet
  for _,e in ipairs(U.find_enemies_in_range(w.entities,b.to,0,60,F_AREA,
    bit.bor(F_FRIEND or 0,F_FLYING or 0)) or {}) do
    local factor=U.dist_factor_inside_ellipse(e.pos,b.to,60)
    local amount=math.floor(b.damage_max-(b.damage_max-b.damage_min)*factor)
    damage(w,b.source_id,e,math.ceil(amount*(b.damage_factor or 1)),DAMAGE_PHYSICAL)
  end
  local c=E:create_entity("controller_kr5_hermit_zone")
  c.pos.x,c.pos.y=b.to.x,b.to.y
  c.kr5_owner,c.kr5_slow=b.source_id,shot.kr5_slow
  c.render.sprites[1].ts=w.tick_ts
  simulation:queue_insert_entity(c)
  M.fx(w,b.to,"hit2","run")
  M.sound("ShootEngineerImpact")
end
function M.projectile(shot,w)
  local b,s=shot.bullet,shot.render.sprites[1]
  local start=w.tick_ts
  U.animation_start(shot,"run",nil,start,true,1,true)
  if shot.kr5_hermit_mode==0 then
    local duration=25/30
    while w.tick_ts-start<duration do
      shot.pos.x,shot.pos.y,s.r=skills.arrow_point(b.from,b.to,w.tick_ts-start,duration,-1000)
      coroutine.yield()
    end
    shot.pos.x,shot.pos.y=b.to.x,b.to.y
    splash(shot,w)
  else
    local vx,vy=0,260
    while w.tick_ts-start<3 do
      local e=w.entities[b.target_id]
      local x,y=b.to.x,b.to.y
      if e and e.health and not e.health.dead then
        local off=e.unit and e.unit.hit_offset or {x=0,y=0}
        x,y=e.pos.x+(off.x or 0),e.pos.y+(off.y or 0)
      end
      local dx,dy=x-shot.pos.x,y-shot.pos.y
      local dist=math.sqrt(dx*dx+dy*dy)
      local dt=w.tick_length
      if dist<math.max(10,math.sqrt(vx*vx+vy*vy)*dt) then
        if e and e.health and not e.health.dead then
          damage(w,b.source_id,e,math.ceil(math.random(b.damage_min,b.damage_max)*(b.damage_factor or 1)),DAMAGE_MAGICAL)
          M.fx(w,{x=x,y=y},"hitfx","run")
        end
        break
      end
      local ax,ay=6000*dx/dist,6000*dy/dist
      vx,vy=vx+ax*dt,vy+ay*dt
      local speed=math.sqrt(vx*vx+vy*vy)
      if speed>450 then vx,vy=vx*450/speed,vy*450/speed end
      shot.pos.x,shot.pos.y=shot.pos.x+vx*dt,shot.pos.y+vy*dt
      s.r=math.atan2(vy,vx)
      coroutine.yield()
    end
  end
  simulation:queue_remove_entity(shot)
end
function M.register(db)
  if db.entities.controller_kr5_hermit_fx then return end
  local fx=db:register_t("controller_kr5_hermit_fx","controller_kr5_more_buff")
  db:add_comps(fx,"render")
  fx.render.sprites={db:clone_c("sprite")}
  fx.main_script.update=M.fx_update
  local zone=db:register_t("controller_kr5_hermit_zone","controller_kr5_hermit_fx")
  local s=zone.render.sprites[1]
  s.prefix,s.name,s.animated,s.loop="kr5_hermit_toad_tower_decal2","run",true,false
  s.z=Z_DECALS
  zone.main_script.update=M.zone
end
function M.cancel(t,w)
  finish(t,w)
end
function M.remove(t,w)
  finish(t,w)
  t.kr5_hermit_switch=nil
end
function M.switch_begin(t,w,mode)
  local clip=mode==1 and "changetower2" or "changetower"
  pose(t,3,clip,w.tick_ts,false,t.render.sprites[3].flip_x)
  if t.render.sprites[5] then pose(t,5,"changetower",w.tick_ts,false,false) end
  t.kr5_hermit_switch={mode=mode,at=w.tick_ts+9/30,done=w.tick_ts+33/30}
  M.sound(mode==1 and "SwitchToMage" or "SwitchToArtillery")
end
function M.switch_update(t,w)
  local a=t.kr5_hermit_switch
  if not a then return false end
  if t.tower.blocked then t.kr5_hermit_switch=nil; return false end
  if not a.splashed and w.tick_ts>=a.at then
    a.splashed=true
    local sprites=t.render.sprites
    if sprites[2] then sprites[2].name=a.mode==1 and "idle" or "idle2" end
    if sprites[4] then sprites[4].name=a.mode==1 and "blue" or "pruple" end
    M.fx(w,{x=t.pos.x+2,y=t.pos.y+10},"splash","run")
  end
  if w.tick_ts>=a.done then
    pose(t,3,a.mode==1 and "idle" or "idle2",w.tick_ts,true,t.render.sprites[3].flip_x)
    if t.render.sprites[5] then pose(t,5,"idle",w.tick_ts,true,false) end
    t.kr5_hermit_switch=nil
    return false
  end
  return true
end
return M
