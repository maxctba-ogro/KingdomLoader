local M = {}
function M.install(images, ids, profiles)
  local references = {}
  local function ref(name, native, id, target)
    references[name] = {native=native, id=id, target=target or name}
  end
  for n, id in ipairs(ids) do
    local tag = id .. "_kr5"
    ref("tower_portraits_big_" .. tag, "tower_portraits_big_archers", id)
    ref("tower_portraits_small_" .. tag, "tower_portraits_small_archers", id)
    ref("icon_room_tower_" .. tag, "icon_room_tower_archers", id, "tower_portraits_small_" .. tag)
    ref("icon_room_" .. tag, "icon_room_archers", id)
    for n=1,2 do
      ref("kr5_" .. id .. "_passive_" .. n, "tower_archers_special_icon_03", id, "tower_portraits_small_" .. tag)
    end
    ref("kr5_" .. id .. "_info", "gui_bottom_info_image_towers_0003", id, "tower_portraits_big_" .. tag)
    for _, suffix in ipairs({"", "_disabled", "_turn_off", "_disabled_turn_off"}) do
      ref("kr5_" .. id .. "_build" .. suffix, "quickmenu_main_icon_archers" .. suffix, id)
      for _, skill in ipairs(profiles[id].skills) do
        ref("kr5_" .. id .. "_room_" .. skill.name, "tower_archers_special_icon_03", id)
        ref("kr5_" .. id .. "_skill_" .. skill.name .. suffix, "quickmenu_special_icons_archers_0001" .. suffix, id)
      end
    end

    for level=1,4 do
      local number = 9600 + (n-1)*10 + level
      ref(string.format("encyclopedia_towers_thumb_%04d", number), string.format("encyclopedia_towers_thumb_%04d", level),
          id, "tower_portraits_small_" .. tag)
      ref(string.format("polaroids_towers_%04d", number), string.format("polaroids_towers_%04d", level),
          id, "tower_portraits_big_" .. tag)
      local skill = profiles[id].skills[level]
      ref(string.format("room_encyclopedia_image_skill_%s_kr5_%04d", id, level),
          string.format("room_encyclopedia_image_skill_archers_%04d", level), id,
          skill and ("kr5_" .. id .. "_room_" .. skill.name) or ("kr5_" .. id .. "_passive_" .. (level-#profiles[id].skills)))
    end
  end
  local original = images.s
  function images:s(name, ...)
    local r = references[name]
    if not r then return original(self, name, ...) end
    local atlas = "kr5_" .. r.id .. "_ui"
    local fs = love and love.filesystem
    local formats = love and love.graphics and (love.graphics.getCompressedImageFormats or love.graphics.getImageFormats)
    local supported = formats and formats() or {}
    local portrait="tower_portraits_big_" .. r.id .. "_kr5"
    if not self.db_atlas[r.target] and not self.db_atlas[portrait] and fs and self.load_atlas then
      local function load(folder, height)
        local dir = "mods/KR5Towers/towers/" .. r.id .. "/images/" .. folder
        local check = fs.getInfo or fs.isFile
        if check and not check(dir .. "/" .. atlas .. ".lua") then return end
        self:load_atlas((REF_H or 768)/height, dir, atlas)
      end
      if supported.DXT5 or supported.dxt5 or supported.BC3 then pcall(load, "hd", 1536) end
      if not self.db_atlas[r.target] and not self.db_atlas[portrait] then pcall(load, "sd", 768) end
    end
    local passive=name:match("_passive_%d+$") or r.target:match("_passive_%d+$")
    local frame=self.db_atlas[r.target] or (passive and self.db_atlas["tower_portraits_small_" .. r.id .. "_kr5"])
    -- KR5 supplies disabled skill icons, but not every skill has a turn-off state.
    if not frame then
      local base=r.target:match("^(kr5_.*_skill_.*)_disabled_turn_off$")
      if base then frame=self.db_atlas[base .. "_disabled"] or self.db_atlas[base] end
      base=not frame and r.target:match("^(kr5_.*_skill_.*)_turn_off$")
      if base then frame=self.db_atlas[base] end
      base=not frame and r.target:match("^(kr5_.*_skill_.*)_disabled$")
      if base then frame=self.db_atlas[base] end
    end
    local target=self.db_atlas[r.native]
    if not frame then return original(self, r.native, ...) end
    if passive then
      return require("mods.KR5Towers.core.room").center_passive(frame,target)
    end
    if not target or not target.size or not frame.trim then return frame end
    local w,h = frame.size[1], frame.size[2]
    local factor = math.min(target.size[1]/w, target.size[2]/h)
    local dx,dy = (target.size[1]/factor-w)/2, (target.size[2]/factor-h)/2
    local out = {}
    for k,v in pairs(frame) do out[k]=v end
    out.size, out.trim = {w+2*dx,h+2*dy}, {frame.trim[1]+dx,frame.trim[2]+dy,frame.trim[3]+dx,frame.trim[4]+dy}
    out.ref_scale = (target.ref_scale or 1)*factor
    return out
  end
end
return M
