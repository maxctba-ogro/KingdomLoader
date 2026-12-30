-- Gift of Nature travels to a fixed area. Roots strike individual ground targets.
local M={}
local U,P,E=require("utils"),require("path_db"),require("entity_db")
local V=require("mods.KR5Towers.core.more_skills")
local function basic_target(t,w,a,skip_marked,preparing)
  local prediction=(a.node_prediction or 0)+(preparing and (a.shoot_time or 20/30) or 0)
  -- KR6 initializes bullet_attack.max_range to zero. Use the live tower range.
  local range=t.attacks.range
  local function eligible(e)
    return not skip_marked or not (e.kr5_vulnerabilities and e.kr5_vulnerabilities[t.id])
  end
  local enemy,_,predicted=U.find_foremost_enemy(w.entities,t.pos,0,range,
    prediction,a.vis_flags,a.vis_bans,eligible)
  if not enemy and skip_marked then
    enemy,_,predicted=U.find_foremost_enemy(w.entities,t.pos,0,range,
      prediction,a.vis_flags,a.vis_bans)
  end
  return enemy,predicted
end
function M.gift_target(t,w,stats,rank)
  local range=V.value(stats,{"max_range"},rank,230)
  local allies=U.find_soldiers_in_range(w.entities,t.pos,0,range,F_RANGED+F_FRIEND,0,function(e)
    return e.health and not e.health.dead and e.health.hp<e.health.hp_max
  end) or {}
  local _,ordered=U.find_entity_most_surrounded(allies)
  for _,e in ipairs(ordered or allies) do
    local nearby=U.find_enemies_in_range(w.entities,e.pos,0,50,F_RANGED+F_FRIEND,0)
    if nearby and #nearby>0 then return e end
  end
  return (ordered or allies)[1]
end
function M.gift(t,w,e,stats,rank)
  if not e or not e.health or e.health.dead then return false end
  local c=E:create_entity("controller_kr5_arb_gift")
  c.pos.x,c.pos.y=e.pos.x,e.pos.y
  if P.nearest_nodes and P.node_pos then
    local nodes=P:nearest_nodes(e.pos.x,e.pos.y,nil,{1},false)
    if nodes and nodes[1] then
      local pi,spi,ni=unpack(nodes[1])
      local point=P:node_pos(pi,spi,ni)
      if point and type(point.x)=="number" and type(point.y)=="number" then
        c.pos.x,c.pos.y=point.x,point.y
      end
    end
  end
  c.kr5_origin={x=t.pos.x,y=t.pos.y}
  c.kr5_stats,c.kr5_rank,c.kr5_owner=stats,rank,t.id
  simulation:queue_insert_entity(c)
  return true
end
function M.gift_update(c,w)
  local sprites=c.render.sprites
  local start=w.tick_ts
  local standing,impulse,travel=33/30,10/30,0.8
  local flight,stagger=standing+impulse+travel,3/30
  local start_offsets={{-35,67},{35,68},{0,50}}
  local end_offsets={{-50,60},{0,80},{50,60}}
  local destinations={{-20,30},{20,30},{0,50}}
  local routes={
    {{0,100,0},{0.3,100,50},{0.5,50,0},{0.7,0,20},{0.8,10,-10},{1,0,0}},
    {{0,0,0},{0.3,20,-20},{0.7,-20,-20},{1,0,0}},
    {{0,0,0},{0.1,-100,0},{0.2,-100,-50},{0.5,-50,0},{0.6,-50,0},{0.7,0,0},{0.8,-20,-10},{1,0,0}}
  }
  for _,s in ipairs(sprites) do s.ts=start end
  local function position(i,now,duration)
    local elapsed=now-start-(i-1)*stagger
    local launch={x=c.kr5_origin.x,y=c.kr5_origin.y+70}
    if elapsed<0 then return launch,true end
    if elapsed<flight then
      local initial={x=c.kr5_origin.x+start_offsets[i][1],y=c.kr5_origin.y+start_offsets[i][2]}
      local apex={x=initial.x+destinations[i][1],y=initial.y+destinations[i][2]}
      local target={x=c.pos.x+end_offsets[i][1],y=c.pos.y+end_offsets[i][2]}
      local from,to,k,arc
      if elapsed<standing then from,to,k,arc=launch,initial,elapsed/standing,8
      elseif elapsed<standing+impulse then
        from,to,k,arc=initial,apex,(elapsed-standing)/impulse,20
      else from,to,k,arc=apex,target,(elapsed-standing-impulse)/travel,24 end
      k=k*k*(3-2*k)
      return {x=from.x+(to.x-from.x)*k,y=from.y+(to.y-from.y)*k+math.sin(math.pi*k)*arc},false
    end
    local phase=math.max(0,math.min(1,(elapsed-flight)/duration))
    local route=routes[i]
    local left,right=route[1],route[#route]
    for j=2,#route do
      if phase<=route[j][1] then left,right=route[j-1],route[j];break end
    end
    local span=right[1]-left[1]
    local k=span>0 and (phase-left[1])/span or 0
    k=k*k*(3-2*k)
    return {x=c.pos.x+left[2]+(right[2]-left[2])*k,y=c.pos.y+left[3]+(right[3]-left[3])*k},false
  end
  local arrived=start+flight
  while w.tick_ts<arrived do
    for i,s in ipairs(sprites) do
      local pos,hidden=position(i,w.tick_ts,6)
      s.hidden=hidden
      s.offset={x=pos.x-c.pos.x,y=pos.y-c.pos.y}
    end
    coroutine.yield()
  end
  local pollen=E:create_entity("controller_kr5_arb_fx")
  pollen.pos.x,pollen.pos.y=c.pos.x,c.pos.y
  pollen.kr5_kind,pollen.kr5_until="pollen",w.tick_ts+V.value(c.kr5_stats,{"duration"},c.kr5_rank,6)
  simulation:queue_insert_entity(pollen)
  local stop,next_tick=pollen.kr5_until,w.tick_ts
  while w.tick_ts<stop do
    local now=w.tick_ts
    for i,s in ipairs(sprites) do
      local pos,hidden=position(i,now,stop-arrived)
      s.hidden=hidden
      s.offset={x=pos.x-c.pos.x,y=pos.y-c.pos.y}
    end
    if now>=next_tick then
      local radius=V.value(c.kr5_stats,{"radius"},c.kr5_rank,75)
      for _,e in ipairs(U.find_soldiers_in_range(w.entities,c.pos,0,radius,F_RANGED+F_FRIEND,0) or {}) do
        if e.health and not e.health.dead and e.health.hp<e.health.hp_max and
          (not e.vis or bit.band(e.vis.flags,F_FLYING or 0)==0) and (e.kr5_arb_next_heal or 0)<=now then
          e.health.hp=math.min(e.health.hp_max,e.health.hp+V.value(c.kr5_stats,{"heal_min"},c.kr5_rank,4))
          e.kr5_arb_next_heal=now+V.value(c.kr5_stats,{"heal_every"},c.kr5_rank,0.25)
          if not e.kr5_arb_heal_fx then
            local f=E:create_entity("controller_kr5_arb_fx")
            f.kr5_kind,f.kr5_target,f.kr5_until="heal",e.id,now+0.5
            f.pos.x,f.pos.y=e.pos.x,e.pos.y
            e.kr5_arb_heal_fx=f
            simulation:queue_insert_entity(f)
          end
        end
      end
      next_tick=now+0.25
    end
    coroutine.yield()
  end
  local fade_start,fade_length=w.tick_ts,10/30
  while w.tick_ts<fade_start+fade_length do
    local k=math.min(1,(w.tick_ts-fade_start)/fade_length)
    for i,s in ipairs(sprites) do
      local pos=position(i,stop,stop-arrived)
      local route=routes[i]
      local dx=route[#route][2]-route[#route-1][2]
      local out_x=dx<0 and -100 or 100
      s.offset={x=pos.x-c.pos.x+out_x*k,y=pos.y-c.pos.y}
      s.alpha=255*(1-k)
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.tower(t,w,animate,shoot,reset)
  local basic,gift,roots=t.attacks.list[1],t.attacks.list[2],t.attacks.list[3]
  local shared=1.5
  local last=w.tick_ts-shared+5/30
  basic.ts=w.tick_ts-basic.cooldown+5/30
  t.kr5_ready=t.kr5_ready or {}
  while true do
    local now=w.tick_ts
    reset(t,now,t.tower.blocked)
    if t.tower.blocked then
      last=now
    elseif t.kr5_attack then
      local a=t.kr5_attack
      if not a.fired and now>=a.release then
        if a.skill=="gift_of_nature" then
          local p=t.powers.gift_of_nature
          local ally=M.gift_target(t,w,p.kr5_stats,p.level)
          require("sound_db"):queue("KR5MoreTowerArboreanEmissaryGiftOfNature")
          if ally then
            M.gift(t,w,ally,p.kr5_stats,p.level)
            t.kr5_ready.gift_of_nature=a.started+(p.cooldown[p.level] or 20)
          else t.kr5_ready.gift_of_nature=now+10/30 end
        elseif a.skill=="wave_of_roots" then
          local p=t.powers.wave_of_roots
          if M.roots(t,w,p.kr5_stats,p.level,false) then
            require("sound_db"):queue("KR5MoreTowerArboreanEmissaryThornyGarden")
          end
          t.kr5_ready.wave_of_roots=a.started+(p.cooldown[p.level] or 15)
        else
          if not t.kr5_more_sounds then require("sound_db"):queue("KR5MoreTowerArboreanEmissaryBasicAttack") end
          local e,predicted=basic_target(t,w,basic,true)
          if e then shoot(t,w,e,basic,nil,predicted) end
          basic.ts=a.started
        end
        a.fired=true
      elseif a.fired and now>=a.finish then
        t.kr5_attack=nil
      end
      reset(t,now,false)
    elseif now-last>=shared then
      local gp=t.powers and t.powers.gift_of_nature
      local rp=t.powers and t.powers.wave_of_roots
      local ally=gp and gp.level>0 and now>=(t.kr5_ready.gift_of_nature or 0)
        and M.gift_target(t,w,gp.kr5_stats,gp.level)
      if ally then
        local duration=animate(t,ally,now,2/30,"gift_of_nature",w)
        t.kr5_attack={target=ally.id,skill="gift_of_nature",started=now,release=now+2/30,finish=now+duration}
        last=now
      else
        local enemies=U.find_enemies_in_range(w.entities,t.pos,0,200,F_STUN,bit.bor(F_FLYING,F_BOSS,F_NIGHTMARE,F_CLIFF,F_WATER)) or {}
        local ready=rp and rp.level>0 and now>=(t.kr5_ready.wave_of_roots or 0)
        if ready and #enemies>=2 then
          local duration=animate(t,enemies[1],now,33/30,"thorny_garden",w)
          t.kr5_attack={target=enemies[1].id,skill="wave_of_roots",started=now,release=now+33/30,finish=now+duration}
          last=now
        elseif now-basic.ts>=basic.cooldown then
          local enemy,predicted=basic_target(t,w,basic,true,true)
          if enemy then
            local duration=animate(t,enemy,now,basic.shoot_time or 20/30,nil,w)
            t.kr5_attack={target=enemy.id,started=now,release=now+(basic.shoot_time or 20/30),finish=now+duration,aim=predicted}
            last=now
          end
        end
      end
    end
    coroutine.yield()
  end
end
function M.projectile(shot,store)
  local b=shot.bullet
  local target=store.entities[b.target_id]
  local trail
  if b.particles_name then
    trail=E:create_entity(b.particles_name)
    trail.particle_system.emit=true
    trail.particle_system.track_id=shot.id
    simulation:queue_insert_entity(trail)
  end
  local vx,vy=0,0
  local start=store.tick_ts
  local last_x,last_y=shot.pos.x,shot.pos.y
  local deadline=start+5
  local function norm(x,y)
    local d=math.sqrt(x*x+y*y)
    if d<0.001 then return 0,0 end
    return x/d,y/d
  end
  local aim=target and target.pos or b.to
  if target and P.predict_enemy_pos then aim=P:predict_enemy_pos(target,5/30) end
  local ix,iy=norm(aim.x-shot.pos.x,aim.y-shot.pos.y)
  while store.tick_ts<deadline do
    target=store.entities[b.target_id]
    if not target or not target.health or target.health.dead or (target.vis and target.vis.bans and bit.band(target.vis.bans,F_RANGED)~=0) then
      target=nil
      b.target_id=nil
    else
      local off=target.unit and target.unit.hit_offset or {x=0,y=0}
      local tx,ty=target.pos.x+(off.x or 0),target.pos.y+(off.y or 0)
      local moved=math.max(math.abs(tx-b.to.x),math.abs(ty-b.to.y))
      if b.max_track_distance and moved>b.max_track_distance then
        target=nil
        b.target_id=nil
      else
        b.to.x,b.to.y=tx,ty
      end
    end
    local dx,dy=b.to.x-shot.pos.x,b.to.y-shot.pos.y
    local dist=math.sqrt(dx*dx+dy*dy)
    local dt=store.tick_length
    if dist<=450*dt then
      shot.pos.x,shot.pos.y=b.to.x,b.to.y
      if target then
        local d=require("script_utils").create_bullet_damage(b,target.id,shot.id)
        store.damage_queue[#store.damage_queue+1]=d
        local owner=store.entities[b.source_id]
        if owner then
          require("mods.KR5Towers.core.more_skills").vulnerable(owner,store,target,shot.kr5_vuln or 1.2,shot.kr5_vuln_duration or 5)
          local mod=target.kr5_vulnerabilities and target.kr5_vulnerabilities[owner.id]
          if mod then
            local f=target.kr5_arb_vuln_fx
            if not f then
              f=E:create_entity("controller_kr5_arb_fx")
              f.kr5_kind,f.kr5_target="weak",target.id
              target.kr5_arb_vuln_fx=f
              simulation:queue_insert_entity(f)
            end
            f.kr5_until,f.kr5_big=mod.kr5_until,target.unit and target.unit.size==UNIT_SIZE_LARGE
          end
        end
      end
      local hit=E:create_entity("controller_kr5_arb_fx")
      hit.pos.x,hit.pos.y=shot.pos.x,shot.pos.y
      hit.kr5_kind,hit.kr5_until="hit",store.tick_ts+19/30
      simulation:queue_insert_entity(hit)
      break
    end
    local nx,ny=norm(dx,dy)
    local ax,ay
    local age=store.tick_ts-start
    if age<0.1 then
      local impulse=(1-age)*9000
      ax,ay=impulse*(-iy),impulse*ix
    else
      local sx,sy=nx*450-vx,ny*450-vy
      if dist<=4*450*dt then sx,sy=norm(sx,sy);sx,sy=sx*1800,sy*1800 end
      ax,ay=sx*10,sy*10
      local al=math.sqrt(ax*ax+ay*ay)
      if al>1800 then ax,ay=ax*1800/al,ay*1800/al end
    end
    vx,vy=vx+ax*dt,vy+ay*dt
    local speed=math.sqrt(vx*vx+vy*vy)
    if speed>450 then vx,vy=vx*450/speed,vy*450/speed end
    last_x,last_y=shot.pos.x,shot.pos.y
    shot.pos.x,shot.pos.y=shot.pos.x+vx*dt,shot.pos.y+vy*dt
    local sprite=shot.render and shot.render.sprites[1]
    if sprite then sprite.r=math.atan2(shot.pos.y-last_y,shot.pos.x-last_x) end
    coroutine.yield()
  end
  if shot.render and shot.render.sprites[1] then shot.render.sprites[1].hidden=true end
  if trail and trail.particle_system then
    trail.particle_system.emit=false
    local lifetime=trail.particle_system.particle_lifetime and trail.particle_system.particle_lifetime[2] or 0
    local stop=store.tick_ts+lifetime
    while store.tick_ts<stop do coroutine.yield() end
    simulation:queue_remove_entity(trail)
  end
  simulation:queue_remove_entity(shot)
end
function M.roots(t,w,stats,rank,check_trigger)
  local trigger=V.value(stats,{"trigger_range"},rank,200)
  local reach=V.value(stats,{"effect_range"},rank,220)
  local bans=(F_FLYING or 0)+(F_BOSS or 0)+(F_NIGHTMARE or 0)+(F_CLIFF or 0)+(F_WATER or 0)
  if check_trigger~=false then
    local trigger_list=U.find_enemies_in_range(w.entities,t.pos,0,trigger,F_STUN,bans) or {}
    if #trigger_list<V.value(stats,{"min_targets"},rank,2) then return false end
  end
  local list=U.find_enemies_in_range(w.entities,t.pos,0,reach,F_STUN,bans) or {}
  for i=#list,2,-1 do local j=math.random(i); list[i],list[j]=list[j],list[i] end
  for i=1,math.min(#list,V.value(stats,{"max_targets"},rank,3)) do
    local e=list[i]
    V.arborean_root_hit(t,w,e,stats,rank)
    local f=E:create_entity("controller_kr5_arb_fx")
    f.kr5_kind,f.kr5_target,f.kr5_until="root",e.id,w.tick_ts+V.value(stats,{"mod_duration"},rank,3)
    f.kr5_big=e.unit and e.unit.size==UNIT_SIZE_LARGE
    f.pos.x,f.pos.y=e.pos.x,e.pos.y
    simulation:queue_insert_entity(f)
  end
  return #list>0
end
function M.fx(c,w)
  local s=c.render.sprites[1]
  local decal=c.render.sprites[2]
  if decal then decal.hidden=c.kr5_kind~="weak" end
  if c.kr5_kind=="pollen" then s.prefix=nil; s.name="kr5_arborean_emissary_gift_of_nature_pollen"
  elseif c.kr5_kind=="heal" then s.prefix=nil; s.name="kr5_arborean_emissary_gift_of_nature_heal_glow"
  elseif c.kr5_kind=="hit" then s.prefix="kr5_arborean_emissary_hit"; s.name="run"
  elseif c.kr5_kind=="weak" then
    local suffix=c.kr5_big and "big" or ""
    s.prefix="kr5_arborean_emissary_basic_attack_modifier"..(suffix~="" and "_"..suffix or "")
    s.name="run"
    if decal then
      decal.prefix=nil
      decal.name="kr5_arborean_emissary_basic_attack_modifier_decal"..(suffix~="" and "_"..suffix or "")
    end
  else s.prefix="kr5_arborean_emissary_thorny_garden_thorns_"..(c.kr5_big and "big" or "small"); s.name="run" end
  require("utils").animation_start(c,s.name,nil,w.tick_ts,c.kr5_kind=="pollen" or c.kr5_kind=="heal" or c.kr5_kind=="weak",1,true)
  local start=w.tick_ts
  while w.tick_ts<c.kr5_until do
    local e=c.kr5_target and w.entities[c.kr5_target]
    if c.kr5_target and (not e or not e.health or e.health.dead) then break end
    if e then c.pos.x,c.pos.y=e.pos.x,e.pos.y end
    if c.kr5_kind=="root" and not c.kr5_idle and w.tick_ts-start>=0.4 then
      c.kr5_idle=true; require("utils").animation_start(c,"idle",nil,w.tick_ts,true,1,true)
    end
    coroutine.yield()
  end
  local e=c.kr5_target and w.entities[c.kr5_target]
  if e and e.kr5_arb_heal_fx==c then e.kr5_arb_heal_fx=nil end
  if e and e.kr5_arb_vuln_fx==c then e.kr5_arb_vuln_fx=nil end
  if c.kr5_kind=="root" then
    require("utils").animation_start(c,"out",nil,w.tick_ts,false,1,true)
    local done=w.tick_ts+0.3
    while w.tick_ts<done do coroutine.yield() end
  end
  simulation:queue_remove_entity(c)
end
return M
