local cfg=require("mods.KR5Towers.towers.ray.balance")
local M={}
function M.register(db,scripts)
	local build=db:register_t("tower_build_ray_kr5","tower_build_wizard")
	build.build_name="tower_ray_kr5_lvl1"
	for _,holder in pairs(db.entities) do
		local ids=holder.tower_holder and holder.tower_holder.preview_ids
		local sprites=holder.render and holder.render.sprites
		if ids and ids.wizard and not ids.ray_kr5 and sprites and sprites[ids.wizard] then
			ids.ray_kr5=#sprites+1
			sprites[ids.ray_kr5]=table.deepclone(sprites[ids.wizard])
		end
	end
	local watch=db:register_t("controller_ray_kr5_sheep")
	db:add_comps(watch,"main_script")
	watch.main_script.update=scripts.sheep
	local slow=db:register_t("mod_ray_kr5_slow","mod_slow")
	slow.slow.factor,slow.modifier.duration=0.8,0.3
	for n=1,4 do
		local t=db:register_t("tower_ray_kr5_lvl"..n,"tower_wizard_lvl"..n)
		t.tower.type,t.tower.level,t.tower.price="ray_kr5",n,cfg.price[n]
		t.info.enc_icon,t.info.i18n_key=9500+n,"TOWER_RAY_KR5_"..n
		t.info.portrait,t.info.room_portrait="kr5_ray_info","icon_room_tower_ray_kr5"
		t.info.tower_portrait="tower_portraits_big_ray_kr5"
		t.info.stat_damage,t.info.stat_range,t.info.stat_cooldown=9,4,2
		t.main_script.insert,t.main_script.update,t.main_script.remove=nil,scripts.update,nil
		local a=t.attacks.list[1]
        t.attacks.range,t.attacks.list=cfg.range[n],{a}
        t.attacks.min_cooldown,t.attacks.attack_delay_on_spawn=cfg.shared_min_cooldown,5/30
        a.shoot_time=cfg.basic_windup
		a.damage_min,a.damage_max,a.cooldown=cfg.damage[n],cfg.damage[n],cfg.cooldown
		a.vis_flags,a.vis_bans=F_RANGED,F_NIGHTMARE
		if n==4 then
			t.powers={ultimate=db:clone_c("power")}
			local ult=t.powers.ultimate
			ult.disabled,ult.active,ult.price=true,false,0
			for i,name in ipairs({"chain","sheep"}) do
				local p=db:clone_c("power")
				t.powers[name]=p
				p.price,p.attack_idx,p.enc_icon=cfg[name].price,i+1,29+i
				p.max_level=#p.price
				p.cooldown=name=="chain" and {0,0,0} or {cfg.sheep.cooldown}
				local attack=db:clone_c("bullet_attack")
				attack.range,attack.cooldown=cfg[name].range,p.cooldown[1]
				t.attacks.list[i+1]=attack
			end
		end
	end
end
return M


