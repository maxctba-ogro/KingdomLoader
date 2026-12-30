local M = {}
-- Reuse only the KR6 upgrade targets associated with each base template.
function M.register(upgrades, ids, profiles)
  for _, upgrade in pairs(upgrades.list or {}) do
    for _, patch in ipairs(upgrade.id~="ulti" and upgrade.patches or {}) do
      local list=patch.templates
      if type(list)=="table" then
        local seen,extra={},{}
        for _,name in ipairs(list) do
          seen[name]=true
          local base,level=name:match("^tower_(%a+)_lvl([1-4])$")
          local shot=name:match("^bullet_tower_archers_lvl([1-4])$") or name:match("^bolt_tower_wizard_lvl([1-4])$")
          local soldier=name:match("^soldier_knights_lvl([1-4])$")
          for _,id in ipairs(ids) do
            local kind=profiles[id].kind
            local native=kind=="barrack" and id~="demon_pit" and "knights" or (kind=="mage" or kind=="support") and "wizard" or "archers"
            if base==native then extra[#extra+1]="tower_"..id.."_kr5_lvl"..level end
            if shot and id~="demon_pit" and native~="knights" and
              ((native=="archers" and name:find("archers",1,true)) or (native=="wizard" and name:find("wizard",1,true))) then
              extra[#extra+1]="bullet_tower_"..id.."_kr5_lvl"..shot
            end
            if soldier and (native=="knights" or id=="demon_pit") then extra[#extra+1]="soldier_"..id.."_kr5_lvl"..soldier end
          end
        end
        for _,name in ipairs(extra) do if not seen[name] then list[#list+1]=name; seen[name]=true end end
      end
    end
  end
end
return M
