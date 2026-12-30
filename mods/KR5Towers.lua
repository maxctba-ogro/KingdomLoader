local mod=require("mods.KR5Towers.core.registry").new({"sand","ray"},require("mods.KR5Towers.core.more"))
local initialize=mod.init
function mod:init(...)
  require("mods.KR5Towers.core.installation").warn()
  return initialize(self,...)
end
return mod