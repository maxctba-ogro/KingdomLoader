local M = {}
local installed = false
local titles = {
  royal_archers="Royal Archers", paladin_covenant="Paladin Covenant", arcane_wizard="Arcane Wizard",
  tricannon="Tricannon", ballista="Ballista Outpost", arborean_emissary="Arborean Emissary",
  demon_pit="Demon Pit", flamespitter="Dwarven Flamespitter", rocket_gunners="Rocket Gunners",
  barrel="Battle Brewmasters", dark_elf="Twilight Longbows", dwarf="Cannoneer Squad",
  elven_stargazers="Elven Stargazer", hermit_toad="Bog Hermit", sparking_geode="Surge Colossus",
  necromancer="Necromancer", ghost="Grim Wraiths", pandas="Bamboo Masters", dragons="Dragon Hatchery"
}
local function words(s)
  s = s:gsub("^skill_", ""):gsub("_", " ")
  return (s:gsub("(%a)([%w']*)", function(a,b) return a:upper() .. b end))
end
local function prefix(id) return "TOWER_" .. id:upper() .. "_KR5" end
local function original(id,locale)
  return require("mods.KR5Towers.core.localization").data(locale)
end
local function title(id,locale)
  return require("mods.KR5Towers.core.localization").title(id,locale,(titles[id] or words(id)) .. " (KR5)")
end
-- Values from nested KR5 effects that are not stored in the skill profile.
local text_values = {
  flamespitter={skill_bomb={duration=5}},
  dwarf={incendiary_ammo={duration=2,s_damage={24,64,112}}},
  tricannon={overheat={s_damage={12,20,28}}},
  barrel={skill_barrel={s_damage=4}}
}
local function text_value(id,skill,profile,path,rank,effects)
  local field=path:match("%.([%w_]+)%[%d+%]$") or path:match("%.([%w_]+)$")
  local index=tonumber(path:match("%[(%d+)%]")) or rank
  if not field then return nil end
  local overrides=text_values[id] and text_values[id][skill.name]
  local value=overrides and overrides[field]
  if type(value)=="table" then value=value[index] end
  if value~=nil then return value end
  if id=="pandas" and skill.name=="hat" and (field=="min" or field=="max") then
    return effects.value(skill.stats,{"damage_"..field},index,nil)
  end
  if id=="paladin_covenant" and skill.name=="lead" and field=="s_aura_damage_buff_factor" then
    return skill.stats.veteran_s_aura_damage_buff_factor
  end
  return effects.value(skill.stats,{field},index,nil) or effects.value(profile.soldier,{field},index,nil)
end
local function strings(messages, ids, profiles, locale)
  local effects = require("mods.KR5Towers.core.more_skills")
  for _, id in ipairs(ids) do
    require("mods.KR5Towers.core.room").strings(messages,id,locale)
    local p = prefix(id)
    local data=original(id,locale)
    local source=require("mods.KR5Towers.core.localization").key(id)
    local desc=data[source .. "_DESC"] or data[source .. "_1_DESCRIPTION"] or effects.tower_description(profiles[id].kind)
    if desc:find("%$",1,true) then desc=effects.tower_description(profiles[id].kind) end
    messages[p .. "_NAME"], messages[p .. "_DESC"] = title(id,locale), desc
    for level=1,4 do
      local key=p .. "_" .. level
      messages[key .. "_NAME"] = title(id,locale) .. " " .. level
      messages[key .. "_DESCRIPTION"], messages[key .. "_DESC"] = desc, desc
    end
    for i, skill in ipairs(profiles[id].skills) do
      local key=p .. "_4_SKILL_" .. i
      local action=skill.name:upper()
      if id=="demon_pit" and skill.name=="big_guy" then action="BIG_DEMON" end
      if id=="pandas" and skill.name=="teleport" then action="FIERY" end
      if id=="elven_stargazers" then action=skill.name=="teleport" and "EVENT_HORIZON" or "RISING_STAR" end
      if id=="sparking_geode" and skill.name=="crystalize" then action="CRISTALIZE" end
      if id=="hermit_toad" and skill.name=="jump" then action="SKILL_JUMP" end
      local stem=source .. "_4_" .. action
      if not data[stem .. "_1_NAME"] and not data[stem .. "_NAME"] then
        action=action:gsub("^SKILL_", ""):gsub("CRYSTALIZE","CRISTALIZE")
        stem=source .. "_4_" .. action
      end
      local name=data[stem .. "_1_NAME"] or data[stem .. "_NAME"]
      messages[key .. "_NAME"]=name or words(skill.name)
      local ranks=type(skill.stats.price)=="table" and #skill.stats.price or 1
      for rank=1,ranks do
        local description=data[stem .. "_" .. rank .. "_DESCRIPTION"] or data[stem .. "_DESCRIPTION"]
        if description then
          local unresolved=false
          description=description:gsub("%%%$([^%%]+)%%%$(%%?)",function(path,percent)
            local n=text_value(id,skill,profiles[id],path,rank,effects)
            if not n then unresolved=true; return "" end
            if percent=="%" and (path:find("factor",1,true) or path:find("mult",1,true)) then n=n*100 end
            return tostring(n)..percent
          end)
          if unresolved then description=nil end
          if description and description:find("%$",1,true) then description=nil end
        end
        messages[key .. "_DESCRIPTION_" .. rank]=description or effects.description(skill.name,locale)
      end
      messages[key .. "_DESCRIPTION"]=messages[key .. "_DESCRIPTION_1"]
    end
  end
end
-- Refresh cached tooltips whenever the game changes language.
local function refresh_menu(data,ids,profiles,locale)
  if type(data)~="table" then return end
  local messages=require("i18n").msgs[locale] or {}
  for _,id in ipairs(ids) do
    local tag=id.."_kr5"
    local p=prefix(id)
    for _,button in ipairs((data.holder and data.holder[1]) or {}) do
      if button.type==tag then
        button.tt_title=title(id,locale)
        button.tt_desc=messages[p.."_DESC"] or ""
      end
    end
    for level,buttons in ipairs(data[tag] or {}) do
      for _,button in ipairs(buttons) do
        if button.action=="tw_upgrade" then
          button.tt_title=title(id,locale).." "..(level+1)
          button.tt_desc=messages[p.."_DESC"] or ""
        elseif button.action=="upgrade_power" then
          for n,skill in ipairs(profiles[id].skills) do
            if button.action_arg==skill.name then
              local key=p.."_4_SKILL_"..n
              local ranks=type(skill.stats.price)=="table" and #skill.stats.price or 1
              button.tt_list={}
              for rank=1,ranks do
                button.tt_list[rank]={tt_title=messages[key.."_NAME"] or words(skill.name),
                  tt_desc=messages[key.."_DESCRIPTION_"..rank] or messages[key.."_DESCRIPTION"] or ""}
              end
            end
          end
        end
      end
    end
  end
end
local function menu(data, ids, profiles)
  local holders=data.holder[1]
  local build
  for _, item in ipairs(holders) do if item.type == "archers" then build=item break end end
  assert(build, "KR6 archers menu missing")
  local messages = require("i18n").msgs[require("i18n").current_locale] or {}
  for _, id in ipairs(ids) do
    local tag=id .. "_kr5"
    if not data[tag] then
      local button=table.deepclone(build)
      button.type, button.action_arg = tag, "tower_build_" .. tag
      button.image, button.preview = "kr5_" .. id .. "_build", tag
      button.tt_title, button.tt_desc = title(id,require("i18n").current_locale), messages[prefix(id) .. "_DESC"] or ""
      holders[#holders+1]=button
      local levels=table.deepclone(data.archers)
      local powers=profiles[id].skills
      for level, buttons in ipairs(levels) do
        local kept, prototype, added = {}, nil, 0
        for _, item in ipairs(buttons) do
          if item.action == "tw_upgrade" then
            item.action_arg = "tower_" .. tag .. "_lvl" .. (level+1)
            item.tt_title, item.tt_desc = title(id,require("i18n").current_locale) .. " " .. (level+1), messages[prefix(id) .. "_DESC"] or ""
          elseif item.action == "upgrade_power" then
            prototype=prototype or table.deepclone(item)
            local skill=powers[added+1]
            if skill then
              added=added+1
              item.action_arg, item.shared_places, item.sounds, item.tt_phrase = skill.name, nil, nil, ""
              item.place, item.image = (profiles[id].kind=="barrack" and added>=3 and 17 or 5+added), "kr5_" .. id .. "_skill_" .. skill.name
              local key=prefix(id) .. "_4_SKILL_" .. added
              local ranks=skill.stats.price
              local count=type(ranks) == "table" and #ranks or 3
              item.tt_list={}
              for rank=1,count do
                item.tt_list[rank]={tt_title=messages[key .. "_NAME"] or words(skill.name),
                  tt_desc=messages[key .. "_DESCRIPTION_" .. rank] or messages[key .. "_DESCRIPTION"] or ""}
              end
            else item=nil end
          end
          if item then kept[#kept+1]=item end
        end
        if prototype then
          for n=added+1,#powers do
            local item=table.deepclone(prototype)
            local skill=powers[n]
            local key=prefix(id) .. "_4_SKILL_" .. n
            item.action_arg, item.shared_places, item.sounds, item.tt_phrase = skill.name, nil, nil, ""
            item.place, item.image = (profiles[id].kind=="barrack" and n>=3 and 17 or 5+n), "kr5_" .. id .. "_skill_" .. skill.name
            item.tt_list={}
            local ranks=skill.stats.price
            for rank=1,(type(ranks)=="table" and #ranks or 3) do
              item.tt_list[rank]={tt_title=messages[key .. "_NAME"] or words(skill.name),
                tt_desc=messages[key .. "_DESCRIPTION_" .. rank] or messages[key .. "_DESCRIPTION"] or ""}
            end
            kept[#kept+1]=item
          end
        end
        if ((profiles[id].kind=="barrack" and id~="demon_pit") or ((id=="barrel" or id=="dark_elf") and level==4)) and data.knights and data.knights[level] then
          for _,button in ipairs(data.knights[level]) do
            if button.action=="tw_rally" then
              kept[#kept+1]=table.deepclone(button)
              break
            end
          end
        end
        local mode=require("mods.KR5Towers.core.more_modes").menu(id,require("i18n").current_locale)
        if mode then kept[#kept+1]=mode end
        levels[level]=kept
      end
      data[tag]=levels
    end
  end
  refresh_menu(data,ids,profiles,require("i18n").current_locale)
  return data
end
function M.install(ids, profiles)
  if installed or #ids == 0 then return end
  local name="data.tower_menus_data"
  local previous=package.preload[name]
  if not previous then
    for _, search in ipairs(package.searchers or package.loaders) do
      local loader, path=search(name)
      if type(loader)=="function" then
        previous=function() return loader(name, path) end
        break
      end
    end
  end
  assert(previous, "KR6 tower menu unavailable")
  package.preload[name]=function(...) return menu(previous(...), ids, profiles) end
  if package.loaded[name] then menu(package.loaded[name], ids, profiles) end
  local map=require("data.map_data")
  local i18n=require("i18n")
  for locale, messages in pairs(i18n.msgs) do strings(messages, ids, profiles, locale) end
  refresh_menu(package.loaded[name],ids,profiles,i18n.current_locale)
  local load_locale=i18n.load_locale
  function i18n.load_locale(locale)
    local result=load_locale(locale)
    if i18n.msgs[locale] then
      strings(i18n.msgs[locale], ids, profiles, locale)
      refresh_menu(package.loaded["data.tower_menus_data"],ids,profiles,locale)
    end
    return result
  end
  local function add(order, data, id)
    if not order or not data then return end
    local tag=id .. "_kr5"
    data[tag]=data[tag] or {icon_idx=data.archers.icon_idx}
    for _, name in ipairs(order) do if name==tag then return end end
    order[#order+1]=tag
  end
  for _, id in ipairs(ids) do
    for _, mode in ipairs({"free","iap"}) do add(map["tower_order_" .. mode], map["tower_data_" .. mode], id) end
    local screen=package.loaded.screen_map
    if type(screen)=="table" and not require("features").demo then add(screen.tower_order, screen.tower_data, id) end
    local tag=id .. "_kr5"
    local key="tower_" .. tag
    local upgrades=table.deepclone(map.data_upgrades.tower_archers)
    for name, slot in pairs(map.tower_info_panel_upgrade_show) do
      upgrades[name].enc_icon=slot
      local n=({skill_a=1,skill_b=2,skill_c=3,ulti=4})[name] or 4
      local skill=profiles[id].skills[n]
      if skill then
        local p=prefix(id) .. "_4_SKILL_" .. n
        upgrades[name].title_key,upgrades[name].description_key=p .. "_NAME",p .. "_DESCRIPTION"
        upgrades[name].img="kr5_" .. id .. "_room_" .. skill.name
      else
        -- Omit unused upgrades so the encyclopedia also hides their slots.
        -- Filled with localized read-only entries below.
      end
    end
    upgrades.origin.img="icon_room_tower_" .. tag
    require("mods.KR5Towers.core.room").decorate(upgrades,map.tower_info_panel_upgrade_show,prefix(id).."_4","icon_room_tower_"..tag,#profiles[id].skills)
    map.data_upgrades[key]=upgrades
    local order=require("game_settings").tower_order
    local empty, present
    for i, item in ipairs(order) do
      if item.name==key then present=true end
      if not empty and item.empty then empty=i end
    end
    if not present then order[empty or #order+1]={name=key,always_shown=true} end
    for _, slot in ipairs({require("data.slot_template"), DEBUG and require("data.slot_template_debug") or false}) do
      if slot then
        slot.towers.status[tag]=slot.towers.status[tag] or {xp=0}
        if slot.upgrades_trees then slot.upgrades_trees[key]=slot.upgrades_trees[key] or {} end
      end
    end
  end
  require("mods.KR5Towers.core.more_interface").install(require("klove.image_db"), ids, profiles)
  local director=require("director")
  local redirect={}
  for _, id in ipairs(ids) do
    local kind=profiles[id].kind
    local base=kind=="barrack" and "knights" or (kind=="mage" or kind=="support") and "wizard" or "archers"
    redirect["go_towers_" .. id .. "_kr5"]="go_towers_" .. base
    redirect["tower_" .. id .. "_kr5"]="tower_" .. base
  end
  for _, method in ipairs({"load_texture_groups","unload_texture_groups","load_sound_groups"}) do
    local previous_method=director[method]
    director[method]=function(self, groups, ...)
      local mapped
      for i, group in ipairs(groups or {}) do
        if redirect[group] then mapped=mapped or table.deepclone(groups); mapped[i]=redirect[group] end
      end
      return previous_method(self, mapped or groups, ...)
    end
  end
  installed=true
end
return M
