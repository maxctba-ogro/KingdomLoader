local cfg = require("mods.KR5Towers.towers.sand.balance").gold
local M = {}

function M.prepare(bullet, rank)
	bullet.damage_min, bullet.damage_max = cfg.damage[rank], cfg.damage[rank]
	bullet.max_bounces, bullet.reward = cfg.bounces, cfg.reward[rank]
end

function M.reward(shot, target, damage, store, effect)
	local b = shot.bullet
	if not b.reward or target.health.dead then return end
	local predicted = require("utils").predict_damage(target, damage)
	if not predicted or predicted < target.health.hp then return end
	if cfg.chance < 1 and math.random() > cfg.chance then return end
	-- Two projectiles can resolve in the same simulation tick, before the
	-- damage queue is consumed. Only award the kill once.
	if target.kr5_bounty_tick == store.tick_ts then return end
	target.kr5_bounty_tick = store.tick_ts
	effect(shot, store, "coins")
	-- KR6 credits player_gold in the GUI handler and shows its reward popup.
	require("hump.signal").emit("got-gold", {x=shot.pos.x, y=shot.pos.y}, b.reward)
end

return M
