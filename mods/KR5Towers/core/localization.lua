-- Read the tower strings extracted from the player's KR5 installation.
local M = {}
local languages = {
  en="en", pt="pt", es="es", fr="fr", de="de", ru="ru",
  ja="ja", ko="ko", kr="ko", ["zh-hans"]="zh-Hans", ["zh-hant"]="zh-Hant",
  ["zh-cn"]="zh-Hans", ["zh-tw"]="zh-Hant", ["zh-hk"]="zh-Hant"
}
local function language(locale)
  local key=(locale or "en"):lower():gsub("_","-")
  return languages[key] or languages[key:match("^([a-z]+)")] or "en"
end
M.language=language
function M.data(locale)
  local lang=language(locale)
  local ok,data=pcall(require,"mods.KR5Towers.locales." .. lang)
  if ok and type(data)=="table" then return data end
  if lang~="en" then
    ok,data=pcall(require,"mods.KR5Towers.locales.en")
    if ok and type(data)=="table" then return data end
  end
  return {}
end
function M.key(id)
  return id=="elven_stargazers" and "TOWER_STARGAZER" or "TOWER_" .. id:upper()
end
function M.title(id,locale,fallback)
  local data,key=M.data(locale),M.key(id)
  local name=data[key .. "_NAME"] or data[key .. "_1_NAME"]
  if name then
    name=name:match("^%s*(.-)%s*$"):gsub("%s+[IVX]+$","")
    return name .. " (KR5)"
  end
  return fallback
end
return M