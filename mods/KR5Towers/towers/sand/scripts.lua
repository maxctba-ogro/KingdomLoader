local M = {}
local cfg = require("mods.KR5Towers.towers.sand.balance")
local bounty = require("mods.KR5Towers.towers.sand.bounty_hunt")
local blade = require("mods.KR5Towers.towers.sand.big_blade")
local upgrades = require("mods.KR5Towers.towers.sand.upgrades")
local U = require("utils")
local E = require("entity_db")
local S = require("sound_db")
local yield = coroutine.yield

local function animate(tower, index, name, now, flip)
	if not tower.sand_art then return end
	local s = tower.render.sprites[index]
	local animation = require("klove.animation_db").db[s.prefix .. "_" .. name]
	if not animation then return end
	U.animation_start(tower, name, flip, now, 1, index, true)
	s.sand_end = now + #animation.frames / 30
end

local function aim(tower, enemy, index, gold, now)
	local sprite = tower.render.sprites[index]
	local offset = tower.sand_art and sprite.offset or {x=0,y=38}
	local back = enemy.pos.y > tower.pos.y + offset.y
	local flip = enemy.pos.x < tower.pos.x + offset.x
	if tower.sand_art then
		local action = gold and "skill1" or "shoot"
		local name
		name, flip = U.animation_name_facing_point(tower, action, enemy.pos, index, offset)
		if gold then flip = not flip end
		back = name == "attack_back"
		sprite.sand_idle = back and "idle_back" or "idle"
		animate(tower,index,name,now,flip)
	end
	local a = tower.attacks.list[gold and 2 or 1]
	local hand = a.bullet_start_offset[back and 1 or 2]
	return {x=tower.pos.x+offset.x+(flip and -hand.x or hand.x), y=tower.pos.y+offset.y+hand.y}
end

local function destination(b, enemy)
	local offset = enemy.unit and enemy.unit.hit_offset
	b.to = b.to or {}
	b.to.x = enemy.pos.x + (offset and offset.x or 0)
	b.to.y = enemy.pos.y + (offset and offset.y or 0)
	b.target_id = enemy.id
end

local function shoot(tower, enemy, attack, gold, origin)
	local shot = E:create_entity(attack.bullet)
	shot.pos.x, shot.pos.y, shot.art = origin.x, origin.y, tower.sand_art
	local b = shot.bullet
	b.source_id, b.from = tower.id, origin
	b.damage_factor = tower.tower.damage_factor or 1
	destination(b,enemy)
	if gold then
		bounty.prepare(b,gold)
		if shot.art then shot.render.sprites[1].prefix = "tower_sand_lvl4_skill_1_projectile" end
	end
	if b.critical_chance and b.critical_chance > 0 and math.random() < b.critical_chance then
		b.damage_factor = 2*b.damage_factor
	end
	simulation:queue_insert_entity(shot)
end

local function refresh(tower, now)
	if tower.sand_art then
		for i = 2,4 do
			local s = tower.render.sprites[i]
			if s.sand_end and now >= s.sand_end then
				U.animation_start(tower,s.sand_idle or "idle",nil,now,-1,i)
				s.sand_end = nil
			end
		end
	end
	if not tower.powers then return end
	for _,power in pairs(tower.powers) do
		if type(power)=="table" and power.level and power.attack_idx and power.sand_level ~= power.level then
			if power.sound and (power.changed or (power.sand_level and power.level>power.sand_level)) then
				S:queue(power.sound)
			end
			power.sand_level, power.changed = power.level, nil
			if power.attack_idx == 2 then tower.attacks.list[2].next_cast, tower.attacks.list[2].retry = now, nil end
		end
	end
end

function M.tower(this,store)
	local attacks = this.attacks
	local basic = attacks.list[1]
	basic.ts = store.tick_ts - basic.cooldown + (attacks.attack_delay_on_spawn or 5/30)
	local function foremost(a)
		return U.find_foremost_enemy(store.entities,this.pos,0,attacks.range,false,a.vis_flags,a.vis_bans)
	end
	while true do
		local now = store.tick_ts
		refresh(this,now)
		blade.try_cast(this,store,animate)
		if not this.tower.blocked then
			local cooldown = basic.cooldown
			local power = this.powers and this.powers.skill_gold
			local special = attacks.list[2]
			local rank = power and power.level>0 and now > (special.next_cast or 0) and now >= (special.retry or 0) and power.level
			local a = rank and special or basic
			if (rank or cooldown < now-basic.ts) and now >= (a.retry or 0) then
				local target = foremost(a)
				if target then
					a.ts = now
					this.sand_shooter = this.sand_shooter == 4 and 3 or 4
					local origin = aim(this,target,this.sand_shooter,rank,now)
					if rank then
						special.next_cast = now + power.cooldown[rank]
						S:queue(this.sand_gold_sound)
					end
					while store.tick_ts-now < a.shoot_time do refresh(this,store.tick_ts); yield() end
					if not this.tower.blocked then
						local enemy = foremost(a) or target
						shoot(this,enemy,a,rank and power.level,origin)
					end
				else
					a.retry = now + 10/30
				end
			end
		end
		yield()
	end
end

local function effect(shot,store,name)
	if not shot.art then return end
	local fx = E:create_entity("fx_kr5_sand_"..name)
	fx.pos.x, fx.pos.y = shot.pos.x, shot.pos.y
	fx.render.sprites[1].ts = store.tick_ts
	simulation:queue_insert_entity(fx)
end

local function hit(shot,store,enemy)
	local b = shot.bullet
	local low,high = b.damage_min,b.damage_max
	if b.max_dmg_unarmored and enemy.health.armor==0 then b.damage_min=high end
	if b.disabled_dmg_factor and b.disabled_dmg_factor~=1 and upgrades.disabled(store,enemy) then
		b.damage_min,b.damage_max=b.damage_min*b.disabled_dmg_factor, high*b.disabled_dmg_factor
	end
	local d = require("script_utils").create_bullet_damage(b,enemy.id,shot.id)
	b.damage_min,b.damage_max = low,high
	table.insert(store.damage_queue,d)
	if shot.sand_hit_sound then S:queue(shot.sand_hit_sound) end
	bounty.reward(shot,enemy,d,store,effect)
end

local function next_target(shot,store,seen)
	local b,p = shot.bullet,shot.pos
	local candidates=U.find_enemies_in_range(store.entities,p,0,b.bounce_range,b.vis_flags,b.vis_bans)
	local best, distance, repeatTarget, repeatDistance
	for _,enemy in ipairs(candidates or {}) do
		if enemy.id~=b.target_id and enemy.health and not enemy.health.dead then
			local dx,dy=enemy.pos.x-p.x,enemy.pos.y-p.y
			local d=dx*dx+dy*dy
			if not seen[enemy.id] then
				if not distance or d<distance then best,distance=enemy,d end
			elseif not repeatDistance or d<repeatDistance then
				repeatTarget,repeatDistance=enemy,d
			end
		end
	end
	if best then return best,seen end
	return repeatTarget,{[b.target_id]=true}
end

function M.projectile(this,store)
	local b,seen,trail=this.bullet,{}
	if this.art then
		trail=E:create_entity(b.reward and "ps_kr5_sand_gold" or "ps_kr5_sand_basic")
		trail.particle_system.track_id=this.id
		trail.pos.x,trail.pos.y=this.pos.x,this.pos.y
		simulation:queue_insert_entity(trail)
	end
	local expires=store.tick_ts+6
	while store.tick_ts < expires do
		local enemy=store.entities[b.target_id]
		local alive=enemy and enemy.health and not enemy.health.dead
		if alive then destination(b,enemy) end
		local dx,dy=b.to.x-this.pos.x,b.to.y-this.pos.y
		local distance=math.sqrt(dx*dx+dy*dy)
		local step=b.fixed_speed*store.tick_length
		if distance<=step then
			this.pos.x,this.pos.y=b.to.x,b.to.y
			if alive then
				hit(this,store,enemy)
				seen[enemy.id]=true
			end
			effect(this,store,b.reward and "gold" or "basic")
			if b.max_bounces<=0 then break end
			local nextEnemy
			nextEnemy,seen=next_target(this,store,seen)
			if not nextEnemy then break end
			destination(b,nextEnemy)
			b.max_bounces=b.max_bounces-1
			b.fixed_speed=b.fixed_speed*cfg.basic.speed_mult
			b.damage_min=math.max(1,math.floor(b.damage_min*cfg.basic.damage_mult))
			b.damage_max=math.max(1,math.floor(b.damage_max*cfg.basic.damage_mult))
		else
			this.pos.x,this.pos.y=this.pos.x+dx*step/distance,this.pos.y+dy*step/distance
			if this.art then this.render.sprites[1].r=require("klua.vector").angleTo(dx,dy) end
		end
		yield()
	end
	if trail then trail.particle_system.emit=false end
	simulation:queue_remove_entity(this)
end

return M
