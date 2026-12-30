local M = {}
local effects = {
  armor_piercer="pierce", rapacious_hunter="eagle", lead="leader", healing_prayer="heal",
  disintegrate="execute", empowerment="buff", bombardment="area", overheat="overheat",
  skill_final_shot="final_shot", skill_bomb="area", gift_of_nature="heal", wave_of_roots="stun",
  master_exploders="explosion_bonus", big_guy="summon", skill_columns="area", sting_missiles="missile",
  phosphoric="slow", skill_warrior="summon", skill_barrel="area", skill_soldiers="summon",
  skill_buff="passive", formation="formation", incendiary_ammo="area", teleport="teleport",
  stars_death="on_death", jump="jump", instakill="execute", crystalize="crystal", spike_burst="field",
  skill_debuff="vulnerability", skill_rider="area", extra_damage="combat_bonus", soul_attack="soul",
  thunder="thunder", hat="bounce", dragon_split="area", massive_fear="stun"
}
local descriptions = {
  pierce="Deals damage that ignores armor.",
  area="Deals damage to enemies in an area.",
  buff="Temporarily increases the damage of nearby friendly units or towers.",
  heal="Restores health to nearby friendly units.",
  execute="Executes a normal enemy and deals damage to bosses.",
  stun="Stuns nearby enemies.",
  slow="Slows enemies in the affected area.",
  summon="Summons a temporary allied unit.",
  teleport="Moves a normal enemy back along its path."
}
function M.effect(name) return effects[name] end
local descriptions_pt = {
  pierce="Causa dano que ignora armadura.",
  area="Causa dano aos inimigos em uma área.",
  buff="Aumenta temporariamente o dano de aliados ou torres próximas.",
  heal="Recupera a vida de unidades aliadas próximas.",
  execute="Elimina um inimigo comum e causa dano a chefes.",
  stun="Atordoa inimigos próximos.",
  slow="Desacelera inimigos na área.",
  summon="Invoca uma unidade aliada temporária.",
  teleport="Move um inimigo comum para trás no caminho."
}
function M.description(name,locale)
  local localized=(locale or ""):sub(1,2)=="pt" and descriptions_pt or descriptions
  return localized[effects[name]] or ""
end
function M.tower_description(kind)
  if kind=="barrack" then return "Deploys allied units to block enemies." end
  if kind=="artillery" then return "Attacks enemies with area damage." end
  if kind=="mage" then return "Deals magical damage to enemies." end
  if kind=="support" then return "Attacks enemies and supports nearby allies." end
  return "Attacks enemies within range."
end
function M.value(stats, names, rank, fallback)
  for _, name in ipairs(names) do
    local v=stats and stats[name]
    if type(v)=="table" then v=v[math.min(rank or 1,#v)] end
    if type(v)=="number" then return v end
  end
  return fallback
end
local extra_descriptions = {
  leader={"Promotes one soldier to a veteran.","Promove um soldado a veterano."},
  overheat={"Temporarily adds scorch fields to bomb impacts.","Adiciona temporariamente campos de fogo às explosões das bombas."},
  explosion_bonus={"Increases the damage of demon explosions.","Aumenta o dano das explosões dos demônios."},
  passive={"Increases damage when this tower defeats enemies.","Aumenta o dano quando a torre derrota inimigos."},
  formation={"Deploys an additional soldier.","Posiciona um soldado adicional."},
  thunder={"Deals area damage and stuns enemies.","Causa dano em área e atordoa inimigos."},
  bounce={"Deals damage to a target and nearby enemies.","Causa dano ao alvo e a inimigos próximos."},
  vulnerability={"Increases damage received by affected enemies.","Aumenta o dano recebido pelos inimigos afetados."},
  eagle={"Sends an eagle to attack enemies.","Envia uma águia para atacar inimigos."},
  on_death={"Defeated enemies release damaging stars.","Inimigos derrotados liberam estrelas que causam dano."},
  crystal={"Increases damage received by nearby enemies.","Aumenta o dano recebido por inimigos próximos."},
  field={"Creates a field that damages and slows enemies.","Cria uma área que causa dano e desacelera inimigos."},
  missile={"Eliminates a weak enemy.","Elimina um inimigo com pouca vida."},
  final_shot={"Fires a powerful shot that stuns its target.","Dispara um projétil poderoso que atordoa o alvo."},
  jump={"Deals damage and stuns enemies near the target.","Causa dano e atordoa inimigos próximos ao alvo."},
  combat_bonus={"Increases a soldier's damage during combat.","Aumenta o dano do soldado durante o combate."},
  soul={"A fallen soldier attacks and slows a nearby enemy.","Um soldado derrotado ataca e desacelera um inimigo próximo."}
}
for effect, text in pairs(extra_descriptions) do
  descriptions[effect],descriptions_pt[effect]=text[1],text[2]
end
local function distance(a,b)
  local x,y=a.x-b.x,a.y-b.y
  return x*x+y*y
end
local function damage(t, store, enemy, amount, kind)
  if not enemy or not enemy.health or enemy.health.dead then return end
  local d=require("entity_db"):create_entity("damage")
  d.source_id, d.target_id, d.xp_dest_id = t.id, enemy.id, t.id
  d.damage_type, d.value, d.track_damage = kind, amount, true
  store.damage_queue[#store.damage_queue+1]=d
end
local function modifier(t, enemy, name, duration, factor)
  local E=require("entity_db")
  if not E.entities[name] then return end
  local m=E:create_entity(name)
  m.modifier.source_id, m.modifier.target_id, m.modifier.duration = t.id, enemy.id, duration
  if m.slow and factor then m.slow.factor=factor end
  simulation:queue_insert_entity(m)
end
local function timed(source,target,store,seconds,dps,factor)
  local db=require("entity_db")
  if not db.entities.controller_kr5_timed_effect then return end
  local c=db:create_entity("controller_kr5_timed_effect")
  c.owner_id,c.target_id=source.id,target.id
  c.pos.x,c.pos.y=target.pos.x,target.pos.y
  c.seconds,c.tick_damage,c.multiplier=seconds,dps,factor
  simulation:queue_insert_entity(c)
  return c
end
function M.timed(c,store)
  local e=store.entities[c.target_id]
  local u=e and e.unit
  if u and c.multiplier then u.damage_factor=(u.damage_factor or 1)*c.multiplier end
  local start,count=store.tick_ts,0
  while e and store.entities[c.target_id]==e and e.health and not e.health.dead do
    local elapsed=store.tick_ts-start
    if c.kr5_demon_burn then
      c.pos.x,c.pos.y=e.pos.x,e.pos.y
      local sprite=c.render.sprites[1]
      sprite.name=({"small","medium","large"})[e.unit and e.unit.size or 1] or "small"
      local offset=e.unit and e.unit.mod_offset
      if offset then sprite.offset={x=offset.x,y=offset.y} end
      if e.render and e.render.sprites[1] then sprite.z=e.render.sprites[1].z end
      local ticks=math.min(math.ceil(((c.kr5_until or start+c.seconds)-start)*4-1e-8),math.floor(elapsed*4+1e-8)+1)
      while count<ticks do
        count=count+1
        damage({id=c.owner_id},store,e,math.random(c.kr5_damage_min,c.kr5_damage_max),DAMAGE_TRUE)
      end
    else
      while c.tick_damage and count<math.min(c.seconds*4,math.floor(elapsed*4)) do
        count=count+1
        damage({id=c.owner_id},store,e,c.tick_damage/4,DAMAGE_TRUE)
      end
    end
    if store.tick_ts>=(c.kr5_until or start+c.seconds) then break end
    coroutine.yield()
  end
  if u and c.multiplier then u.damage_factor=u.damage_factor/c.multiplier end
  if e and e.kr5_captain_buff==c then e.kr5_captain_buff=nil end
  if e and e.kr5_necro_buff==c then e.kr5_necro_buff=nil end
  if e and e.kr5_flame_burn==c then e.kr5_flame_burn=nil end
  simulation:queue_remove_entity(c)
end
function M.arborean_root_hit(t,store,e,stats,rank)
  damage(t,store,e,M.value(stats,{"damage_min"},rank,40),DAMAGE_TRUE)
  modifier(t,e,"mod_stun",M.value(stats,{"mod_duration"},rank,3))
end
function M.hermit_eat(t,store,e)
  local kind=bit.bor(DAMAGE_EAT or 0,DAMAGE_INSTAKILL,DAMAGE_NO_SPAWNS or 0)
  damage(t,store,e,0,kind)
  if e.unit then
    e.unit.can_explode=false
    e.unit.death_animation=nil
    e.unit.hide_during_death=true
  end
end

function M.heat(t,shot,store)
  if t.kr5_overheat_until and store.tick_ts<t.kr5_overheat_until then
    shot.kr5_heat=t.powers.overheat.level
    shot.render.sprites[1].name="tricannon_tower_lvl4_bomb_overheat"
  end
end
function M.burn(shot,store,pos)
  local fire=require("entity_db"):create_entity("controller_kr5_ground_fire")
  fire.render.sprites[1].ts=store.tick_ts
  fire.pos.x,fire.pos.y=pos.x,pos.y
  fire.kr5_owner,fire.kr5_rank=shot.bullet.source_id,shot.kr5_heat
  fire.kr5_until=store.tick_ts+5
  fire.main_script.update=function(c,w)
    local tick=w.tick_ts
    while w.tick_ts<c.kr5_until do
      if w.tick_ts>=tick then
        for _,e in ipairs(require("utils").find_enemies_in_range(w.entities,c.pos,0,40,F_RANGED,F_NIGHTMARE) or {}) do
          if (e.kr5_heat_tick or -1)<=w.tick_ts then
            e.kr5_heat_tick=w.tick_ts+0.25
            damage({id=c.kr5_owner},w,e,1+2*c.kr5_rank,DAMAGE_TRUE)
          end
        end
        tick=tick+0.25
      end
      coroutine.yield()
    end
    simulation:queue_remove_entity(c)
  end
  simulation:queue_insert_entity(fire)
end
local function flight(s,w)
  local b,sprite=s.bullet,s.render.sprites[1]
  local start=w.tick_ts+s.kr5_delay
  sprite.hidden=true
  while w.tick_ts<start do coroutine.yield() end
  sprite.hidden=false
  local dx,dy=b.to.x-b.from.x,b.to.y-b.from.y
  while w.tick_ts<start+s.kr5_time do
    local k=(w.tick_ts-start)/s.kr5_time
    s.pos.x,s.pos.y=b.from.x+k*dx,b.from.y+k*dy+320*k*(1-k)
    sprite.r=math.atan2(dy+320*(1-2*k),dx)
    coroutine.yield()
  end
  local owner={id=b.source_id}
  local list=require("utils").find_enemies_in_range(w.entities,b.to,0,s.kr5_radius,F_RANGED,F_NIGHTMARE) or {}
  for _,e in ipairs(list) do
    damage(owner,w,e,math.random(b.damage_min,b.damage_max)*b.damage_factor,DAMAGE_PHYSICAL)
  end
  if s.kr5_heat then M.burn(s,w,b.to) end
  simulation:queue_remove_entity(s)
end
local function volley(t,w,target,stats,rank)
  local points={}
  local nav,P=target.nav_path,require("path_db")
  if nav and nav.ni and P.is_node_valid then
    for ni=nav.ni-stats.spread[rank],nav.ni+stats.spread[rank],stats.node_skip[rank] do
      if ni>0 and P:is_node_valid(nav.pi,ni) then points[#points+1]=P:node_pos(nav.pi,nav.spi,ni) end
    end
  end
  if #points==0 then points[1]=target.pos end
  local delay=0
  for _,pos in ipairs(points) do
    local s=require("entity_db"):create_entity(t.attacks.list[1].bullet)
    local b=s.bullet
    s.main_script.update=flight
    s.pos.x,s.pos.y=t.pos.x,t.pos.y+71
    b.source_id,b.target_id=t.id,target.id
    b.from,b.to={x=s.pos.x,y=s.pos.y},{x=pos.x,y=pos.y}
    b.damage_min,b.damage_max,b.damage_factor=stats.damage_min[rank],stats.damage_max[rank],t.tower.damage_factor or 1
    s.kr5_delay,s.kr5_time,s.kr5_radius=delay,25/30,stats.damage_radius
    M.heat(t,s,w)
    delay=delay+math.random(3,9)/30
    simulation:queue_insert_entity(s)
  end
  return true
end

-- Constant gravity gives the KR5 fixed-height arrow its curved flight.
function M.arrow_point(from,to,elapsed,duration,gravity)
  local t=math.max(0,math.min(elapsed,duration))
  local vx=(to.x-from.x)/duration
  local vy=(to.y-from.y-0.5*gravity*duration*duration)/duration
  return from.x+vx*t,from.y+vy*t+0.5*gravity*t*t,math.atan2(vy+gravity*t,vx)
end
function M.arrow_duration(height,gravity)
  return 2*math.sqrt(2*height/-gravity)
end
function M.disintegrate_hit(t,store,e,stats,rank)
  local boss=e.vis and bit.band(e.vis.flags,(F_BOSS or 0)+(F_MINIBOSS or 0))~=0
  damage(t,store,e,boss and M.value(stats,{"boss_damage"},rank,800) or 0,
    boss and DAMAGE_MAGICAL or DAMAGE_INSTAKILL)
end
-- Lead by Example promotes the first barracks slot, including after respawn.
function M.promote_paladin(s,stats,rank,now)
  return require("mods.KR5Towers.core.more_paladin").promote(s,stats,rank,now)
end
function M.paladin(s,store,owner)
  return require("mods.KR5Towers.core.more_paladin").soldier(s,store,owner)
end
function M.repeat_fear(t,w)
  local pending=t.kr5_fear_repeat
  if not pending or w.tick_ts<pending.at then return end
  t.kr5_fear_repeat=nil
  local list=require("utils").find_enemies_in_range(w.entities,t.pos,0,pending.range,F_RANGED,F_BOSS) or {}
  for _,e in ipairs(list) do
    if not pending.seen[e.id] and not (e.unit and e.unit.is_stunned) and
       not (e.vis and bit.band(e.vis.flags or 0,F_BOSS)~=0) and not (e.health and e.health.dead) then
      modifier(t,e,"mod_kr5_dragon_screech",pending.duration)
      pending.left=pending.left-1
      if pending.left==0 then break end
    end
  end
end
function M.cast(name, stats, rank, tower, store, target)
  if tower.kr5_more_id=="flamespitter" and (name=="skill_bomb" or name=="skill_columns") then
    return require("mods.KR5Towers.core.more_flamespitter").cast(tower,store,name,stats,rank)
  end
  local effect=effects[name]
  if not effect then return false end
  local value=M.value
  local range=value(stats,{"max_range","range","trigger_range","effect_range"},rank,tower.attacks and tower.attacks.range or 180)
  local radius=value(stats,{"damage_radius","radius","radius_out","effect_range","damage_area"},rank,70)
  local duration=value(stats,{"duration","stun_time","stun_duration","s_stun_time","mod_duration","slow_duration"},rank,1.5)
  local power=value(stats,{"damage_min","damages_min","boss_damage","s_damage","damage_in_min","damage_out_min","damage_area_min"},rank,35+rank*20)
  if effect=="eagle" then return false end
  if effect=="formation" then
    if not tower.barrack or tower.barrack.max_soldiers>=3 then return false end
    tower.barrack.max_soldiers=3
    tower.barrack.rally_new=true
    return true
  end
  if effect=="overheat" then
    if not target then return false end
    tower.kr5_overheat_until=store.tick_ts+duration
    return true
  end
  if name=="phosphoric" and tower.kr5_more_id=="rocket_gunners" then return true end
  if effect=="explosion_bonus" then
    tower.kr5_explosion_rank=rank
    return true
  end
  if effect=="passive" or effect=="on_death" or effect=="combat_bonus" or effect=="soul" then return false end
  if effect=="leader" then
    return M.promote_paladin(tower.barrack and tower.barrack.soldiers[1],stats,rank,store.tick_ts)
  end
  if name=="gift_of_nature" and tower.kr5_more_id=="arborean_emissary" then
    return require("mods.KR5Towers.core.more_arborean").gift(tower,store,target,stats,rank)
  end
  if name=="healing_prayer" or name=="gift_of_nature" then
    local affected=0
    for _,e in pairs(store.entities) do
      if e.soldier and e.health and e.health.hp and not e.health.dead and not e.kr5_healing then
        local own=name~="healing_prayer" or e.soldier.tower_id==tower.id
        local threshold=value(stats,{"health_trigger_factor"},rank,1)
        if own and e.health.hp<e.health.hp_max*threshold and distance(e.pos,tower.pos)<=range*range then
          local c=require("entity_db"):create_entity("controller_kr5_more_heal")
          c.pos.x,c.pos.y=e.pos.x,e.pos.y
          c.target_id,c.kr5_until=e.id,store.tick_ts+duration
          c.kr5_amount=value(stats,{"heal","heal_min"},rank,10)
          c.kr5_interval=value(stats,{"heal_every"},rank,1)
          c.kr5_invulnerable=name=="healing_prayer"
          simulation:queue_insert_entity(c)
          affected=affected+1
        end
      end
    end
    return affected>0
  end
  if name=="empowerment" then
    require("mods.KR5Towers.core.more_arcane").empower(tower,store,{level=rank,kr5_stats=stats})
    return true
  end
  if effect=="buff" then
    local db=require("entity_db")
    for _,e in pairs(store.entities) do
      if e.tower and e.pos and e.id~=tower.id and (e.attacks or e.barrack) and not e.kr5_aura and distance(e.pos,tower.pos)<=range*range then
        local c=db:create_entity("controller_kr5_more_buff")
        c.pos.x,c.pos.y=e.pos.x,e.pos.y
        c.target_id=e.id
        e.kr5_aura=c.id
        simulation:queue_insert_entity(c)
      end
    end
    return true
  end
  if not target then return false end

  if name=="dragon_split" then
    local E=require("entity_db")
    local template="bullet_tower_dragons_kr5_lvl4"
    if tower.kr5_more_id=="dragons" and E.entities[template] then
      local targets,seen={target},{[target.id]=true}
      local minimum=value(stats,{"min_range"},rank,150)
      local _,predicted=require("utils").find_foremost_enemy(store.entities,tower.pos,minimum,range,1,F_RANGED,F_NIGHTMARE)
      if predicted then for _,e in ipairs(predicted) do if not seen[e.id] and #targets<3 then targets[#targets+1]=e; seen[e.id]=true end end end
      for _,e in ipairs(require("utils").find_enemies_in_range(store.entities,tower.pos,minimum,range,F_RANGED,F_NIGHTMARE) or {}) do
        if #targets>=3 then break end
        if not seen[e.id] then targets[#targets+1]=e; seen[e.id]=true end
      end
      for i,e in ipairs(targets) do
        local shot=E:create_entity(template)
        local b=shot.bullet
        local x_offset=e.pos.x<tower.pos.x and -30 or 0
        if tower.render.sprites[2].flip_x then x_offset=-x_offset end
        shot.pos.x,shot.pos.y=tower.pos.x+x_offset,tower.pos.y+53
        b.source_id,b.target_id=tower.id,e.id
        b.from={x=shot.pos.x,y=shot.pos.y}
        local off=e.unit and e.unit.hit_offset
        b.to={x=e.pos.x+(off and off.x or 0),y=e.pos.y+(off and off.y or 0)}
        b.damage_min,b.damage_max=power/#targets,value(stats,{"damage_max"},rank,power)/#targets
        b.damage_type,b.damage_factor=DAMAGE_MAGICAL,1
        shot.kr5_radius,shot.kr5_hit_offset,shot.kr5_launch_at=radius,true,store.tick_ts+0.1*i
        shot.kr5_dragon_split=true
      b.damage_factor=tower.tower and tower.tower.damage_factor or 1
        shot.kr5_spit_out_sound=tower.kr5_dragon_sounds and tower.kr5_dragon_sounds.spit_out
        shot.kr5_splash={value(stats,{"damage_min_area"},rank,20),value(stats,{"damage_max_area"},rank,30)}
        local sprite=shot.render.sprites[1]
        sprite.prefix,sprite.name="kr5_dlc_dragons_tower_projectil_skill_shoot","run"
        simulation:queue_insert_entity(shot)
      end
      return true
    end
    damage(tower,store,target,power,DAMAGE_MAGICAL)
    local enemies=require("utils").find_enemies_in_range(store.entities,target.pos,0,radius,F_RANGED,F_NIGHTMARE) or {}
    local splash=value(stats,{"damage_min_area","damage_area_min"},rank,20)
    for _,e in ipairs(enemies) do
      if e.id~=target.id then damage(tower,store,e,splash,DAMAGE_MAGICAL) end
    end
    return true
  end
  if name=="massive_fear" then
    local candidates=require("utils").find_enemies_in_range(store.entities,tower.pos,0,range,F_RANGED,F_NIGHTMARE) or {}
    local enemies={}
    for _,e in ipairs(candidates) do
      if not (e.unit and e.unit.is_stunned) and not (e.vis and bit.band(e.vis.flags or 0,F_BOSS)~=0) then enemies[#enemies+1]=e end
    end
    if #enemies<value(stats,{"min_targets"},rank,3) then return false end
    local limit=value(stats,{"max_targets"},rank,15)
    local seen={}
    if #enemies<limit then
      tower.kr5_fear_repeat={at=store.tick_ts+1,range=range,duration=duration,seen=seen,left=limit-#enemies}
    end
    for i=1,math.min(#enemies,limit) do
      seen[enemies[i].id]=true
      modifier(tower,enemies[i],"mod_kr5_dragon_screech",duration)
    end
    return true
  end
  if effect=="summon" then
    tower.kr5_summons=tower.kr5_summons or {}
    local alive={}
    for _,s in ipairs(tower.kr5_summons) do
      if s.health and not s.health.dead and (s.health.hp or s.health.hp_max or 0)>0 then alive[#alive+1]=s end
    end
    tower.kr5_summons=alive
    local cap=name=="skill_soldiers" and 2 or 1
    if #alive>=cap then return false end
    local id=tower.kr5_more_id
    if name=="big_guy" then id="demon_pit_big_guy" end
    for i=#alive+1,cap do
      local e=require("entity_db"):create_entity("soldier_" .. id .. "_kr5_lvl" .. rank)
      e.pos.x,e.pos.y=target.pos.x+(i-1)*12,target.pos.y
      if e.soldier then e.soldier.tower_id=tower.id end
      if stats.duration then e.kr5_expire=store.tick_ts+duration end
      if name=="skill_warrior" then
        e.health.hp_max=value(stats,{"hp_max"},rank,100)
        e.health.hp=e.health.hp_max
        if e.melee then
          local a=e.melee.attacks[1]
          a.damage_min,a.damage_max=value(stats,{"damage_min"},rank,26),value(stats,{"damage_max"},rank,38)
        end
      end
      if name=="big_guy" then
        e.kr5_explosion_damage=value(stats,{"explosion_damage"},rank,100)
        e.kr5_explosion_radius=value(stats,{"explosion_range"},rank,60)
      end
      alive[#alive+1]=e
      simulation:queue_insert_entity(e)
    end
    return true
  end
  if effect=="teleport" then
    if tower.kr5_more_id=="elven_stargazers" then
      return require("mods.KR5Towers.core.more_stargazers").start(tower,store,target,stats,rank)
    end
    local U,P=require("utils"),require("path_db")
    local list=U.find_enemies_in_range(store.entities,tower.pos,0,range,F_RANGED,F_NIGHTMARE) or {target}
    local count=0
    for _,e in ipairs(list) do
      if e.nav_path and e.enemy and not (e.vis and bit.band(e.vis.flags,F_BOSS or 0)~=0) then
        local nav=e.nav_path
        local nodes=value(stats,{"teleport_nodes_back","nodes_offset_min"},rank,20)
        nav.ni=math.max(1,nav.ni-math.abs(nodes))
        local p=P:node_pos(nav)
        if p then e.pos.x,e.pos.y=p.x,p.y end
        U.unblock_all(store,e)
        if tower.kr5_more_id=="pandas" then damage(tower,store,e,power,DAMAGE_TRUE) end
        count=count+1
        if count>=value(stats,{"max_targets"},rank,1) then break end
      end
    end
    return count>0
  end
  if effect=="pierce" then
    return require("mods.KR5Towers.core.more_royal").cast_armor(tower,store,target,rank)
  end
  if name=="bombardment" then return volley(tower,store,target,stats,rank) end
  if name=="disintegrate" then
    return require("mods.KR5Towers.core.more_arcane").disintegrate(tower,store,target,stats,rank)
  end
  if effect=="execute" then
    local boss=target.vis and bit.band(target.vis.flags,F_BOSS or 0)~=0
    local kind=effect=="execute" and not boss and DAMAGE_INSTAKILL or DAMAGE_TRUE
    damage(tower,store,target,power,kind)
    return true
  end
  if effect=="crystal" then
    local list=require("utils").find_enemies_in_range(store.entities,tower.pos,0,range,F_RANGED,F_NIGHTMARE) or {}
    local n=0
    for _,e in ipairs(list) do
      modifier(tower,e,"mod_stun",duration)
      M.vulnerable(tower,store,e,value(stats,{"received_damage_factor"},rank,1.3),duration)
      n=n+1
      if n>=value(stats,{"max_targets"},rank,2) then break end
    end
    return n>0
  end
  if effect=="field" then
    local c=require("entity_db"):create_entity("controller_kr5_more_field")
    c.pos.x,c.pos.y=tower.pos.x,tower.pos.y
    c.kr5_owner,c.kr5_stats,c.kr5_rank=tower.id,stats,rank
    c.kr5_until=store.tick_ts+duration
    simulation:queue_insert_entity(c)
    return true
  end
  if effect=="missile" then
    local list=require("utils").find_enemies_in_range(store.entities,tower.pos,value(stats,{"min_range"},rank,20),
      value(stats,{"max_range"},rank,200),F_RANGED,F_NIGHTMARE) or {}
    for _,e in ipairs(list) do
      if e.health.hp_max<=value(stats,{"hp_max_target"},rank,300) and not (e.vis and bit.band(e.vis.flags,F_BOSS or 0)~=0) then
        damage(tower,store,e,0,DAMAGE_INSTAKILL)
        return true
      end
    end
    return false
  end
  if effect=="final_shot" then return false end
  if name=="wave_of_roots" and tower.kr5_more_id=="arborean_emissary" then
    return require("mods.KR5Towers.core.more_arborean").roots(tower,store,stats,rank)
  end
  if effect=="jump" then
    local list=require("utils").find_enemies_in_range(store.entities,target.pos,0,radius,F_RANGED,F_NIGHTMARE) or {target}
    if #list<value(stats,{"min_targets"},rank,1) then return false end
    for _,e in ipairs(list) do
      if not e.vis or bit.band(e.vis.flags,F_FLYING or 0)==0 then
        damage(tower,store,e,power,DAMAGE_PHYSICAL)
        modifier(tower,e,"mod_stun",duration)
      end
    end
    return true
  end
  if effect=="vulnerability" then
    local list=require("utils").find_enemies_in_range(store.entities,target.pos,0,radius,F_RANGED,F_NIGHTMARE) or {}
    if #list<value(stats,{"min_targets"},rank,1) then return false end
    for _,e in ipairs(list) do
      M.vulnerable(tower,store,e,value(stats,{"damage_factor"},rank,1.5),value(stats,{"aura_duration"},rank,10))
    end
    return true
  end
  if effect=="bounce" then
    local seen={}
    local e=target
    local count=value(stats,{"max_bounces"},rank,2)+1
    for _=1,count do
      if not e then break end
      damage(tower,store,e,power,DAMAGE_TRUE)
      seen[e.id]=true
      local next_enemy,dist
      for _,v in ipairs(require("utils").find_enemies_in_range(store.entities,e.pos,0,value(stats,{"bounce_range"},rank,200),F_RANGED,F_NIGHTMARE) or {}) do
        local d=distance(e.pos,v.pos)
        if not seen[v.id] and (not dist or d<dist) then next_enemy,dist=v,d end
      end
      e=next_enemy
    end
    return true
  end
  local enemies=require("utils").find_enemies_in_range(store.entities,target.pos,0,radius,F_RANGED,F_NIGHTMARE) or {}
  if #enemies==0 then enemies={target} end
  local limit=value(stats,{"max_targets","columns"},rank,12)
  local n=0
  for _,e in ipairs(enemies) do
    if n>=limit then break end
    if effect=="area" or effect=="thunder" then
      local kind=(name=="skill_rider" and DAMAGE_TRUE) or (effect=="thunder" and DAMAGE_EXPLOSION) or DAMAGE_PHYSICAL
      damage(tower,store,e,power,kind)
      if name=="incendiary_ammo" then timed(tower,e,store,2,({12,32,56})[rank])
      elseif name=="skill_barrel" then timed(tower,e,store,4,4)
      elseif name=="skill_bomb" and tower.kr5_more_id=="flamespitter" then timed(tower,e,store,5,16) end
      if name=="skill_columns" then modifier(tower,e,"mod_stun",value(stats,{"s_stun"},rank,1)) end
      if effect=="thunder" then modifier(tower,e,"mod_stun",duration) end
    elseif effect=="stun" then
      if name=="wave_of_roots" then damage(tower,store,e,power,DAMAGE_TRUE) end
      modifier(tower,e,"mod_stun",duration)
    elseif effect=="slow" then modifier(tower,e,"mod_slow",duration,value(stats,{"slow_factor"},rank,0.7)) end
    n=n+1
  end
  return n>0
end
function M.field(c,store)
  local next_tick=store.tick_ts
  while store.tick_ts<c.kr5_until and store.entities[c.kr5_owner] do
    if store.tick_ts>=next_tick then
      local owner=store.entities[c.kr5_owner]
      local p,n=c.kr5_stats,c.kr5_rank
      local enemies=require("utils").find_enemies_in_range(store.entities,c.pos,0,M.value(p,{"radius"},n,200),F_RANGED,F_NIGHTMARE) or {}
      for _,e in ipairs(enemies) do
        damage(owner,store,e,M.value(p,{"damage_min"},n,3),DAMAGE_MAGICAL)
        modifier(owner,e,"mod_slow",0.6,M.value(p,{"speed_factor"},n,0.7))
      end
      next_tick=store.tick_ts+M.value(p,{"damage_every"},n,0.5)
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end

function M.star_burst(tower,store,origin,power)
  local stats,rank=power.kr5_stats,power.level
  local list=require("utils").find_enemies_in_range(store.entities,origin.pos,0,M.value(stats,{"max_range"},rank,200),F_ENEMY,F_FLYING) or {}
  local count=M.value(stats,{"stars"},rank,3)
  local n=0
  for _,e in ipairs(list) do
    if n>=count then break end
    if not e.vis or bit.band(e.vis.flags,F_FLYING or 0)==0 then
      local s=require("entity_db"):create_entity("bullet_kr5_stargazer_star")
      local b=s.bullet
      s.pos.x,s.pos.y=origin.pos.x,origin.pos.y
      b.source_id,b.target_id=tower.id,e.id
      b.from={x=s.pos.x,y=s.pos.y}
      local off=e.unit and e.unit.hit_offset
      b.to={x=e.pos.x+(off and off.x or 0),y=e.pos.y+(off and off.y or 0)}
      b.damage_min,b.damage_max=M.value(stats,{"damage_min"},rank,18),M.value(stats,{"damage_max"},rank,30)
      b.damage_type,b.damage_factor=DAMAGE_MAGICAL,1
      s.kr5_star,s.kr5_no_on_hit,s.kr5_stun=true,true,M.value(stats,{"stun"},rank,0.8)
      s.kr5_flight=(20+math.random(-3,3))/30
      simulation:queue_insert_entity(s)
      n=n+1
    end
  end
end
function M.vulnerable(tower,store,enemy,factor,duration)
  enemy.kr5_vulnerabilities=enemy.kr5_vulnerabilities or {}
  local c=enemy.kr5_vulnerabilities[tower.id]
  if c then c.kr5_until=store.tick_ts+duration; return end
  c=require("entity_db"):create_entity("modifier_kr5_more_vulnerability")
  c.modifier.source_id,c.modifier.target_id=tower.id,enemy.id
  c.kr5_factor,c.kr5_until=factor,store.tick_ts+duration
  enemy.kr5_vulnerabilities[tower.id]=c
  simulation:queue_insert_entity(c)
end
function M.demon_burn(source,target,store,duration,minimum,maximum)
  local c=require("entity_db"):create_entity("controller_kr5_demon_burn")
  c.owner_id,c.target_id,c.seconds=source.id,target.id,duration
  c.kr5_demon_burn,c.kr5_damage_min,c.kr5_damage_max=true,minimum,maximum
  c.pos.x,c.pos.y=target.pos.x,target.pos.y
  c.render.sprites[1].ts=store.tick_ts
  simulation:queue_insert_entity(c)
  return c
end
function M.explode(source,store,amount,radius)
  local enemies=require("utils").find_enemies_in_range(store.entities,source.pos,0,radius,F_RANGED,F_NIGHTMARE) or {}
  local owner=source.soldier and store.entities[source.soldier.tower_id]
  local p=owner and owner.powers and owner.powers.master_exploders
  for _,e in ipairs(enemies) do
    damage(source,store,e,amount,DAMAGE_EXPLOSION)
    if p and p.level>0 then
      local stats,n=p.kr5_stats,p.level
      timed(owner,e,store,M.value(stats,{"s_burning_duration"},n,3),4*math.random(stats.burning_damage_min[n],stats.burning_damage_max[n]))
    end
  end
end
return M




