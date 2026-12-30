-- Paladin Covenant combat actions and their timing.
local M={}
local art=require("mods.KR5Towers.core.more_combat_art")
local function value(stats,key,rank,default)
  local v=stats and stats[key]
  if type(v)=="table" then return v[rank] or default end
  return type(v)=="number" and v or default
end
local function sprite(s) return s.render and s.render.sprites and s.render.sprites[1] end
local function pose(s,prefix,name,now,loop)
  local r=sprite(s)
  if r then
    r.prefix=prefix
    require("utils").animation_start(s,name,nil,now,loop or false,1,true)
  end
end
local function sound(id)
  if id then require("sound_db"):queue(id) end
end
local function effect(store,source,target,kind,until_ts)
  local c=require("entity_db"):create_entity("controller_kr5_paladin_fx")
  c.kr5_target,c.kr5_kind,c.kr5_until=target.id,kind,until_ts
  c.pos.x,c.pos.y=target.pos.x,target.pos.y
  simulation:queue_insert_entity(c)
end
function M.promote(s,stats,rank,now)
  if not s or not s.soldier or s.soldier.tower_soldier_idx~=1 or s.kr5_veteran
    or not s.health or s.health.dead or (s.health.hp or 1)<=0 then return false end
  s.kr5_veteran,s.soldier.is_captain=true,true
  local hp=value(stats,"veteran_hp",rank,200)
  s.health.hp_max,s.health.hp=hp,hp
  s.health.armor=value(stats,"veteran_armor",rank,0.6)
  if s.regen then s.regen.health=value(stats,"veteran_regen_hp",rank,30) end
  for _,a in ipairs(s.melee and s.melee.attacks or {}) do
    a.damage_min,a.damage_max=value(stats,"veteran_damage_min",rank,14),value(stats,"veteran_damage_max",rank,22)
    a._original_damage_min,a._original_damage_max=a.damage_min,a.damage_max
    a.hit_time=12/30
  end
  if s.health_bar then
    if HEALTH_BAR_SIZE_MEDIUM then s.health_bar.type=HEALTH_BAR_SIZE_MEDIUM end
    if s.health_bar.offset then s.health_bar.offset.y=s.health_bar.offset.y+2 end
  end
  pose(s,"kr5_soldier_captain_lvl4","raise",now,false)
  s.kr5_promote_until=now+math.max(12/30,sprite(s) and art.duration(sprite(s),"raise") or 0)
  s.kr5_next_aura=now+value(stats,"veteran_aura_cooldown",rank,20)
  return true
end
local function restore(s,now)
  local r=sprite(s)
  if r and s.kr5_saved_prefix then
    pose(s,s.kr5_saved_prefix,"idle",now,true)
  end
  s.kr5_saved_prefix=nil
end
function M.cancel(s,now)
  if s.kr5_paladin_heal then s.kr5_paladin_heal.kr5_cancelled=true end
  s.kr5_paladin_heal=nil
  s.kr5_heal_until,s.kr5_heal_phase,s.kr5_aura_until,s.kr5_aura_fired,s.kr5_promote_until=nil,nil,nil,nil,nil
  restore(s,now)
end
function M.soldier(s,store,owner)
  if not s.kr5_paladin or not owner or owner.kr5_more_id~="paladin_covenant" or not s.health then return end
  local now=store.tick_ts
  if s.health.dead or (s.health.hp or 1)<=0 or (s.unit and s.unit.is_stunned) or (s.nav_rally and s.nav_rally.new) then
    if s.kr5_heal_until or s.kr5_aura_until or s.kr5_promote_until then M.cancel(s,now) end
    return
  end
  local powers=owner.powers or {}
  local lead=powers.lead
  if lead and lead.level>0 and M.promote(s,lead.kr5_stats,lead.level,now) then
    sound(owner.kr5_paladin_sounds and owner.kr5_paladin_sounds.lead_taunt)
  end
  if s.kr5_promote_until then
    if now<s.kr5_promote_until then return end
    s.kr5_promote_until=nil
    pose(s,"kr5_soldier_captain_lvl4","idle",now,true)
  end
  local r=sprite(s)
  local function action_pose(name,loop)
    pose(s,s.kr5_action_prefix,name,now,loop)
  end
  if s.kr5_heal_until then
    if not s.kr5_paladin_heal and now>=s.kr5_heal_hit then
      local h=s.kr5_heal_plan
      local c=require("entity_db"):create_entity("controller_kr5_more_heal")
      c.target_id,c.kr5_until,c.kr5_damage_factor_invulnerable=s.id,s.kr5_heal_hit+h.duration,true
      c.pos.x,c.pos.y=s.pos.x,s.pos.y
      c.kr5_amount,c.kr5_interval=h.amount,h.interval
      s.kr5_paladin_heal=c
      s.kr5_next_heal=s.kr5_heal_hit+h.cooldown
      simulation:queue_insert_entity(c)
      effect(store,s,s,"heal",c.kr5_until)
    end
    if now>=s.kr5_heal_end then
      s.kr5_heal_until,s.kr5_heal_phase,s.kr5_paladin_heal,s.kr5_heal_plan=nil,nil,nil,nil
      restore(s,now)
    elseif now>=s.kr5_heal_hit+s.kr5_heal_plan.duration and s.kr5_heal_phase~="end" then
      s.kr5_heal_phase="end"
      action_pose("end",false)
    elseif now>=s.kr5_heal_loop and s.kr5_heal_phase=="start" then
      s.kr5_heal_phase="loop"
      action_pose("loop",true)
    end
    return
  end
  if s.kr5_aura_until then
    if now>=s.kr5_aura_hit and not s.kr5_aura_fired then
      s.kr5_aura_fired=true
      local stats=lead and lead.kr5_stats
      local radius=value(stats,"veteran_aura_range",1,70)
      local duration=value(stats,"veteran_aura_duration",1,8)
      local factor=value(stats,"veteran_aura_damage_buff_factor",1,1.2)
      if stats then
        local timed=require("entity_db")
        for _,ally in pairs(store.entities) do
          local dx,dy=ally.pos and ally.pos.x-s.pos.x or math.huge,ally.pos and ally.pos.y-s.pos.y or math.huge
          if (ally.soldier or ally.hero) and ally.unit and not ally.enemy and ally.health and not ally.health.dead
            and not ally.kr5_captain_buff and dx*dx+dy*dy<=radius*radius then
            local c=timed:create_entity("controller_kr5_timed_effect")
            c.owner_id,c.target_id,c.seconds,c.multiplier=s.id,ally.id,duration,factor
            c.pos.x,c.pos.y=ally.pos.x,ally.pos.y
            ally.kr5_captain_buff=c
            simulation:queue_insert_entity(c)
            effect(store,s,ally,"buff",now+duration)
          end
        end
        effect(store,s,s,"aura",now+1)
      end
      sound(owner.kr5_paladin_sounds and owner.kr5_paladin_sounds.lead)
    end
    if now>=s.kr5_aura_until then
      s.kr5_aura_until,s.kr5_aura_fired=nil,nil
      restore(s,now)
    end
    return
  end
  -- Native attacks and movement finish before a timed action starts.
  if not r then return end
  local idle=r.name=="idle" or r.name=="idle2"
  local recovered=(r.name=="attack" or r.name=="attack2") and require("utils").animation_finished
    and require("utils").animation_finished(s)
  if not idle and not recovered then return end
  local heal=powers.healing_prayer
  if heal and heal.level>0 and now>=(s.kr5_next_heal or 0)
    and s.health.hp<=s.health.hp_max*value(heal.kr5_stats,"health_trigger_factor",heal.level,0.25) then
    local stats,rank=heal.kr5_stats,heal.level
    local hit=now+(s.kr5_veteran and 9 or 10)/30
    s.kr5_saved_prefix=r.prefix
    s.kr5_action_prefix=s.kr5_veteran and "kr5_paladin_soldiers_lvl4_captain_soldier_healing" or "kr5_paladin_soldier_lvl4_healing"
    s.kr5_heal_plan={duration=value(stats,"duration",rank,4),amount=value(stats,"heal",rank,3),
      interval=value(stats,"heal_every",rank,0.25),cooldown=heal.cooldown[rank] or 28}
    s.kr5_heal_hit,s.kr5_heal_phase=hit,"start"
    action_pose("start",false)
    local start_len=math.max(hit-now,art.duration(r,"start"))
    local end_len=math.max(1/30,art.duration(r,"end"))
    s.kr5_heal_loop=now+start_len
    s.kr5_heal_end=hit+s.kr5_heal_plan.duration+end_len
    s.kr5_heal_until=s.kr5_heal_end
    sound(owner.kr5_paladin_sounds and owner.kr5_paladin_sounds.heal)
    return
  end
  if s.kr5_veteran and lead and lead.level>0 and now>=(s.kr5_next_aura or 0) then
    local _,enemies=require("utils").find_foremost_enemy(store.entities,s.pos,0,90,false,0,F_FLYING)
    enemies=enemies or {}
    s.kr5_next_aura=now+15/30-1e-6
    for _,e in ipairs(enemies) do
      if not e.vis or bit.band(e.vis.flags,F_FLYING or 0)==0 then
        s.kr5_saved_prefix=r.prefix
        s.kr5_action_prefix="kr5_paladin_soldiers_lvl4_captain_soldier"
        s.kr5_aura_hit=now+8/30
        action_pose("armor",false)
        s.kr5_aura_until=now+math.max(18/30,art.duration(r,"armor"))
        s.kr5_next_aura=s.kr5_aura_hit+value(lead.kr5_stats,"veteran_aura_cooldown",1,20)
        return
      end
    end
  end
end
function M.door(t,store,spawned)
  local r=t.render and t.render.sprites[3]
  if not r then return end
  local now=store.tick_ts
  local function animate(name)
    require("utils").animation_start(t,name,nil,now,false,3,true)
  end
  if spawned then
    if not t.kr5_paladin_door or t.kr5_paladin_door.phase=="close" then animate("open") end
    t.kr5_paladin_door={phase="open",close_at=now+10/30}
  elseif t.kr5_paladin_door and t.kr5_paladin_door.phase=="open" and now>=t.kr5_paladin_door.close_at then
    animate("close")
    t.kr5_paladin_door.phase="close"
  end
end
function M.fx(c,store)
  local sprites=c.render.sprites
  local r=sprites[1]
  local started=store.tick_ts
  local kind=c.kr5_kind or "buff"
  if kind=="heal" then
    r.name,r.animated,r.loop="paladin_soldier_lvl4_healing_glow_0010",false,false
    local plus=require("entity_db"):clone_c("sprite")
    plus.name,plus.animated,plus.loop="kr5_paladin_soldiers_lvl4_healing_plusSymbol",true,true
    plus.z=r.z
    sprites[2]=plus
  elseif kind=="aura" then
    r.name,r.animated,r.loop="kr5_paladin_soldiers_lvl4_captain_armor_decal_start",true,false
  else
    r.name,r.animated,r.loop="paladin_soldiers_lvl4_captain_armor_mod_decal",false,false
  end
  while store.tick_ts<(c.kr5_until or started) do
    local target=store.entities[c.kr5_target]
    if not target or not target.health or target.health.dead then break end
    c.pos.x,c.pos.y=target.pos.x,target.pos.y
    if kind=="heal" and target.unit and target.unit.mod_offset then
      local o=target.unit.mod_offset
      for _,sp in ipairs(sprites) do sp.offset={x=o.x,y=o.y} end
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
return M