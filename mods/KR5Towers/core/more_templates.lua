local M = {}
local modes=require("mods.KR5Towers.core.more_modes")
local value=require("mods.KR5Towers.core.more_skills").value
local scripts=require("mods.KR5Towers.core.more_scripts")
local function at(v,n,fallback)
  if type(v)=="table" then return v[math.min(n,#v)] or fallback end
  return type(v)=="number" and v or fallback
end
local function series(v, default)
  if type(v)=="table" and #v>0 then return v end
  return {type(v)=="number" and v or default}
end
local function damage_type(id, kind)
  if id=="sparking_geode" or id=="pandas" or id=="ghost" or id=="flamespitter" then return DAMAGE_TRUE end
  if kind=="mage" or kind=="support" then return DAMAGE_MAGICAL end
  if kind=="artillery" or id=="barrel" then return DAMAGE_EXPLOSION end
  return DAMAGE_PHYSICAL
end
local function add_powers(db,t,p)
  db:add_comps(t,"powers")
  for i, skill in ipairs(p.skills) do
    local power=db:clone_c("power")
    local stats=skill.stats
    power.price=series(stats.price,150)
    power.cooldown=series(stats.cooldown,15)
    power.max_level=#power.price
    power.attack_idx,power.enc_icon=i+1,26+i
    power.kr5_stats=stats
    t.powers[skill.name]=power
    if t.attacks then t.attacks.list[i+1]=db:clone_c("bullet_attack") end
  end
  local ultimate=db:clone_c("power")
  ultimate.disabled,ultimate.active,ultimate.price=true,false,0
  t.powers.ultimate=ultimate
end
local function soldier(db,id,p,level)
  local e=db:register_t("soldier_" .. id .. "_kr5_lvl" .. level,"soldier_knights_lvl1")
  local b=p.soldier and p.soldier.damage_min and p.soldier or p.basic
  local hp=at(p.soldier and (p.soldier.hp or p.soldier.hp_max) or b.hp or b.hp_max,level,100)
  e.health.hp_max,e.health.armor=hp,at(p.soldier and p.soldier.armor or b.armor,level,0)
  e.regen.health=at(p.soldier and p.soldier.regen_hp or b.regen_hp or b.regen_health,level,10)
  e.motion.max_speed=at(p.soldier and (p.soldier.speed or p.soldier.max_speed or p.soldier.speed_ground) or b.speed or b.max_speed,level,75)
  local a=e.melee.attacks[1]
  a.damage_min,a.damage_max=at(b.damage_min,level,5),at(b.damage_max,level,9)
  a.cooldown=at(b.cooldown,level,1)
  if id=="paladin_covenant" then
    e.kr5_paladin=true
    if e.idle_flip then
      e.idle_flip.animations=level==3 and {"idle","idle2"} or {"idle"}
      e.idle_flip.last_animation="idle"
    end
    e.melee.range,e.health.dead_lifetime=70,12
    a.hit_time=({10,10,11,9})[level]/30
    a.animation,a.damage_type,a.basic_attack="attack",DAMAGE_PHYSICAL,true
    if e.health_bar and e.health_bar.offset then e.health_bar.offset.y=level==4 and 35 or 30 end
    if e.soldier then e.soldier.melee_slot_offset={x=level==4 and 8 or 4,y=0};e.soldier.melee_slot_spread={x=-8,y=-8} end
    if e.unit then e.unit.hit_offset={x=0,y=12};e.unit.mod_offset={x=0,y=13} end
  end
  if id=="paladin_covenant" and level==4 then
    a.animation,a.hit_time,a.shared_cooldown="attack",9/30,true
    local alt={}
    for k,v in pairs(a) do alt[k]=v end
    alt.animation,alt.hit_time,alt.chance="attack2",8/30,0.5
    e.melee.attacks[2]=alt
  end
  local art=require("mods.KR5Towers.core.more_soldiers").sprite(db,id,level)
  if art then e.render.sprites[1]=art end
  if id=="ghost" then
    e.kr5_ghost=true
    e.melee.range=70
    e.health.dead_lifetime=8
    a.animation,a.hit_time,a.damage_type,a.hit_decal="attack",16/30,DAMAGE_TRUE,"controller_kr5_ghost_melee_hit"
    if e.unit then e.unit.hit_offset={x=0,y=12};e.unit.mod_offset={x=0,y=13} end
  end
  if id=="dark_elf" then
    db:add_comps(e,"dodge")
    e.kr5_dark_harasser=true
    e.melee.range=70
    a.hit_time,a.damage_type,a.shared_cooldown,a.animation=17/30,DAMAGE_PHYSICAL,true,"attack"
    local alt={}
    for k,v in pairs(a) do alt[k]=v end
    alt.animation,alt.chance="attack2",0.5
    e.melee.attacks[2]=alt
    e.dodge.chance,e.dodge.animation,e.dodge.time_before_hit=0.6,"evade",5/30
    e.health.dead_lifetime=10
    if e.unit then e.unit.hit_offset={x=0,y=12}; e.unit.mod_offset={x=0,y=13} end
  end
  if id=="barrel" then
    e.kr5_barrel_warrior=true
    e.melee.range=72
    a.hit_time,a.damage_type,a.shared_cooldown=8/30,DAMAGE_PHYSICAL,true
    local alt={}
    for k,v in pairs(a) do alt[k]=v end
    alt.animation,alt.chance="attack2",0.5
    e.melee.attacks[2]=alt
  end
  if id=="demon_pit" or id=="demon_pit_big_guy" then
    local militia=db.entities.soldier_militia.main_script
    e.main_script.insert,e.main_script.remove=militia.insert,militia.remove
    e.main_script.update=require("mods.KR5Towers.core.more_demon").soldier(militia.update)
    e.kr5_demon_big=id=="demon_pit_big_guy"
    e.melee.range=e.kr5_demon_big and 40 or 60
    e.melee.attacks[1].hit_time=(e.kr5_demon_big and 5 or 10)/30
    e.melee.attacks[1].cooldown=1
    e.regen.cooldown=1
    if e.unit then
      e.unit.hit_offset={x=0,y=5}
      e.unit.mod_offset={x=0,y=14}
    end
    if e.health_bar and e.health_bar.offset then e.health_bar.offset.y=e.kr5_demon_big and 42 or 27 end
    if e.soldier then e.soldier.melee_slot_offset={x=e.kr5_demon_big and 15 or 2,y=0} end
  end
  local native=e.main_script.update
  if native and id~="demon_pit" and id~="demon_pit_big_guy" then e.main_script.update=scripts.soldier(native) end
  if id=="rocket_gunners" then modes.rocket_soldier(db,e,level,scripts) end
  if id=="dwarf" then require("mods.KR5Towers.core.more_dwarf").configure(db,e,level) end
  return e
end
function M.register(db,ids,profiles)
  if not db.entities.controller_kr5_more_buff then
    local c=db:register_t("controller_kr5_more_buff")
    db:add_comps(c,"pos","main_script")
    c.main_script.update=scripts.buff
    for name,clip in pairs({controller_kr5_arcane_start="kr5_arcane_wizard_tower_ray_start_idle",
      controller_kr5_arcane_end="kr5_arcane_wizard_tower_ray_end_idle"}) do
      local fx=db:register_t(name,"controller_kr5_more_buff")
      db:add_comps(fx,"render")
      local sprite=db:clone_c("sprite")
      sprite.name,sprite.animated,sprite.loop=clip,true,false
      sprite.z=Z_OBJECTS
      fx.render.sprites={sprite}
      fx.main_script.update=scripts.arcane_fx_update
    end
    modes.visuals(db)
    require("mods.KR5Towers.core.more_demon").register(db)
    require("mods.KR5Towers.core.more_flamespitter").register(db)
    require("mods.KR5Towers.core.more_rocket").register(db)
    require("mods.KR5Towers.core.more_barrel").register(db)
    require("mods.KR5Towers.core.more_dark_elf").register(db)
    require("mods.KR5Towers.core.more_dwarf").register(db)
    require("mods.KR5Towers.core.more_hermit").register(db)
    require("mods.KR5Towers.core.more_geode").register(db)
    require("mods.KR5Towers.core.more_necromancer").register(db)
    require("mods.KR5Towers.core.more_pandas").register(db)
    require("mods.KR5Towers.core.more_ghost").register(db)
    for name,fn in pairs({controller_tower_swap=modes.swap,tower_ghost_hover_controller=modes.hover}) do
      if not db.entities[name] then
        local controller=db:register_t(name,"controller_kr5_more_buff")
        controller.main_script.update=fn
        if fn==modes.hover then
          controller.main_script.insert,controller.main_script.remove=modes.hover_insert,modes.hover_remove
        end
      end
    end
    local drake=db:register_t("controller_kr5_drake","controller_kr5_more_buff")
    db:add_comps(drake,"render")
    local body,shadow=db:clone_c("sprite"),db:clone_c("sprite")
    body.prefix,body.name,body.animated,body.loop="kr5_dlc_dragons_tower_drake_lvl1","idle",true,true
    body.offset,body.z,body.draw_order={x=0,y=80},Z_FLYING_HEROES,2
    shadow.name,shadow.animated,shadow.z="decal_flying_shadow_hard",false,Z_DECALS
    drake.render.sprites={body,shadow}
    drake.main_script.update=scripts.drake
    local screech=db:register_t("mod_kr5_dragon_screech","mod_stun")
    if not screech.render then db:add_comps(screech,"render") end
    screech.render.sprites[1].prefix="dlc_dragons_tower_modifier_stun"
    screech.render.sprites[1].name="run"
    screech.render.sprites[1].animated=true
    screech.render.sprites[1].loop=true
    local split_hit=db:register_t("fx_kr5_dragon_split_hit",db.entities.fx and "fx" or nil)
    if not split_hit.pos then db:add_comps(split_hit,"pos") end
    if not split_hit.render then db:add_comps(split_hit,"render") end
    split_hit.render.sprites[1].name="dlc_dragons_tower_hit_skill_shoot_voladores_run"
    local split_decal=db:register_t("fx_kr5_dragon_split_decal",db.entities.fx and "fx" or nil)
    if not split_decal.pos then db:add_comps(split_decal,"pos") end
    if not split_decal.render then db:add_comps(split_decal,"render") end
    split_decal.render.sprites[1].name="dlc_dragons_tower_decal_projectile_run"
    split_decal.render.sprites[1].z=Z_DECALS
    local split_trail=db:register_t("ps_kr5_dragon_split_trail","particle_system_kr6")
    split_trail.particle_system.name="dlc_dragons_tower_trail_skill_shoot_run"
    split_trail.particle_system.animation_fps,split_trail.particle_system.emission_rate=30,18
    split_trail.particle_system.particle_lifetime={12/30,12/30}
    local star=db:register_t("bullet_kr5_stargazer_star","bullet_archers_lvl1")
    star.main_script.insert,star.main_script.remove,star.main_script.update=nil,nil,scripts.projectile
    local star_sprite=db:clone_c("sprite")
    star_sprite.prefix,star_sprite.name,star_sprite.animated="kr5_elven_stargazers_tower_rising_star_star","idle",true
    star_sprite.z=Z_BULLETS
    star.render.sprites={star_sprite}
    local arb=require("mods.KR5Towers.core.more_arborean")
    local trail=db:register_t("ps_tower_arborean_emissary_bolt_trail","particle_system_kr6").particle_system
    trail.name,trail.animation_fps,trail.emission_rate="kr5_arborean_emissary_particle",30,45
    trail.particle_lifetime,trail.emit_area_spread={15/30,15/30},{x=8,y=8}
    local gift=db:register_t("controller_kr5_arb_gift","controller_kr5_more_buff")
    db:add_comps(gift,"render")
    gift.render.sprites={}
    for i=1,3 do
      local s=db:clone_c("sprite")
      s.name,s.animated,s.loop,s.z="kr5_arborean_emissary_gift_of_nature_wisp",true,true,Z_BULLETS
      gift.render.sprites[i]=s
    end
    gift.main_script.update=arb.gift_update
    local arbfx=db:register_t("controller_kr5_arb_fx","controller_kr5_more_buff")
    db:add_comps(arbfx,"render")
    arbfx.render.sprites[1]=db:clone_c("sprite")
    arbfx.render.sprites[1].animated=true
    arbfx.render.sprites[2]=db:clone_c("sprite")
    arbfx.render.sprites[2].animated=false
    arbfx.render.sprites[2].z=Z_DECALS
    arbfx.main_script.update=arb.fx
    local horizon=db:register_t("controller_kr5_stargazer_horizon","controller_kr5_more_buff")
    local stars=require("mods.KR5Towers.core.more_stargazers")
    horizon.main_script.update,horizon.main_script.remove=stars.update,stars.remove
    local starfx=db:register_t("controller_kr5_stargazer_fx","controller_kr5_more_buff")
    db:add_comps(starfx,"render")
    starfx.render.sprites[1]=db:clone_c("sprite")
    starfx.render.sprites[1].animated=true
    starfx.main_script.update=stars.fx
    local mark=db:register_t("controller_kr5_stargazer_mark","controller_kr5_more_buff")
    mark.main_script.update,mark.main_script.remove=stars.mark_update,stars.mark_remove
    if db.entities.mod_stun then
      local stun=db:register_t("modifier_kr5_stargazer_star_stun","mod_stun")
      stun.render=nil
      stun.modifier.vis_flags,stun.modifier.vis_bans=bit.bor(F_MOD,F_STUN),F_BOSS
    end
    local totem=db:register_t("controller_kr5_necro_totem","controller_kr5_more_buff")
    db:add_comps(totem,"render")
    local body,floor=db:clone_c("sprite"),db:clone_c("sprite")
    body.prefix,body.name,body.animated="necromancer_tower_mark_of_silence_totem","start",true
    body.z=Z_OBJECTS
    floor.name,floor.animated,floor.loop,floor.z="necromancer_tower_mark_of_silence_floorFX_idle",true,true,Z_DECALS
    totem.render.sprites={body,floor}
    totem.main_script.update=require("mods.KR5Towers.core.more_necromancer").totem
    local rider=db:register_t("controller_kr5_necro_rider","controller_kr5_more_buff")
    db:add_comps(rider,"render")
    local horse=db:clone_c("sprite")
    horse.prefix,horse.name,horse.animated,horse.z="necromancer_tower_death_rider","spawn",true,Z_OBJECTS
    rider.render.sprites={horse}
    rider.main_script.update=require("mods.KR5Towers.core.more_necromancer").rider
    local palfx=db:register_t("controller_kr5_paladin_fx","controller_kr5_more_buff")
    db:add_comps(palfx,"render")
    local ps=db:clone_c("sprite")
    ps.name,ps.animated,ps.loop="kr5_paladin_soldiers_lvl4_captain_armor_mod_decal_loop",true,true
    ps.z=Z_DECALS
    palfx.render.sprites={ps}
    palfx.main_script.update=scripts.paladin_fx
    local timed=db:register_t("controller_kr5_timed_effect","controller_kr5_more_buff")
    timed.main_script.update=require("mods.KR5Towers.core.more_skills").timed
    local v=db:register_t("modifier_kr5_more_vulnerability","modifier")
    v.main_script.insert,v.main_script.update,v.main_script.remove=scripts.vulnerability_insert,scripts.vulnerability_update,scripts.vulnerability_remove
    local h=db:register_t("controller_kr5_more_heal","controller_kr5_more_buff")
    h.main_script.insert,h.main_script.update,h.main_script.remove=scripts.heal_insert,scripts.heal_update,scripts.heal_remove
    require("mods.KR5Towers.core.more_royal").register(db)
    local field=db:register_t("controller_kr5_more_field","controller_kr5_more_buff")
    field.main_script.update=scripts.field
    local fire=db:register_t("controller_kr5_ground_fire","controller_kr5_more_field")
    db:add_comps(fire,"render")
    local flame=db:clone_c("sprite")
    flame.name,flame.animated,flame.loop="kr5_tricannon_tower_overheat_fire_fx",true,true
    flame.z=Z_DECALS or flame.z
    fire.render.sprites[1]=flame
    -- Add visual components only after cloning the unrelated controllers.
    db:add_comps(c,"render")
    local ring,particles=db:clone_c("sprite"),db:clone_c("sprite")
    ring.name,ring.animated="arcane_wizard_tower_empowerment_decal",false
    ring.z,ring.offset=Z_TOWER_BASES+1,{x=0,y=5}
    particles.name="kr5_arcane_wizard_tower_empowerment_particles_idle"
    particles.animated,particles.loop,particles.draw_order=true,true,11
    particles.z,particles.offset=Z_OBJECTS,{x=0,y=5}
    ring.hidden,particles.hidden=true,true
    c.render.sprites={ring,particles}
  end
  require("mods.KR5Towers.core.more_arcane").register(db)
  require("mods.KR5Towers.core.more_tricannon").register(db)
  require("mods.KR5Towers.core.more_ballista").register(db)
  for index,id in ipairs(ids) do
    local p=profiles[id]
    local tag=id .. "_kr5"
    if not db.entities["tower_" .. tag .. "_lvl1"] then
      local barrack=p.kind=="barrack" and id~="demon_pit"
      local summons=id=="necromancer"
      for _,skill in ipairs(p.skills) do
        if require("mods.KR5Towers.core.more_skills").effect(skill.name)=="summon" then summons=true end
      end
      local base=barrack and "knights" or (p.kind=="mage" or p.kind=="support") and "wizard" or "archers"
      local build=db:register_t("tower_build_" .. tag,"tower_build_" .. base)
      build.build_name="tower_" .. tag .. "_lvl1"
      for _,holder in pairs(db.entities) do
        local ids2=holder.tower_holder and holder.tower_holder.preview_ids
        local sprites=holder.render and holder.render.sprites
        if ids2 and ids2[base] and not ids2[tag] and sprites and sprites[ids2[base]] then
          ids2[tag]=#sprites+1
          sprites[ids2[tag]]=table.deepclone(sprites[ids2[base]])
        end
      end
      for level=1,4 do
        local suffix=tag .. "_lvl" .. level
        local t=db:register_t("tower_" .. suffix,"tower_" .. base .. "_lvl1")
        t.tower.type,t.tower.level,t.tower.price=tag,level,p.price[level]
        local kinds={tricannon=TOWER_KIND_ENGINEER,flamespitter=TOWER_KIND_ENGINEER,barrel=TOWER_KIND_ENGINEER,
          elven_stargazers=TOWER_KIND_ENGINEER,sparking_geode=TOWER_KIND_ENGINEER,rocket_gunners=TOWER_KIND_ARCHER}
        t.tower.kind=kinds[id] or (p.kind=="barrack" and TOWER_KIND_BARRACK) or
          ((p.kind=="mage" or p.kind=="support") and TOWER_KIND_MAGE) or TOWER_KIND_ARCHER
        t.info.enc_icon,t.info.i18n_key=9600+(index-1)*10+level,"TOWER_" .. id:upper() .. "_KR5_" .. level
        t.info.portrait,t.info.room_portrait="kr5_" .. id .. "_info","icon_room_tower_" .. tag
        t.info.tower_portrait="tower_portraits_big_" .. tag
        local st=p.stats or {}
        t.info.stat_damage=st.damage
        if p.kind=="barrack" then
          -- The native Tower Room has three stat groups for barracks.
          t.info.stat_range,t.info.stat_cooldown=nil,nil
          t.info.stat_hp,t.info.stat_armor=st.hp,st.armor
        else
          t.info.stat_hp,t.info.stat_armor=nil,nil
          t.info.stat_range,t.info.stat_cooldown=st.range,st.cooldown
        end
        t.kr5_more_id=id
        if id=="dragons" then db:add_comps(t,"user_selection","tower_upgrade_persistent_data") end
        if id=="necromancer" or (id=="ballista" and not t.tower_upgrade_persistent_data) then db:add_comps(t,"tower_upgrade_persistent_data") end
        modes.attach(db,t,id)
        if barrack or summons or id=="demon_pit" then
          soldier(db,id,p,level)
          if id=="necromancer" then
            local golem={hp_max=150,armor=0,regen_hp=10,speed=28,cooldown=1,damage_min=8,damage_max=12}
            soldier(db,"necromancer_golem",{basic=golem,soldier=golem},level)
          end
          if id=="pandas" then
            t.barrack.solder_upgrade_map={}
            for _,color in ipairs({"blue","red","green"}) do
              for old_level=1,4 do
                t.barrack.solder_upgrade_map["soldier_pandas_"..color.."_kr5_lvl"..old_level]=
                  "soldier_pandas_"..color.."_kr5_lvl"..level
              end
            end
            for _,color in ipairs({"blue","red","green"}) do
              soldier(db,"pandas_" .. color,p,level)
            end
            for _,color in ipairs({"blue","red","green"}) do
              local shot=db:register_t("bullet_tower_pandas_"..color.."_kr5_lvl"..level,"bullet_archers_lvl1")
              shot.main_script.insert,shot.main_script.remove,shot.main_script.update=nil,nil,scripts.projectile
              local b=shot.bullet
              b.damage_min,b.damage_max=at(p.basic.damage_min,level,4),at(p.basic.damage_max,level,6)
              b.damage_type=DAMAGE_TRUE
              require("mods.KR5Towers.core.more_pandas").configure_shot(db,shot,color)
              local e=db.entities["soldier_pandas_"..color.."_kr5_lvl"..level]
              e.kr5_panda_color=color
              e.melee.range=90
              local attack=e.melee.attacks[1]
              local frames=level==4 and {7,13,color=="green" and 23 or 25} or {7,13}
              attack.animation,attack.hit_time,attack.hit_times,attack.damage_type="attack",nil,{},DAMAGE_PHYSICAL
              for i,frame in ipairs(frames) do attack.hit_times[i]=frame/30 end
              attack.damage_min,attack.damage_max=attack.damage_min/#frames,attack.damage_max/#frames
              attack.hit_fx="controller_kr5_panda_melee_"..color.."_fx"
              attack.hit_fx_offset={x=30,y=12}
            end
          end
          if id=="demon_pit" then
            for _,skill in ipairs(p.skills) do
              if skill.name=="big_guy" then
                soldier(db,"demon_pit_big_guy",{basic=skill.stats,soldier=skill.stats},level)
              end
            end
          end
        end
        if barrack then
          t.barrack.soldier_type="soldier_" .. suffix
          t.barrack.rally_range=at(p.rally,level,145)
          t.barrack.max_soldiers=at(p.soldiers,level,3)
          if id=="paladin_covenant" then
            t.tower.show_rally=true
            t.barrack.respawn_offset={x=0,y=9}
            t.barrack.solder_upgrade_map={}
            for old=1,4 do
              t.barrack.solder_upgrade_map["soldier_paladin_covenant_kr5_lvl"..old]="soldier_paladin_covenant_kr5_lvl"..level
            end
          end
          if id=="ghost" then
            t.barrack.respawn_offset={x=0,y=({15,28,35,40})[level]}
            t.main_script.update=require("mods.KR5Towers.core.more_ghost").tower
          elseif id=="pandas" then
            db:add_comps(t,"user_selection")
            t.user_selection.allowed=true
            t.user_selection.actions={tw_free_action={allowed=false}}
            t.main_script.update=require("mods.KR5Towers.core.more_pandas").tower
          elseif t.main_script.update then t.main_script.update=scripts.barrack(t.main_script.update) end
        elseif id=="demon_pit" then
          t.main_script.insert,t.main_script.remove,t.main_script.update=nil,nil,require("mods.KR5Towers.core.more_demon").tower
          t.attacks.range=160
        else
          local shot=db:register_t("bullet_tower_" .. suffix,"bullet_archers_lvl1")
          shot.main_script.insert,shot.main_script.remove=nil,nil
          shot.main_script.update=scripts.projectile
          if id=="ballista" then shot.main_script.update=require("mods.KR5Towers.core.more_ballista").projectile end
          local b=shot.bullet
          b.damage_min,b.damage_max=at(p.basic.damage_min,level,5),at(p.basic.damage_max,level,10)
          b.damage_type,b.fixed_speed=damage_type(id,p.kind),b.fixed_speed or 350
          if id=="arborean_emissary" then b.particles_name="ps_tower_arborean_emissary_bolt_trail" end
          local art=require("mods.KR5Towers.core.more_combat_art")
          art.configure(db,shot,id,level)
          if id=="elven_stargazers" then shot.main_script.update=require("mods.KR5Towers.core.more_stargazers").ray end
          if id=="hermit_toad" then shot.main_script.update=require("mods.KR5Towers.core.more_hermit").projectile end
          if id=="sparking_geode" then shot.main_script.update=require("mods.KR5Towers.core.more_geode").ray end
          if id=="necromancer" then shot.main_script.update=require("mods.KR5Towers.core.more_necromancer").skull end
          t.main_script.insert,t.main_script.remove,t.main_script.update=nil,nil,scripts.tower
          if id=="hermit_toad" then t.main_script.remove=require("mods.KR5Towers.core.more_hermit").remove end
          if id=="sparking_geode" then t.main_script.update=require("mods.KR5Towers.core.more_geode").tower end
          if id=="necromancer" then t.main_script.update=require("mods.KR5Towers.core.more_necromancer").tower end
          t.attacks.range=at(p.basic.range,level,180)
          local a=t.attacks.list[1] or db:clone_c("bullet_attack")
          t.attacks.list={a}
          a.bullet,a.cooldown="bullet_tower_" .. suffix,at(p.basic.cooldown,level,1.5)
          if id=="sparking_geode" then
            a.kr5_stats=p.basic
            t.attacks.min_cooldown=p.basic.shared_min_cooldown or p.basic.cooldown
          end
          a.shoot_time,a.vis_flags,a.vis_bans=art.spec(id).windup/30,F_RANGED,F_NIGHTMARE
          if id=="hermit_toad" then modes.hermit_stats(t,t.tower_upgrade_persistent_data.current_mode) end
          if id=="arborean_emissary" then a.node_prediction=level==4 and 1 or 0 end
          if id=="tricannon" and level==4 then a.shoot_time=48/30 end
          if id=="flamespitter" then a.shoot_time=14/30 end
          if id=="barrel" then a.shoot_time=({8,7,9,8})[level]/30 end
          if id=="dark_elf" then a.shoot_time=13/30 end
          a.animation="attack"
          t.kr5_radius=at(p.basic.damage_radius,level,id=="flamespitter" and 40 or nil)
          t.kr5_burst_count=at(p.basic.burst_count or p.basic.bomb_amount,level,1)
          t.kr5_burst_interval=at(p.basic.time_between_bombs,level,0.12)
          t.kr5_bounces=at(p.basic.bounces_max or p.basic.bounces_min,level,0)
          t.kr5_bounce_range=at(p.basic.bounce_range,level,100)
          t.kr5_bounce_factor=at(p.basic.bounce_damage_factor,level,1)
          t.kr5_vuln=at(p.basic.received_damage_factor,level,nil)
          t.kr5_vuln_duration=at(p.basic.modifier_duration,level,1)
          t.kr5_slow=at(p.basic.slow_factor,level,nil)
          t.kr5_slow_duration=at(p.basic.slow_duration or p.basic.slow_decal_duration,level,2)
        end
        if id=="dark_elf" and level==4 then
          db:add_comps(t,"barrack")
          t.barrack.soldier_type,t.barrack.max_soldiers="soldier_dark_elf_kr5_lvl4",2
          t.barrack.rally_range,t.barrack.rally_radius=145,25
          t.barrack.respawn_offset={x=0,y=12}
          t.tower.show_rally=false
        end
        if id=="barrel" and level==4 then
          db:add_comps(t,"barrack")
          t.barrack.soldier_type,t.barrack.max_soldiers="soldier_barrel_kr5_lvl4",1
          t.barrack.rally_range,t.barrack.rally_radius=145,25
          t.tower.show_rally=false
        end
        if level==4 then
          add_powers(db,t,p)
          if id=="barrel" then t.powers.skill_warrior.show_rally=true end
          if id=="dark_elf" then t.powers.skill_soldiers.show_rally=true end
        end
      end
    end
  end
end
return M



