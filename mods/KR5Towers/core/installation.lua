local M = {}
M.ids = {
  "sand","ray","royal_archers","paladin_covenant","arcane_wizard","tricannon","ballista",
  "arborean_emissary","demon_pit","flamespitter","rocket_gunners","barrel","dark_elf","dwarf",
  "elven_stargazers","hermit_toad","sparking_geode","necromancer","ghost","pandas","dragons"
}
function M.can_check()
  local fs=love and love.filesystem
  return fs and (fs.getInfo or fs.isFile)
end
local function exists(file)
  local fs=love and love.filesystem
  if not fs then return false end
  if fs.getInfo then return not not fs.getInfo(file,"file") end
  return fs.isFile and fs.isFile(file) or false
end
function M.available(id)
  local dir="mods/KR5Towers/towers/" .. id .. "/"
  local files={
    "animations.lua","events.lua",
    "images/sd/go_towers_" .. id .. ".lua","images/sd/go_towers_" .. id .. "-1.png",
    "images/sd/kr5_" .. id .. "_ui.lua","images/sd/kr5_" .. id .. "_ui-1.png"
  }
  for _,file in ipairs(files) do if not exists(dir .. file) then return false end end
  return true
end
function M.warn()
  if not M.can_check() then return end
  local missing={}
  for _,id in ipairs(M.ids) do if not M.available(id) then missing[#missing+1]=id end end
  if #missing==0 and exists("mods/KR5Towers/locales/en.lua") then return end
  local message="KR5Towers resources are missing. Run KR5_Asset_extractor/KR5Extractor.exe, select your Kingdom Rush Alliance.exe, choose the Kingdom Loader folder, and extract resources. Restart the game afterwards."
  if #missing>0 then message=message .. "\nMissing towers: " .. table.concat(missing,", ") end
  print(message)
  if love and love.window and love.window.showMessageBox then
    pcall(love.window.showMessageBox,"KR5Towers",message,"warning",true)
  end
end
return M