local M = {}
local stats, visible, drag = {}, true, nil
local x, y, width, height = 20, 80, 440, 360
local SLOTS = { "basic", "skill_a", "skill_b", "skill_c", "ultimate", "talent_1", "talent_2", "other" }
local SKILL_SUFFIXES = { "", "SKILL_A_1", "SKILL_B_1", "SKILL_C_1", "ULT", "TALENT_1", "TALENT_2" }
local i18n = require("i18n")

local function ui(pt, en)
	if i18n.current_locale == "pt" then
		return pt
	end
	return en
end

local origins = setmetatable({}, { __mode = "k" })
local wrapped_db
local creators = {}

local function track_origins()
	local db = require("entity_db")
	local scripts = package.loaded.scripts_game or {}
	creators = {}
	for name, slot in pairs({
		controller_princess_skill_c = 4,
		mod_princess_ulti_lock = 5,
		decal_oni_skill_c = 4,
		bullet_hero_myriath_skill_a = 2,
	}) do
		local script = scripts[name]
		if script and script.update then
			creators[script.update] = slot
		end
	end
	if wrapped_db == db or not debug or not debug.getinfo then
		return
	end
	local create = db.create_entity
	function db:create_entity(template)
		local entity = create(self, template)
		if template == "damage" and entity then
			local caller = debug.getinfo(2, "f")
			if caller then
				origins[entity] = creators[caller.func]
			end
		end
		return entity
	end
	wrapped_db = db
end
local SKILL_ALIASES = {
	hero_oni = { attack_strong = 6 },
	hero_connor = { slash = 2 },
	hero_osnir = { stampede = 4 },
	hero_faustus = { breath = 3 },
	hero_malik = { stun = 3, instakill = 4 },
	hero_ashbite = { breath = 2, sneeze = 3, feeding_attack = 4 },
	hero_bolin = { mortarskill = 2, powershoot = 4 },
	hero_drakkan = { clone = 4 },
}

local function title(s)
	local function latin(c, n)
		local b = c:byte(2)
		if b >= n and b <= n + 30 and b ~= n + 23 then
			return string.char(195, b + (n == 128 and 32 or -32))
		end
		return c
	end
	s = s:gsub("_", " "):lower():gsub("\195[\128-\158]", function(c)
		return latin(c, 128)
	end)
	return (
		s:gsub("[^%s%-]+", function(word)
			if word:byte() == 195 then
				return latin(word:sub(1, 2), 160) .. word:sub(3)
			end
			return word:gsub("^%l", string.upper)
		end)
	)
end

local EFFECT_OWNERS = {
	aura_illiana_ult_fire_stream = "hero_illiana",
	aura_illiana_ult_ground_fire = "hero_illiana",
	bullet_illiana_basic = "hero_illiana",
	bullet_illiana_dragon_basic = "hero_illiana",
	bullet_illiana_skill_a = "hero_illiana",
	decal_illiana_dragon = "hero_illiana",
	aura_oni_ult = "hero_oni",
	decal_zefira_ultimate_spear = "hero_zefira",
	decal_ignus_hit_skill_c = "hero_ignus",
	hero_osnir_stampede_unit = "hero_osnir",
	hero_osnir_ulti_unit = "hero_osnir",
	aura_myriath_ult = "hero_myriath",
}
local heroes = {}

local function effect_owner(store, source)
	local key = source and EFFECT_OWNERS[source.template_name]
	if not key then
		return
	end
	local cached = heroes[key]
	if cached and store.entities[cached.id] == cached then
		return cached
	end
	for _, entity in pairs(store.entities) do
		if entity.template_name == key and entity.hero then
			heroes[key] = entity
			return entity
		end
	end
end

local function owner(store, entity)
	for i = 1, 8 do
		if not entity then
			break
		end
		if entity.hero then
			return entity
		end
		local id = entity.id_illiana
			or entity.source_id
			or (entity.bullet and entity.bullet.source_id)
			or (entity.modifier and entity.modifier.source_id)
			or (entity.aura and entity.aura.source_id)
			or entity.owner_id
		entity = store.entities[id]
	end
end

local ILLIANA_SLOTS = {
	bullet_illiana_basic = 1,
	bullet_illiana_dragon_basic = 1,
	bullet_illiana_skill_a = 2,
	bullet_illiana_skill_b = 3,
	decal_illiana_dragon = 4,
	aura_illiana_ult_fire_stream = 5,
	aura_illiana_ult_ground_fire = 5,
}
local BASIC_ANIMATIONS = {
	attack = true,
	melee = true,
	shoot = true,
	melee_attack = true,
	range_attack = true,
	attack_melee = true,
	attack_range = true,
	basic_ranged = true,
}

local function classify(hero, source, damage_event)
	if origins[damage_event] then
		return origins[damage_event]
	end
	if hero.template_name == "hero_illiana" and source and ILLIANA_SLOTS[source.template_name] then
		return ILLIANA_SLOTS[source.template_name]
	end
	local skills = hero.hero.skills or {}
	local direct = hero == source
	local sprite = direct and hero.render and hero.render.sprites and hero.render.sprites[1]
	local name = damage_event.skill_name
		or (source and (source.skill_name or source.ability_name))
		or (sprite and sprite.name)
		or (not direct and source and source.template_name)
		or ""
	name = tostring(name):lower()
	local token = ("_" .. name .. "_"):gsub("_skill_0([123])_", "_skill_%1_")
	for i = 2, 7 do
		local skill = skills[SLOTS[i]]
		if
			token:find("_" .. SLOTS[i] .. "_", 1, true)
			or (i <= 4 and token:find("_skill_" .. (i - 1) .. "_", 1, true))
			or (
				skill and (skill.bullet == name or (skill.key and token:find("_" .. skill.key:lower() .. "_", 1, true)))
			)
		then
			return i
		end
	end
	if token:find("_ulti_") or token:find("_ult_") then
		return 5
	end
	for key, index in pairs(SKILL_ALIASES[hero.template_name] or {}) do
		if token:find("_" .. key .. "_", 1, true) then
			return index
		end
	end
	if direct then
		if BASIC_ANIMATIONS[name] or name:match("^attack_%d+$") or name:match("^attack_[ab]$") then
			return 1
		end
		return 8
	end
	for _, attack in ipairs(hero.ranged and hero.ranged.attacks or {}) do
		if attack.bullet == name then
			return 1
		end
	end
	return 8
end

local function attack_label(hero, key, index)
	local skill = (hero.hero.skills or {})[SLOTS[index]]
	local label = ui("Outros danos", "Other damage")
	if index == 1 then
		label = ui("Ataque básico", "Auto-attack")
	elseif SKILL_SUFFIXES[index] then
		local fallback = skill and skill.key and title(skill.key) or label
		label = _(key:upper() .. "_" .. SKILL_SUFFIXES[index] .. "_TITLE", fallback)
		if index <= 4 then
			label = label:gsub(" I$", "")
		end
		label = title(label)
	end
	return label
end

local function record(store, damage_event)
	if not damage_event.damage_applied or damage_event.damage_applied <= 0 then
		return
	end
	local source = store.entities[damage_event.source_id]
	local hero = owner(store, store.entities[damage_event.xp_dest_id])
		or owner(store, source)
		or effect_owner(store, source)
	if not hero then
		return
	end
	local key = hero.template_name
	local row = stats[key]
	if not row then
		row = { name = _(key:upper() .. "_NAME", title((key:gsub("^hero_", "")))), total = 0 }
		stats[key] = row
	end
	local index = classify(hero, source, damage_event)
	local attack_stats = row[index]
	if not attack_stats then
		local label = attack_label(hero, key, index)
		attack_stats = { label = label, total = 0, hits = 0 }
		row[index] = attack_stats
	end
	row.total = row.total + damage_event.damage_applied
	attack_stats.total = attack_stats.total + damage_event.damage_applied
	attack_stats.hits = attack_stats.hits + 1
end

local history, selected, active, result = {}, 0, nil, nil
local level_at_start, notice = nil, 0

local function finish(store, won)
	if store == active and not result then
		result = { rows = stats, level = level_at_start, won = won }
	end
end
local events = require("hump.signal")
events.register("game-victory", function(store)
	finish(store, true)
end)
events.register("game-defeat", function(store)
	finish(store, false)
end)

local function begin_battle(store)
	if active and not result and next(stats) then
		finish(active, nil)
	end
	if result then
		history[2], history[1] = history[1], result
	end
	selected, active, result = 0, store, nil
	level_at_start, notice = store.level_idx, 0
	stats, drag = {}, nil
end

local function arrow_x(older)
	return older and x + 8 or x + width - 46
end

local function navigate(mouse_x, mouse_y)
	if mouse_y < y + 5 or mouse_y > y + 35 then
		return false
	end
	for _, older in ipairs({ true, false }) do
		local left = arrow_x(older)
		if mouse_x >= left and mouse_x <= left + 38 then
			if #history == 0 then
				notice = 3
			else
				selected = (selected + (older and 1 or -1)) % (#history + 1)
			end
			drag = nil
			return true
		end
	end
	return false
end

local function caption()
	if notice > 0 then
		return ui("Sem histórico nesta sessão", "No history this session")
	end
	local item = history[selected] or result
	local label = ui("Atual", "Live")
	if item then
		local prefix = selected == 0 and "" or "-" .. selected .. "  "
		local level = item.level and ui("Fase ", "Level ") .. item.level .. "  " or ""
		local status = item.won and ui("Vitória", "Victory") or ui("Derrota", "Defeat")
		if item.won == nil then
			status = ui("Interrompida", "Interrupted")
		end
		label = prefix .. level .. status
	end
	if not item and active and active.level_idx then
		label = label .. "  /  " .. ui("Fase ", "Level ") .. active.level_idx
	end
	return label .. "  (" .. (selected + 1) .. "/" .. (#history + 1) .. ")"
end
local collector = {}

function collector:on_update(dt, ts, store)
	if result or store ~= active then
		return
	end
	for _, damage_event in ipairs(store.damage_queue) do
		record(store, damage_event)
	end
end

local function reset()
	stats, drag = {}, nil
end

local function clamp_panel()
	local w, h = love.graphics.getDimensions()
	width, height = math.min(width, w), math.min(height, h)
	x, y = math.max(0, math.min(x, w - width)), math.max(0, math.min(y, h - height))
end

local font

local function measure_rows()
	local rows, count, total = {}, 0, 0
	local hits, damage = ui("ACERTOS", "HITS"), ui("DANO", "DAMAGE")
	local hits_width, damage_width = font:getWidth(hits), font:getWidth(damage)
	local view = history[selected]
	for _, row in pairs(view and view.rows or stats) do
		rows[#rows + 1] = row
		total = total + row.total
		count = count + 1
		row.amount = string.format("%.0f", row.total)
		damage_width = math.max(damage_width, font:getWidth(row.amount))
		for i = 1, #SLOTS do
			local attack_stats = row[i]
			if attack_stats then
				count = count + 1
				hits_width = math.max(hits_width, font:getWidth(tostring(attack_stats.hits)))
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.total == b.total then
			return a.name < b.name
		end
		return a.total > b.total
	end)
	local amount = string.format("%.0f", total)
	damage_width = math.max(damage_width, font:getWidth(amount))
	return {
		rows = rows,
		count = count,
		total = total,
		amount = amount,
		hits = hits,
		damage = damage,
		hits_width = hits_width,
		damage_width = damage_width,
	}
end

local function draw_cell(value, left, top, w, h, align)
	local graphics = love.graphics
	local size = font:getWidth(value)
	local scale = math.min(1, w / math.max(1, size), (h - 1) / font:getHeight())
	if scale <= 0 then
		return
	end
	if align then
		left = left - size * scale
	end
	graphics.print(value, math.floor(left), math.floor(top + (h - font:getHeight() * scale) / 2), 0, scale, scale)
end

local function draw_header(graphics)
	graphics.setColor(13, 21, 32, 232)
	graphics.rectangle("fill", x, y, width, height, 7, 7)
	graphics.setColor(81, 119, 144, 255)
	graphics.setLineWidth(1)
	graphics.rectangle("line", x, y, width, height, 7, 7)
	local function arrow(older, enabled)
		local left = arrow_x(older)
		if enabled then
			graphics.setColor(39, 91, 105, 255)
		else
			graphics.setColor(32, 44, 56, 255)
		end
		graphics.rectangle("fill", left, y + 5, 38, 30, 5, 5)
		if enabled then
			graphics.setColor(120, 245, 209, 255)
		else
			graphics.setColor(111, 132, 150, 255)
		end
		local dx = older and 4 or -4
		graphics.setLineWidth(2)
		graphics.line(left + 19 + dx, y + 14, left + 19 - dx, y + 20, left + 19 + dx, y + 26)
		graphics.setLineWidth(1)
	end
	arrow(true, #history > 0)
	arrow(false, #history > 0)
	local label = caption()
	graphics.setColor(221, 236, 249, 255)
	draw_cell(label, x + math.max(52, (width - font:getWidth(label)) / 2), y, width - 104, 40)
end

local function draw()
	if not visible then
		return
	end
	clamp_panel()
	local graphics = love.graphics
	graphics.push("all")
	graphics.origin()
	graphics.setScissor()
	if not font then
		font = graphics.newFont(15)
		if font.setFallbacks then
			font:setFallbacks(graphics.getFont())
		end
	end
	graphics.setFont(font)
	local layout = measure_rows()
	local hits_width, damage_width = layout.hits_width, layout.damage_width
	local function percent(value)
		local s = string.format("%.1f%%", layout.total > 0 and value * 100 / layout.total or 0)
		if i18n.current_locale == "pt" then
			s = s:gsub("%.", ",")
		end
		return s
	end
	local line = math.min(font:getHeight() + 10, (height - 100) / (1 + math.max(1, layout.count)))
	local right = x + width - 14
	local percent_width = math.min(font:getWidth("100,0%"), width * 0.16)
	damage_width, hits_width = math.min(damage_width, width * 0.20), math.min(hits_width, width * 0.18)
	local damage_right = right - percent_width - 10
	local hits_right = damage_right - damage_width - 10
	local name_width = hits_right - hits_width - x - 24
	draw_header(graphics)
	local columns = y + 40
	graphics.setColor(168, 204, 231, 255)
	draw_cell(ui("HERÓI / HABILIDADE", "HERO / ABILITY"), x + 14, columns, name_width, 28)
	draw_cell(layout.hits, hits_right, columns, hits_width, 28, true)
	draw_cell(layout.damage, damage_right, columns, damage_width, 28, true)
	draw_cell("%", right, columns, percent_width, 28, true)
	local top = columns + 28
	graphics.setColor(65, 51, 32, 255)
	graphics.rectangle("fill", x + 5, top, width - 10, line, 3, 3)
	graphics.setColor(255, 219, 149, 255)
	draw_cell(ui("TOTAL GERAL", "TOTAL"), x + 14, top, name_width, line)
	draw_cell(layout.amount, damage_right, top, damage_width, line, true)
	draw_cell(percent(layout.total), right, top, percent_width, line, true)
	top = top + line
	for _, row in ipairs(layout.rows) do
		graphics.setColor(30, 58, 76, 255)
		graphics.rectangle("fill", x + 5, top, width - 10, line, 3, 3)
		graphics.setColor(107, 232, 195, 255)
		draw_cell(row.name, x + 14, top, name_width, line)
		draw_cell(row.amount, damage_right, top, damage_width, line, true)
		draw_cell(percent(row.total), right, top, percent_width, line, true)
		top = top + line
		for i = 1, #SLOTS do
			local attack_stats = row[i]
			if attack_stats then
				graphics.setColor(218, 228, 239, 255)
				draw_cell(attack_stats.label, x + 26, top, name_width - 12, line)
				graphics.setColor(153, 182, 201, 255)
				draw_cell(tostring(attack_stats.hits), hits_right, top, hits_width, line, true)
				graphics.setColor(255, 219, 149, 255)
				draw_cell(string.format("%.0f", attack_stats.total), damage_right, top, damage_width, line, true)
				draw_cell(percent(attack_stats.total), right, top, percent_width, line, true)
				top = top + line
			end
		end
	end
	graphics.setColor(160, 192, 214, 255)
	if layout.count == 0 then
		draw_cell(ui("Aguardando dano...", "Waiting for damage..."), x + 14, top, width - 28, line)
	end
	local controls = ui("H Ocultar", "H Hide")
	if selected == 0 and not result then
		controls = controls .. ui("   R Zerar", "   R Reset")
	end
	draw_cell(controls, x + 14, y + height - 32, width - 48, 32)
	for offset = 7, 19, 6 do
		graphics.line(x + width - offset, y + height - 5, x + width - 5, y + height - offset)
	end
	graphics.pop()
end

local function inside_panel(mouse_x, mouse_y)
	return visible and mouse_x >= x and mouse_x <= x + width and mouse_y >= y and mouse_y <= y + height
end

function M:game_start(store)
	begin_battle(store)
	heroes = {}
	track_origins()
	local systems = game.simulation.systems_on_update
	for i, sys in ipairs(systems) do
		if sys.name == "health" then
			if systems[i + 1] ~= collector then
				table.insert(systems, i + 1, collector)
			end
			break
		end
	end
end

function M:draw()
	draw()
end

function M:update(dt)
	if notice > 0 then
		notice = math.max(0, notice - dt)
	end
	local outcome = active and active.game_outcome
	if not result and type(outcome) == "table" and type(outcome.victory) == "boolean" then
		finish(active, outcome.victory)
	end
	if not drag then
		return
	end
	if not love.mouse.isDown(1) then
		drag = nil
		return
	end
	local mouse_x, mouse_y = love.mouse.getPosition()
	if drag.resize then
		local w, h = love.graphics.getDimensions()
		width = math.min(w - x, math.max(300, mouse_x - x + drag.dx))
		height = math.min(h - y, math.max(150, mouse_y - y + drag.dy))
	else
		x, y = mouse_x - drag.x, mouse_y - drag.y
	end
	clamp_panel()
end

function M:mousepressed(mouse_x, mouse_y, button)
	if button == 1 and inside_panel(mouse_x, mouse_y) then
		if navigate(mouse_x, mouse_y) then
			return
		end
		local dx, dy = x + width - mouse_x, y + height - mouse_y
		if dx <= 26 and dy <= 26 then
			drag = { resize = true, dx = dx, dy = dy }
		elseif mouse_y <= y + 68 then
			drag = { x = mouse_x - x, y = mouse_y - y }
		end
	elseif button == 3 then
		visible, drag = not visible, nil
	end
end

function M:keypressed(key, repeated)
	if repeated then
		return
	end
	if key == "h" then
		visible, drag = not visible, nil
	end

	if key == "r" and selected == 0 and not result then
		reset()
	end
end

return M
