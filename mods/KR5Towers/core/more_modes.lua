local M = {}
local engineer = {
  cooldown=2.5, range={180,200,220,240}, min={7,15,29,45}, max={9,21,39,59},
  radius=60, slow={0.8,0.7,0.6,0.5}
}
local mage = {
  cooldown=1.2, range={160,175,190,200}, min={7,17,29,47}, max={10,22,38,63}
}
local function hermit_stats(mode) return mode==1 and mage or engineer end
local function visual(name,pos,store)
  local e=require("entity_db"):create_entity(name)
  e.pos.x,e.pos.y=pos.x,pos.y
  for _,sprite in ipairs(e.render.sprites) do sprite.ts=store.tick_ts end
  simulation:queue_insert_entity(e)
  return e
end
local function available(h)
  if not h or not h.tower or h.tower.blocked or h.tower.sell or h.tower.upgrade_to or h.kr5_swap_locked then return false end
  if h.tower_holder and h.tower_holder.blocked then return false end
  local name=(h.template_name or ""):lower()
  local kind=(h.tower.type or ""):lower()
  return not (name:find("rubble",1,true) or name:find("broken",1,true) or
    kind:find("rubble",1,true) or kind:find("broken",1,true))
end
function M.can_swap(t,h)
  return t and h and t~=h and t.kr5_more_id=="ghost" and t.barrack and t.tower and
    not t.tower.blocked and not t.tower.sell and not t.tower.upgrade_to and available(h)
end
function M.hover_insert(c,store)
  c.markers={}
  for _,h in pairs(store.entities) do
    if available(h) and h.ui and h.ui.can_click then
      c.markers[#c.markers+1]=visual("kr5_swap_marker",h.pos,store)
    end
  end
  return true
end
function M.hover_remove(c)
  for _,marker in ipairs(c.markers or {}) do simulation:queue_remove_entity(marker) end
  c.markers=nil
  return true
end
function M.flash(e,store)
  local finish=store.tick_ts+20/30
  while store.tick_ts<finish do coroutine.yield() end
  simulation:queue_remove_entity(e)
end
function M.visuals(db)
  local function effect(name,clips)
    local e=db:register_t(name,"controller_kr5_more_buff")
    db:add_comps(e,"render")
    local flash=#clips==1
    e.main_script.update=flash and M.flash or M.hover
    for i,clip in ipairs(clips) do
      local s=db:clone_c("sprite")
      s.name,s.animated,s.loop="kr5_ghost_tower_"..clip,true,not flash
      s.offset={x=0,y=flash and 10 or 14}
      s.z=flash and ((Z_OBJECTS_COVERS or 0)+1) or ((i==1 or i==4) and ((Z_TOWER_BASES or 0)+1) or Z_OBJECTS)
      e.render.sprites[i]=s
    end
  end
  effect("kr5_swap_marker",{"swap_indicator_back","swap_indicator_particles_idle","swap_indicator_front","swap_indicator_fx_idle"})
  effect("kr5_swap_in",{"teleport_fx_in_idle"})
  effect("kr5_swap_out",{"teleport_fx_out_idle"})
end
-- Site properties belong to the slot. Combat and upgrade state remain on the tower.
local function site(e)
  local t=e.tower
  return {x=e.pos.x,y=e.pos.y,holder_id=t.holder_id,
    holder_template=e.tower_holder and e.template_name or t.holder_template or "tower_holder",
    flip_x=t.flip_x,default_rally_pos=t.default_rally_pos,terrain_style=t.terrain_style,
    nav_mesh_id=e.ui and e.ui.nav_mesh_id}
end
local function apply_site(e,p,store)
  e.pos.x,e.pos.y=p.x,p.y
  local t=e.tower
  if (not not t.flip_x)~=(not not p.flip_x) and e.render then
    for _,sprite in ipairs(e.render.sprites) do sprite.flip_x=not sprite.flip_x end
  end
  t.holder_id,t.holder_template,t.flip_x=p.holder_id,p.holder_template,p.flip_x
  t.default_rally_pos,t.terrain_style=p.default_rally_pos,p.terrain_style
  if e.ui then e.ui.nav_mesh_id=p.nav_mesh_id end
  local tpl=require("entity_db"):get_template(e.template_name)
  if p.terrain_style and tpl and tpl.render and e.render then
    for i,sprite in ipairs(e.render.sprites) do
      local original=tpl.render.sprites[i]
      if original and type(original.name)=="string" and original.name:find("%%") then
        sprite.name=string.format(original.name,p.terrain_style)
      end
    end
  end
  if e.tower_upgrade_persistent_data then
    e.tower_upgrade_persistent_data.swaped=true
    if e.kr5_more_id then e.tower_upgrade_persistent_data.swaped=nil end
  end
  if e.barrack then
    local p2=p.default_rally_pos or e.pos
    e.barrack.rally_pos,e.barrack.rally_new={x=p2.x,y=p2.y},true
  end
  if e.kr5_attack then
    for i,pose in pairs(e.kr5_poses or {}) do
      if e.render.sprites[i] then
        require("utils").animation_start(e,pose.name,pose.flip or false,store.tick_ts,pose.loop~=false,i,true)
      end
    end
    e.kr5_attack,e.kr5_poses=nil,nil
  end
end
local function wait_frames(store,n)
  local until_ts=store.tick_ts+n/30
  while store.tick_ts<until_ts do coroutine.yield() end
end
function M.swap(c,store)
  local t,h=c.tower_1,c.tower_2
  local function valid()
    return t and h and store.entities[t.id]==t and store.entities[h.id]==h and M.can_swap(t,h)
  end
  if not valid() then simulation:queue_remove_entity(c); return end
  local tc,hc=t.ui and t.ui.can_click,h.ui and h.ui.can_click
  t.kr5_swap_locked,h.kr5_swap_locked=true,true
  if t.ui then t.ui.can_click=false end
  if h.ui then h.ui.can_click=false end
  local function unlock()
    t.kr5_swap_locked,h.kr5_swap_locked=nil,nil
    if t.ui then t.ui.can_click=tc end
    if h.ui then h.ui.can_click=hc end
  end
  local sounds=package.loaded.sound_db
  if sounds and sounds.sounds and sounds.sounds.KR5MoreTowerGhostTeleport then sounds:queue("KR5MoreTowerGhostTeleport") end
  -- Recheck the entities after the departure animation.
  visual("kr5_swap_out",t.pos,store)
  wait_frames(store,4)
  if not h.tower_holder then
    visual("kr5_swap_out",h.pos,store)
    wait_frames(store,14)
  end
  local locked=h.kr5_swap_locked
  h.kr5_swap_locked=nil
  local ready=valid()
  h.kr5_swap_locked=locked
  if ready then
    local a,b=site(t),site(h)
    local old
    if h.tower_holder then
      old=require("entity_db"):create_entity(a.holder_template)
      apply_site(old,a,store)
    end
    unlock()
    apply_site(t,b,store)
    if old then
      simulation:queue_remove_entity(h)
      simulation:queue_insert_entity(old)
    else
      apply_site(h,a,store)
      visual("kr5_swap_in",h.pos,store)
    end
    visual("kr5_swap_in",t.pos,store)
  else
    unlock()
  end
  simulation:queue_remove_entity(c)
end
-- The native swap selector filters out non-sellable towers. Grim Wraiths can
-- select any usable site, including an occupied site, unless it is rubble.
local gui_patches={}
function M.install_gui(gui)
  if not gui or not gui.ism_data then return end
  local rows=gui.ism_data[GUI_MODE_SWAP_TOWER or "SWAP_TOWER"]
  if not rows then return end
  M.uninstall_gui()
  for _,row in ipairs(rows) do
    if row[2]==gui.q_selected_swappable_tower then
      local original=row[2]
      local wrapped=function(ctx)
        local t=gui.swap_entity
        if not t or t.kr5_more_id~="ghost" then return original(ctx) end
        local _,_,x,y=gui.get_pos_from_ctx(ctx)
        local h=x and gui:entity_at_pos(x,y)
        if h and h.ui and h.ui.can_click and M.can_swap(t,h) then ctx.entity=h;return true end
        return false
      end
      gui_patches[#gui_patches+1]={row=row,index=2,original=original,wrapped=wrapped}
      row[2]=wrapped
    end
    if row[4]==gui.c_swap_tower then
      local original=row[4]
      local wrapped=function(ctx)
        local t=gui.swap_entity
        if not t or t.kr5_more_id~="ghost" then return original(ctx) end
        local h=ctx.entity or gui.last_tower_hover
        if not h or not h.ui or not h.ui.can_click or not M.can_swap(t,h) then return end
        local flag=h.cannot_be_swapped
        h.cannot_be_swapped=nil
        local ok,result=pcall(original,ctx)
        h.cannot_be_swapped=flag
        if not ok then error(result) end
        return result
      end
      gui_patches[#gui_patches+1]={row=row,index=4,original=original,wrapped=wrapped}
      row[4]=wrapped
    end
  end
end
function M.uninstall_gui()
  for _,p in ipairs(gui_patches) do
    if p.row[p.index]==p.wrapped then p.row[p.index]=p.original end
  end
  gui_patches={}
end
function M.hover(c,store)
  -- The GUI owns this controller until cancellation or confirmation.
  while true do coroutine.yield() end
end
function M.attach(db,t,id)
  if id=="ghost" then
    db:add_comps(t,"tower_upgrade_persistent_data")
    t.tower_upgrade_persistent_data.current_mode=0
    return
  end
  if id~="hermit_toad" and id~="rocket_gunners" and id~="dark_elf" then return end
  db:add_comps(t,"tower_upgrade_persistent_data")
  t.tower_upgrade_persistent_data.current_mode=id=="hermit_toad" and 1 or 0
  t.kr5_mode_tower=id
end
function M.hermit_stats(t,mode)
  local p=hermit_stats(mode)
  t.tower.kind=mode==1 and TOWER_KIND_MAGE or TOWER_KIND_ENGINEER
  t.attacks.range=p.range[t.tower.level]
  t.attacks.list[1].cooldown=p.cooldown
end
function M.change(t)
  if not t.kr5_mode_tower then return end
  local state=t.tower_upgrade_persistent_data
  if not state then return end
  if t.change_mode then
    t.change_mode=false
    if not state.disable_change_mode then state.current_mode=state.current_mode==1 and 0 or 1 end
  end
  local mode=state.current_mode or 0
  if t.kr5_applied_mode==mode then return end
  t.kr5_applied_mode=mode
  if t.kr5_mode_tower=="hermit_toad" then
    M.hermit_stats(t,mode)
    for _,s in ipairs(t.render.sprites) do
      if s.prefix and s.prefix:find("hermit_toad_tower_frog",1,true) then
        s.prefix=s.prefix:gsub("frog[1-4]","frog" .. t.tower.level)
      elseif s.prefix and s.prefix:find("hermit_toad_tower_bubbles_frog",1,true) then
        s.name=mode==1 and "blue" or "pruple"
      end
    end
  end
end
function M.shot(t,shot)
  if t.kr5_mode_tower~="hermit_toad" then return end
  local mode=t.tower_upgrade_persistent_data.current_mode
  local p,n=hermit_stats(mode),t.tower.level
  local b=shot.bullet
  shot.kr5_hermit_mode=mode
  b.damage_min,b.damage_max,b.damage_type=p.min[n],p.max[n],mode==1 and DAMAGE_MAGICAL or DAMAGE_PHYSICAL
  shot.kr5_radius=mode==0 and p.radius or nil
  shot.kr5_slow=mode==0 and p.slow[n] or nil
  shot.kr5_slow_duration=1.75
  local sprite=shot.render and shot.render.sprites[1]
  if sprite then
    sprite.prefix=mode==1 and "kr5_hermit_toad_tower_projectile" or "kr5_hermit_toad_tower_projectile2"
    sprite.name,sprite.animated="run",true
  end
end
function M.rocket_soldier(db,e,level,scripts)
  return require("mods.KR5Towers.core.more_rocket").configure(db,e,level,scripts)
end
function M.rocket_update(s,store)
  return require("mods.KR5Towers.core.more_rocket").update(s,store)
end
function M.menu(id,locale)
  if id=="pandas" then
    local data=require("mods.KR5Towers.core.localization").data(locale)
    local title=data.TOWER_PANDAS_RETREAT_NAME or "Tactical Retreat"
    local desc=(data.TOWER_PANDAS_RETREAT_DESCRIPTION or "Return deployed pandas to the tower for 10 seconds."):gsub("8","10")
    return {action="tw_free_action",action_arg="pandas_retreat",place=13,
      image="quickmenu_action_icons_0004",halo="quickmenu_action_icons_0001_hover",
      tt_title=title,tt_desc=desc,tt_phrase=data.TOWER_PANDAS_RETREAT_NOTE or ""}
  end
  if id=="ghost" then
    local pt=(locale or ""):sub(1,2)=="pt"
    local title=pt and "Mover torre" or "Move tower"
    local desc=pt and "Escolha um terreno livre ou uma torre para trocar de lugar." or "Select an empty site or another tower to swap."
    return {action="tw_swap_mode",place=13,image="quickmenu_action_icons_0004",
      halo="quickmenu_action_icons_0001_hover",tt_title=title,tt_desc=desc,
      tt_title_mode0=title,tt_title_mode1=title,tt_desc_mode0=desc,tt_desc_mode1=desc,
      tt_phrase_mode0="",tt_phrase_mode1=""}
  end
  if id~="hermit_toad" and id~="rocket_gunners" and id~="dark_elf" then return end
  local pt=(locale or ""):sub(1,2)=="pt"
  local a,b
  if id=="hermit_toad" then a,b=pt and "Engenheiro" or "Engineer",pt and "Mago" or "Mage"
  elseif id=="dark_elf" then a,b=pt and "Mais próximo" or "Foremost",pt and "Maior vida" or "Highest health"
  else a,b=pt and "Voo" or "Flight",pt and "Solo" or "Ground" end
  local desc=id=="dark_elf" and (pt and "Alterna a prioridade entre o inimigo à frente e o de maior vida máxima." or "Switches priority between the foremost enemy and the enemy with the highest maximum health.") or
    (pt and "Alterna o modo de ataque da torre." or "Changes the tower's attack mode.")
  local desc0,desc1,note0,note1
  if id=="dark_elf" then
    local data=require("mods.KR5Towers.core.localization").data(locale)
    local key="TOWER_DARK_ELF_CHANGE_MODE_"
    a,b=data[key.."FOREMOST_NAME"] or a,data[key.."MAXHP_NAME"] or b
    desc0,desc1=data[key.."FOREMOST_DESCRIPTION"],data[key.."MAXHP_DESCRIPTION"]
    note0,note1=data[key.."FOREMOST_NOTE"],data[key.."MAXHP_NOTE"]
  end
  return {
    action="tw_change_mode",place=13,disableable=true,
    image="quickmenu_action_icons_0010",image_modes={"quickmenu_action_icons_0010","quickmenu_action_icons_0011"},
    check="quickmenu_action_icons_0003",halo="quickmenu_action_icons_0001_hover",
    tt_title_mode0=a,tt_title_mode1=b,tt_desc_mode0=desc0 or desc,tt_desc_mode1=desc1 or desc,
    tt_phrase_mode0=note0 or "",tt_phrase_mode1=note1 or ""
  }
end
return M