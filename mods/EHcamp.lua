local log = require("klua.log"):new("EHcamp")

local M = {
	version = "2.1.0",
	name = "EHcamp",
	description = "3-Hero Campaign + 6-Hero Hero Party with Unequip buttons (desktop only)",
}

local CAMPAIGN_SLOTS = 3
local HERO_PARTY_SLOTS = 6

local CAMPAIGN_SLOT_Y = { -78.4, 1.6, 81.6 }

local CAMPAIGN_DEFAULT_HEROES = { "hero_gerald", "hero_zefira", "hero_bolin" }

local CAMPAIGN_HERO_TEMPLATE = "group_selected_towers_desktop"
local CAMPAIGN_HERO_GROUP_ID = "group_hero_selected"
local CAMPAIGN_HERO_BUTTON_FMT = "button_selected_hero_%02d"
local CAMPAIGN_HERO_BUTTON_PATTERN = "^button_selected_hero_(%d+)$"

if #CAMPAIGN_SLOT_Y < CAMPAIGN_SLOTS then
	error(string.format("EHcamp: CAMPAIGN_SLOT_Y has %d positions for %d slots", #CAMPAIGN_SLOT_Y, CAMPAIGN_SLOTS))
end

local HERO_PARTY_TEMPLATE = "window_level_select"
local HERO_PARTY_INFO_ID = "group_mode_hero_party_info"
local HERO_PARTY_GROUP_ID = "group_equipped_heroes"
local HERO_PARTY_BG_ID = "image_equipped_towers_bg_03"
local HERO_PARTY_BUTTON_FMT = "button_equipped_slot_%02d"
local HERO_PARTY_BUTTON_PATTERN = "^button_equipped_slot_(%d+)$"
local HERO_PARTY_DEFAULT_STEP = 106.33

local HERO_PARTY_BASE = { "hero_gerald", "hero_zefira", "hero_bolin", "hero_connor" }

local HERO_PARTY_EXTRAS = { "hero_princess", "hero_malik" }

local HERO_PARTY_UNEQUIP_SLOTS = { 5, 6 }

local UNEQUIP_BUTTON_PATTERN = "^button_unequip_(%d+)$"

local function unequip_button_id(i)
	return string.format("button_unequip_%02d", i)
end

local UNEQUIP_BUTTON = {
	class = "GG5Button",
	default_image_name = "room_tower_image_button_minus_0001",
	focus_image_name = "room_tower_image_button_minus_0003",
	image_offset = { x = -19.3, y = -18.35 },
	hit_rect = { pos = { x = -24, y = -23 }, size = { x = 48, y = 46 } },
	pos = { x = 46, y = 48 },
	scale = { x = 0.4, y = 0.4 }
}

local function contains_value(list, value)
	for _, v in pairs(list) do
		if v == value then
			return true
		end
	end
	return false
end

local function round2(n)
	return math.floor(n * 100 + 0.5) / 100
end

local function find_by_id(node, id)
	if type(node) ~= "table" then
		return nil
	end

	for _, child in ipairs(node.children or {}) do
		if child.id == id then
			return child
		end

		local found = find_by_id(child, id)

		if found then
			return found
		end
	end

	return nil
end

local function hero_party_mode()
	return rawget(_G, "GAME_MODE_EXTRA_HEROES") or 6
end

local function patch_game_settings()
	local GS = require("game_settings")

	GS.number_of_heroes = CAMPAIGN_SLOTS

	local team = {}

	for _, hero in ipairs(GS.default_team or {}) do
		table.insert(team, hero)
	end

	for _, hero in ipairs(CAMPAIGN_DEFAULT_HEROES) do
		if #team >= CAMPAIGN_SLOTS then
			break
		end

		if not contains_value(team, hero) then
			table.insert(team, hero)
		end
	end

	GS.default_team = team

	return GS
end

local function is_hero_ext_allowed(hero, slot)
	local sm = rawget(_G, "screen_map")

	if not sm or type(sm.is_content_stage_unlocked) ~= "function" or not sm.progression_rewards or sm.total_stars == nil then
		return false
	end

	local ok, unlocked = pcall(sm.is_content_stage_unlocked, sm, hero, slot)

	if not ok or not unlocked then
		return false
	end

	local ok2, allowed = pcall(function()
		local psmod = package.loaded.platform_services or require("platform_services")
		local ud = sm.hero_data and sm.hero_data[hero]

		if ud and ud.iap and psmod and psmod.services and psmod.services.iap then
			local premium, exceptions = psmod.services.iap:is_premium()

			if not premium or premium and exceptions then
				local product = psmod.services.iap:get_product(hero)

				if not product or not product.owned then
					return false
				end
			end
		end

		return true
	end)

	return ok2 and allowed == true
end

local function fill_hero_party_team(slot)
	if type(slot) ~= "table" then
		return
	end

	if type(slot.team_for_mode) ~= "table" then
		slot.team_for_mode = {}
	end

	local mode = hero_party_mode()
	local team = slot.team_for_mode[mode]

	if type(team) ~= "table" then
		team = {}
		slot.team_for_mode[mode] = team
	end

	for i = #team, HERO_PARTY_SLOTS + 1, -1 do
		team[i] = nil
	end

	local last = 0

	for i = 1, HERO_PARTY_SLOTS do
		if team[i] ~= nil then
			last = i
		end
	end

	local hole = false

	for i = 1, last do
		if team[i] == nil then
			hole = true

			break
		end
	end

	if hole then
		local out = {}
		local n = 0

		for i = 1, last do
			if team[i] ~= nil then
				n = n + 1
				out[n] = team[i]
			end
		end

		slot.team_for_mode[mode] = out
		team = out
	end

	if type(slot.ehcamp_empty_party) == "table" then
		slot.ehcamp_empty_party = nil
		slot.ehcamp_party_max = #team
	end

	local saved_limit = tonumber(slot.ehcamp_party_max) or HERO_PARTY_SLOTS
	local target = math.min(HERO_PARTY_SLOTS, math.max(saved_limit, #team))

	local candidates = {}

	for _, hero in ipairs(HERO_PARTY_BASE) do
		table.insert(candidates, hero)
	end

	for _, hero in ipairs(HERO_PARTY_EXTRAS) do
		if is_hero_ext_allowed(hero, slot) then
			table.insert(candidates, hero)
		end
	end

	for i = 1, target do
		if not team[i] then
			for _, hero in ipairs(candidates) do
				if not contains_value(team, hero) then
					team[i] = hero

					break
				end
			end
		end
	end
end

local function get_storage()
	local storage = package.loaded.storage

	if type(storage) ~= "table" or type(storage.load_slot) ~= "function" then
		return nil
	end

	return storage
end

local function unequip_campaign_slot(idx)
	local storage = get_storage()

	if not storage then
		return false
	end

	local slot = storage:load_slot()
	local team = slot and slot.heroes and slot.heroes.team

	if type(team) ~= "table" or team[idx] == nil then
		return false
	end

	team[idx] = nil
	storage:save_slot(slot)

	return true
end

local function unequip_party_slot(i)
	local storage = get_storage()

	if not storage then
		return false
	end

	local slot = storage:load_slot()
	local mode = hero_party_mode()
	local team = slot and slot.team_for_mode and slot.team_for_mode[mode]

	if type(team) ~= "table" or team[i] == nil then
		return false
	end

	table.remove(team, i)
	slot.ehcamp_party_max = #team
	storage:save_slot(slot)

	return true
end

local function patch_storage()
	local storage = package.loaded.storage

	if not storage then
		local ok, loaded = pcall(require, "storage")

		if ok and type(loaded) == "table" then
			storage = loaded
		end
	end

	if not storage then
		log.error("storage module not available; Hero Party team normalization disabled")

		return false
	end

	if storage._ehcamp_load_hooked then
		return true
	end
	storage._ehcamp_load_hooked = true

	local original_load_slot = storage.load_slot

	function storage:load_slot(idx, force)
		local slot = original_load_slot(self, idx, force)

		if slot then
			fill_hero_party_team(slot)
		end

		return slot
	end

	return true
end

local function patch_campaign_template(t)
	local group = find_by_id(t, CAMPAIGN_HERO_GROUP_ID)

	if not group then
		return false
	end

	local buttons, max_idx, last = {}, 0, nil

	for _, child in ipairs(group.children or {}) do
		local sn = type(child.id) == "string" and child.id:match(CAMPAIGN_HERO_BUTTON_PATTERN)
		local idx = sn and tonumber(sn)

		if idx then
			buttons[idx] = child

			if idx > max_idx then
				max_idx, last = idx, child
			end
		end
	end

	if not last then
		return false
	end

	for i = 1, CAMPAIGN_SLOTS do
		if not buttons[i] then
			local b = table.deepclone(last)
			b.id = string.format(CAMPAIGN_HERO_BUTTON_FMT, i)
			table.insert(group.children, b)
			buttons[i] = b
		end
	end

	for i = 1, CAMPAIGN_SLOTS do
		local b = buttons[i]

		if b and b.pos then
			b.pos.y = CAMPAIGN_SLOT_Y[i]
		end
	end

	local extra = buttons[CAMPAIGN_SLOTS]

	if extra then
		if not find_by_id(extra, unequip_button_id(CAMPAIGN_SLOTS)) then
			local x = table.deepclone(UNEQUIP_BUTTON)

			x.id = unequip_button_id(CAMPAIGN_SLOTS)

			if type(extra.children) ~= "table" then
				extra.children = {}
			end

			table.insert(extra.children, x)
		end
	end

	return true
end

local function patch_hero_party_template(t)
	local info = find_by_id(t, HERO_PARTY_INFO_ID)

	if not info then
		return false
	end

	local group, bg = nil, nil

	for _, child in ipairs(info.children or {}) do
		if child.id == HERO_PARTY_GROUP_ID then
			group = child
		elseif child.id == HERO_PARTY_BG_ID then
			bg = child
		end
	end

	if not group then
		return false
	end

	local buttons, max_idx, last = {}, 0, nil
	local existing = 0
	local min_x, max_x
	local base_y = 0

	for _, child in ipairs(group.children or {}) do
		local sn = type(child.id) == "string" and child.id:match(HERO_PARTY_BUTTON_PATTERN)
		local idx = sn and tonumber(sn)

		if idx then
			buttons[idx] = child
			existing = existing + 1

			if idx > max_idx then
				max_idx, last = idx, child
			end

			local x = child.pos and child.pos.x or 0
			min_x = min_x and math.min(min_x, x) or x
			max_x = max_x and math.max(max_x, x) or x

			if child.pos and child.pos.y then
				base_y = child.pos.y
			end
		end
	end

	if not last then
		return false
	end

	for i = 1, HERO_PARTY_SLOTS do
		if not buttons[i] then
			local b = table.deepclone(last)
			b.id = string.format(HERO_PARTY_BUTTON_FMT, i)
			table.insert(group.children, b)
			buttons[i] = b
		end
	end

	local step, center

	if existing >= 2 and min_x and max_x and max_x > min_x then
		step = (max_x - min_x) / (existing - 1)
		center = (min_x + max_x) / 2
	else
		step = HERO_PARTY_DEFAULT_STEP
		center = last.pos and last.pos.x or 0
	end

	for i = 1, HERO_PARTY_SLOTS do
		local b = buttons[i]

		if not b.pos then
			b.pos = { x = 0, y = base_y }
		end
		b.pos.x = round2(center + (i - (HERO_PARTY_SLOTS + 1) / 2) * step)
		b.pos.y = base_y
	end

	if bg and bg.size and bg.anchor then
		local extra = (HERO_PARTY_SLOTS - existing) * step

		if extra > 0 then
			bg.size.x = bg.size.x + extra
			bg.anchor.x = bg.anchor.x + extra / 2
		end
	end

	for _, i in ipairs(HERO_PARTY_UNEQUIP_SLOTS) do
		local b = buttons[i]

		if b and not find_by_id(b, unequip_button_id(i)) then
			local x = table.deepclone(UNEQUIP_BUTTON)

			x.id = unequip_button_id(i)

			if type(b.children) ~= "table" then
				b.children = {}
			end

			table.insert(b.children, x)
		end
	end

	return true
end

local template_warned = {}

local function warn_template(key, msg)
	if template_warned[key] then
		return
	end
	template_warned[key] = true
	log.warning(msg)
end

local function hook_kui_db()
	local ok, kui_db = pcall(require, "klove.kui_db")

	if not ok or type(kui_db) ~= "table" then
		log.error("kui_db module not available; UI template hooks disabled")

		return false
	end

	if kui_db._ehcamp_hooked then
		return true
	end
	kui_db._ehcamp_hooked = true

	local original_get_table = kui_db.get_table

	function kui_db:get_table(name, ctx)
		local t = original_get_table(self, name, ctx)

		if not t then
			return t
		end

		if name == CAMPAIGN_HERO_TEMPLATE then
			if not patch_campaign_template(t) then
				warn_template(name, string.format("EHcamp: template '%s' has no '%s' hero buttons; 3rd campaign hero slot will not be shown", name, CAMPAIGN_HERO_GROUP_ID))
			end
		elseif name == HERO_PARTY_TEMPLATE then
			if not patch_hero_party_template(t) then
				warn_template(name, string.format("EHcamp: template '%s' has no '%s' group; Hero Party 5th/6th slots will not be shown", name, HERO_PARTY_INFO_ID))
			end
		end

		return t
	end

	return true
end

local ui_wired = false

local function click_sound()
	local S = rawget(_G, "S")

	if S and S.queue then
		S:queue("GUIButtonCommon")
	end
end

local function read_slot_for_ui()
	local storage = get_storage()
	if storage then
		local ok, slot = pcall(storage.load_slot, storage)
		if ok then
			return slot
		end
	end
end

local function configure_unequip_button(parent, index, has_hero, on_click)
	local button = parent:ci(unequip_button_id(index))
	if not button then
		return
	end

	button.hidden = not has_hero
	button.propagate_on_click = false
	button.down_bounce = false
	button.on_click = function()
		click_sound()
		on_click()
	end
end

local function wire_campaign_unequip()
	local BaseRoomView = rawget(_G, "BaseRoomView")

	if not BaseRoomView or BaseRoomView._ehcamp_unequip_hooked then
		return BaseRoomView ~= nil
	end
	BaseRoomView._ehcamp_unequip_hooked = true

	local original_refresh = BaseRoomView.refresh_selected_units

	function BaseRoomView:refresh_selected_units()
		original_refresh(self)

		if self.savegame_group ~= "heroes" then
			return
		end

		local slot = read_slot_for_ui()
		local team = slot and slot.heroes and slot.heroes.team
		local has_hero = type(team) == "table" and team[CAMPAIGN_SLOTS] ~= nil

		configure_unequip_button(self, CAMPAIGN_SLOTS, has_hero, function()
			if unequip_campaign_slot(CAMPAIGN_SLOTS) then
				log.info("EHcamp: unequipped campaign hero from slot %d", CAMPAIGN_SLOTS)
			end

			self:refresh_selected_units()
			if self.refresh_roster_upgrade_tree then
				self:refresh_roster_upgrade_tree()
			end
		end)

		local slot_button = self:get_selected_slot_button(CAMPAIGN_SLOTS)

		if slot_button then
			local icon = slot_button:ci("image_tower_icon")

			if icon then
				icon.hidden = not has_hero
			end

			local lock = slot_button:ci("image_equipped_unit_slot_locked_icon")

			if lock then
				lock.hidden = true
			end
		end
	end

	return true
end

local function wire_popup_unequip()
	local LevelSelect = rawget(_G, "GG5PopUpLevelSelect")

	if not LevelSelect or LevelSelect._ehcamp_unequip_hooked then
		return LevelSelect ~= nil
	end
	LevelSelect._ehcamp_unequip_hooked = true

	local original_show_mode = LevelSelect.show_mode

	function LevelSelect:show_mode(game_mode)
		original_show_mode(self, game_mode)

		if game_mode ~= hero_party_mode() then
			return
		end

		local info = self:ci(HERO_PARTY_INFO_ID)
		local equipped_group = info and info:ci(HERO_PARTY_GROUP_ID)

		if not equipped_group then
			return
		end

		local slot = read_slot_for_ui()
		local team = slot and slot.team_for_mode and slot.team_for_mode[game_mode]

		for _, i in ipairs(HERO_PARTY_UNEQUIP_SLOTS) do
			local slot_button = equipped_group.children and equipped_group.children[i]
			local has_hero = type(team) == "table" and team[i] ~= nil

			if slot_button then
				if not has_hero then
					slot_button._disabled = false

					local lock = slot_button:ci("image_equippe_hero_locked")

					if lock then
						lock.hidden = true
					end
				end

				local icon = slot_button:ci("image_equipped")

				if icon then
					icon.hidden = not has_hero
				end

				configure_unequip_button(slot_button, i, has_hero, function()
					if unequip_party_slot(i) then
						log.info("EHcamp: unequipped Hero Party hero from slot %02d", i)
						self:show_mode(game_mode)
					end
				end)
			end
		end
	end

	return true
end

local function try_wire_ui()
	if ui_wired then
		return
	end

	ui_wired = wire_campaign_unequip() and wire_popup_unequip()
end

local initialized = false

function M:init()
	if initialized then
		return
	end
	initialized = true

	patch_game_settings()
	patch_storage()

	if rawget(_G, "IS_DESKTOP") == false then
		log.warning("EHcamp %s is desktop-only; skipping UI template hooks", M.version)
	else
		hook_kui_db()
	end

	log.info("EHcamp %s loaded (campaign slots: %d, Hero Party slots: %d)", M.version, CAMPAIGN_SLOTS, HERO_PARTY_SLOTS)
end

function M:update()
	try_wire_ui()
end

return M
