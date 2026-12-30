local M={}
local E,U,S=require("entity_db"),require("utils"),require("script_utils")
local values=require("mods.KR5Towers.core.more_skills")
local function alive(e) return e and e.health and not e.health.dead and (e.health.hp or 1)>0 end
local function inside(e,src,p)
  local low=values.value(p.kr5_stats,{"min_range"},p.level,80)
  local high=values.value(p.kr5_stats,{"max_range"},p.level,220)
  return U.is_inside_ellipse(e.pos,src.pos,high) and not U.is_inside_ellipse(e.pos,src.pos,low)
end
local function factor(p) return values.value(p.kr5_stats,{"damage_factor"},p.level,1.15) end
local function sound(t,key)
  if t.kr5_arcane_sounds and t.kr5_arcane_sounds[key] then
    require("sound_db"):queue(t.kr5_arcane_sounds[key])
  end
end
function M.fx(name,pos,store)
  local e=E:create_entity(name)
  e.pos.x,e.pos.y=pos.x,pos.y
  e.render.sprites[1].ts=store.tick_ts
  simulation:queue_insert_entity(e)
end
function M.fx_update(e,store)
  local sprite=e.render.sprites[1]
  local a=package.loaded["klove.animation_db"]
  local anim=a and a.db and a.db[sprite.name]
  local duration=anim and anim.frames and #anim.frames/(sprite.fps or a.fps or 30) or 9/30
  local stop=store.tick_ts+math.max(1/30,duration)
  while store.tick_ts<stop do coroutine.yield() end
  simulation:queue_remove_entity(e)
end
local function target(t,store,disintegrate)
  local flags=disintegrate and (F_DISINTEGRATED or F_RANGED) or F_RANGED
  local filter=disintegrate and function(e) return e.template_name~="enemy_overseer_hit_point" end or nil
  return U.find_foremost_enemy(store.entities,t.pos,0,disintegrate and 186 or t.attacks.range,0,flags,F_NIGHTMARE,filter)
end
local function eligible(t,e,p)
  return e~=t and e.tower and e.pos and not e.pending_removal and not e.tower.blocked and e.tower.can_be_mod~=false and
    inside(e,t,p) and factor(p)>(e.kr5_arcane_factor or 1)
end
local function candidates(t,store,p)
  local out={}
  for _,e in pairs(store.entities) do
    if eligible(t,e,p) then out[#out+1]=e end
  end
  return out
end
function M.empower(t,store,p)
  t.kr5_arcane_empowered=true
  for _,e in ipairs(candidates(t,store,p)) do
    if not e.kr5_arcane_aura then
      for _,existing in pairs(store.entities) do
        if existing.template_name=="controller_kr5_arcane_empowerment" and existing.modifier.target_id==e.id then
          e.kr5_arcane_aura=existing
          break
        end
      end
    end
    if not e.kr5_arcane_aura then
      local c=E:create_entity("controller_kr5_arcane_empowerment")
      c.modifier.target_id,c.kr5_target_id=e.id,e.id
      c.pos.x,c.pos.y=e.pos.x,e.pos.y
      e.kr5_arcane_aura=c
      simulation:queue_insert_entity(c)
    end
  end
  sound(t,"empowerment")
end
local function clear_aura(c,store)
  local e=store.entities[c.modifier.target_id]
  if e and e.kr5_arcane_aura==c then
    if e.tower then e.tower.damage_factor=(e.tower.damage_factor or 1)/(c.kr5_applied or 1) end
    e.kr5_arcane_aura,e.kr5_arcane_factor=nil,nil
  end
  c.kr5_applied=nil
end
function M.aura_remove(c,store) clear_aura(c,store) end
function M.aura(c,store)
  local e
  while true do
    e=store.entities[c.modifier.target_id]
    if e and c.kr5_target_id~=e.id then
      c.kr5_target_id,c.kr5_applied,c.kr5_visible=e.id,nil,nil
      e.kr5_arcane_aura=c
    end
    if not e or not e.tower or e.pending_removal or e.kr5_arcane_aura~=c then break end
    local best=1
    for _,src in pairs(store.entities) do
      local p=src.powers and src.powers.empowerment
      if src~=e and src.kr5_more_id=="arcane_wizard" and src.kr5_arcane_empowered and
        not src.pending_removal and p and p.level>0 and inside(e,src,p) then
        best=math.max(best,factor(p))
      end
    end
    if best==1 then break end
    e.tower.damage_factor=(e.tower.damage_factor or 1)/(c.kr5_applied or 1)*best
    c.kr5_applied,e.kr5_arcane_factor=best,best
    c.pos.x,c.pos.y=e.pos.x,e.pos.y
    local ring,particles=unpack(c.render.sprites)
    ring.hidden,particles.hidden=false,false
    if not c.kr5_visible then particles.ts=store.tick_ts; c.kr5_visible=true end
    local next_check=store.tick_ts+0.1
    repeat coroutine.yield() until store.tick_ts>=next_check
  end
  clear_aura(c,store)
  simulation:queue_remove_entity(c)
end
local function boss(e) return e.vis and bit.band(e.vis.flags or 0,bit.bor(F_BOSS,F_MINIBOSS))~=0 end
function M.lock_insert(c,store)
  local e=store.entities[c.modifier.target_id]
  c.modifier.ts=store.tick_ts
  if alive(e) and not boss(e) then
    c.kr5_bans=U.push_bans(e.vis,F_ALL)
    S.stun_inc(e)
  end
end
function M.lock_remove(c,store)
  local e=store.entities[c.modifier.target_id]
  if e and c.kr5_bans then
    U.pop_bans(e.vis,c.kr5_bans)
    S.stun_dec(e)
  end
  c.kr5_bans=nil
end
function M.lock(c,store)
  local m=c.modifier
  local stop=(m.ts or store.tick_ts)+5/30
  while alive(store.entities[m.target_id]) and store.tick_ts<stop do coroutine.yield() end
  local e=store.entities[m.target_id]
  if alive(e) then
    local d=E:create_entity("damage")
    d.source_id,d.target_id=c.id,e.id
    if boss(e) then
      d.damage_type,d.value=DAMAGE_MAGICAL,values.value(c.kr5_stats,{"boss_damage"},m.level,800)
    else
      d.damage_type=bit.bor(DAMAGE_DISINTEGRATE,DAMAGE_INSTAKILL,DAMAGE_NO_SPAWNS,DAMAGE_IGNORE_SHIELD)
      d.value=1
    end
    store.damage_queue[#store.damage_queue+1]=d
  end
  simulation:queue_remove_entity(c)
end
function M.disintegrate(t,store,e,stats,rank)
  if not alive(e) then return false end
  local shot=E:create_entity(t.attacks.list[1].bullet)
  local b=shot.bullet
  shot.pos.x,shot.pos.y=t.pos.x,t.pos.y+98
  b.source_id,b.target_id=t.id,e.id
  b.from,b.to={x=shot.pos.x,y=shot.pos.y},{x=e.pos.x,y=e.pos.y}
  shot.render.sprites[1].prefix="kr5_arcane_wizard_tower_lvl4_disintegration_ray"
  shot.kr5_combat_art={beam=155,hit=1,life=24}
  shot.kr5_disintegrate={stats=stats,rank=rank}
  shot.kr5_arcane=true
  local lock=E:create_entity("modifier_kr5_arcane_disintegrate")
  lock.modifier.source_id,lock.modifier.target_id,lock.modifier.level=t.id,e.id,rank
  lock.kr5_stats=stats
  simulation:queue_insert_entity(shot)
  simulation:queue_insert_entity(lock)
  return true
end
-- The original divides one damage roll into five pulses over ten frames.
function M.ray(shot,store)
  local b,p=shot.bullet,shot.kr5_combat_art
  local s=shot.render.sprites[1]
  local origin={x=b.from.x,y=b.from.y}
  U.animation_start(shot,s.name,nil,store.tick_ts,false,1,true)
  if not shot.kr5_disintegrate then M.fx("controller_kr5_arcane_start",origin,store) end
  local start=store.tick_ts
  local applied,raw,extra,per,remainder,cycles=false,0,0,0,0,0
  while store.tick_ts-start<p.life/30 do
    local e=store.entities[b.target_id]
    if not alive(e) then break end
    local off=e.unit and e.unit.hit_offset
    local x,y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
    local dx,dy=x-origin.x,y-origin.y
    shot.pos.x,shot.pos.y=(x+origin.x)/2,(y+origin.y)/2
    s.r=math.atan2(dy,dx)
    s.scale=s.scale or {x=1,y=1}
    s.scale.x=math.sqrt(dx*dx+dy*dy)/p.beam
    local elapsed=store.tick_ts-start
    if not applied and elapsed>=(p.hit or 2)/30 then
      applied=true
      if shot.kr5_disintegrate then
        M.fx("controller_kr5_arcane_disintegrate_end",{x=x,y=y},store)
      else
        M.fx("controller_kr5_arcane_end",{x=x,y=y},store)
        raw=math.ceil(U.frandom(b.damage_min,b.damage_max)*(b.damage_factor or 1))
        extra=math.max(0,raw-(e.health.hp or raw))
        per=math.floor((raw-extra)/5)
        remainder=raw-extra-per*5
      end
    end
    if applied and not shot.kr5_disintegrate then
      local since=elapsed-(p.hit or 2)/30
      local due=math.min(5,math.floor((since+0.00001)/(2/30)))
      while cycles<due do
        cycles=cycles+1
        local amount=per+(cycles==1 and remainder or 0)
        if amount>0 then
          local d=E:create_entity("damage")
          d.source_id,d.target_id,d.value=shot.id,e.id,amount
          d.damage_type=bit.bor(DAMAGE_MAGICAL,DAMAGE_ONE_SHIELD_HIT or 0)
          store.damage_queue[#store.damage_queue+1]=d
        end
      end
      if since>=10/30 and extra>0 then
        local d=E:create_entity("damage")
        d.source_id,d.target_id,d.value=shot.id,e.id,extra
        d.damage_type=bit.bor(DAMAGE_MAGICAL,DAMAGE_ONE_SHIELD_HIT or 0)
        store.damage_queue[#store.damage_queue+1]=d
        extra=0
      end
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(shot)
end
function M.tower(t,store,animate,shoot,reset)
  local state={last=store.tick_ts-2+5/30,dis=0,emp=0}
  t.kr5_arcane_state=state
  while true do
    local now=store.tick_ts
    local dis=t.powers and t.powers.disintegrate
    local emp=t.powers and t.powers.empowerment
    if dis and dis.level~=(state.dis_level or 0) then state.dis,state.dis_level=now,dis.level end
    if emp and emp.level~=(state.emp_level or 0) then state.emp,state.emp_level=now,emp.level end
    local a=t.kr5_attack
    if t.tower.blocked or t.pending_removal then
      if a then reset(t,now,true) end
      a=nil
    elseif a then
      if a.kind=="dis" and not a.loaded and now>=a.load then
        a.loaded=true
        M.fx("controller_kr5_arcane_disintegrate_start",{x=t.pos.x,y=t.pos.y+98},store)
      end
      if not a.fired and now>=a.release then
        local p=t.powers and t.powers[a.kind=="dis" and "disintegrate" or "empowerment"]
        if a.kind=="dis" then
          local e=target(t,store,true)
          if e and p and p.level>0 then M.disintegrate(t,store,e,p.kr5_stats,p.level) end
        elseif a.kind=="emp" then
          if p and p.level>0 then M.empower(t,store,p) end
        else
          local e=target(t,store,false)
          if e then shoot(t,store,e,t.attacks.list[1]) end
        end
        a.fired=true
      end
      if a.fired and now>=a.finish then reset(t,now,false); a=nil end
    end
    if not t.tower.blocked and not t.pending_removal and not t.kr5_attack and now-state.last>=2 then
      local dis=t.powers and t.powers.disintegrate
      local emp=t.powers and t.powers.empowerment
      local e,kind
      if dis and dis.level>0 and now>=state.dis then
        e=target(t,store,true)
        if e then kind="dis" else state.dis=now+10/30 end
      end
      if not kind and emp and emp.level>0 and now>=state.emp then
        local list=candidates(t,store,emp)
        if #list>0 then
          if t.kr5_arcane_empowered then
            M.empower(t,store,emp)
            state.emp=now+(emp.cooldown[emp.level] or emp.cooldown[1])
          else e,kind=list[1],"emp" end
        end
      end
      if not kind and now>=(state.basic_retry or 0) then
        e=target(t,store,false)
        if e then kind="basic" else state.basic_retry=now+10/30 end
      end
      if kind then
        local frames=kind=="dis" and 31 or kind=="emp" and 20 or 15
        local clip=kind=="dis" and "skill1" or kind=="emp" and "skill2" or nil
        local length=animate(t,e,now,frames/30,clip)
        t.kr5_attack={kind=kind,release=now+frames/30,load=now+13/30,finish=now+length}
        state.last=now
        if kind=="dis" then
          state.dis=now+(dis.cooldown[dis.level] or dis.cooldown[1])
          sound(t,"disintegrate")
        elseif kind=="emp" then state.emp=now+(emp.cooldown[emp.level] or emp.cooldown[1]) end
      end
    end
    coroutine.yield()
  end
end
function M.register(db)
  if db.entities.controller_kr5_arcane_empowerment then return end
  local aura=db:register_t("controller_kr5_arcane_empowerment","controller_kr5_more_buff")
  db:add_comps(aura,"render","modifier")
  aura.modifier.duration=1e99
  aura.modifier.keep_on_tower_upgrade=true
  aura.modifier.use_mod_offset=false
  aura.main_script.update,aura.main_script.remove=M.aura,M.aura_remove
  local ring,particles=db:clone_c("sprite"),db:clone_c("sprite")
  ring.name,ring.animated="arcane_wizard_tower_empowerment_decal",false
  ring.z,ring.offset=Z_TOWER_BASES+1,{x=0,y=5}
  particles.prefix,particles.name,particles.animated,particles.loop="kr5_arcane_wizard_tower_empowerment_particles","idle",true,true
  particles.z,particles.offset,particles.draw_order=Z_OBJECTS,{x=0,y=5},11
  aura.render.sprites={ring,particles}
  local lock=db:register_t("modifier_kr5_arcane_disintegrate","modifier")
  lock.main_script.insert,lock.main_script.update,lock.main_script.remove=M.lock_insert,M.lock,M.lock_remove
  lock.modifier.duration=5/30
  for name,clip in pairs({controller_kr5_arcane_disintegrate_start="kr5_arcane_wizard_tower_lvl4_disintegration_ray_charge_origin",
    controller_kr5_arcane_disintegrate_end="kr5_arcane_wizard_tower_lvl4_disintegration_hit_idle"}) do
    local fx=db:register_t(name,"controller_kr5_more_buff")
    db:add_comps(fx,"render")
    local s=db:clone_c("sprite")
    s.name,s.animated,s.loop,s.z=clip,true,false,Z_OBJECTS
    fx.render.sprites={s}
    fx.main_script.update=M.fx_update
  end
end
return M
