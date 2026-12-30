local M = {}
local actions = {
  idle={"idle","idle_floor","idle_1_front"},
  walk={"walk","running","run","idle"},
  attack={"attack","attack01","attack_floor","attack_1_front","attack_2"},
  attack2={"attack2","attack02","attack_2","attack","attack01"},
  death={"death","death_floor","out","idle"},
  idle2={"idle2","idle","idle_floor"},
  idleback={"idle_back","idle_floor_back","idle_air_back","idle"},
  attackback={"attack_back","attack_floor_back","attack"},
  run={"running","walk"},
  spawn={"landing","spawn","spawn_end","idle"},
  hit={"hit","idle"},
  evade={"evade","idle"}, skill={"skill"}
}
local function base(id,level)
  if id=="dark_elf" then return "harrasser" end
  if id=="captain" then return level==4 and "paladin_soldiers_lvl4_captain_soldier" end
  if id=="paladin_covenant" then
    return level==4 and "paladin_soldier_lvl4" or "paladin_soldiers_lvl" .. level
  elseif id=="demon_pit_big_guy" then return "demon_pit_tower_demon_big_guy"
  elseif id=="demon_pit" then return "demon_pit_tower_demon_minion"
  elseif id=="rocket_gunners" then return "rocket_gunners_tower_lvl" .. level .. "_gunner"
  elseif id=="dwarf" then return "tower_dwarf_dwarf_lvl" .. level
  elseif id=="ghost" then return "ghost_tower_lvl" .. level .. "_unit"
  elseif id=="pandas_blue" or id=="pandas_red" or id=="pandas_green" then
    return "tower_" .. id:gsub("_", "_panda_") .. "_lvl" .. level
  elseif id=="pandas" then return "tower_pandas_panda_green_lvl" .. level
  elseif id=="barrel" then return "barrel_tower_berserker_unit"
  elseif id=="necromancer" then return "necromancer_tower_skeleton_warrior"
  elseif id=="necromancer_golem" then return "necromancer_tower_bone_golem"
  end
end
function M.aliases(id, loaded, add)
  local units={id}
  if id=="demon_pit" then units[2]="demon_pit_big_guy" end
  if id=="paladin_covenant" then units[2]="captain" end
  if id=="necromancer" then units[2]="necromancer_golem" end
  if id=="pandas" then
    units[#units+1],units[#units+2],units[#units+3]="pandas_blue","pandas_red","pandas_green"
  end
  for _,unit in ipairs(units) do
  for level=1,4 do
    local prefix=base(unit,level)
    if prefix then
      for action, alternatives in pairs(actions) do
        for _, candidate in ipairs(alternatives) do
          local original=loaded["kr5_" .. prefix .. "_" .. candidate]
          if original then
            local copy={}
            for k,v in pairs(original) do copy[k]=v end
            add("soldier_" .. unit .. "_lvl" .. level .. "_" .. action, copy)
            break
          end
        end
      end
    end
  end
  end
  if id=="paladin_covenant" then
    for _,clip in ipairs({"raise","armor"}) do
      local original=loaded["kr5_paladin_soldiers_lvl4_captain_soldier_"..clip]
      if original then
        local copy={}
        for k,v in pairs(original) do copy[k]=v end
        add("soldier_captain_lvl4_"..clip,copy)
      end
    end
  end
  if id=="dwarf" then
    for level=1,4 do
      local clips={melee="attack_2",attack_front="attack_1_front",attack_up="attack_1_up",
        attack_down="attack_1_down",death="death",jump_in="jump_in",jump_out="jump_out"}
      if level==4 then clips.skill="skill" end
      for alias,clip in pairs(clips) do
        local original=loaded["kr5_"..base(id,level).."_"..clip]
        if not original and (clip=="jump_in" or clip=="jump_out") then
          original=loaded["kr5_tower_dwarf_dwarf_lvl2_"..clip]
        end
        if original then
          local copy={}
          for k,v in pairs(original) do copy[k]=v end
          add("soldier_dwarf_lvl"..level.."_"..alias,copy)
        end
      end
    end
  end
  if id=="rocket_gunners" then
    local actions_by_mode={
      air={idle="idle_air",walk="idle_air",attack="attack_air",death="death_air",run="idle_air"},
      ground={idle="idle_floor",walk="walk",attack="attack_floor",death="death_floor",run="walk"}
    }
    for level=1,4 do
      local prefix=base(id,level)
      for mode,actions2 in pairs(actions_by_mode) do
        for action,candidate in pairs(actions2) do
          local original=loaded["kr5_" .. prefix .. "_" .. candidate]
          if original then
            local copy={}
            for k,v in pairs(original) do copy[k]=v end
            add("soldier_rocket_gunners_" .. mode .. "_lvl" .. level .. "_" .. action,copy)
          end
        end
      end
    end
  end
end
function M.sprite(db,id,level)
  if not base(id,level) then return nil end
  local s=db:clone_c("sprite")
  s.prefix,s.name,s.animated="kr5_soldier_" .. id .. "_lvl" .. level,"idle",true
  s.offset={x=0,y=0}
  return s
end
return M

