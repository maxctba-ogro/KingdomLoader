-- Event Horizon selects a cluster, hides its targets, and restores them on the path.
local M={}
local U,P,E=require("utils"),require("path_db"),require("entity_db")
local V=require("mods.KR5Towers.core.more_skills")
local function eligible(e,nodes)
  if not e or not e.enemy or not e.health or e.health.dead or not e.nav_path or e.nav_path.ni<nodes then return false end
  local v=e.vis
  return v and bit.band(v.flags,(F_BOSS or 0)+(F_MINIBOSS or 0)+(F_NIGHTMARE or 0))==0
    and bit.band(v.bans or 0,F_TELEPORT or 0)==0 and not e.kr5_stargazer_hidden
end
local function fx(kind,pos)
  local f=E:create_entity("controller_kr5_stargazer_fx")
  f.pos.x,f.pos.y=pos.x,pos.y
  f.kr5_kind=kind
  simulation:queue_insert_entity(f)
end
M.spawn_fx=fx
function M.fx(c,w)
  local s=c.render.sprites[1]
  local clip=c.kr5_kind=="ray_end" and "end" or "idle"
  s.prefix="kr5_elven_stargazers_tower_"..(c.kr5_kind=="big" and "event_horizon_decal_big" or
    c.kr5_kind=="small" and "event_horizon_decal" or (c.kr5_kind=="star" or c.kr5_kind=="ray_start") and "rising_star_hit_fx" or
    c.kr5_kind=="ray_end" and "ray_end" or "event_horizon")
  s.name=clip
  if c.kr5_kind=="ray_start" then s.scale={x=1.5,y=1.5} end
  U.animation_start(c,clip,nil,w.tick_ts,false,1,true)
  local short=c.kr5_kind=="ray_end" or c.kr5_kind=="ray_start"
  local until_ts=w.tick_ts+(short and 10 or 32)/30
  while w.tick_ts<until_ts do coroutine.yield() end
  simulation:queue_remove_entity(c)
end
local function pose(t,phase,now)
  local db=package.loaded["klove.animation_db"]
  for i,s in ipairs(t.render.sprites) do
    if s.prefix and i~=t.kr5_stargazer_fx then
      local name
      if s.group=="layers" then name=({start="attack_in",loop="atack_loop",out="attack_out",idle="idle"})[phase]
      elseif s.prefix:find("_elf",1,true) then
        name=({start="attack_in_event_horizon",loop="attack_loop_event_horizon",out="attack_out_event_horizon",idle="idle"})[phase]
      end
      if name and db and db.db[s.prefix.."_"..name] then
        U.animation_start(t,name,nil,now,phase=="loop" or phase=="idle",i,true)
      end
    end
  end
end
local function reveal(r)
  local e=r.entity
  if not e or not r.bans then return end
  U.pop_bans(e.vis,r.bans)
  if e.render then U.sprites_show(e,nil,nil,true) end
  if e.ui then e.ui.can_click=r.click end
  if e.health_bar then e.health_bar.hidden=r.bar end
  if e.kr5_stargazer_hidden==r.owner then e.kr5_stargazer_hidden=nil end
  r.bans=nil
end
function M.remove(c,w)
  for _,r in ipairs(c.kr5_targets or {}) do reveal(r) end
  local t=w.entities[c.kr5_owner]
  if t and t.kr5_stargazer_action==c then
    if t.kr5_stargazer_fx then t.render.sprites[t.kr5_stargazer_fx].hidden=true end
    pose(t,"idle",w.tick_ts)
    t.kr5_stargazer_action=nil
  end
  return true
end
function M.start(t,w,target,stats,rank)
  if t.kr5_stargazer_action or t.kr5_attack or not t.kr5_stargazer_fx then return false end
  local nodes=V.value(stats,{"teleport_nodes_back"},rank,20)
  if not eligible(target,nodes) then
    target=nil
    for _,e in ipairs(U.find_enemies_in_range(w.entities,t.pos,0,t.attacks.range,F_TELEPORT,
      (F_BOSS or 0)+(F_MINIBOSS or 0)+(F_NIGHTMARE or 0)) or {}) do
      if eligible(e,nodes) then target=e; break end
    end
  end
  if not target then return false end
  local c=E:create_entity("controller_kr5_stargazer_horizon")
  c.kr5_owner,c.kr5_anchor,c.kr5_nodes=t.id,target.id,nodes
  c.kr5_max=V.value(stats,{"max_targets"},rank,3)
  c.kr5_phase,c.kr5_at="windup",w.tick_ts+31/30
  c.kr5_fx_at=w.tick_ts+13/30
  t.kr5_stargazer_action=c
  pose(t,"start",w.tick_ts)
  simulation:queue_insert_entity(c)
  return true
end
function M.update(c,w)
  while true do
    local t=w.entities[c.kr5_owner]
    if not t or t.pending_removal or t.tower.blocked then break end
    local now=w.tick_ts
    if c.kr5_phase=="windup" then
      if now>=c.kr5_fx_at and not c.kr5_fx_started then
        c.kr5_fx_started=true
        M.sound("EventHorizonTeleportOut")
        pose(t,"loop",now)
        t.render.sprites[t.kr5_stargazer_fx].hidden=false
        U.animation_start(t,"idle",nil,now,true,t.kr5_stargazer_fx,true)
      end
      if now>=c.kr5_at then
        local anchor=w.entities[c.kr5_anchor]
        if not eligible(anchor,c.kr5_nodes) then break end
        local list=U.find_enemies_in_range(w.entities,anchor.pos,0,100,F_TELEPORT,
          bit.bor(F_BOSS,F_MINIBOSS,F_NIGHTMARE)) or {}
        c.kr5_targets={}
        local mid={x=0,y=0}
        for _,e in ipairs(list) do
          if #c.kr5_targets>=c.kr5_max then break end
          if eligible(e,0) then
            local pi,ni
            if P.find_valid_node then pi,ni=P:find_valid_node(e.nav_path.pi,math.max(1,e.nav_path.ni-c.kr5_nodes-5),1,NF_ALL) end
            if not ni then ni=e.nav_path.ni-c.kr5_nodes end
            ni=math.max(1,ni)
            local dest=ni+math.random(0,5)
            if P.is_node_valid and not P:is_node_valid(pi or e.nav_path.pi,dest) then dest=ni end
            local nav={pi=pi or e.nav_path.pi,spi=e.nav_path.spi,ni=dest}
            local pos=P:node_pos(nav)
            if pos then
              local r={entity=e,nav=nav,owner=c,click=e.ui and e.ui.can_click,bar=e.health_bar and e.health_bar.hidden}
              c.kr5_targets[#c.kr5_targets+1]=r
              mid.x,mid.y=mid.x+e.pos.x,mid.y+e.pos.y
              for _,obj in pairs(w.entities) do
                if (obj.modifier and obj.modifier.target_id==e.id) or
                  (obj.aura and obj.aura.track_source and obj.aura.source_id==e.id) then
                  simulation:queue_remove_entity(obj)
                end
              end
              U.unblock_all(w,e)
              if e.kr5_stargazer_mark then e.kr5_stargazer_mark.kr5_cancel=true end
              r.bans=U.push_bans(e.vis,F_ALL)
              e.kr5_stargazer_hidden=c
              if e.ui then e.ui.can_click=false end
              if e.health_bar then e.health_bar.hidden=true end
              if e.render then U.sprites_hide(e,nil,nil,true) end
            end
          end
        end
        if #c.kr5_targets>0 then
          mid.x,mid.y=mid.x/#c.kr5_targets,mid.y/#c.kr5_targets
          fx("middle",mid)
        end
        c.kr5_phase,c.kr5_at="hidden",now+0.7
      end
    elseif c.kr5_phase=="hidden" and now>=c.kr5_at then
      for _,r in ipairs(c.kr5_targets or {}) do
        local e=r.entity
        if w.entities[e.id]==e and e.health and not e.health.dead then
          local pos=P:node_pos(r.nav)
          if pos then
            e.nav_path.pi,e.nav_path.ni=r.nav.pi,r.nav.ni
            e.pos.x,e.pos.y=pos.x,pos.y
            fx(e.unit and e.unit.size==UNIT_SIZE_LARGE and "big" or "small",e.pos)
          end

        end
        reveal(r)
      end
      M.sound("EventHorizonTeleportIn")
      pose(t,"out",now)
      t.render.sprites[t.kr5_stargazer_fx].hidden=true
      c.kr5_phase,c.kr5_at="out",now+0.3
    elseif c.kr5_phase=="out" and now>=c.kr5_at then break end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end

-- The Stargazers fire five short rays after a shared charge.
function M.sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerElvenStargazers"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function basic_pose(t,phase,now)
  local db=package.loaded["klove.animation_db"]
  for i,s in ipairs(t.render.sprites) do
    if s.prefix and i~=t.kr5_stargazer_fx and i~=t.kr5_stargazer_moon then
      local name
      if s.group=="layers" then
        name=({enter="attack_in",loop="atack_loop",out="attack_out",idle="idle"})[phase]
      elseif s.prefix:find("_elf",1,true) then
        name=({enter="attack_in",loop="attack_loop",out="attack_out",idle="idle"})[phase]
      end
      if name and db and db.db[s.prefix.."_"..name] then
        U.animation_start(t,name,nil,now,phase=="loop" or phase=="idle",i,true)
      end
    end
  end
end
local function moon(t,name,now,loop)
  local i=t.kr5_stargazer_moon
  if not i then return end
  local s=t.render.sprites[i]
  s.hidden=name==nil
  if name then U.animation_start(t,name,nil,now,loop,i,true) end
end
local function mark(t,w,e,p)
  if not p or p.level<=0 then return end
  local c=e.kr5_stargazer_mark
  if c and not c.kr5_done then
    c.kr5_until=w.tick_ts+1
    c.kr5_rank=math.max(c.kr5_rank,p.level)
    return
  end
  c=E:create_entity("controller_kr5_stargazer_mark")
  c.kr5_target,c.kr5_owner,c.kr5_rank=e.id,t.id,p.level
  c.kr5_factor=t.tower.damage_factor or 1
  c.kr5_until=w.tick_ts+1
  c.kr5_stats=p.kr5_stats
  c.kr5_entity=e
  e.kr5_stargazer_mark=c
  simulation:queue_insert_entity(c)
end
function M.mark_remove(c)
  local e=c.kr5_entity
  if e and e.kr5_stargazer_mark==c then e.kr5_stargazer_mark=nil end
  c.kr5_done=true
  return true
end
function M.mark_update(c,w)
  local e=c.kr5_entity
  while e and not c.kr5_cancel and w.tick_ts<=c.kr5_until do
    if e.health and e.health.dead then
      local t=w.entities[c.kr5_owner] or {id=c.kr5_owner,tower={damage_factor=c.kr5_factor}}
      V.star_burst(t,w,e,{level=c.kr5_rank,kr5_stats=c.kr5_stats})
      break
    end
    if w.entities[c.kr5_target]~=e then break end
    coroutine.yield()
  end
  M.mark_remove(c)
  simulation:queue_remove_entity(c)
end
function M.fire(t,w,e)
  if not e or not e.health or e.health.dead then return end
  local a=t.attacks.list[1]
  local s=E:create_entity(a.bullet)
  local b=s.bullet
  local off=e.unit and e.unit.hit_offset or {x=0,y=0}
  local origin=t.kr5_stargazer_origin or {x=3,y=85.7}
  s.pos.x,s.pos.y=t.pos.x+origin.x,t.pos.y+origin.y
  b.from={x=s.pos.x,y=s.pos.y}
  b.to={x=e.pos.x+off.x,y=e.pos.y+off.y}
  b.source_id,b.target_id,b.damage_factor,b.level=t.id,e.id,t.tower.damage_factor or 1,0
  mark(t,w,e,t.powers and t.powers.stars_death)
  M.sound("BasicAttack")
  simulation:queue_insert_entity(s)
end
function M.ray(s,w)
  local b,sp=s.bullet,s.render.sprites[1]
  local start,applied=w.tick_ts,false
  U.animation_start(s,"idle",nil,start,false,1,true)
  fx("ray_start",b.from)
  local x,y=b.to.x,b.to.y
  while w.tick_ts-start<5/30 do
    local e=w.entities[b.target_id]
    if e and e.vis and bit.band(e.vis.bans or 0,F_RANGED)~=0 then e=nil;b.target_id=nil end
    if e and e.health and not e.health.dead then
      local off=e.unit and e.unit.hit_offset or {x=0,y=0}
      local nx,ny=e.pos.x+off.x,e.pos.y+off.y
      if math.abs(nx-x)<=300 and math.abs(ny-y)<=300 then x,y=nx,ny else e=nil;b.target_id=nil end
    end
    local dx,dy=x-b.from.x,y-b.from.y
    s.pos.x,s.pos.y=(x+b.from.x)/2,(y+b.from.y)/2
    sp.r=math.atan2(dy,dx)
    sp.scale={x=math.sqrt(dx*dx+dy*dy)/169,y=1}
    if not applied and w.tick_ts-start>=2/30 then
      applied=true
      if e and e.health and not e.health.dead then
        local d=require("script_utils").create_bullet_damage(b,e.id,s.id)
        w.damage_queue[#w.damage_queue+1]=d
        fx("ray_end",{x=x,y=y})
      end
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(s)
end
function M.tower(t,w)
  local a=t.attacks.list[1]
  local last=w.tick_ts-a.cooldown
  local ready=w.tick_ts+5/30
  local basic_retry=ready
  local cast
  while true do
    local now=w.tick_ts
    if t.tower.blocked then
      if cast then basic_pose(t,"idle",now);moon(t,nil,now);cast=nil end
    elseif not t.kr5_stargazer_action then
      if cast then
        local elapsed=now-cast.start
        if cast.phase=="elf" and elapsed>=0.5 then
          basic_pose(t,"enter",now)
          for i,s in ipairs(t.render.sprites) do
            if s.prefix and s.prefix:find("_elf",1,true) then U.animation_start(t,"attack_loop",nil,now,true,i,true) end
          end
          cast.phase="layers"
        end
        if cast.phase=="layers" and elapsed>=0.75 then
          for i,s in ipairs(t.render.sprites) do
            if s.group=="layers" then U.animation_start(t,"atack_loop",nil,now,true,i,true) end
          end
          moon(t,"start",now,false)
          cast.phase="moon"
        end
        if cast.phase=="moon" and elapsed>=1 then
          moon(t,"loop",now,true)
          cast.phase,cast.next="fire",now
        end
        if cast.phase=="fire" and now>=cast.next then
          local e,list=U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,false,F_RANGED,F_NIGHTMARE)
          if e and cast.shots<5 then
            local chosen=list and #list>0 and list[(cast.shots%#list)+1] or e
            M.fire(t,w,chosen or e)
            cast.shots=cast.shots+1
            cast.next=now+0.2
          end
          if not e or cast.shots>=5 then cast.phase,cast.next="out",now+0.2 end
        elseif cast.phase=="out" and now>=cast.next then
          basic_pose(t,"out",now)
          moon(t,"end",now,false)
          cast.phase,cast.next="finish",now+0.25
        elseif cast.phase=="finish" and now>=cast.next then
          basic_pose(t,"idle",now)
          moon(t,nil,now)
          cast=nil
        end
      elseif now>=ready and now-last>=2 then
        local p=t.powers and t.powers.teleport
        local anchor
        if p and p.level>0 and (not t.kr5_horizon_last or now-t.kr5_horizon_last>=(p.cooldown[p.level] or 20)) then
          local _,list=U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,false,F_TELEPORT,
            bit.bor(F_BOSS,F_MINIBOSS,F_NIGHTMARE))
          list=list or {}
          local nodes=V.value(p.kr5_stats,{"teleport_nodes_back"},p.level,20)
          for _,e in ipairs(list) do if eligible(e,nodes) then anchor=e;break end end
        end
        if anchor and M.start(t,w,anchor,p.kr5_stats,p.level) then
          last=now
          M.sound("EventHorizonCast")
          t.kr5_horizon_last=now
        else
          local e=now>=basic_retry and U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,false,F_RANGED,F_NIGHTMARE)
        if not e and now>=basic_retry then basic_retry=now+10/30 end
          if e then
            cast={start=now,phase="elf",shots=0}
            last=now
            for i,s in ipairs(t.render.sprites) do
              if s.prefix and s.prefix:find("_elf",1,true) then U.animation_start(t,"attack_in",nil,now,false,i,true) end
            end
          end
        end
      end
    end
    coroutine.yield()
  end
end

return M
