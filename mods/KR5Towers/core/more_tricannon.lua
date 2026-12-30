local M={}
local E,U,P=require("entity_db"),require("utils"),require("path_db")
local V=require("mods.KR5Towers.core.more_skills").value
local art=require("mods.KR5Towers.core.more_combat_art")
local function sound(t,key)
  local s=t.kr5_tricannon_sounds and t.kr5_tricannon_sounds[key]
  if s then require("sound_db"):queue(s) end
end
local function targets(t,w,bomb)
  local predict=t.tower.level==4 and 25/30 or true
  local flags=bomb and bit.bor(F_MOD,F_RANGED) or F_RANGED
  return U.find_foremost_enemy(w.entities,t.pos,0,t.attacks.range,predict,flags,bit.bor(F_FLYING,F_NIGHTMARE,F_CLIFF))
end
local function predicted(e,predict)
  if e.nav_path and e.motion and P.predict_enemy_pos then return P:predict_enemy_pos(e,predict) end
  return {x=e.pos.x,y=e.pos.y}
end
local function snap(pos,path)
  if not path or not P.nearest_nodes then return pos end
  local nodes=P:nearest_nodes(pos.x,pos.y,{path})
  if not nodes or not nodes[1] then return pos end
  local pi,spi,ni=unpack(nodes[1])
  return P:node_pos(pi,spi,ni)
end
function M.basic_plan(t,enemy,list)
  list=list and #list>0 and list or {enemy}
  local out,seen={},{}
  local prediction=t.tower.level==4 and 25/30 or true
  for i=1,3 do
    local e=list[(i%#list)+1]
    local p=predicted(e,prediction)
    if seen[e.id] then
      p=snap({x=p.x+U.frandom(0,30)*U.random_sign(),y=p.y+U.frandom(0,20)*U.random_sign()},e.nav_path and e.nav_path.pi)
    end
    seen[e.id]=true
    out[#out+1]=p
  end
  return out
end
function M.bombard_plan(t,e,p)
  local nav=e.nav_path
  if not nav or not P.nearest_nodes then return {{x=e.pos.x,y=e.pos.y}} end
  local point=predicted(e,25/30)
  local nodes=P:nearest_nodes(point.x,point.y,{nav.pi})
  local pi,_,ni=nav.pi,nav.spi,nav.ni
  if nodes and nodes[1] then pi,_,ni=unpack(nodes[1]) end
  local spread,skip=V(p.kr5_stats,{"spread"},p.level,20),V(p.kr5_stats,{"node_skip"},p.level,11)
  local indexes={}
  for n=ni-spread,ni+spread,skip do
    if n>0 and P:is_node_valid(pi,n) then indexes[#indexes+1]=n end
  end
  local count=#indexes
  for i=1,count do if P:is_node_valid(pi,indexes[i]+1) then indexes[#indexes+1]=indexes[i]+1 end end
  for i=#indexes,2,-1 do local j=math.random(i);indexes[i],indexes[j]=indexes[j],indexes[i] end
  local out={}
  for _,n in ipairs(indexes) do
    local spi=math.random(1,3)
    if not P.paths or not P.paths[pi] or not P.paths[pi][spi] then spi=nav.spi end
    out[#out+1]=P:node_pos(pi,spi,n)
  end
  if #out==0 then out[1]=point end
  return out
end
local origins={
  {{0,45},{-14,36},{14,36}},
  {{0,59},{-14,50},{14,50}},
  {{0,59},{-14,50},{14,50}},
  {{14,71},{-14,71},{0,62}}
}
function M.fire(t,w,pos,index,bombard)
  local shot=E:create_entity(t.attacks.list[1].bullet)
  local b=shot.bullet
  local origin=origins[t.tower.level][bombard and 1 or index]
  local hot=t.kr5_tricannon and t.kr5_tricannon.hot_until~=nil
  shot.pos.x,shot.pos.y=t.pos.x+origin[1],t.pos.y+origin[2]
  b.from,b.to={x=shot.pos.x,y=shot.pos.y},{x=pos.x,y=pos.y}
  b.source_id,b.damage_factor=t.id,t.tower.damage_factor or 1
  local p=bombard and t.powers.bombardment
  if p then b.damage_min,b.damage_max=V(p.kr5_stats,{"damage_min"},p.level,24),V(p.kr5_stats,{"damage_max"},p.level,48) end
  shot.kr5_tricannon={hot=hot,rank=hot and t.powers.overheat.level or 0,
    radius=bombard and 50 or 45,flight=(bombard and 26 or hot and 28 or 31)/30,
    gravity=bombard and -1260 or hot and -1350 or -900,rotate=t.tower.level>1 or bombard}
  if hot then shot.render.sprites[1].name="tricannon_tower_lvl4_bomb_overheat" end
  if t.tower.level>1 and E.clone_c then
    for i=1,3 do
      local trail=E:clone_c("sprite")
      trail.name=hot and "kr5_tricannon_tower_lvl4_particle_overheat" or "kr5_tricannon_tower_lvl4_particle"
      trail.animated,trail.loop,trail.hidden=true,true,true
      trail.z,trail.draw_order=Z_BULLETS,-i
      trail.ts=w.tick_ts
      trail.scale={x=1-i*0.18,y=1-i*0.18}
      shot.render.sprites[i+1]=trail
    end
  end
  shot.kr5_tricannon.impact_sound=t.kr5_tricannon_sounds and t.kr5_tricannon_sounds.impact
  simulation:queue_insert_entity(shot)
end
local function fx(name,pos,w)
  if not E.entities[name] then return end
  local e=E:create_entity(name)
  e.pos.x,e.pos.y=pos.x,pos.y
  if e.render then e.render.sprites[1].ts=w.tick_ts end
  simulation:queue_insert_entity(e)
end
function M.damage_at(b,e,radius)
  local fraction=U.dist_factor_inside_ellipse(e.pos,b.to,radius)
  return math.ceil((b.damage_factor or 1)*math.floor(b.damage_max-(b.damage_max-b.damage_min)*fraction))
end
function M.projectile(s,w)
  local b,p=s.bullet,s.kr5_tricannon
  local start=w.tick_ts
  local history,next_sample={},start
  while w.tick_ts-start<p.flight do
    local dt=w.tick_ts-start
    local k=dt/p.flight
    local x=b.from.x+(b.to.x-b.from.x)*k
    local y=b.from.y+(b.to.y-b.from.y)*k+0.5*p.gravity*dt*(dt-p.flight)
    if p.rotate then s.render.sprites[1].r=math.atan2(y-s.pos.y,x-s.pos.x) end
    s.pos.x,s.pos.y=x,y
    if w.tick_ts>=next_sample then
      table.insert(history,1,{x=x,y=y})
      if #history>7 then table.remove(history) end
      next_sample=w.tick_ts+2/30
    end
    for i=2,#s.render.sprites do
      local trail,point=s.render.sprites[i],history[2*(i-1)+1]
      trail.hidden=not point
      if point then
        trail.offset={x=point.x-x,y=point.y-y}
        trail.alpha=255-(i-1)*48
      end
    end
    coroutine.yield()
  end
  for _,e in ipairs(U.find_enemies_in_range(w.entities,b.to,0,p.radius,0,0) or {}) do
    if e.health and not e.health.dead and U.is_inside_ellipse(e.pos,b.to,p.radius) then
      local d=E:create_entity("damage")
      d.source_id,d.target_id,d.value,d.damage_type=s.id,e.id,M.damage_at(b,e,p.radius),DAMAGE_EXPLOSION
      w.damage_queue[#w.damage_queue+1]=d
    end
  end
  fx(p.radius==45 and "explosion_small_KR5" or "explosion_big_KR5",b.to,w)
  fx("decal_bomb_crater_KR5",b.to,w)
  if p.impact_sound then require("sound_db"):queue(p.impact_sound) end
  if p.hot then
    local field=E:create_entity("controller_kr5_tricannon_scorch")
    field.pos.x,field.pos.y=b.to.x,b.to.y
    field.kr5_rank,field.kr5_owner=p.rank,b.source_id
    simulation:queue_insert_entity(field)
  end
  simulation:queue_remove_entity(s)
end
function M.field(c,w)
  local start=w.tick_ts
  local stop,next_tick=start+5,start
  if c.render then c.render.sprites[2].ts=start end
  while w.tick_ts<stop do
    if c.render then
      local alpha=255*math.min(1,(w.tick_ts-start)/0.33,(stop-w.tick_ts)/0.5)
      c.render.sprites[1].alpha=math.max(0,alpha)
      c.render.sprites[2].alpha=math.max(0,alpha*(0.85+0.15*math.sin(w.tick_ts*18)))
    end
    if w.tick_ts>=next_tick then
      for _,e in ipairs(U.find_enemies_in_range(w.entities,c.pos,0,40,F_MOD,bit.bor(F_FLYING,F_NIGHTMARE)) or {}) do
        if e.health and not e.health.dead then
          local burn=e.kr5_tricannon_burn
          if not burn then
            burn=E:create_entity("modifier_kr5_tricannon_burn")
            burn.modifier.target_id,burn.modifier.source_id=e.id,c.kr5_owner
            burn.kr5_rank, burn.kr5_until=c.kr5_rank,w.tick_ts+3
            e.kr5_tricannon_burn=burn
            simulation:queue_insert_entity(burn)
          else
            burn.kr5_until=w.tick_ts+3
            burn.kr5_rank=math.max(burn.kr5_rank,c.kr5_rank)
          end
        end
      end
      next_tick=w.tick_ts+0.3
    end
    coroutine.yield()
  end
  simulation:queue_remove_entity(c)
end
function M.burn_remove(c,w)
  local e=w.entities[c.modifier.target_id]
  if e and e.kr5_tricannon_burn==c then e.kr5_tricannon_burn=nil end
end
function M.burn(c,w)
  if c.render then
    local s=c.render.sprites[1]
    local e=w.entities[c.modifier.target_id]
    local size=e and e.unit and e.unit.size
    s.name=({[1]="small",[2]="medium",[3]="large"})[size] or "small"
    s.ts=w.tick_ts
  end
  local next_tick=w.tick_ts
  while w.tick_ts<c.kr5_until do
    local e=w.entities[c.modifier.target_id]
    if not e or not e.health or e.health.dead then break end
    if w.tick_ts>=next_tick then
      local d=E:create_entity("damage")
      d.source_id,d.target_id,d.value,d.damage_type=c.id,e.id,1+2*c.kr5_rank,DAMAGE_TRUE
      w.damage_queue[#w.damage_queue+1]=d
      next_tick=next_tick+0.25
    end
    if c.render then
      local off=e.unit and e.unit.hit_offset
      c.pos.x,c.pos.y=e.pos.x+(off and off.x or 0),e.pos.y+(off and off.y or 0)
    end
    coroutine.yield()
  end
  M.burn_remove(c,w)
  simulation:queue_remove_entity(c)
end
local function pose(t,name,now,loop)
  local db=package.loaded["klove.animation_db"]
  local duration=0
  for i,s in ipairs(t.render.sprites) do
    if s.prefix and db and db.db and db.db[s.prefix.."_"..name] then
      duration=math.max(duration,art.duration(s,name))
      U.animation_start(t,name,false,now,loop,i,true)
    end
  end
  return duration
end
function M.tower(t,w,animate,shoot,reset)
  local state={last=w.tick_ts-3+5/30,bomb=0,heat=0}
  t.kr5_tricannon=state
  while true do
    local now=w.tick_ts
    local bomb=t.powers and t.powers.bombardment
    local heat=t.powers and t.powers.overheat
    if bomb and bomb.level~=(state.bomb_level or 0) then state.bomb,state.bomb_level=now,bomb.level end
    if heat and heat.level~=(state.heat_level or 0) then state.heat,state.heat_level=now,heat.level end
    local a=t.kr5_attack
    if t.tower.blocked or t.pending_removal then
      if a then reset(t,now,true) end
      a=nil
    elseif a then
      if not a.plan and now>=a.release then
        if a.kind=="basic" or a.kind=="bomb" then
          local e,list=targets(t,w,a.kind=="bomb")
          if e then
            a.plan=a.kind=="bomb" and M.bombard_plan(t,e,bomb) or M.basic_plan(t,e,list)
          else a.plan=a.fallback or {} end
          a.index,a.next=1,now
          if a.kind=="bomb" then pose(t,"loop",now,true);sound(t,"bomb"..bomb.level) else sound(t,"basic") end
        elseif a.kind=="charge" then
          a.fired=true
        elseif a.kind=="fade" then a.fired=true end
      end
      if a.plan then
        while a.index<=#a.plan and now>=a.next do
          M.fire(t,w,a.plan[a.index],a.index,a.kind=="bomb")
          a.index=a.index+1
          a.next=a.next+(a.kind=="bomb" and math.random(3,9) or 1)/30
        end
        if a.index>#a.plan and not a.fired then
          a.fired=true
          if a.kind=="bomb" then a.finish=now+pose(t,"loop_end",now,false) end
        end
      end
      if a.fired and now>=a.finish then
        local kind=a.kind
        reset(t,now,false)
        if kind=="charge" then pose(t,"skill_2_idle",now,true)
        elseif kind=="fade" then pose(t,"idle",now,true) end
        a=nil
      end
    end
    if not t.tower.blocked and not t.pending_removal and not t.kr5_attack then
      if state.hot_until and now>=state.hot_until then
        state.hot_until=nil
        local length=pose(t,"skill_2_fade_out",now,false)
        t.kr5_attack={kind="fade",release=now,finish=now+length}
        t.kr5_poses={}
      elseif now-state.last>=3 then
        local e,list=targets(t,w)
        if e then
          local kind,clip,frames
          if heat and heat.level>0 and not state.hot_until and now>=state.heat then
            kind,clip,frames="charge","skill_2_charge",0
            state.hot_until=now+V(heat.kr5_stats,{"duration"},heat.level,3)
            state.heat=now+(heat.cooldown[heat.level] or heat.cooldown[1])
            sound(t,"heat")
          elseif bomb and bomb.level>0 and now>=state.bomb then
            local be,bl=targets(t,w,true)
            if be then
              kind,clip,frames="bomb","skill1",45
              state.bomb=now+(bomb.cooldown[bomb.level] or bomb.cooldown[1])
            else kind,clip,frames="basic",state.hot_until and "skill_2_attack" or "shoot",t.tower.level==4 and 48 or 39 end
          else
            kind,clip,frames="basic",state.hot_until and "skill_2_attack" or "shoot",t.tower.level==4 and 48 or 39
          end
          local length=animate(t,e,now,frames/30,clip)
          local fallback=kind=="bomb" and M.bombard_plan(t,e,bomb) or M.basic_plan(t,e,list)
          t.kr5_attack={kind=kind,release=now+frames/30,finish=now+length,fallback=fallback}
          if kind~="charge" then state.last=now end
        end
      end
    end
    coroutine.yield()
  end
end
function M.register(db)
  if db.entities.controller_kr5_tricannon_scorch then return end
  local field=db:register_t("controller_kr5_tricannon_scorch","controller_kr5_more_buff")
  db:add_comps(field,"render")
  field.main_script.update=M.field
  local decal,fire=db:clone_c("sprite"),db:clone_c("sprite")
  decal.name,decal.animated,decal.z="tricannon_tower_fissure_decal",false,Z_DECALS
  fire.name,fire.animated,fire.loop="kr5_tricannon_tower_overheat_fire_fx",true,true
  fire.z=Z_DECALS
  field.render.sprites={decal,fire}
  local burn=db:register_t("modifier_kr5_tricannon_burn","modifier")
  db:add_comps(burn,"render","pos")
  burn.main_script.update,burn.main_script.remove=M.burn,M.burn_remove
  burn.modifier.duration=1e99
  local s=db:clone_c("sprite")
  s.prefix,s.name,s.animated,s.loop="fire","small",true,true
  s.z=Z_OBJECTS
  burn.render.sprites={s}
end
return M
