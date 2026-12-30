local M = {}
local E,U,S = require("entity_db"),require("utils"),require("script_utils")
local skills = require("mods.KR5Towers.core.more_skills")
local modes = require("mods.KR5Towers.core.more_modes")
local yield=coroutine.yield
local function distance(a,b)
  local x,y=a.x-b.x,a.y-b.y
  return x*x+y*y
end
local function target(t,store,max_range,min_range,node_prediction)
  local range=max_range or (t.attacks and t.attacks.range) or (t.barrack and t.barrack.rally_range) or 180
  local bans=t.kr5_more_id=="barrel" and bit.bor(F_NIGHTMARE,F_FLYING,F_CLIFF) or F_NIGHTMARE
  if t.kr5_more_id=="hermit_toad" then return require("mods.KR5Towers.core.more_hermit").basic_target(t,store,35/30) end
  if t.kr5_more_id=="dark_elf" then return require("mods.KR5Towers.core.more_dark_elf").target(t,store,range,min_range) end
  if t.kr5_more_id=="flamespitter" and node_prediction==nil then node_prediction=35/30 end
  return U.find_foremost_enemy(store.entities,t.pos,min_range or 0,range,node_prediction or false,F_RANGED,bans)
end
local art=require("mods.KR5Towers.core.more_combat_art")
-- Only play clips present in the active KR5 animation group.
local casts={
  armor_piercer={"armor_piercer",53},disintegrate={"skill1",31},
  bombardment={"skill1",45},overheat={"skill_2_charge",12},
  wave_of_roots={"thorny_garden",33},skill_barrel={"bad_barrel",43},
  skill_debuff={"mark_of_silence",27},skill_rider={"call_death_rider",27},
  massive_fear={"scream",16},dragon_split={"shoot_right",20},
  crystalize={"hability_2",16},spike_burst={"hability_1",26}
}
local function animate(t,enemy,now,windup,clip,store)
  if t.kr5_more_id=="dark_elf" and not clip then
    return require("mods.KR5Towers.core.more_dark_elf").animate(t,enemy,now,windup,store)
  end
  local duration=windup+0.1
  t.kr5_poses={}
  local db=package.loaded["klove.animation_db"]
  local left=enemy.pos.x<t.pos.x
  for index,s in ipairs(t.render.sprites) do
    if s.prefix and db and db.db then
      local function exists(key) return key and db.db[s.prefix.."_"..key] end
      local name,flip=clip,left
      if clip then
        if clip=="shoot_right" and left then name,flip="shoot_left",false end
        if enemy.pos.y>t.pos.y+35 and exists(name.."_back") then name=name.."_back" end
      else
        local angles=s.angles or {}
        local group=angles.shoot and "shoot" or angles.attack and "attack" or angles.shot and "shot"
        if group and #angles[group]<=3 and U.animation_name_facing_point then
          name,flip=U.animation_name_facing_point(t,group,enemy.pos,index,s.offset)
        end
        if group and not name then
          local a=angles[group]
          local dy=enemy.pos.y-t.pos.y-(s.offset and s.offset.y or 0)
          local dx=math.abs(enemy.pos.x-t.pos.x)
          local up=dy>0
          local slot=up and 1 or #a
          if #a==5 then
            slot=math.abs(dy)>2.4*dx and (up and 4 or 5) or math.abs(dy)<0.41*dx and 2 or (up and 3 or 1)
          end
          name=a[slot]
        end
        if not exists(name) then
          for _,key in ipairs({"attack","shoot","attack_in"}) do
            if exists(key) then name=key break end
          end
        end
        if t.kr5_more_id=="hermit_toad" and t.kr5_applied_mode==0 and exists("shoot2") then name="shoot2" end
      end
      if exists(name) then
        if s.group=="layers" then flip=false end
        t.kr5_poses[index]={name=s.name,loop=s.loop,flip=s.flip_x}
        local length=art.duration(s,name)
        duration=math.max(duration,length)
        local stem=name:match("^(attack)_in")
        if stem then
          local suffix=name:sub(10)
          local loop=stem.."_loop"..suffix
          local out=stem.."_out"..suffix
          if exists(loop) and exists(out) then
            local pose=t.kr5_poses[index]
            pose.loop_name,pose.out_name=loop,out
            pose.loop_at=now+length
            pose.out_at=now+math.max(length,windup)+(t.kr5_more_id=="sparking_geode" and 16 or 5)/30
            duration=math.max(duration,pose.out_at-now+art.duration(s,out))
          end
        end
        U.animation_start(t,name,flip,now,false,index,true)
      end
    end
  end
  return duration
end
local function reset(t,now,force)
  if not t.kr5_attack or (not force and (not t.kr5_attack.fired or now<t.kr5_attack.finish)) then return end
  for index,pose in pairs(t.kr5_poses or {}) do
    if t.render.sprites[index] then U.animation_start(t,pose.name,pose.flip or false,now,pose.loop~=false,index,true) end
  end
  if t.kr5_flame_fire_sprite then
    t.render.sprites[t.kr5_flame_fire_sprite].hidden=true
    t.kr5_flame_fire_at=nil
  end
  t.kr5_poses,t.kr5_attack,t.kr5_flame_plan=nil,nil,nil
end
local function powers(t,store)
  if not t.powers then return end
  t.kr5_ready=t.kr5_ready or {}
  local now=store.tick_ts
  if t.kr5_more_id=="hermit_toad" then
    local h=require("mods.KR5Towers.core.more_hermit")
    for _,name in ipairs({"instakill","jump"}) do
      local p=t.powers[name]
      if p and p.level>0 and now>=(t.kr5_ready[name] or 0) then
        if h.start(t,store,name,p.kr5_stats,p.level) then
          t.kr5_ready[name]=now+(p.cooldown[p.level] or p.cooldown[1])
          return
        end
        t.kr5_ready[name]=now+10/30
      end
    end
    return
  end
  for name,p in pairs(t.powers) do
    if not (t.kr5_more_id=="barrel" and name=="skill_warrior") and
      not (t.kr5_more_id=="dark_elf" and (name=="skill_soldiers" or name=="skill_buff")) and name~="skill_final_shot" and name~="rapacious_hunter" and not (t.kr5_more_id=="paladin_covenant" and name=="lead") and not (t.kr5_more_id=="paladin_covenant" and name=="healing_prayer") and type(p)=="table" and p.level and p.level>0 and p.kr5_stats and now>=(t.kr5_ready[name] or 0) then
      local reach=skills.value(p.kr5_stats,{"max_range","range","trigger_range","range_trigger","effect_range"},p.level,nil)
      local minimum=skills.value(p.kr5_stats,{"min_range"},p.level,0)
      local enemy=target(t,store,reach,minimum,name=="dragon_split" and 1 or false)
      local clip=t.attacks and not t.barrack and casts[name]
      if t.kr5_more_id=="barrel" and name=="skill_barrel" then
        local barrel=require("mods.KR5Towers.core.more_barrel")
        local e=barrel.target(t,store)
        if e and not t.kr5_attack then
          local delay=43/30
          local length=animate(t,e,now,delay,"bad_barrel")
          t.kr5_attack={target=e.id,release=now+delay,finish=now+length,skill=name,
            barrel_pos=barrel.aim(t,store,e,delay+25/30)}
          t.kr5_ready[name]=now+(p.cooldown[p.level] or 24)
        end
      elseif t.kr5_more_id=="flamespitter" and (name=="skill_bomb" or name=="skill_columns") then
        if not t.kr5_attack and (t.kr5_burst_left or 0)==0 then
          local flame=require("mods.KR5Towers.core.more_flamespitter")
          local plan=flame.prepare(t,store,name,p.kr5_stats,p.level)
          if plan then
            local delay=(name=="skill_bomb" and 50 or 16)/30
            local clip=name=="skill_bomb" and "blazing_trail" or "scorching_torches"
            local length=animate(t,store.entities[plan.target],now,delay,clip)
            t.kr5_flame_plan=plan
            t.kr5_flame_fire_at=now+16/30
            t.kr5_flame_fire_clip=clip
            t.kr5_attack={target=plan.target,release=now+delay,finish=now+length,skill=name,started=now}
          else t.kr5_ready[name]=now+0.5 end
        end
      elseif t.kr5_more_id=="arborean_emissary" and name=="gift_of_nature" then
        local ally=require("mods.KR5Towers.core.more_arborean").gift_target(t,store,p.kr5_stats,p.level)
        if ally and not t.kr5_attack then
          local length=animate(t,ally,now,2/30,"gift_of_nature")
          t.kr5_attack={target=ally.id,release=now+2/30,finish=now+length,skill=name}
        end
      elseif t.kr5_more_id=="hermit_toad" and (name=="jump" or name=="instakill") then
        local started=require("mods.KR5Towers.core.more_hermit").start(t,store,name,p.kr5_stats,p.level)
        t.kr5_ready[name]=now+(started and (p.cooldown[p.level] or p.cooldown[1] or 15) or 0.5)
      elseif clip then
        if enemy and p.kr5_stats.min_targets then
          local list=U.find_enemies_in_range(store.entities,t.pos,minimum,reach or t.attacks.range,F_RANGED,F_NIGHTMARE) or {}
          local count=0
          for _,candidate in ipairs(list) do
            local valid=true
            if name=="massive_fear" then
              valid=not (candidate.unit and candidate.unit.is_stunned) and
                not (candidate.vis and bit.band(candidate.vis.flags or 0,F_BOSS)~=0)
            end
            if valid then count=count+1 end
          end
          if count<skills.value(p.kr5_stats,{"min_targets"},p.level,1) then enemy=nil end
        end
        if enemy and not t.kr5_attack and (t.kr5_burst_left or 0)==0 then
          if t.kr5_more_id=="dragons" and name=="massive_fear" and t.kr5_dragon_sounds and t.kr5_dragon_sounds.screech then require("sound_db"):queue(t.kr5_dragon_sounds.screech) end
          local delay=clip[2]/30
          local length=animate(t,enemy,now,delay,clip[1])
          t.kr5_attack={target=enemy.id,started=now,release=now+delay,finish=now+length,skill=name}
        end
      elseif skills.cast(name,p.kr5_stats,p.level,t,store,enemy) then
        t.kr5_ready[name]=now+(p.cooldown[p.level] or p.cooldown[1] or 15)
      else t.kr5_ready[name]=now+0.5 end
    end
  end
end
local function shoot(t,store,enemy,a,drake,aim)
  local shot=E:create_entity(a.bullet)
  local offset=art.origin(t.kr5_more_id,t.tower.level,enemy.pos.x<t.pos.x)
  if t.kr5_more_id=="hermit_toad" then
    offset=require("mods.KR5Towers.core.more_hermit").origin(t,enemy.pos.x<t.pos.x)
  end
  if drake then
    local flip=enemy.pos.x<drake.pos.x
    shot.pos.x,shot.pos.y=drake.pos.x+(flip and -18 or 18),drake.pos.y+47
    shot.kr5_hit_offset=true
  else
    shot.pos.x,shot.pos.y=t.pos.x+offset.x,t.pos.y+offset.y
  end
  local b=shot.bullet
  if t.kr5_more_id=="flamespitter" then
    local origin,facing=require("mods.KR5Towers.core.more_flamespitter").origin(t,enemy)
    shot.pos.x,shot.pos.y=origin.x,origin.y
    shot.kr5_flame_pivot={x=t.pos.x,y=t.pos.y+20}
    shot.kr5_flame_basic,shot.kr5_flame_level,shot.kr5_flame_facing=true,t.tower.level,facing
  end
  b.source_id,b.target_id=t.id,enemy.id
  local star=t.powers and t.powers.stars_death
  if t.kr5_more_id=="elven_stargazers" and star and star.level>0 then
    t.kr5_hits=t.kr5_hits or {}
    t.kr5_hits[enemy.id]={enemy=enemy,until_ts=store.tick_ts+1}
  end
  b.from={x=shot.pos.x,y=shot.pos.y}
  b.to={x=aim and aim.x or enemy.pos.x,y=aim and aim.y or enemy.pos.y}
  b.damage_factor=t.tower.damage_factor or 1
  b.damage_min=b.damage_min+(t.kr5_bonus_min or 0)
  b.damage_max=b.damage_max+(t.kr5_bonus_max or 0)
  if t.kr5_more_id=="dark_elf" then
    local data=t.tower_upgrade_persistent_data
    b.damage_min=b.damage_min+(data.souls_extra_damage_min or 0)
    b.damage_max=b.damage_max+(data.souls_extra_damage_max or 0)
    shot.kr5_dark=true
    require("mods.KR5Towers.core.more_dark_elf").sound("BasicAttackCast")
  end
  shot.kr5_radius=t.kr5_radius
  if t.kr5_more_id=="royal_archers" then
    shot.kr5_arrow=true
    local off=enemy.unit and enemy.unit.hit_offset
    b.to.x,b.to.y=enemy.pos.x+(off and off.x or 0),enemy.pos.y+(off and off.y or 0)
  end
  if t.kr5_more_id=="barrel" then
    shot.kr5_barrel_base=true
    require("mods.KR5Towers.core.more_barrel").sound("BasicAttackCast")
  end
  if t.kr5_more_id=="arcane_wizard" then shot.kr5_arcane=true end
  if t.kr5_more_id=="arborean_emissary" then shot.kr5_arborean=true end
  if t.kr5_more_id=="tricannon" then skills.heat(t,shot,store) end
  shot.kr5_bounces,shot.kr5_bounce_range,shot.kr5_bounce_factor=t.kr5_bounces,t.kr5_bounce_range,t.kr5_bounce_factor
  shot.kr5_slow,shot.kr5_slow_duration=t.kr5_slow,t.kr5_slow_duration
  shot.kr5_vuln,shot.kr5_vuln_duration=t.kr5_vuln,t.kr5_vuln_duration
  modes.shot(t,shot)
  if t.kr5_more_sounds then require("sound_db"):queue(t.kr5_more_sounds) end
  simulation:queue_insert_entity(shot)
end

local function process_hits(t,store)
  if not t.kr5_hits then return end
  for id,hit in pairs(t.kr5_hits) do
    local e=hit.enemy
    if e.health and (e.health.dead or (e.health.hp or math.huge)<=0) then
      if t.kr5_more_id=="elven_stargazers" then
        local p=t.powers and t.powers.stars_death
        if p and p.level>0 then skills.star_burst(t,store,e,p) end

      end
      t.kr5_hits[id]=nil
    elseif store.tick_ts>=hit.until_ts then t.kr5_hits[id]=nil end
  end
end
local drake_offsets={
  {{14,10}},{{-36,10},{42,10}},{{-44,10},{14,25},{50,10}}
}
local function dragon_selection(t,now)
  local data=t.tower_upgrade_persistent_data
  local selected=t.user_selection and t.user_selection.menu_shown or false
  if data.is_awake==nil then data.is_awake=false end
  if selected~=data.is_awake then
    data.is_awake=selected
    local level=t.tower.level
    local clip=selected and "tap_in" or (level<4 and "tap_out" or "idle")
    U.animation_start(t,clip,nil,now,clip=="idle",2,true)
    local duration=(selected or level<4) and art.duration(t.render.sprites[2],clip) or 0
    t.kr5_dragon_selection={selected=selected,level=level,until_ts=now+duration}
  end
  local transition=t.kr5_dragon_selection
  if transition and transition.until_ts and now>=transition.until_ts then
    local clip=transition.selected and (transition.level<4 and "tap_loop" or "idle") or "idle"
    U.animation_start(t,clip,nil,now,true,2,true)
    t.kr5_dragon_selection={selected=transition.selected,level=transition.level}
  end
  local head=t.render.sprites[3]
  local power=t.powers and t.powers.massive_fear
  if head and power then
    local show=power.level and power.level>0
    if head.hidden==show then
      head.hidden=not show
      if show then U.animation_start(t,head.name,nil,now,false,3,true) end
    end
  end
end
local function ensure_drakes(t,store)
  if t.kr5_more_id~="dragons" then return end
  t.kr5_drakes=t.kr5_drakes or {}
  local offsets=drake_offsets[math.min(t.tower.level,3)]
  for i,o in ipairs(offsets) do
    if not t.kr5_drakes[i] then
      local d=E:create_entity("controller_kr5_drake")
      d.kr5_owner,d.kr5_index=t.id,i
      d.pos.x,d.pos.y=t.pos.x+o[1],t.pos.y+o[2]
      d.render.sprites[1].prefix="kr5_dlc_dragons_tower_drake_lvl"..t.tower.level
      d.kr5_next=store.tick_ts+t.attacks.list[1].cooldown
      t.kr5_drakes[i]=d
      simulation:queue_insert_entity(d)
    end
  end
end
function M.drake(d,store)
  local U=require("utils")
  local sprite=d.render.sprites[1]
  local state="spawn"
  local deadline=store.tick_ts+12/30
  U.animation_start(d,"spawn",nil,store.tick_ts,false,1,true)
  local function move(x,y,speed)
    local dx,dy=x-d.pos.x,y-d.pos.y
    local dist=math.sqrt(dx*dx+dy*dy)
    local step=speed*store.tick_length
    if dx~=0 then sprite.flip_x=dx<0 end
    if dist<=step then d.pos.x,d.pos.y=x,y; return true end
    d.pos.x,d.pos.y=d.pos.x+dx*step/dist,d.pos.y+dy*step/dist
    return false
  end
  local function pose(name,loop)
    U.animation_start(d,name,nil,store.tick_ts,loop,1,true)
  end
  while true do
    local t=store.entities[d.kr5_owner]
    if not t or t.pending_removal then break end
    local now=store.tick_ts
    local enemy=store.entities[d.kr5_target]
    if enemy and (not enemy.health or enemy.health.dead or
      distance(enemy.pos,t.pos)>t.attacks.range*t.attacks.range) then enemy=nil; d.kr5_target=nil end
    if t.tower.blocked then enemy=nil; d.kr5_target=nil end
    if state=="spawn" and now>=deadline then state="idle"; pose("idle",true) end
    if state=="idle" and not enemy and not t.tower.blocked and now>d.kr5_next then
      local reserved={}
      for _,other in ipairs(t.kr5_drakes or {}) do
        if other~=d and other.kr5_target then reserved[other.kr5_target]=true end
      end
      local candidates=U.find_enemies_in_range(store.entities,t.pos,0,t.attacks.range,F_RANGED,F_NIGHTMARE) or {}
      local best
      for _,e in ipairs(candidates) do
        local dist=distance(d.pos,e.pos)
        if not reserved[e.id] and (not best or dist<best) then enemy,best=e,dist end
      end
      if enemy then
        d.kr5_target=enemy.id
        d.kr5_next=now+t.attacks.list[1].cooldown
        state="fly"
        pose("fly",true)
      end
    end
    if state=="fly" then
      if not enemy then state="idle"; pose("idle",true)
      else
        local x,y=enemy.pos.x,enemy.pos.y+(enemy.flight_height or 0)
        local path=package.loaded.path_db
        if not path then local ok,value=pcall(require,"path_db"); if ok then path=value end end
        if enemy.nav_path and path and path.predict_enemy_pos then
          local travel=math.sqrt(distance(d.pos,{x=x,y=y}))/120
          local predicted=path:predict_enemy_pos(enemy,travel)
          if predicted then x,y=predicted.x,predicted.y+(enemy.flight_height or 0) end
        end
        if distance(d.pos,{x=x,y=y})<30*30 then
          state,deadline="attack",now+12/30
          pose("attack",false)
        else move(x,y,120) end
      end
    elseif state=="attack" and now>=deadline then
      if enemy then shoot(t,store,enemy,t.attacks.list[1],d) end
      d.kr5_target=nil
      state,deadline="recover",now+math.max(0.1,art.duration(sprite,"attack")-12/30)
    elseif state=="recover" and now>=deadline then state="idle"; pose("idle",true)
    elseif state=="idle" then
      local o=drake_offsets[math.min(t.tower.level,3)][d.kr5_index]
      local angle=now*1.5+d.kr5_index*2
      move(t.pos.x+o[1]+24*math.cos(angle),t.pos.y+o[2]+12*math.sin(angle),80)
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(d)
end
function M.tower(t,store)
  if t.kr5_more_id=="royal_archers" then return require("mods.KR5Towers.core.more_royal").tower(t,store) end
  if t.kr5_more_id=="ballista" then return require("mods.KR5Towers.core.more_ballista").tower(t,store) end
  if t.kr5_more_id=="tricannon" then return require("mods.KR5Towers.core.more_tricannon").tower(t,store,animate,shoot,reset) end
  if t.kr5_more_id=="arcane_wizard" then return require("mods.KR5Towers.core.more_arcane").tower(t,store,animate,shoot,reset) end
  if t.kr5_more_id=="arborean_emissary" then return require("mods.KR5Towers.core.more_arborean").tower(t,store,animate,shoot,reset) end
  if t.kr5_more_id=="hermit_toad" then modes.change(t) end
  if t.kr5_more_id=="elven_stargazers" then return require("mods.KR5Towers.core.more_stargazers").tower(t,store) end
  local a=t.attacks.list[1]
  a.ts=store.tick_ts-a.cooldown+(t.kr5_more_id=="hermit_toad" and 2 or 5/30)
  while true do
    local now=store.tick_ts
    if t.kr5_more_id=="dragons" then
      dragon_selection(t,now)
      skills.repeat_fear(t,store)
    end
    local previous_mode=t.kr5_applied_mode
    modes.change(t)
    local switching=false
    if t.kr5_more_id=="hermit_toad" then
      local h=require("mods.KR5Towers.core.more_hermit")
      if previous_mode~=nil and previous_mode~=t.kr5_applied_mode then
        h.cancel(t,store)
        reset(t,now,true)
        h.switch_begin(t,store,t.kr5_applied_mode)
      end
      switching=h.switch_update(t,store)
    end
    if not switching then

    if not t.tower.blocked then ensure_drakes(t,store) end
    reset(t,now,t.tower.blocked)
    if t.kr5_flame_fire_sprite and t.kr5_flame_fire_at and now>=t.kr5_flame_fire_at then
      local index=t.kr5_flame_fire_sprite
      t.render.sprites[index].hidden=false
      U.animation_start(t,t.kr5_flame_fire_clip,nil,now,false,index,true)
      t.kr5_flame_fire_at=nil
    end
    for index,pose in pairs(t.kr5_poses or {}) do
      if pose.out_at and now>=pose.out_at then
        U.animation_start(t,pose.out_name,nil,now,false,index,true)
        pose.out_at,pose.loop_at=nil,nil
      elseif pose.loop_at and now>=pose.loop_at then
        U.animation_start(t,pose.loop_name,nil,now,true,index,true)
        pose.loop_at=nil
      end
    end
    if t.kr5_more_id=="dark_elf" then
      local dark=require("mods.KR5Towers.core.more_dark_elf")
      dark.pose_update(t,store)
      dark.update(t,store)
      dark.collect(t,store)
    end
    process_hits(t,store)
    local hermit_active=t.kr5_more_id=="hermit_toad" and require("mods.KR5Towers.core.more_hermit").update(t,store)
    local barrel_spawning=t.kr5_more_id=="barrel" and require("mods.KR5Towers.core.more_barrel").update(t,store)
    if not t.tower.blocked and not barrel_spawning then
      if not hermit_active and not t.kr5_stargazer_action then powers(t,store) end
      local attack=t.kr5_attack
      if attack and attack.flame and not attack.fired then
        local current=store.entities[attack.target]
        if not current or not current.health or current.health.dead or
            (U.is_inside_ellipse and not U.is_inside_ellipse(current.pos,t.pos,t.attacks.range)) then
          current=target(t,store,nil,nil,0)
        end
        if current then
          attack.target=current.id
          attack.point={x=current.pos.x,y=current.pos.y}
        end
        local phase=now-attack.started>=14/30 and "attack" or "idle"
        require("mods.KR5Towers.core.more_flamespitter").face(t,attack.point,now,phase,now>=attack.release)
      end
      if attack and not attack.fired and now>=attack.release then
        local e=store.entities[attack.target]
        if attack.flame then
          shoot(t,store,{id=attack.target,pos=attack.point},a,nil,attack.point)
        elseif t.kr5_more_id=="barrel" and attack.skill=="skill_barrel" then
          require("mods.KR5Towers.core.more_barrel").release(t,store,attack)
        elseif t.kr5_more_id=="barrel" and attack.barrel_pos then
          shoot(t,store,e or attack.barrel_target,a,nil,attack.barrel_pos)
          t.kr5_burst_left=0
        elseif attack.skill then
          local p=t.powers[attack.skill]
          local committed=t.kr5_more_id=="flamespitter" and t.kr5_flame_plan
          local ok=(committed or (e and e.health and not e.health.dead)) and skills.cast(attack.skill,p.kr5_stats,p.level,t,store,e)
          local cooldown=ok and (p.cooldown[p.level] or p.cooldown[1] or 15) or 0.5
          t.kr5_ready[attack.skill]=(ok and (committed or attack.skill=="massive_fear") and attack.started or now)+cooldown
        elseif t.kr5_more_id=="hermit_toad" and attack.hermit_aim then
          local h=require("mods.KR5Towers.core.more_hermit")
          local next_enemy,_,point=h.basic_target(t,store,1,1.1)
          shoot(t,store,next_enemy or attack.hermit_target,a,nil,point or attack.hermit_aim)
          h.sound(t.kr5_applied_mode==0 and "ShootEngineer" or "ShootMagic")
        elseif e and e.health and not e.health.dead then
          shoot(t,store,e,a,nil,attack.barrel_pos)
          t.kr5_burst_left=math.max(0,(t.kr5_burst_count or 1)-1)
          t.kr5_next_shot=now+(t.kr5_burst_interval or 0.12)
        end
        attack.fired=true
      end
      if t.kr5_burst_left and t.kr5_burst_left>0 and now>=t.kr5_next_shot then
        local e=target(t,store)
        if e then
          shoot(t,store,e,a)
          t.kr5_burst_left=t.kr5_burst_left-1
          t.kr5_next_shot=now+(t.kr5_burst_interval or 0.12)
        else t.kr5_burst_left=0 end
      end
      local cooldown=a.cooldown
      if t.kr5_more_id~="dragons" and not t.kr5_hermit_action and not t.kr5_stargazer_action and not t.kr5_attack and (t.kr5_burst_left or 0)==0 and now-a.ts>=cooldown then
        local e,_,hermit_aim=target(t,store)
        if not e and t.kr5_more_id=="dark_elf" then a.ts=now-cooldown+10/30-1e-6 end
        if t.kr5_more_id=="flamespitter" then
          local flame=require("mods.KR5Towers.core.more_flamespitter")
          if not e then
            a.ts=now-cooldown+10/30-1e-6
          elseif flame.face(t,e.pos,now,"idle",false) then
            flame.start(t,now)
            flame.face(t,e.pos,now,"idle",true)
            a.ts=now
            t.kr5_attack={flame=true,target=e.id,point={x=e.pos.x,y=e.pos.y},started=now,release=now+35/30,finish=now+35/30+0.5}
          end
        elseif e then
          local windup=a.shoot_time or 0
          local duration,release=animate(t,e,now,windup,nil,store)
          a.ts=now
          local aim=t.kr5_more_id=="barrel" and require("mods.KR5Towers.core.more_barrel").aim(t,store,e,windup+25/30) or nil
          t.kr5_attack={target=e.id,release=now+(release or windup),finish=now+duration,barrel_pos=aim,barrel_target=aim and e or nil,
            hermit_aim=t.kr5_more_id=="hermit_toad" and hermit_aim or nil,
            hermit_target=t.kr5_more_id=="hermit_toad" and e or nil}
        end
      end
    else t.kr5_burst_left=0 end
    end
    yield()
  end
end
local function hit(shot,store,enemy)
  local b=shot.bullet
  if shot.kr5_stun and E.entities.mod_stun then
    local kind=shot.kr5_star and E.entities.modifier_kr5_stargazer_star_stun and "modifier_kr5_stargazer_star_stun" or "mod_stun"
    local m=E:create_entity(kind)
    m.modifier.source_id,m.modifier.target_id,m.modifier.duration=b.source_id,enemy.id,shot.kr5_stun
    simulation:queue_insert_entity(m)
  end
  local d=S.create_bullet_damage(b,enemy.id,shot.id)
  store.damage_queue[#store.damage_queue+1]=d
  local owner=store.entities[b.source_id]
  if not shot.kr5_no_on_hit and owner and owner.kr5_more_id=="dark_elf" then
    require("mods.KR5Towers.core.more_dark_elf").on_hit(owner,store,enemy,d)
  end

  if shot.kr5_armor_reduction and enemy.health then
    enemy.health.armor=math.max(0,(enemy.health.armor or 0)-shot.kr5_armor_reduction)
  end
  if shot.kr5_vuln and owner then
    skills.vulnerable(owner,store,enemy,shot.kr5_vuln,shot.kr5_vuln_duration or 1)
  end
  if shot.kr5_slow and E.entities.mod_slow then
    local m=E:create_entity("mod_slow")
    m.modifier.source_id,m.modifier.target_id,m.modifier.duration=b.source_id,enemy.id,shot.kr5_slow_duration or 2
    m.slow.factor=shot.kr5_slow
    simulation:queue_insert_entity(m)
  end
end
local function impact(shot,store,enemy)
  local list={enemy}
  if shot.kr5_radius and shot.kr5_radius>0 then
    list=U.find_enemies_in_range(store.entities,enemy.pos,0,shot.kr5_radius,F_RANGED,F_NIGHTMARE) or {}
    if #list==0 then list={enemy} end
  end
  local b=shot.bullet
  local low,high=b.damage_min,b.damage_max
  for _,e in ipairs(list) do
    if e.id~=enemy.id and shot.kr5_splash then b.damage_min,b.damage_max=shot.kr5_splash[1],shot.kr5_splash[2] end
    hit(shot,store,e)
    b.damage_min,b.damage_max=low,high
  end
  return list
end
local function projectile_hit_fx(shot,store,pos)
  local name=shot.kr5_panda_hit_fx
  if not name then return end
  local fx=E:create_entity(name)
  fx.pos.x,fx.pos.y=pos.x,pos.y
  fx.render.sprites[1].ts=store.tick_ts
  simulation:queue_insert_entity(fx)
end
function M.arcane_fx(name,pos,store)
  local e=E:create_entity(name)
  e.pos.x,e.pos.y=pos.x,pos.y
  e.render.sprites[1].ts=store.tick_ts
  simulation:queue_insert_entity(e)
end
function M.arcane_fx_update(e,store)
  return require("mods.KR5Towers.core.more_arcane").fx_update(e,store)
end
-- Beams remain visible through their original animation and track the target.
local function beam(shot,store)
  local b,p=shot.bullet,shot.kr5_combat_art
  local sprite=shot.render.sprites[1]
  sprite.scale=sprite.scale or {x=1,y=1}
  local origin={x=b.from.x,y=b.from.y}
  if shot.kr5_arcane then M.arcane_fx("controller_kr5_arcane_start",origin,store) end
  local seen,remaining={},shot.kr5_bounces or 0
  while true do
    local enemy=store.entities[b.target_id]
    if not enemy or not enemy.health or enemy.health.dead then break end
    local start,applied=store.tick_ts,false
    while store.tick_ts-start < (p.life or 12)/30 do
      if not enemy.health or enemy.health.dead then break end
      local offset=enemy.unit and enemy.unit.hit_offset
      local x,y=enemy.pos.x+(offset and offset.x or 0),enemy.pos.y+(offset and offset.y or 0)
      if p.ground then
        shot.pos.x,shot.pos.y=enemy.pos.x,enemy.pos.y
      else
        local dx,dy=x-origin.x,y-origin.y
        shot.pos.x,shot.pos.y=(x+origin.x)/2,(y+origin.y)/2
        sprite.r=math.atan2(dy,dx)
        sprite.scale.x=math.sqrt(dx*dx+dy*dy)/p.beam
      end
      if not applied and store.tick_ts-start >= (p.hit or 0)/30 then
        if shot.kr5_arcane then M.arcane_fx("controller_kr5_arcane_end",{x=x,y=y},store) end
        if shot.kr5_disintegrate then
          local owner=store.entities[b.source_id] or {id=b.source_id}
          skills.disintegrate_hit(owner,store,enemy,shot.kr5_disintegrate.stats,shot.kr5_disintegrate.rank)
        else
          impact(shot,store,enemy)
          projectile_hit_fx(shot,store,{x=x,y=y})
        end
        applied=true
      end
      yield()
    end
    if not applied then break end
    seen[enemy.id]=true
    if remaining<=0 then break end
    local candidate,best
    for _,e in ipairs(U.find_enemies_in_range(store.entities,enemy.pos,0,shot.kr5_bounce_range or 100,F_RANGED,F_NIGHTMARE) or {}) do
      local d=distance(enemy.pos,e.pos)
      if not seen[e.id] and (not best or d<best) then candidate,best=e,d end
    end
    if not candidate then break end
    origin={x=enemy.pos.x,y=enemy.pos.y}
    b.target_id=candidate.id
    local factor=shot.kr5_bounce_factor or 1
    b.damage_min=math.max(1,math.floor(b.damage_min*factor))
    b.damage_max=math.max(1,math.floor(b.damage_max*factor))
    remaining=remaining-1
  end
  simulation:queue_remove_entity(shot)
end
local function arrow(shot,store)
  local b,sprite=shot.bullet,shot.render.sprites[1]
  local start=store.tick_ts
  local duration=skills.arrow_duration(40,-1000)
  while store.tick_ts-start<duration do
    local enemy=store.entities[b.target_id]
    if enemy and enemy.health and not enemy.health.dead then
      local off=enemy.unit and enemy.unit.hit_offset
      b.to.x,b.to.y=enemy.pos.x+(off and off.x or 0),enemy.pos.y+(off and off.y or 0)
    end
    shot.pos.x,shot.pos.y,sprite.r=skills.arrow_point(b.from,b.to,store.tick_ts-start,duration,-1000)
    sprite.flip_y=b.to.x<b.from.x
    yield()
  end
  local enemy=store.entities[b.target_id]
  if enemy and enemy.health and not enemy.health.dead then impact(shot,store,enemy) end
  simulation:queue_remove_entity(shot)
end
local function star_projectile(shot,store)
  local b,s=shot.bullet,shot.render.sprites[1]
  local start=store.tick_ts
  while store.tick_ts-start<shot.kr5_flight do
    local k=math.min(1,(store.tick_ts-start)/shot.kr5_flight)
    shot.pos.x=b.from.x+(b.to.x-b.from.x)*k
    shot.pos.y=b.from.y+(b.to.y-b.from.y)*k+160*k*(1-k)
    s.r=15*(store.tick_ts-start)
    yield()
  end
  local e=store.entities[b.target_id]
  if e and e.health and not e.health.dead then
    local off=e.unit and e.unit.hit_offset or {x=0,y=0}
    local dx,dy=shot.pos.x-e.pos.x-off.x,shot.pos.y-e.pos.y-off.y
    local dodged=e.dodge and S.unit_dodges and S.unit_dodges(store,e,true)
    if dx*dx+dy*dy<16*16 and not dodged then
      hit(shot,store,e)
      require("mods.KR5Towers.core.more_stargazers").spawn_fx("star",e.pos)
      require("mods.KR5Towers.core.more_stargazers").sound("RisingStarImpact")
    end
  end
  simulation:queue_remove_entity(shot)
end
local function dragon_split_projectile(shot,store)
  local b=shot.bullet
  local sprite=shot.render and shot.render.sprites[1]
  if shot.kr5_launch_at and sprite then
    sprite.hidden=true
    while store.tick_ts<shot.kr5_launch_at do yield() end
    sprite.hidden=false
  end
  if shot.kr5_spit_out_sound then require("sound_db"):queue(shot.kr5_spit_out_sound) end
  local started=store.tick_ts
  local vx,vy=0,0
  local trail=E:create_entity("ps_kr5_dragon_split_trail")
  trail.particle_system.track_id=shot.id
  trail.pos.x,trail.pos.y=shot.pos.x,shot.pos.y
  simulation:queue_insert_entity(trail)
  local initial={x=b.to.x,y=b.to.y}
  local hit_target
  while store.tick_ts-started<8 do
    local enemy=store.entities[b.target_id]
    if enemy and enemy.health and not enemy.health.dead then
      local offset=shot.kr5_hit_offset and enemy.unit and enemy.unit.hit_offset
      b.to.x,b.to.y=enemy.pos.x+(offset and offset.x or 0),enemy.pos.y+(offset and offset.y or 0)
      local max_track=b.max_track_distance or 0
      if max_track>0 and (math.abs(b.to.x-initial.x)>max_track or math.abs(b.to.y-initial.y)>max_track) then enemy=nil; b.target_id=nil end
    else enemy=nil end
    local dx,dy=b.to.x-shot.pos.x,b.to.y-shot.pos.y
    local distance_to_target=math.sqrt(dx*dx+dy*dy)
    local dt=store.tick_length
    local speed=math.sqrt(vx*vx+vy*vy)
    if enemy and distance_to_target<=math.max(12,speed*dt) then hit_target=enemy; break end
    local ax,ay
    local elapsed=store.tick_ts-started
    if elapsed<0.1 then ax,ay=0,4500*(1-elapsed) else
      local desired_x,desired_y=dx,dy
      local magnitude=math.max(1,distance_to_target)
      desired_x,desired_y=desired_x/magnitude*450,desired_y/magnitude*450
      local change_x,change_y=desired_x-vx,desired_y-vy
      local change=math.sqrt(change_x*change_x+change_y*change_y)
      if change>3000*dt then change_x,change_y=change_x/change*3000*dt,change_y/change*3000*dt end
      ax,ay=change_x/dt,change_y/dt
    end
    vx,vy=vx+ax*dt,vy+ay*dt
    speed=math.sqrt(vx*vx+vy*vy)
    if speed>450 then vx,vy=vx*450/speed,vy*450/speed end
    shot.pos.x,shot.pos.y=shot.pos.x+vx*dt,shot.pos.y+vy*dt
    if shot.render and shot.render.sprites[1] then shot.render.sprites[1].r=math.atan2(vy,vx) end
    yield()
  end
  if hit_target then
    local owner=store.entities[b.source_id]
    if owner and owner.kr5_dragon_sounds and owner.kr5_dragon_sounds.spit_impact then require("sound_db"):queue(owner.kr5_dragon_sounds.spit_impact) end
    impact(shot,store,hit_target)
    local offset=hit_target.unit and hit_target.unit.hit_offset
    for _,name in ipairs({"fx_kr5_dragon_split_hit","fx_kr5_dragon_split_decal"}) do
      local fx=E:create_entity(name)
      fx.pos.x=hit_target.pos.x+(offset and offset.x or 0)
      fx.pos.y=hit_target.pos.y+(offset and offset.y or 0)
      fx.render.sprites[1].ts=store.tick_ts
      simulation:queue_insert_entity(fx)
    end
  end
  trail.particle_system.emit=false
  simulation:queue_remove_entity(shot)
end
function M.projectile(shot,store)
  if shot.kr5_dragon_split then return dragon_split_projectile(shot,store) end
  if shot.kr5_tricannon then return require("mods.KR5Towers.core.more_tricannon").projectile(shot,store) end
  if shot.kr5_arcane then return require("mods.KR5Towers.core.more_arcane").ray(shot,store) end
  if shot.kr5_arborean then return require("mods.KR5Towers.core.more_arborean").projectile(shot,store) end
  if shot.kr5_dark then return require("mods.KR5Towers.core.more_dark_elf").projectile(shot,store,hit) end
  if shot.kr5_barrel_base then return require("mods.KR5Towers.core.more_barrel").projectile(shot,store) end
  if shot.kr5_flame_basic then return require("mods.KR5Towers.core.more_flamespitter").basic(shot,store) end
  local sprite=shot.render and shot.render.sprites[1]
  if shot.kr5_launch_at and sprite then
    sprite.hidden=true
    while store.tick_ts<shot.kr5_launch_at do yield() end
    sprite.hidden=false
    if shot.kr5_spit_out_sound then require("sound_db"):queue(shot.kr5_spit_out_sound) end
  end
  if sprite and sprite.animated then U.animation_start(shot,sprite.name,nil,store.tick_ts,not (shot.kr5_combat_art and shot.kr5_combat_art.beam),1,true) end
  if shot.kr5_combat_art and (shot.kr5_combat_art.beam or shot.kr5_combat_art.ground) then return beam(shot,store) end
  if shot.kr5_arrow then return arrow(shot,store) end
  if shot.kr5_star then return star_projectile(shot,store) end
  local b=shot.bullet
  local trail
  if b.particles_name then
    trail=E:create_entity(b.particles_name)
    trail.particle_system.track_id=shot.id
    trail.particle_system.emit=true
    trail.pos.x,trail.pos.y=shot.pos.x,shot.pos.y
    simulation:queue_insert_entity(trail)
  end
  local source=store.entities[b.source_id]
  local owner=source and source.kr5_rocket and source.soldier and store.entities[source.soldier.tower_id]
  local phosphoric=owner and owner.powers and owner.powers.phosphoric
  if phosphoric and phosphoric.level>0 then
    shot.kr5_radius=40
    shot.kr5_armor_reduction=skills.value(phosphoric.kr5_stats,{"armor_reduction"},phosphoric.level,0.01)
  end
  local deadline=store.tick_ts+8
  local remaining,seen=shot.kr5_bounces or 0,{}
  while store.tick_ts<deadline do
    local e=store.entities[b.target_id]
    if e and e.health and not e.health.dead then
      local off=shot.kr5_hit_offset and e.unit and e.unit.hit_offset
      b.to.x,b.to.y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
    end
    local dx,dy=b.to.x-shot.pos.x,b.to.y-shot.pos.y
    local dist=math.sqrt(dx*dx+dy*dy)
    local speed=b.fixed_speed or 350
    if shot.kr5_panda_motion then
      local motion=shot.kr5_panda_motion
      speed=shot.kr5_panda_velocity or shot.kr5_panda_min_speed or motion.min
      speed=math.min(motion.max,speed+30*math.ceil(speed*0.1/30))
      shot.kr5_panda_velocity=speed
    end
    local step=speed*store.tick_length
    if dist<=step then
      if not e or not e.health or e.health.dead then break end
      if shot.kr5_heat then skills.burn(shot,store,e.pos) end
      local owner=store.entities[b.source_id]
      if shot.kr5_dragon_split and owner and owner.kr5_dragon_sounds and owner.kr5_dragon_sounds.spit_impact then require("sound_db"):queue(owner.kr5_dragon_sounds.spit_impact) end
      local list=impact(shot,store,e)
      local offset=e.unit and e.unit.hit_offset
      projectile_hit_fx(shot,store,{x=e.pos.x+(offset and offset.x or 0),y=e.pos.y+(offset and offset.y or 0)})
      for _,enemy in ipairs(list) do seen[enemy.id]=true end
      if remaining<=0 then break end
      local next_enemy,best
      for _,candidate in ipairs(U.find_enemies_in_range(store.entities,e.pos,0,shot.kr5_bounce_range or 100,F_RANGED,F_NIGHTMARE) or {}) do
        local d=distance(e.pos,candidate.pos)
        if not seen[candidate.id] and (not best or d<best) then next_enemy,best=candidate,d end
      end
      if not next_enemy then break end
      shot.pos.x,shot.pos.y=e.pos.x,e.pos.y
      b.target_id=next_enemy.id
      b.to.x,b.to.y=next_enemy.pos.x,next_enemy.pos.y
      local factor=shot.kr5_bounce_factor or 1
      b.damage_min=math.max(1,math.floor(b.damage_min*factor))
      b.damage_max=math.max(1,math.floor(b.damage_max*factor))
      if shot.kr5_bounce_speed then
        b.fixed_speed=(b.fixed_speed or 350)*shot.kr5_bounce_speed
        if shot.kr5_panda_motion then
          shot.kr5_panda_min_speed=(shot.kr5_panda_min_speed or shot.kr5_panda_motion.min)*shot.kr5_bounce_speed
          shot.kr5_panda_velocity=nil
        end
      end
      remaining=remaining-1
    else
      shot.pos.x,shot.pos.y=shot.pos.x+dx*step/dist,shot.pos.y+dy*step/dist
      local sprite=shot.render and shot.render.sprites[1]
      if sprite and (shot.kr5_panda_rotate or (shot.kr5_combat_art and shot.kr5_combat_art.rotate)) then sprite.r=math.atan2(dy,dx) end
      if trail and sprite then trail.particle_system.emit_direction=sprite.r end
    end
    yield()
  end
  if trail then trail.particle_system.emit=false end
  simulation:queue_remove_entity(shot)
end
local function run_native(fn,entity,store,script,callback)
  local thread=coroutine.create(fn)
  while coroutine.status(thread)~="dead" do
    if entity.kr5_rocket then modes.rocket_update(entity,store) end
    local jumping=entity.kr5_dwarf and require("mods.KR5Towers.core.more_dwarf").jump_update(entity,store)
    if entity.kr5_paladin and entity.soldier and not store.entities[entity.soldier.tower_id] then
      require("mods.KR5Towers.core.more_paladin").cancel(entity,store.tick_ts)
    end
    local paused=entity.kr5_heal_until or entity.kr5_aura_until or entity.kr5_promote_until or entity.kr5_rocket_transition or entity.kr5_panda_cast
    if paused and entity.soldier and not store.entities[entity.soldier.tower_id] then
      local sprite=entity.render and entity.render.sprites[1]
      if sprite and entity.kr5_saved_prefix then sprite.prefix=entity.kr5_saved_prefix end
      entity.kr5_heal_until,entity.kr5_aura_until,entity.kr5_promote_until=nil,nil,nil
      paused=false
    end
    if entity.kr5_rocket_restart then
      thread=coroutine.create(fn)
      entity.kr5_rocket_restart=nil
    end
    if not paused and not jumping then
      local ok,err=coroutine.resume(thread,entity,store,script)
      if not ok then error(err) end
    end
    if callback then callback(entity,store) end
    if coroutine.status(thread)~="dead" then yield() end
  end
end
function M.barrack()
  local signal=require("hump.signal")
  local V=require("klua.vector")
  local function rally(t,s,i)
    local b=t.barrack
    local pos,center=U.rally_formation_position(i,b,b.max_soldiers,b.rally_angle_offset)
    s.nav_rally.pos,s.nav_rally.center,s.nav_rally.new=pos,center,true
  end
  return function(t,store)
    local b=t.barrack
    while true do
      modes.change(t)
      if not b.rally_pos then b.rally_pos=V.vclone(t.tower.default_rally_pos or t.pos) end
      if not t.tower.blocked then
        if t.kr5_more_id=="dwarf" then require("mods.KR5Towers.core.more_dwarf").update(t,store) end
        if b.rally_new then
          b.rally_new=false
          signal.emit("rally-point-changed",t)
          for i,s in ipairs(b.soldiers) do
            if not s.health.dead then rally(t,s,i) end
          end
        end
        local paladin_spawn=false
        for i=1,b.max_soldiers do
          local s=b.soldiers[i]
          if not s or (s.health.dead and not store.entities[s.id]) then
            local kind=b.soldier_type
            if t.kr5_more_id=="pandas" then
              local color=({"blue","red","green"})[i]
              if color then kind="soldier_pandas_" .. color .. "_kr5_lvl" .. t.tower.level end
            end
            s=E:create_entity(kind)
            s.soldier.tower_id,s.soldier.tower_soldier_idx=t.id,i
            local offset=b.respawn_offset or {x=0,y=0}
            s.pos.x,s.pos.y=t.pos.x+offset.x,t.pos.y+offset.y
            rally(t,s,i)
            b.soldiers[i]=s
            if t.kr5_more_id=="paladin_covenant" then
              paladin_spawn=true
              s.kr5_paladin_exit=store.tick_ts+5/30
              if s.render and s.render.sprites[1] then s.render.sprites[1].hidden=true end
            end
            simulation:queue_insert_entity(s)
            signal.emit("tower-spawn",t,s)
          end
        end
        if t.kr5_more_id=="paladin_covenant" then require("mods.KR5Towers.core.more_paladin").door(t,store,paladin_spawn) end
        if t.kr5_more_id=="rocket_gunners" then require("mods.KR5Towers.core.more_rocket").tower(t,store)
        elseif t.kr5_more_id~="dwarf" then powers(t,store) end
      end
      yield()
    end
  end
end
function M.soldier(native)
  return function(e,store,script)
    if e.kr5_paladin_exit then
      local r=e.render and e.render.sprites[1]
      local bans=e.vis and e.vis.bans
      if e.vis then e.vis.bans=F_ALL end
      while store.tick_ts<e.kr5_paladin_exit and e.health and not e.health.dead do yield() end
      if r then r.hidden=false end
      if e.vis then e.vis.bans=bans end
      e.kr5_paladin_exit=nil
    end
    if e.kr5_ghost and e.kr5_ghost_spawn then require("mods.KR5Towers.core.more_ghost").spawn(e,store) end
    if e.kr5_spawn_at then
      local sprite=e.render.sprites[1]
      local bans=e.vis and e.vis.bans
      sprite.hidden=true
      if e.vis then e.vis.bans=F_ALL end
      while store.tick_ts<e.kr5_spawn_at do yield() end
      sprite.hidden=false
      if e.vis then e.vis.bans=bans end
      U.animation_start(e,"spawn",nil,store.tick_ts,false,1,true)
      local finish=store.tick_ts+math.min(1,art.duration(sprite,"spawn"))
      while store.tick_ts<finish do yield() end
      e.kr5_spawn_at=nil
    end
    modes.rocket_update(e,store)
    run_native(native,e,store,script,function(s,w)
      modes.rocket_update(s,w)
      if s.kr5_dwarf then require("mods.KR5Towers.core.more_dwarf").soldier_update(s,w) end
      if s.soldier then skills.paladin(s,w,w.entities[s.soldier.tower_id]) end
      if (s.kr5_barrel_warrior or s.kr5_dark_harasser) and s.soldier and not w.entities[s.soldier.tower_id] and s.health then s.health.hp=0 end
      if s.kr5_lifetime and not s.kr5_expire then s.kr5_expire=w.tick_ts+s.kr5_lifetime end
      if s.kr5_expire and w.tick_ts>=s.kr5_expire and s.health then s.health.hp=0 end
      if s.kr5_ghost then require("mods.KR5Towers.core.more_ghost").soldier(s,w) end
      if s.kr5_panda_color then require("mods.KR5Towers.core.more_pandas").soldier(s,w) end
      if s.kr5_explosion_damage and not s.kr5_exploded and s.health and (s.health.dead or (s.health.hp or math.huge)<=0) then
        s.kr5_exploded=true
        local owner=s.soldier and w.entities[s.soldier.tower_id]
        local rank=owner and owner.kr5_explosion_rank
        local factor=rank and (1+0.2*rank) or 1
        skills.explode(s,w,s.kr5_explosion_damage*factor,s.kr5_explosion_radius or 40)
      end
    end)
  end
end
function M.buff(c,store)
  local e=store.entities[c.target_id]
  local applied=1
  while e and e.tower and store.entities[c.target_id]==e do
    local best=1
    for _,src in pairs(store.entities) do
      local p=src.powers and src.powers.empowerment
      if src~=e and src.kr5_more_id=="arcane_wizard" and p and p.level>0 and
          not src.pending_removal and not src.tower.blocked then
        local d=distance(src.pos,e.pos)
        local stats=p.kr5_stats
        local low=skills.value(stats,{"min_range"},p.level,0)
        local high=skills.value(stats,{"max_range"},p.level,220)
        if d>=low*low and d<=high*high then
          best=math.max(best,skills.value(stats,{"damage_factor"},p.level,1.15))
        end
      end
    end
    if best~=applied then
      e.tower.damage_factor=(e.tower.damage_factor or 1)/applied*best
      applied=best
    end
    if c.render then
      local ring,particles=unpack(c.render.sprites)
      ring.hidden,particles.hidden=best==1,best==1
      if not c.kr5_visible then particles.ts=store.tick_ts end
      c.kr5_visible=true
      c.pos.x,c.pos.y=e.pos.x,e.pos.y
    end
    if best==1 then break end
    local next_check=store.tick_ts+0.2
    repeat yield() until store.tick_ts>=next_check
  end
  if e then e.kr5_aura=nil end
  simulation:queue_remove_entity(c)
end
function M.vulnerability_insert(c,store)
  local e=store.entities[c.modifier.target_id]
  if not e or not e.health or e.health.dead then return false end
  e.health.damage_factor=(e.health.damage_factor or 1)*c.kr5_factor
  c.kr5_applied=true
  return true
end
function M.vulnerability_update(c,store)
  while store.tick_ts<c.kr5_until and store.entities[c.modifier.target_id] do yield() end
  simulation:queue_remove_entity(c)
end
function M.vulnerability_remove(c,store)
  local e=store.entities[c.modifier.target_id]
  if e and e.health and c.kr5_applied then
    e.health.damage_factor=(e.health.damage_factor or 1)/c.kr5_factor
    if e.kr5_vulnerabilities then e.kr5_vulnerabilities[c.modifier.source_id]=nil end
  end
  c.kr5_applied=false
  return true
end
function M.paladin_fx(c,store)
  return require("mods.KR5Towers.core.more_paladin").fx(c,store)
end
function M.heal_insert(c,store)
  local e=store.entities[c.target_id]
  if not e or not e.health or e.health.dead or e.kr5_healing or c.kr5_cancelled then return false end
  e.kr5_healing=c
  if c.kr5_damage_factor_invulnerable then
    c.kr5_old_damage_factor=e.health.damage_factor or 1
    e.health.damage_factor=0
  end
  if c.kr5_invulnerable then
    c.kr5_old_immune=e.health.immune_to
    e.health.immune_to=DAMAGE_ALL_TYPES
  end
  return true
end
function M.heal_update(c,store)
  local next_heal=store.tick_ts
  while store.tick_ts<c.kr5_until and not c.kr5_cancelled do
    local e=store.entities[c.target_id]
    if not e or not e.health or e.health.dead then break end
    if store.tick_ts>=next_heal then
      e.health.hp=math.min(e.health.hp_max,e.health.hp+c.kr5_amount)
      next_heal=store.tick_ts+(c.kr5_interval or 1)
    end
    yield()
  end
  simulation:queue_remove_entity(c)
end
function M.heal_remove(c,store)
  local e=store.entities[c.target_id]
  if e and e.kr5_healing==c then
    if c.kr5_damage_factor_invulnerable and e.health then e.health.damage_factor=c.kr5_old_damage_factor or 1 end
    if c.kr5_invulnerable and e.health then e.health.immune_to=c.kr5_old_immune end
    e.kr5_healing=nil
  end
  return true
end

M.field=skills.field
return M




