local M = {}
local cfg = require("mods.KR5Towers.towers.sand.balance")
local basic = cfg.basic

local function add_power(db, tower, name, index, icon)
	local power = db:clone_c("power")
	power.attack_idx, power.enc_icon = index, icon
	tower.powers[name] = power
	local attack = db:clone_c("bullet_attack")
	tower.attacks.list[index] = attack
	if name=="skill_gold" then
		power.price,power.cooldown=cfg.gold.price,cfg.gold.cooldown
		attack.cooldown,attack.range=cfg.gold.cooldown[1],tower.attacks.range
		attack.shoot_time=cfg.gold.windup/30
		attack.bullet=tower.attacks.list[1].bullet
		attack.bullet_start_offset={{x=-12,y=13},{x=-12,y=12}}
		attack.vis_flags,attack.vis_bans=F_RANGED,F_FRIEND+F_NIGHTMARE
		attack.animation="skill1"
	else
		require("mods.KR5Towers.towers.sand.big_blade").configure(power,attack)
	end
end

local function effects(db)
	for name,animation in pairs({
		basic="tower_sand_basic_hit", gold="tower_sand_lvl4_skill_1_hit",
		coins="tower_sand_lvl4_skill_1_coins_hit",
	}) do
		local fx=db:register_t("fx_kr5_sand_"..name,"fx")
		fx.render.sprites[1].name=animation
	end
	for name,animation in pairs({basic="tower_sand_lvl1_particle_idle", gold="tower_sand_lvl4_skill_1_particle_idle"}) do
		local ps=db:register_t("ps_kr5_sand_"..name,"particle_system_kr6").particle_system
		ps.name,ps.animation_fps,ps.emission_rate=animation,30,150
		ps.particle_lifetime,ps.emit_area_spread={10/30,10/30},{x=10,y=0}
	end
end

function M.register(db, scripts)
	if db.entities.tower_sand_kr5_lvl1 then return end
	for _, base in ipairs({"tower_archers_lvl1", "bullet_archers_lvl1", "mod_slow", "tower_build_archers"}) do
		assert(db.entities[base], "Missing KR6 template " .. base)
	end
	for _, holder in pairs(db.entities) do
		local ids = holder.tower_holder and holder.tower_holder.preview_ids
		local sprites = holder.render and holder.render.sprites
		if ids and ids.archers and not ids.sand_kr5 and sprites and sprites[ids.archers] then
			local preview = table.deepclone(sprites[ids.archers])
			preview.name = "tower_sand_preview"
			ids.sand_kr5 = #sprites + 1
			sprites[ids.sand_kr5] = preview
		end
	end
	effects(db)
	local build = db:register_t("tower_build_sand_kr5", "tower_build_archers")
	build.build_name = "tower_sand_kr5_lvl1"
	require("mods.KR5Towers.towers.sand.big_blade").register(db)
	for level = 1, 4 do
		local suffix = "sand_kr5_lvl" .. level
		local projectile = db:register_t("bullet_tower_" .. suffix, "bullet_archers_lvl1")
		projectile.main_script = db:clone_c("main_script")
		projectile.main_script.update = scripts.projectile
		local b = projectile.bullet
		b.damage_min, b.damage_max = basic.damage_min[level], basic.damage_max[level]
		b.damage_type, b.max_bounces = DAMAGE_PHYSICAL, basic.bounces[level]
		b.bounce_range, b.fixed_speed = basic.bounce_range, basic.speed
		b.vis_flags,b.vis_bans = F_RANGED,F_NIGHTMARE
		b.critical_chance,b.disabled_dmg_factor=0,1

		-- Use the first level to avoid inheriting the archers' special powers.
		local tower = db:register_t("tower_" .. suffix, "tower_archers_lvl1")
		tower.tower.type, tower.tower.level = "sand_kr5", level
		tower.tower.price = cfg.price[level]
		tower.info.portrait = "kr5_sand_info"
		tower.info.room_portrait = "icon_room_tower_sand_kr5"
		tower.info.tower_portrait = "tower_portraits_big_sand_kr5"
		tower.info.i18n_key = "TOWER_SAND_KR5_" .. level
		tower.info.stat_damage, tower.info.stat_range, tower.info.stat_cooldown = cfg.stats.damage, cfg.stats.range, cfg.stats.cooldown
		tower.main_script.update, tower.main_script.remove = scripts.tower, nil
		tower.attacks.range = basic.range[level]
		local a = tower.attacks.list[1]
		a.bullet, a.cooldown = "bullet_tower_" .. suffix, basic.cooldown
		a.shoot_time = basic.windup[level]/30
		a.bullet_start_offset={{x=-15,y=13},{x=15,y=12}}
		a.vis_flags,a.vis_bans=F_RANGED,F_NIGHTMARE
		tower.info.enc_icon=9400+level
		tower.tower.menu_offset={x=0,y=({20,22,22,25})[level]}
		if level == 4 then
			db:add_comps(tower, "powers")
			add_power(db, tower, "skill_gold", 2, 27)
			add_power(db, tower, "skill_big_blade", 3, 28)
			tower.tower.size=TOWER_SIZE_LARGE
			tower.powers.ultimate=db:clone_c("power")
			local ult=tower.powers.ultimate
			ult.disabled,ult.active,ult.price=true,false,0
		end
	end
end

return M

