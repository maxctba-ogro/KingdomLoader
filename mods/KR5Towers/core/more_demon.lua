local M={}
local U,E=require("utils"),require("entity_db")
local art=require("mods.KR5Towers.core.more_combat_art")
local skills=require("mods.KR5Towers.core.more_skills")
local profile=require("mods.KR5Towers.core.profiles").demon_pit
local function sound(name)
  local db=package.loaded.sound_db
  local key="KR5MoreTowerDemonPit"..name
  if db and db.sounds and db.sounds[key] then db:queue(key) end
end
local function pose(t,clip,now)
  U.animation_start(t,clip,nil,now,false,4,true)
end
local function duration(t,clip,fallback)
  local s=t.render and t.render.sprites[4]
  local n=s and art.duration(s,clip) or 0
  return n>0 and n or fallback
end
local function find(t,w,big,releasing)
  local prediction=(big and 80 or 60)/30
  local bans=(F_FLYING or 0)+(big and 0 or (F_CLIFF or 0))
  local enemy,list,pos=U.find_foremost_enemy(w.entities,t.pos,0,(t.attacks and t.attacks.range or 160)*1.2,prediction,F_RANGED,bans)
  if releasing and not big and list then
    for _,e in ipairs(list) do
      if not e.enemy or not e.enemy.blockers or #e.enemy.blockers==0 then
        return e,e.__ffe_pos or e.pos
      end
    end
  end
  return enemy,pos or (enemy and enemy.pos)
end
function M.launch(t,w,big,rank,pos)
  local s=E:create_entity("bullet_kr5_demon_pit_launch")
  local b=s.bullet
  s.pos.x,s.pos.y=t.pos.x-7,t.pos.y+(big and 70 or 100)
  b.from,b.to={x=s.pos.x,y=s.pos.y},{x=pos.x+math.random(-10,10),y=pos.y+math.random(-10,10)}
  b.source_id=t.id
  s.kr5_demon_big,s.kr5_demon_rank=big,rank
  s.kr5_demon_tower_level=t.tower.level
  local sprite=s.render.sprites[1]
  sprite.prefix=big and "kr5_demon_pit_tower_demon_big_guy_projectile" or "kr5_demon_pit_tower_demon_projectile"
  sprite.name=big and "idle_1" or "idle"
  sound("BasicAttack")
  simulation:queue_insert_entity(s)
  return s
end
function M.flight(s,w)
  local b,sprite=s.bullet,s.render.sprites[1]
  local start=w.tick_ts
  local flight=31/30
  U.animation_start(s,sprite.name,nil,start,true,1,true)
  local changed=false
  while w.tick_ts-start<flight do
    local k=math.min(1,(w.tick_ts-start)/flight)
    local y=b.from.y+(b.to.y-b.from.y)*k+160*k*(1-k)
    s.pos.x,s.pos.y=b.from.x+(b.to.x-b.from.x)*k,y
    if s.kr5_demon_big then
      sprite.flip_x=b.to.x<b.from.x
      if k>=0.5 and not changed then
        changed=true
        U.animation_start(s,"idle_2",nil,w.tick_ts,false,1,true)
      end
    else sprite.r=5*(w.tick_ts-start) end
    coroutine.yield()
  end
  local big=s.kr5_demon_big
  local rank=big and s.kr5_demon_rank or s.kr5_demon_tower_level
  local unit=E:create_entity("soldier_"..(big and "demon_pit_big_guy" or "demon_pit").."_kr5_lvl"..rank)
  unit.pos.x,unit.pos.y=b.to.x,b.to.y
  unit.soldier.tower_id=b.source_id
  unit.kr5_demon_rank=rank
  unit.kr5_demon_source=b.source_id
  local owner=w.entities[b.source_id]
  local master=owner and owner.powers and owner.powers.master_exploders
  unit.kr5_master_power=master and master.level>0 and master or nil
  unit.kr5_demon_expires=w.tick_ts+(big and 30 or 10)
  if unit.nav_rally then
    unit.nav_rally.pos={x=unit.pos.x,y=unit.pos.y}
    unit.nav_rally.center={x=unit.pos.x,y=unit.pos.y}
    unit.nav_rally.new=not big
    if big then unit.nav_rally.center=nil end
  end
  simulation:queue_insert_entity(unit)
  simulation:queue_remove_entity(s)
end
function M.tower(t,w)
  local now=w.tick_ts
  t.kr5_demon_next_basic=now+5/30
  t.kr5_demon_next_big=now
  while true do
    now=w.tick_ts
    local big=t.powers and t.powers.big_guy
    if big and big.level>0 and big.level~=(t.kr5_demon_big_rank or 0) then
      local first=not t.kr5_demon_big_rank
      t.kr5_demon_big_rank=big.level
      t.kr5_demon_next_big=now
      if first then
        t.kr5_demon_action={phase="buy",until_ts=now+duration(t,"big_guy_buy",0.5)}
        pose(t,"big_guy_buy",now)
      end
    end
    if not t.tower.blocked then
      local a=t.kr5_demon_action
      if a then
        if now>=a.until_ts then
          if a.phase=="buy" or a.phase=="recover" then
            t.kr5_demon_action=nil
            U.animation_start(t,"idle",nil,now,true,4,true)
          elseif a.phase=="reload" then
            a.phase,a.until_ts="fire",now+33/30
            pose(t,"attack",now)
          elseif a.phase=="fire" then
            local _,pos=find(t,w,a.big,true)
            M.launch(t,w,a.big,a.rank,pos or a.pos)
            local clip=a.big and "big_guy_reload_big_guy" or "reload_2"
            a.phase,a.until_ts="recover",now+duration(t,clip,0.35)
            pose(t,clip,now)
          end
        end
      else
        local is_big=big and big.level>0 and now>=t.kr5_demon_next_big
        if is_big or now>=t.kr5_demon_next_basic then
          local enemy,pos=find(t,w,is_big)
          if not enemy and is_big and now>=t.kr5_demon_next_basic then
            is_big=false
            enemy,pos=find(t,w,false)
          end
          if enemy and pos then
            if is_big then
              t.kr5_demon_next_big=now+40
              t.kr5_demon_action={phase="fire",big=true,rank=big.level,pos=pos,until_ts=now+43/30}
              pose(t,"big_guy_spawn",now)
            else
              t.kr5_demon_next_basic=now+4
              t.kr5_demon_action={phase="reload",rank=t.tower.level,pos=pos,until_ts=now+duration(t,"reload_2",0.35)}
              pose(t,"reload_2",now)
              M.reload_fx(t,w)
            end
          end
        end
      end
    end
    coroutine.yield()
  end
end
function M.reload_fx(t,w)
  local c=E:create_entity("controller_kr5_demon_fx")
  c.pos.x,c.pos.y=t.pos.x,t.pos.y
  local sprite=c.render.sprites[1]
  sprite.name="kr5_demon_pit_tower_lvl"..t.tower.level.."_tower_"..
    (t.tower.level==1 and "demon_" or "").."reload_reload_1"
  sprite.animated=true
  sprite.z=Z_TOWER_BASES+1
  c.kr5_until=w.tick_ts+math.max(0.2,art.duration(sprite,sprite.name))
  sprite.ts=w.tick_ts
  simulation:queue_insert_entity(c)
end
local function blast(s,w)
  local big=s.kr5_demon_big
  local rank=s.kr5_demon_rank
  local power=not big and s.kr5_master_power
  local n=power and power.level or 0
  local stats=n>0 and power.kr5_stats
  local factor=stats and skills.value(stats,{"explosion_damage_factor"},n,1) or 1
  local min,max
  if big then
    min=profile.skills[2].stats.explosion_damage[rank]
    max=min
  else
    min,max=profile.demon_explosion.damage_min[rank],profile.demon_explosion.damage_max[rank]
  end
  local list=U.find_enemies_in_range(w.entities,s.pos,0,big and 60 or 40,0,(F_FLYING or 0)+(F_CLIFF or 0)) or {}
  for _,e in ipairs(list) do
    local d=E:create_entity("damage")
    d.source_id,d.target_id,d.damage_type=s.id,e.id,DAMAGE_EXPLOSION
    d.value=math.random(min,max)*factor
    w.damage_queue[#w.damage_queue+1]=d
    if not big then
      if not e.vis or bit.band(e.vis.flags or 0,F_BOSS or 0)==0 then
        local stun=E:create_entity("mod_stun")
        stun.modifier.source_id,stun.modifier.target_id,stun.modifier.duration=s.id,e.id,profile.demon_explosion.stun_duration[rank]
        simulation:queue_insert_entity(stun)
      end
      if stats then
        skills.demon_burn(s,e,w,skills.value(stats,{"burning_duration"},n,2.75),
          skills.value(stats,{"burning_damage_min"},n,2),skills.value(stats,{"burning_damage_max"},n,4))
      end
    end
  end
  sound("DemonExplosion")
  if not big then
    local c=E:create_entity("controller_kr5_demon_fx")
    c.pos.x,c.pos.y=s.pos.x,s.pos.y
    local sprite=c.render.sprites[1]
    sprite.name,sprite.animated,sprite.z="kr5_demon_pit_tower_demon_minion_explosion_decal_idle",false,Z_DECALS
    c.kr5_until=w.tick_ts+3
    sprite.ts=w.tick_ts
    simulation:queue_insert_entity(c)
  end
end
M.blast=blast
local function patrol(s,w)
  if not s.nav_rally or not s.kr5_home then return end
  if s.soldier and s.soldier.target_id then
    s.kr5_next_patrol=nil
    return
  end
  local rally=s.nav_rally.pos or s.kr5_home
  local dx,dy=s.pos.x-rally.x,s.pos.y-rally.y
  if dx*dx+dy*dy>=25 then
    s.kr5_next_patrol=nil
    return
  end
  local P=require("path_db")
  if not P.nearest_nodes or not P.node_pos then return end
  local pos
  if s.kr5_demon_big then
    if not s.kr5_patrol_path then
      local paths
      if w.level and w.level.ignore_walk_backwards_paths and P.paths then
        paths={}
        for pi in pairs(P.paths) do
          local ignored=false
          for _,id in ipairs(w.level.ignore_walk_backwards_paths) do if id==pi then ignored=true end end
          if not ignored then paths[#paths+1]=pi end
        end
      end
      local nodes=P:nearest_nodes(s.pos.x,s.pos.y,paths)
      if nodes and nodes[1] then
        local p=nodes[1]
        s.kr5_patrol_path={pi=p[1],spi=p[2],ni=p[3]-3}
      end
    end
    local p=s.kr5_patrol_path
    if p and p.ni>=1 and (not P.is_node_valid or P:is_node_valid(p.pi,p.ni)) then
      pos=P:node_pos(p.pi,p.spi,p.ni)
      p.ni=p.ni-3
    end
  else
    if not s.kr5_next_patrol then s.kr5_next_patrol=w.tick_ts+math.random(3,6) end
    if w.tick_ts<s.kr5_next_patrol then return end
    if not s.kr5_patrol_pos then
      local home=s.kr5_home
      local best
      for _,sign in ipairs({1,-1}) do
        local x,y=home.x+15*sign,home.y+10*sign
        local nodes=P:nearest_nodes(x,y)
        local p=nodes and nodes[1] and P:node_pos(unpack(nodes[1]))
        if p then
          local d=(p.x-x)^2+(p.y-y)^2
          if not best or d<best then best,s.kr5_patrol_pos=d,p end
        end
      end
    end
    if s.kr5_patrol_pos then
      if s.kr5_patrol_away then pos=s.kr5_home else pos=s.kr5_patrol_pos end
      s.kr5_patrol_away=not s.kr5_patrol_away
    end
    s.kr5_next_patrol=w.tick_ts+math.random(3,6)
  end
  if pos then
    s.nav_rally.pos={x=pos.x,y=pos.y}
    -- A new rally unblocks enemies and suspends melee until arrival.
    -- Let militia walk to pos between attacks, targeting from its current position.
    if s.kr5_demon_big then
      s.nav_rally.center=nil
      s.nav_rally.new=false
      return
    end
    s.nav_rally.center={x=pos.x,y=pos.y}
    s.nav_rally.new=true
  end
end
function M.soldier(native)
  return function(s,w,script)
    s.kr5_home={x=s.pos.x,y=s.pos.y}
    s.kr5_demon_expires=s.kr5_demon_expires or w.tick_ts+(s.kr5_demon_big and 30 or 10)
    if s.health_bar then s.health_bar.hidden=true end
    U.animation_start(s,"spawn",nil,w.tick_ts,false,1,true)
    local sprite=s.render.sprites[1]
    local landing=w.tick_ts+math.max(0.2,art.duration(sprite,"spawn"))
    while w.tick_ts<landing and not s.health.dead and (s.health.hp or 1)>0 do coroutine.yield() end
    if s.health_bar then s.health_bar.hidden=nil end
    if s.kr5_demon_big and s.melee and s.melee.attacks[1] then
      local db=package.loaded.sound_db
      local key="KR5MoreTowerDemonPitBigGuyBasicAttack"
      if db and db.sounds and db.sounds[key] then s.melee.attacks[1].sound=key end
    end
    local thread=coroutine.create(native)
    while not s.health.dead and (s.health.hp or 1)>0 and w.tick_ts<s.kr5_demon_expires do
      local owner=w.entities[s.kr5_demon_source]
      if not s.kr5_demon_big and owner and owner.tower then
        local factor=owner.tower.damage_factor or 1
        for _,a in ipairs(s.melee and s.melee.attacks or {}) do
          a._original_damage_min=a._original_damage_min or a.damage_min
          a._original_damage_max=a._original_damage_max or a.damage_max
          a.damage_min,a.damage_max=a._original_damage_min*factor,a._original_damage_max*factor
        end
      end
      local ok,err=coroutine.resume(thread,s,w,script)
      if not ok then error(err) end
      if coroutine.status(thread)=="dead" then break end
      patrol(s,w)
      coroutine.yield()
    end
    s.health.hp,s.health.dead=0,true
    if U.unblock_target then U.unblock_target(w,s) end
    if s.vis then s.vis.bans=F_ALL end
    if s.health_bar then s.health_bar.hidden=true end
    local big=s.kr5_demon_big
    if not big then sprite.prefix="kr5_demon_pit_tower_demon_minion" end
    local clip=big and "death" or "the_expendables"
    U.animation_start(s,clip,nil,w.tick_ts,false,1,true)
    local start=w.tick_ts
    while w.tick_ts-start<20/30 do coroutine.yield() end
    blast(s,w)
    local finish=start+math.max(40/30,art.duration(sprite,clip))
    while w.tick_ts<finish do coroutine.yield() end
    simulation:queue_remove_entity(s)
  end
end
function M.fx(c,w)
  while w.tick_ts<c.kr5_until do coroutine.yield() end
  simulation:queue_remove_entity(c)
end
function M.register(db)
  if db.entities.bullet_kr5_demon_pit_launch then return end
  local shot=db:register_t("bullet_kr5_demon_pit_launch","bullet_archers_lvl1")
  shot.main_script.insert,shot.main_script.remove,shot.main_script.update=nil,nil,M.flight
  local sprite=db:clone_c("sprite")
  sprite.prefix,sprite.name,sprite.animated="kr5_demon_pit_tower_demon_projectile","idle",true
  sprite.z=Z_BULLETS
  shot.render.sprites={sprite}
  local fx=db:register_t("controller_kr5_demon_fx","controller_kr5_more_buff")
  db:add_comps(fx,"render")
  fx.render.sprites={db:clone_c("sprite")}
  fx.main_script.update=M.fx
  local burn=db:register_t("controller_kr5_demon_burn","controller_kr5_demon_fx")
  local flame=burn.render.sprites[1]
  flame.prefix,flame.name,flame.animated,flame.loop="fire","small",true,true
  flame.draw_order=2
  burn.main_script.update=skills.timed
end
return M
