-- Royal Archers alternate shooters and use a separate flying hunter.
local M={}
local E,U,S=require("entity_db"),require("utils"),require("script_utils")
local skills=require("mods.KR5Towers.core.more_skills")
local art=require("mods.KR5Towers.core.more_combat_art")
local prefix="kr5_royal_archer_tower_royal_archer_lvl4_rapacious_hunter_"
local function play(e,name,now,loop,index,flip)
  U.animation_start(e,name,flip,now,loop,index or 1,true)
end
local function sound(t,key)
  local id=t and t.kr5_royal_sounds and t.kr5_royal_sounds[key]
  if id then require("sound_db"):queue(id) end
end
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function hand(t) return t.pos.x+31,t.pos.y+7 end
local function perch(t) return t.pos.x+41,t.pos.y+7 end
local function move(e,x,y,speed,dt)
  local dx,dy=x-e.pos.x,y-e.pos.y
  local d=math.sqrt(dx*dx+dy*dy)
  if dx~=0 then e.render.sprites[1].flip_x=dx<0 end
  local step=speed*dt
  if d<=step then e.pos.x,e.pos.y=x,y;return true end
  e.pos.x,e.pos.y=e.pos.x+dx*step/d,e.pos.y+dy*step/d
  return false
end
local function fx(name,pos,w,animated,life,rotation,z)
  local e=E:create_entity("controller_kr5_royal_arrow_fx")
  e.pos.x,e.pos.y=pos.x,pos.y
  local s=e.render.sprites[1]
  s.name,s.animated,s.loop,s.ts=name,animated,false,w.tick_ts
  s.r,s.z=rotation or 0,z or Z_OBJECTS
  e.kr5_until,e.kr5_fade=w.tick_ts+life,not animated
  simulation:queue_insert_entity(e)
  return e
end
function M.fx(e,w)
  while w.tick_ts<e.kr5_until do
    if e.kr5_fade then e.render.sprites[1].alpha=255*math.min(1,(e.kr5_until-w.tick_ts)/0.5) end
    coroutine.yield()
  end
  simulation:queue_remove_entity(e)
end
function M.armor_targets(t,w,first,list)
  local e,all=U.find_foremost_enemy(w.entities,t.pos,0,200,false,F_RANGED,bit.bor(F_FRIEND,F_NIGHTMARE))
  if e and all and #all>0 then first,list=e,all end
  list=list and #list>0 and list or {first}
  local out={}
  local left=first.pos.x<t.pos.x
  for i=1,3 do
    local v=list[(i-1)%#list+1]
    if (v.pos.x<t.pos.x)==left then out[i]=v else out[i]=out[i-1] or first end
  end
  table.sort(out,function(a,b) return dist(a.pos,t.pos)>dist(b.pos,t.pos) end)
  return out
end
function M.fire(t,w,e,index,rank)
  local shot=E:create_entity(t.attacks.list[1].bullet)
  local b=shot.bullet
  local shot_number=type(index)=="table" and index.shot or 1
  if type(index)=="table" then index=index.sprite end
  local shooter=t.render.sprites[index]
  local off=shooter.offset or {x=0,y=0}
  local up=e.pos.y>t.pos.y
  local right=e.pos.x>=(rank and t.pos.x or t.pos.x+off.x)
  local ox,oy
  if rank then ox,oy=up and 6 or 0,20 else ox,oy=up and 11 or 12,up and 18 or 22 end
  shot.pos.x,shot.pos.y=t.pos.x+off.x+ox*(right and 1 or -1),t.pos.y+off.y+oy
  b.from={x=shot.pos.x,y=shot.pos.y}
  local hit=e.unit and e.unit.hit_offset or {x=0,y=0}
  b.to={x=e.pos.x+hit.x,y=e.pos.y+hit.y}
  b.source_id,b.target_id,b.damage_factor=t.id,e.id,t.tower.damage_factor or 1
  local height,gravity=40,-1000
  if rank then
    local stats=t.powers.armor_piercer.kr5_stats
    b.damage_min,b.damage_max=stats.damage_min[rank],stats.damage_max[rank]
    b.reduce_armor=stats.armor_penetration[rank]
    height,gravity=20+(shot_number-1)*15,-1620
  end
  local duration=skills.arrow_duration(height,gravity)
  local motion=e.motion and e.motion.speed
  if motion then
    local ex=motion.x~=0 and U.frandom(0,1)*10 or 0
    local ey=motion.y~=0 and -U.frandom(0,1)*10 or 0
    b.to.x,b.to.y=b.to.x+motion.x*duration+ex,b.to.y+motion.y*duration+ey
  end
  local s=shot.render.sprites[1]
  s.prefix,s.animated=nil,false
  s.name=rank and "royal_archer_tower_lvl4_arrow_armor_piercer_0001" or
    ("royal_archer_tower_lvl"..(t.tower.level==4 and 4 or 1).."_arrow_0001")
  s.scale={x=rank and 1 or 0.9,y=rank and 1 or 0.9}
  s.z=Z_BULLETS
  if rank and shot.sound_events then shot.sound_events.insert=nil end
  shot.kr5_royal_arrow={duration=duration,gravity=gravity,pierce=rank~=nil,level=t.tower.level,
    hit_sound=t.kr5_royal_sounds and t.kr5_royal_sounds.pierce_hit}
  if rank and E.clone_c then
    for i=2,3 do
      local trail=E:clone_c("sprite")
      trail.name,trail.animated,trail.loop,trail.hidden="kr5_royal_archer_tower_lvl4_arrow_armor_piercer_trail_particle_idle_1",true,true,true
      trail.z,trail.draw_order=Z_BULLETS,-i
      trail.ts=w.tick_ts
      shot.render.sprites[i]=trail
    end
  end
  shot.main_script.update=M.projectile
  simulation:queue_insert_entity(shot)
  return shot
end
function M.cast_armor(t,w,e,rank,index,list)
  if not e then return false end
  for i,v in ipairs(M.armor_targets(t,w,e,list)) do M.fire(t,w,v,{sprite=index or 3,shot=i},rank) end
  return true
end
function M.projectile(shot,w)
  local b,p,s=shot.bullet,shot.kr5_royal_arrow,shot.render.sprites[1]
  local start=w.tick_ts
  local history={}
  while w.tick_ts-start<p.duration do
    shot.pos.x,shot.pos.y,s.r=skills.arrow_point(b.from,b.to,w.tick_ts-start,p.duration,p.gravity)
    s.flip_y=b.to.x<b.from.x
    s.hidden=dist(shot.pos,b.from)<6 or dist(shot.pos,b.to)<6
    if p.pierce then
      table.insert(history,1,{x=shot.pos.x,y=shot.pos.y})
      if #history>5 then table.remove(history) end
      for i=2,#shot.render.sprites do
        local trail,old=shot.render.sprites[i],history[(i-1)*2+1]
        trail.hidden=not old
        if old then
          trail.offset={x=old.x-shot.pos.x,y=old.y-shot.pos.y}
          trail.alpha=255-i*55
        end
      end
    end
    coroutine.yield()
  end
  local e=w.entities[b.target_id]
  local hit=false
  if e and e.health and not e.health.dead then
    local off=e.unit and e.unit.hit_offset or {x=0,y=0}
    local p2={x=e.pos.x+off.x,y=e.pos.y+off.y}
    local dodged=e.dodge and S.unit_dodges and S.unit_dodges(w,e,true)
    if dist(b.to,p2)<22 and not dodged then
      local d=S.create_bullet_damage(b,e.id,shot.id)
      w.damage_queue[#w.damage_queue+1]=d
      hit=true
      if E.entities.fx_blood_splat and e.unit and e.unit.blood_color and e.unit.blood_color~=BLOOD_NONE then
        local blood=E:create_entity("fx_blood_splat")
        blood.pos.x,blood.pos.y=p2.x,p2.y
        if blood.use_blood_color then blood.render.sprites[1].name=e.unit.blood_color end
        blood.render.sprites[1].ts=w.tick_ts
        simulation:queue_insert_entity(blood)
      end
      if p.pierce then
        fx("kr5_royal_archer_tower_royal_archer_lvl4_armor_breaker_hit_fx_armor_breaker_hit_fx",p2,w,true,0.5)
        if p.hit_sound then require("sound_db"):queue(p.hit_sound) end
      end
    end
  end
  if not hit then
    fx(p.pierce and "royal_archer_tower_lvl4_arrow_armor_piercer_0002" or
      ("royal_archer_tower_lvl"..(p.level==4 and 4 or 1).."_arrow_0002"),b.to,w,false,2.1,
      -math.pi/2*(1+(0.5-math.random())*0.35),Z_DECALS)
  end
  simulation:queue_remove_entity(shot)
end
local function shooter(t,st,e,now,armor)
  st.shooter=st.shooter%2+1
  local index=st.shooter+2
  local s=t.render.sprites[index]
  local name,flip
  if armor then name,flip="armor_piercer",e.pos.x<t.pos.x+(s.offset and s.offset.x or 0)
  else name,flip=U.animation_name_facing_point(t,"shoot",e.pos,index,s.offset) end
  play(t,name,now,false,index,flip)
  st.last[index]={x=e.pos.x,y=e.pos.y}
  return index,name
end
local function idle(t,st,now)
  for index=3,4 do
    local s=t.render.sprites[index]
    local p=st.last[index] or {x=t.pos.x+100,y=t.pos.y}
    local name,flip=U.animation_name_facing_point(t,"idle",p,index,s.offset)
    play(t,name,now,true,index,flip)
  end
end
function M.tower(t,w)
  local now=w.tick_ts
  local st={last={},shooter=1,basic=now-0.8+5/30,armor=-math.huge,rank=0}
  idle(t,st,now)
  while true do
    now=w.tick_ts
    M.update(t,w)
    local p=t.powers and t.powers.armor_piercer
    if p and p.level~=st.rank then
      if st.rank==0 then st.armor=-math.huge end
      st.rank=p.level
    end
    if t.tower.blocked or t.pending_removal then
      if st.action then st.action=nil;idle(t,st,now) end
    elseif st.action then
      local a=st.action
      if not a.fired and now>=a.release then
        a.fired=true
        local e=w.entities[a.target.id] or a.target
        if a.armor then
          M.cast_armor(t,w,e,a.rank,a.index,a.list)
        else
          local next=U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,false,F_RANGED,F_NIGHTMARE)
          M.fire(t,w,next or e,a.index)
        end
      end
      if a.fired and now>=a.finish then st.action=nil;idle(t,st,now) end
    else
      local e,list,armor
      if p and p.level>0 and now-st.armor>=(p.cooldown[p.level] or p.cooldown[1]) then
        e,list=U.find_foremost_enemy(w.entities,t.pos,0,140,false,F_RANGED,bit.bor(F_FRIEND,F_NIGHTMARE))
        armor=e~=nil
        if not armor then st.armor=now-(p.cooldown[p.level] or p.cooldown[1])+10/30-1e-6 end
      end
      if not e and now-st.basic>=0.8 then
        e=U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,false,F_RANGED,F_NIGHTMARE)
        if not e then st.basic=now-0.8+10/30-1e-6 end
      end
      if e then
        local index,name=shooter(t,st,e,now,armor)
        local windup=armor and 53/30 or 8/30
        local length=art.duration(t.render.sprites[index],name)
        st.action={target=e,list=list,index=index,armor=armor,rank=p and p.level or 0,
          release=now+windup,finish=now+math.max(windup,length)}
        st.basic=now
        if armor then st.armor=now;sound(t,"pierce_shot") end
      end
    end
    coroutine.yield()
  end
end
local function unmark(c,w)
  local e=w.entities[c.kr5_marked]
  if e and e.kr5_royal_mark==c.id then e.kr5_royal_mark=nil end
  c.kr5_marked=nil
end
local function mark(c,e)
  c.kr5_marked=e.id
  e.kr5_royal_mark=c.id
end
local function hunter_target(c,t,w)
  return U.find_foremost_enemy(w.entities,t.pos,0,220,false,bit.bor(F_MOD or 0,bit.bor(F_CUSTOM or 0,F_RANGED)),bit.bor(F_CUSTOM or 0,F_NIGHTMARE),
    function(e) return not e.kr5_royal_mark or e.kr5_royal_mark==c.id end)
end
function M.update(t,w)
  if t.kr5_more_id~="royal_archers" then return end
  local p=t.powers and t.powers.rapacious_hunter
  if p and p.level>0 and not t.kr5_tamer then
    local c=E:create_entity("controller_kr5_royal_tamer")
    c.kr5_owner=t.id
    c.pos.x,c.pos.y=hand(t)
    t.kr5_tamer=c
    simulation:queue_insert_entity(c)
    local dust=fx("tower_build_dust",c.pos,w,true,12/30)
    dust.render.sprites[1].scale={x=0.5,y=0.5}
  end
end
function M.tamer(c,w)
  local state,until_ts="intro",w.tick_ts+19/30
  local last_cheer=w.tick_ts
  play(c,"in_animation",w.tick_ts,false,2)
  while true do
    local t=w.entities[c.kr5_owner]
    local p=t and t.powers and t.powers.rapacious_hunter
    if not t or not p or p.level<=0 or t.pending_removal then break end
    c.pos.x,c.pos.y=hand(t)
    local now=w.tick_ts
    if (state=="intro" or state=="return" or state=="cheer") and now>=until_ts then
      state="idle";play(c,c.kr5_eagle and "idle_3" or "idle_1",now,true,2)
    elseif state=="leave" and now>=until_ts then
      state="away";play(c,"idle_3",now,true,2)
    end
    if c.kr5_eagle and c.kr5_eagle.kr5_returned then
      c.kr5_eagle=nil;unmark(c,w)
      state,until_ts="return",now+12/30
      play(c,"return",now,false,2)
    end
    if not c.kr5_eagle and state=="idle" and not t.tower.blocked then
      local e=hunter_target(c,t,w)
      if e then
        mark(c,e)
        state,until_ts="leave",now+22/30
        c.kr5_launch=now+7/30
        play(c,"leave",now,false,2)
        sound(t,"hunter_cast")
      end
    end
    if c.kr5_launch and now>=c.kr5_launch then
      local e=E:create_entity("controller_kr5_more_eagle")
      e.kr5_owner,e.kr5_target=t.id,c.kr5_marked
      e.pos.x,e.pos.y=perch(t)
      e.render.sprites[1].offset={x=0,y=27}
      c.kr5_eagle=e;c.kr5_launch=nil
      simulation:queue_insert_entity(e)
      sound(t,"hunter_takeoff")
    end
    if state=="away" and c.kr5_eagle and c.kr5_eagle.kr5_dive and not c.kr5_cheered and now-last_cheer>=1 then
      c.kr5_cheered=true;last_cheer=now
      state,until_ts="cheer",now+34/30
      play(c,"cheer_up",now,false,2)
    end
    if not c.kr5_eagle then c.kr5_cheered=nil end
    coroutine.yield()
  end
  unmark(c,w)
  if c.kr5_eagle then simulation:queue_remove_entity(c.kr5_eagle) end
  simulation:queue_remove_entity(c)
end
function M.eagle(c,w)
  local phase,anim,next_attack="approach",nil,w.tick_ts+2
  local target_id=c.kr5_target
  local until_ts,aim,speed,side=0,nil,300,1
  local trail_history={}
  local function pose(name,loop)
    if anim~=name then anim=name;play(c,name,w.tick_ts,loop) end
  end
  while true do
    local t=w.entities[c.kr5_owner]
    local p=t and t.powers and t.powers.rapacious_hunter
    if not t or not p or p.level<=0 or t.pending_removal then break end
    local now,dt=w.tick_ts,w.tick_length
    local tamer=t.kr5_tamer
    local e=w.entities[target_id]
    if not e or not e.health or e.health.dead then
      if tamer then unmark(tamer,w) end
      if phase~="return" then phase="approach";c.kr5_dive=false;anim=nil end
      e=tamer and hunter_target(tamer,t,w) or nil
      target_id=e and e.id
      if e and tamer then mark(tamer,e) end
    end
    if not e or t.tower.blocked then phase="return" end
    local sprite=c.render.sprites[1]
    if phase=="return" then
      local x,y=perch(t)
      pose("idle_1",true)
      sprite.offset.y=math.max(27,sprite.offset.y-45*dt)
      if move(c,x,y,speed,dt) then c.kr5_returned=true;break end
      speed=math.min(600,speed+180*dt)
    elseif phase=="approach" then
      pose("idle_1",true)
      sprite.offset.y=math.min(60,sprite.offset.y+45*dt)
      local x,y=e.pos.x+side*51,e.pos.y
      move(c,x,y,math.min(100,5*dist(c.pos,{x=x,y=y})),dt)
      if dist(c.pos,e.pos)<60 and now>=next_attack then
        phase,until_ts="windup",now+6/30
        c.kr5_dive=true
        pose("attack_in",false)
      end
    elseif phase=="windup" and now>=until_ts then
      phase,speed="dive",300
      local head=e.unit and e.unit.head_offset or {x=0,y=0}
      aim={x=e.pos.x+head.x,y=e.pos.y+head.y}
      pose("projectile",false)
      sound(t,"hunter_descend")
    elseif phase=="dive" then
      local d=dist(c.pos,aim)
      local height=e.unit and e.unit.hit_offset and e.unit.hit_offset.y or 0
      if move(c,aim.x,aim.y,speed,dt) then
        c.pos.y=c.pos.y-1;sprite.offset.y=height
        local damage=E:create_entity("damage")
        damage.source_id,damage.target_id,damage.damage_type=c.id,e.id,DAMAGE_PHYSICAL
        damage.value=math.random(p.kr5_stats.damage_min[p.level],p.kr5_stats.damage_max[p.level])
        w.damage_queue[#w.damage_queue+1]=damage
        local hit=E:create_entity("controller_kr5_royal_hit")
        hit.pos.x,hit.pos.y=aim.x,aim.y
        hit.render.sprites[1].offset={x=0,y=height}
        hit.render.sprites[1].ts=now
        simulation:queue_insert_entity(hit)
        sound(t,"hunter_hit")
        side=-side;next_attack=now+6/30+2
        c.kr5_dive=false
        phase,until_ts="recover",now+6/30
        pose("attack_out",false)
        if dist(c.pos,t.pos)>200 then phase="return" end
      else
        sprite.offset.y=math.max(0,sprite.offset.y+(height-sprite.offset.y)*math.min(1,speed*dt/math.max(d,1)))
        speed=math.min(600,speed+600*dt)
      end
    elseif phase=="recover" and now>=until_ts then
      phase="approach";pose("idle_1",true)
    end
    if phase=="dive" then
      table.insert(trail_history,1,{x=c.pos.x,y=c.pos.y+sprite.offset.y})
      if #trail_history>7 then table.remove(trail_history) end
    else trail_history={} end
    for i=3,#c.render.sprites do
      local trail,old=c.render.sprites[i],trail_history[(i-2)*2+1]
      trail.hidden=not old
      if old then
        trail.offset={x=old.x-c.pos.x,y=old.y-c.pos.y}
        trail.alpha=255-(i-2)*55
      end
    end
    coroutine.yield()
  end
  local t=w.entities[c.kr5_owner]
  if t and t.kr5_tamer then unmark(t.kr5_tamer,w) end
  simulation:queue_remove_entity(c)
end
function M.flash(e,w)
  local until_ts=w.tick_ts+7/30
  while w.tick_ts<until_ts do coroutine.yield() end
  simulation:queue_remove_entity(e)
end
function M.register(db)
  local t=db:register_t("controller_kr5_royal_tamer","controller_kr5_more_buff")
  db:add_comps(t,"render")
  t.main_script.update=M.tamer
  local s=db:clone_c("sprite")
  s.prefix,s.name,s.animated=prefix.."tamer","idle_1",true
  s.offset,s.z,s.draw_order={x=0,y=0},Z_OBJECTS,2
  local base=db:clone_c("sprite")
  base.name,base.animated="royal_archer_tower_lvl4_tower_rapacious_hunter_base",false
  base.offset,base.z,base.draw_order={x=-30,y=6},Z_OBJECTS,2
  t.render.sprites={base,s}
  local e=db:register_t("controller_kr5_more_eagle","controller_kr5_more_buff")
  db:add_comps(e,"render")
  local bird=db:clone_c("sprite")
  bird.prefix,bird.name,bird.animated,bird.loop=prefix.."eagle","idle_1",true,true
  bird.z,bird.offset=Z_FLYING_HEROES,{x=0,y=27}
  local shadow=db:clone_c("sprite")
  shadow.name,shadow.animated,shadow.z="decal_flying_shadow_hard",false,Z_DECALS
  shadow.scale={x=0.7,y=0.7}
  local sprites={bird,shadow}
  for i=3,5 do
    local trail=db:clone_c("sprite")
    trail.name,trail.animated,trail.loop,trail.hidden=prefix.."eagle_attack_particle_idle_1",true,true,true
    trail.z,trail.draw_order=Z_FLYING_HEROES,-i
    sprites[i]=trail
  end
  e.render.sprites=sprites
  e.main_script.update=M.eagle
  local hit=db:register_t("controller_kr5_royal_hit","controller_kr5_more_buff")
  db:add_comps(hit,"render")
  local f=db:clone_c("sprite")
  f.name,f.animated,f.loop=prefix.."eagle_hit_fx_rapacious_hunter_hit_fx",true,false
  f.z=Z_OBJECTS
  hit.render.sprites={f}
  hit.main_script.update=M.flash
  local arrow=db:register_t("controller_kr5_royal_arrow_fx","controller_kr5_more_buff")
  db:add_comps(arrow,"render")
  arrow.render.sprites={db:clone_c("sprite")}
  arrow.main_script.update=M.fx
end
return M
