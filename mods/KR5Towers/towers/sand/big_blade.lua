-- Whirling Doom uses a separate controller so the sentinels can keep firing.
local M = {}
local controller = "controller_sand_kr5_blades"
local blade = "aura_sand_kr5_blade"
local trail = "ps_sand_kr5_blade"
local impact = "fx_sand_kr5_blade"
local slow = "mod_tower_sand_kr5_skill_big_blade_slow"
local decal = "tower_sand_lvl4_skill_2_decal"
local yield = coroutine.yield

local stats = require("mods.KR5Towers.towers.sand.balance").blade

function M.configure(power, attack)
	power.price = stats.price
	power.cooldown = stats.cooldown
	power.damage_min = stats.damage_min
	power.damage_max = stats.damage_max
	power.duration = stats.duration
	attack.bullet, attack.animation = blade, "skill2"
	attack.cooldown, attack.range, attack.min_targets = stats.cooldown[1], stats.range, stats.min_targets
	attack.shoot_time = stats.launch
	attack.bullet_start_offset = {{x=-17,y=18}, {x=17,y=18}}
	attack.vis_flags = F_RANGED
	attack.vis_bans = F_FRIEND + F_FLYING + F_NIGHTMARE
end

local function destinations(enemy, predicted)
	local path = require("path_db")
	local nav = enemy.nav_path
	if not nav or not predicted then return end
	local nodes = path:nearest_nodes(predicted.x, predicted.y, {nav.pi})
	local node = nodes and nodes[1]
	if not node then return end
	local pi, ni = node[1], node[3]
	local lanes = path.paths[pi]
	if not lanes then return end
	local result = {}
	for i = 1, 2 do
		local lane = i + 1
		if not lanes[lane] or #lanes[lane] == 0 then lane = 1 end
		if not lanes[lane] or #lanes[lane] == 0 then return end
		-- node_pos clamps the requested index at both ends of the road.
		result[i] = path:node_pos(pi, lane, ni + (i == 1 and 3 or -3))
	end
	return result
end

function M.try_cast(tower, store, animate)
	local power = tower.powers and tower.powers.skill_big_blade
	if not power or power.level == 0 then return end
	local attack, now = tower.attacks.list[3], store.tick_ts
	if attack.rank ~= power.level then
		attack.rank, attack.next_cast = power.level, now
		power.changed = nil
	end
	if tower.tower.blocked or now <= attack.next_cast then return end
	attack.next_cast = now + 10/30
	local first, enemies, predicted = require("utils").find_foremost_enemy(
		store.entities, tower.pos, 0, attack.range, attack.shoot_time[1] + 20/30,
		attack.vis_flags, attack.vis_bans)
	if not first or not enemies or #enemies < attack.min_targets then return end
	local points = destinations(first, predicted)
	if not points then return end
	attack.ts, attack.next_cast = now, now + power.cooldown[power.level]
	animate(tower, 2, attack.animation, now)
	require("sound_db"):queue(tower.sand_blade_sound)
	local cast = require("entity_db"):create_entity(controller)
	cast.source_id, cast.started, cast.points = tower.id, now, points
	simulation:queue_insert_entity(cast)
end

local function launch(cast, store)
	local db = require("entity_db")
	local tower = store.entities[cast.source_id]
	if tower then
		local attack = tower.attacks.list[3]
		local power = tower.powers.skill_big_blade
		for i, delay in ipairs(attack.shoot_time) do
			while store.tick_ts < cast.started + delay do yield() end
			if store.entities[cast.source_id] ~= tower then break end
			local entity = db:create_entity(attack.bullet)
			local offset, rank = attack.bullet_start_offset[i], power.level
			entity.pos.x, entity.pos.y = tower.pos.x + offset.x, tower.pos.y + offset.y
			entity.destination, entity.art = cast.points[i], tower.sand_art
			local a = entity.aura
			a.source_id, a.level, a.duration = tower.id, rank, power.duration[rank]
			a.damage_min, a.damage_max = power.damage_min[rank], power.damage_max[rank]
			if not entity.art then entity.render = nil end
			simulation:queue_insert_entity(entity)
		end
	end
	simulation:queue_remove_entity(cast)
end

local function pulse(entity, store)
	local db, a = require("entity_db"), entity.aura
	local enemies = require("utils").find_enemies_in_range(store.entities, entity.pos,
		0, a.radius, a.vis_flags, a.vis_bans) or {}
	for _, enemy in ipairs(enemies) do
		local damage = db:create_entity("damage")
		damage.source_id, damage.target_id = entity.id, enemy.id
		damage.damage_type, damage.value = a.damage_type, math.random(a.damage_min, a.damage_max)
		damage.track_damage, damage.xp_dest_id, damage.xp_gain_factor = a.track_damage, a.xp_dest_id, a.xp_gain_factor
		table.insert(store.damage_queue, damage)
		if entity.art then
			local fx = db:create_entity(impact)
			local offset = enemy.unit and enemy.unit.hit_offset
			fx.pos.x = enemy.pos.x + (offset and offset.x or 0)
			fx.pos.y = enemy.pos.y + (offset and offset.y or 0)
			fx.render.sprites[1].ts = store.tick_ts
			simulation:queue_insert_entity(fx)
		end
		local mod = db:create_entity(a.mod)
		mod.modifier.source_id, mod.modifier.target_id, mod.modifier.level = entity.id, enemy.id, a.level
		simulation:queue_insert_entity(mod)
	end
	return #enemies
end

local function spin(entity, store)
	local U, a = require("utils"), entity.aura
	local pos, dest = entity.pos, entity.destination
	local next_hit, victims, landed = a.ts, 0, false
	local particles, sprite
	if entity.art then
		sprite = entity.render.sprites[1]
		particles = require("entity_db"):create_entity(trail)
		particles.particle_system.track_id = entity.id
		particles.pos.x, particles.pos.y = pos.x, pos.y
		simulation:queue_insert_entity(particles)
		U.animation_start(entity, "idle", nil, store.tick_ts, true, 1)
	end
	-- Lifetime includes travel and the landing animation, as in KR5.
	while store.tick_ts <= a.ts + a.duration do
		if not landed then
			local dx, dy = dest.x - pos.x, dest.y - pos.y
			local distance = math.sqrt(dx*dx + dy*dy)
			local step = stats.speed * store.tick_length
			if distance > step then
				pos.x, pos.y = pos.x + dx*step/distance, pos.y + dy*step/distance
			else
				landed = true
				pos.x, pos.y = dest.x, dest.y
				if sprite then
					sprite.prefix = decal
					U.y_animation_play(entity, "in", nil, store.tick_ts, 1, 1)
					sprite.z = Z_DECALS
					U.animation_start(entity, "loop", nil, store.tick_ts, true, 1)
					particles.particle_system.emit = false
				end
			end
		end
		if store.tick_ts > a.ts + a.duration then break end
		if not entity.interrupt and store.tick_ts >= next_hit then
			victims = victims + pulse(entity, store)
			next_hit = store.tick_ts + a.cycle_time
		end
		yield()
	end
	require("hump.signal").emit("aura-apply-mod-victims", entity, victims)
	if sprite then
		particles.particle_system.emit = false
		sprite.prefix = decal
		U.y_animation_play(entity, "out", nil, store.tick_ts, 1, 1)
	end
	simulation:queue_remove_entity(entity)
end

function M.register(db)
	local mod = db:register_t(slow, "mod_slow")
	mod.slow.factor, mod.modifier.duration = stats.slow, stats.slow_duration
	local cast = db:register_t(controller)
	db:add_comps(cast, "main_script")
	cast.main_script.update = launch
	local fx = db:register_t(impact, "fx")
	fx.render.sprites[1].name = "tower_sand_lvl4_skill_2_hit_FX_loop"
	local ps = db:register_t(trail, "particle_system_kr6").particle_system
	ps.name = "tower_sand_lvl4_skill_2_particle_idle"
	ps.animation_fps, ps.emission_rate = 30, 20
	ps.emit_area_spread, ps.particle_lifetime = {x=0,y=0}, {10/30,10/30}
	local entity = db:register_t(blade, "aura")
	db:add_comps(entity, "render")
	local a = entity.aura
	a.radius, a.cycle_time, a.damage_type, a.mod = stats.radius, stats.interval, DAMAGE_PHYSICAL, slow
	a.vis_flags, a.vis_bans = F_AREA, F_FRIEND + F_FLYING
	local s = entity.render.sprites[1]
	s.prefix, s.name, s.z = "tower_sand_lvl4_skill_2_projectile", "idle", Z_BULLETS
	entity.main_script.insert = function(self, store)
		self.aura.ts = store.tick_ts
		return store.entities[self.aura.source_id] ~= nil
	end
	entity.main_script.update = spin
end

return M

