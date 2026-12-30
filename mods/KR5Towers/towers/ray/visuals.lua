-- All offsets use the 768p game coordinate system.
local M={}
local U=require("utils")
local V=require("klua.vector")
local prefix="channeler_tower_"
local function sprite(db,key,y,animation,hidden)
	local s=db:clone_c("sprite")
	s.offset={x=0,y=y}
	s.hidden=hidden or false
	s.animated=animation~=nil
	if animation then
		s.prefix,s.name,s.loop=prefix..key,animation,true
	else s.name=prefix..key end
	return s
end

function M.install(db)
	local build=db.entities.tower_build_ray_kr5
	build.render.sprites[2]=sprite(db,"build",13)
	for _,holder in pairs(db.entities) do
		local ids=holder.tower_holder and holder.tower_holder.preview_ids
		if ids and ids.ray_kr5 then
			local s=sprite(db,"preview",13,nil,true)
			holder.render.sprites[ids.ray_kr5]=s
		end
	end
	for n=1,4 do
		local t=db.entities["tower_ray_kr5_lvl"..n]
		local level="lvl"..n.."_"
		local h=({83,92,95,102})[n]
		local list={t.render.sprites[1]}
		local art={height=h,crystals={},lights={},beams={}}
		local function add(key,y,anim,hide,z)
			local s=sprite(db,key,y,anim,hide)
			if z then s.z=z end
			list[#list+1]=s
			return #list
		end
		add("towers_decal",13,nil,false,Z_DECALS)
		if n==4 then
			add(level.."tower_shadow",13)
			add(level.."rock_d",13)
			add(level.."rock_e",13)
			add(level.."rock_core",13)
			for i=1,3 do art.lights[i]=add(level.."rock_"..string.char(96+i),13,"idle") end
			art.flash=add(level.."tower_attack_fx",13,"idle",true)
			art.shocks={}
			for i=1,4 do art.shocks[i]=add(level.."idle_shock_fx_"..string.char(96+i),13,"idle",true) end
		else
			add(level.."tower",13)
			art.lights[1]=add(level.."rune_glow",13,"idle",true)
		end
		for i=1,({0,5,6,12})[n] do add(level.."stone_"..string.char(96+i),13) end
		t.render.sid_shooter=add(level.."mage",13,"idle")
		for i=1,(n==4 and 8 or 6) do
			local key=(n==4 and "lvl4_" or "lvl1_2_3_").."crystal_"..string.char(96+i)
			art.crystals[i]=add(key,n==4 and 20 or h-15,"idle")
		end
		art.full=add("crystal_full",h,"idle",true)
		art.union=add("crystal_union_fx",h,"run",true)
		art.hex=add("mutation_tower_fx",h,"idle",true,Z_BULLETS)
		art.orb=add("mutation_projectile_particle",h,"idle",true,Z_BULLETS)
		art.start=add("ray_start",h,"loop",true,Z_BULLETS)
		for i=1,4 do
			local line=add("ray",h,"loop",true,Z_BULLETS)
			list[line].scale={x=1,y=1}
			art.beams[i]={line,add("ray_end",h,"loop",true,Z_BULLETS)}
		end
		t.render.sprites,t.ray_art=list,art
	end
	-- Use the engine polymorph operation to transfer the path, bounty and
	-- lives cost while discarding the enemy's original attacks.
	if db.entities.enemy and db.entities.mod_polymorph and not db.entities.mod_ray_kr5_ground then
		for _,kind in ipairs({"ground","flying"}) do
			local air=kind=="flying"
			local name="enemy_ray_kr5_"..kind
			local e=db:register_t(name,"enemy")
			e.vis.bans=bit.bor(F_BLOCK,F_SKELETON,F_EAT,F_POLYMORPH)
			e.vis.flags=air and bit.bor(F_ENEMY,F_FLYING) or F_ENEMY
			e.ray_sheep,e.ray_original_art=true,true
			e.info.i18n_key="ENEMY_SHEEP"
			e.info.portrait=air and "gui_bottom_info_image_soldiers_0029" or "gui_bottom_info_image_soldiers_0028"
			e.health.armor,e.health.magic_armor=0,0
			e.motion.max_speed=28
			e.ui.can_click=true
			local height=air and 40 or 0
			e.ui.click_rect.pos.y=height-5
			e.health_bar.offset={x=0,y=height+28}
			e.unit.hit_offset,e.unit.mod_offset={x=0,y=height+12},{x=0,y=height+12}
			e.unit.can_explode=false
			e.unit.hide_after_death=true
			local s=sprite(db,air and "sheep_flying" or "sheep",height,"idle")
			s.angles={walk={"walk","walk_up","walk_down"}}
			e.render.sprites={s}
			if air then
				e.flight_height=height
				e.render.sprites[2]=sprite(db,"sheep_flying_shadow",0,nil,false,Z_DECALS)
			end
			e.clicks_to_destroy=5
			e.main_script.update=require("mods.KR5Towers.towers.ray.scripts").walk
			local mod=db:register_t("mod_ray_kr5_"..kind,"mod_polymorph")
			local p=mod.polymorph
			p.custom_entity_names.default=name
			p.transfer_lives_cost_factor,p.transfer_health_factor,p.transfer_gold_factor=1,0.5,1
			p.hit_fx_sizes={[0]="fx_ray_kr5_hex","fx_ray_kr5_hex","fx_ray_kr5_hex","fx_ray_kr5_hex_big","fx_ray_kr5_hex_big"}
			mod.modifier.use_mod_offset=true
		end
		for _,suffix in ipairs({"","_big"}) do
			local fx=db:register_t("fx_ray_kr5_hex"..suffix,"fx")
			fx.render.sprites[1].name="channeler_tower_mutation_fx"..suffix.."_idle"
		end
	end
	local watch=db.entities.controller_ray_kr5_sheep
	if not watch.render then db:add_comps(watch,"pos","render") end
	watch.render.sprites={sprite(db,"sheep",0,"idle"),sprite(db,"mutation_fx",12,"idle")}
	watch.render.sprites[2].loop=false
end

local function play(t,id,name,now,loop,flip)
	if not id then return end
	t.render.sprites[id].hidden=false
	U.animation_start(t,name,flip,now,loop and -1 or 1,id,true)
end
function M.hex(t,now)
	if t.ray_art then
		play(t,t.ray_art.hex,"idle",now,false)
		t.hex_until=now+21/30
	end
end
function M.projectile(t,e,f)
	local a=t.ray_art
	local orb=t.render.sprites[a.orb]
	local d=e.unit and e.unit.hit_offset
	orb.hidden=f>=1
	orb.offset.x=(e.pos.x-t.pos.x+(d and d.x or 0))*f
	orb.offset.y=a.height*(1-f)+(e.pos.y-t.pos.y+(d and d.y or 10))*f
end
function M.begin(t,now,e)
	local art=t.ray_art
	if art.shocks then
		for _,id in ipairs(art.shocks) do t.render.sprites[id].hidden=true end
	end
	t.ray_direction=e.pos.y>t.pos.y+40 and "attack_back_" or "attack_"
	t.ray_flip=e.pos.x<t.pos.x
	play(t,t.render.sid_shooter,t.ray_direction.."start",now,false,t.ray_flip)
	for _,i in ipairs(art.crystals) do play(t,i,"union",now,false) end
	for _,i in ipairs(art.lights) do play(t,i,"glow_start",now,false) end
	play(t,art.flash,"idle",now,false)
	t.ray_end=nil
end
function M.channel(t,now)
	local art=t.ray_art
	play(t,t.render.sid_shooter,t.ray_direction.."loop",now,true,t.ray_flip)
	for _,i in ipairs(art.crystals) do t.render.sprites[i].hidden=true end
	for _,i in ipairs(art.lights) do play(t,i,art.flash and "idle_2" or "idle",now,true) end
	play(t,art.full,"idle",now,true)
	play(t,art.union,"run",now,false)
	play(t,art.start,"loop",now,true)
	t.ray_start=now
end
function M.finish(t,now)
	local art=t.ray_art
	play(t,t.render.sid_shooter,t.ray_direction.."end",now,false,t.ray_flip)
	for _,i in ipairs(art.crystals) do play(t,i,"break",now,false) end
	for _,i in ipairs(art.lights) do play(t,i,"glow_end",now,false) end
	for _,i in ipairs({art.start,art.full,art.union,art.flash}) do t.render.sprites[i].hidden=true end
	for _,pair in ipairs(art.beams) do
		if not t.render.sprites[pair[1]].hidden then play(t,pair[1],"fade",now,false) end
		t.render.sprites[pair[2]].hidden=true
	end
	t.ray_end,t.ray_start=now,nil
end
function M.frame(t,now)
	local art=t.ray_art
	if not art then return end
	local sprites=t.render.sprites
	if t.hex_until and now>=t.hex_until then sprites[art.hex].hidden=true t.hex_until=nil end
	if t.ray_end then
		if now-t.ray_end>=8/30 then
			for _,p in ipairs(art.beams) do sprites[p[1]].hidden=true end
		end
		if now-t.ray_end>=10/30 then
			for _,i in ipairs(art.crystals) do play(t,i,"idle",now,true) end
			for _,i in ipairs(art.lights) do
				if art.flash then play(t,i,"idle",now,true) else sprites[i].hidden=true end
			end
			play(t,t.render.sid_shooter,"idle",now,true)
			t.ray_end=nil
		end
	end
	if not t.ray_start then
		if art.shocks and not t.ray_end and sprites[art.crystals[1]].name=="idle" then
			local slot=math.floor(now/1.5)%4+1
			for j,id in ipairs(art.shocks) do
				local s=sprites[id]
				if j==slot and now%1.5<16/30 then
					if s.hidden then play(t,id,"idle",now,false) end
				else s.hidden=true end
			end
		end
		return
	end
	if now-t.ray_start>0.55 then
		sprites[art.union].hidden=true
		if art.flash then sprites[art.flash].hidden=true end
	end
	local x,y=0,art.height
	local connected=true
	for i,pair in ipairs(art.beams) do
		local line,impact=sprites[pair[1]],sprites[pair[2]]
		local e=t.ray_targets[i]
		if connected and e and not e.health.dead and now-t.ray_start>=(i-1)*0.1 then
			local d=e.unit and e.unit.hit_offset
			local u,v=e.pos.x-t.pos.x+(d and d.x or 0),e.pos.y-t.pos.y+(d and d.y or 10)
			local dx,dy=u-x,v-y
			if line.hidden then
				play(t,pair[1],"loop",now,true)
				play(t,pair[2],"loop",now,true)
			end
			line.offset.x,line.offset.y=x,y
			line.r,line.scale.x=V.angleTo(dx,dy),math.sqrt(dx*dx+dy*dy)/152.5
			impact.offset.x,impact.offset.y=u,v
			x,y=u,v
		else
			line.hidden,impact.hidden,connected=true,true,false
		end
	end
end
return M


