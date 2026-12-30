-- KR5 projectile artwork and attack timing, in 30 Hz frames.
local M={}
local specs={
  royal_archers={windup=8, image="royal_archer_tower_lvl1_arrow_0001", origin={0,45}},
  arcane_wizard={windup=15, prefix="arcane_wizard_tower_lvl4_ray", anim="idle", beam=152.5, hit=2, life=24,
    origins={{0,80},{0,88},{0,90},{0,98}}},
  tricannon={windup=39, image="tricannon_tower_lvl%d_bomb", origins={{0,45},{0,59},{0,59},{0,59}}},
  ballista={windup=8, prefix="ballista_tower_arrow", anim="idle", origins={{13,35},{16,43},{16,47},{16,47}}},
  arborean_emissary={windup=20, prefix="arborean_emissary_projectile", anim="flying", origin={0,23}},
  flamespitter={windup=10, prefix="dwarven_flamespitter_tower_burn", anim="idle", ground=15, life=15, origin={0,20}},
  barrel={windup=8, prefix="barrel_tower_projectile", anim="idle", origins={{-3,55},{-3,65},{-3,65},{-3,65}}},
  dark_elf={windup=13, prefix="shot", anim="run", origins={{18,80},{18,88},{18,93},{18,93}}},
  elven_stargazers={windup=15, prefix="elven_stargazers_tower_ray", anim="idle", beam=169, hit=2, life=5, origin={3,65}},
  hermit_toad={windup=18, prefix="hermit_toad_tower_projectile2", anim="run",
    origins={{30,30},{25,56},{33,60},{33,60}}},
  sparking_geode={windup=10, prefix="sparking_geode_ray", anim="run", beam=174, hit=2, life=16, origin={0,60}},
  necromancer={windup=10, prefix="necromancer_tower_skull_projectile", anim="idle",
    origins={{-15,75},{-15,85},{-15,85},{-15,85}}},
  dragons={windup=12, prefix="dlc_dragons_tower_drake_proyectile", anim="flying", origin={0,53}},
}
function M.spec(id) return specs[id] end
function M.origin(id,level,flip)
  local p=specs[id]
  local o=p and ((p.origins and p.origins[level]) or p.origin) or {0,28}
  return {x=flip and -o[1] or o[1],y=o[2]}
end
function M.configure(db,shot,id,level)
  local p=assert(specs[id],"Missing KR5 projectile art: "..id)
  shot.kr5_combat_art=p
  p.rotate=({royal_archers=true,ballista=true,dark_elf=true,hermit_toad=true,dragons=true})[id] or false
  shot.render.sprites={}
  local s=db:clone_c("sprite")
  if p.prefix then
    s.prefix,s.name,s.animated,s.loop="kr5_"..p.prefix,p.anim,true,true
    if id=="dragons" and level==4 then s.prefix="kr5_dlc_dragons_tower_drake_lvl4_proyectile" end
  elseif p.image then
    s.name=p.image:find("%d",1,true) and string.format(p.image,level) or p.image
    if id=="royal_archers" and level==4 then s.name="royal_archer_tower_lvl4_arrow_0001" end
    s.animated=false
  end
  if p.beam then s.anchor={x=0.5,y=0.5}; s.scale={x=1,y=1} end
  s.z=Z_BULLETS
  shot.render.sprites[1]=s
end
-- Return the duration of the selected animation, including its recovery frames.
function M.duration(sprite,name)
  local A=package.loaded["klove.animation_db"]
  local a=A and A.db and sprite.prefix and A.db[sprite.prefix.."_"..name]
  if not a or not a.frames then return 0 end
  return #a.frames/(sprite.fps or A.fps or 30)
end
return M
