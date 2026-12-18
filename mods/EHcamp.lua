-- EHcamp v2.0.0 - 3-Hero Campaign + 6-Hero Party (desktop only)
-- Kingdom Loader edition
--
-- Everything happens at boot in M:init():
--   1. Patches GS.number_of_heroes = 3 and appends "hero_bolin" to
--      GS.default_team (fallback team) without replacing existing entries.
--   2. Wraps storage:load_slot to normalize slot.team_for_mode[6] (Hero Party):
--      trims > 6 entries and fills empty slots up to 6. The vanilla four
--      defaults are always allowed; the extra heroes ("hero_princess",
--      "hero_malik") are only auto-filled when unlocked/owned according to
--      screen_map:is_content_stage_unlocked / IAP ownership, so the mod does
--      not grant paid or star-locked heroes early.
--   3. Wraps kui_db:get_table to inject template elements in memory:
--      - "group_selected_towers_desktop": injects "button_selected_hero_03"
--        into "group_hero_selected" and redistributes the 3 hero slot buttons
--        inside the roster panel (y = -78.4 / 1.6 / 81.6).
--      - "window_level_select": injects "button_equipped_slot_05/06" into
--        the Hero Party "group_equipped_heroes", re-centers all 6 buttons
--        with the existing spacing and widens "image_equipped_towers_bg_03"
--        by the same amount.
--
-- All hooks are idempotent: repeated init or leftover template overrides from
-- older EHcamp versions (already containing the extra buttons) are detected,
-- repositioned and never duplicated.
--
-- Game reference (3.00.018):
--   GS.number_of_heroes read at kr6/kviews_screen_map_game.lua:5052,5060
--   Hero room buttons/loops at kr6/kviews_screen_map_game.lua:2948+
--   Hero Party popup is dynamic (loops eq.children / team_for_mode[6]):
--   kr6/kviews_screen_map_game.lua:10194+ (show_mode), storage:load_slot
--   (all/storage.lua:249-444), storage:equip_unit (all/storage.lua:473-490),
--   battle uses full team via LU.deck_for_mode (all/level_utils.lua:60-110).

local log = require("klua.log"):new("EHcamp")

local M = {
	version = "2.0.0",
	name = "EHcamp",
	description = "3-Hero Campaign + 6-Hero Hero Party (desktop only)",
}

local CAMPAIGN_SLOTS = 3
local HERO_PARTY_SLOTS = 6

----------------------------------------------------------------------
-- Campaign (3 hero slots)
----------------------------------------------------------------------

-- Vertical positions (y) of the hero slot buttons inside group_hero_selected.
-- Vanilla buttons: y = -49.6 and 52.8. Spacing 80 keeps all 3 inside the
-- panel frame (same tested layout as EHmod v1.2.0).
local CAMPAIGN_SLOT_Y = { -78.4, 1.6, 81.6 }

-- Canonical fallback team used when a save has no/invalid team: existing
-- GS.default_team entries are preserved, missing ones are appended up to 3.
local CAMPAIGN_DEFAULT_HEROES = { "hero_gerald", "hero_zefira", "hero_bolin" }

local CAMPAIGN_HERO_TEMPLATE = "group_selected_towers_desktop"
local CAMPAIGN_HERO_GROUP_ID = "group_hero_selected"
local CAMPAIGN_HERO_BUTTON_FMT = "button_selected_hero_%02d"
local CAMPAIGN_HERO_BUTTON_PATTERN = "^button_selected_hero_(%d+)$"

if #CAMPAIGN_SLOT_Y < CAMPAIGN_SLOTS then
	error(string.format("EHcamp: CAMPAIGN_SLOT_Y has %d positions for %d slots", #CAMPAIGN_SLOT_Y, CAMPAIGN_SLOTS))
end

----------------------------------------------------------------------
-- Hero Party (6 hero slots)
----------------------------------------------------------------------

local HERO_PARTY_TEMPLATE = "window_level_select"
local HERO_PARTY_INFO_ID = "group_mode_hero_party_info"
local HERO_PARTY_GROUP_ID = "group_equipped_heroes"
local HERO_PARTY_BG_ID = "image_equipped_towers_bg_03"
local HERO_PARTY_BUTTON_FMT = "button_equipped_slot_%02d"
local HERO_PARTY_BUTTON_PATTERN = "^button_equipped_slot_(%d+)$"
local HERO_PARTY_DEFAULT_STEP = 106.33

-- The vanilla slot_template.lua already pre-equips these 4 heroes for Hero
-- Party (kr6/data/slot_template.lua:317-322); they are always valid defaults.
local HERO_PARTY_BASE = { "hero_gerald", "hero_zefira", "hero_bolin", "hero_connor" }

-- Candidates for the new 5th/6th slots. Only auto-equipped when unlocked
-- (premium progression stars) and not IAP-locked (see README).
local HERO_PARTY_EXTRAS = { "hero_princess", "hero_malik" }

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------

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

----------------------------------------------------------------------
-- 1. Game settings patch (campaign: 3 slots)
----------------------------------------------------------------------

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

----------------------------------------------------------------------
-- 2. Hero Party team normalization (via storage:load_slot hook)
----------------------------------------------------------------------

-- Same rules as BaseRoomView:content_lock_state / is_iap_locked
-- (kr6/kviews_screen_map_game.lua:4102-4130, sequels/screen_map.lua:2900-2930).
-- Returns true only when the hero is confirmed available for this slot.
local function is_hero_ext_allowed(hero, slot)
	local sm = rawget(_G, "screen_map")

	if not sm or type(sm.is_content_stage_unlocked) ~= "function" or not sm.progression_rewards or sm.total_stars == nil then
		-- screen_map not initialized yet: defer filling extras to a later load.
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

	-- Trim entries beyond the 6 supported slots (e.g. old/corrupt saves).
	for i = #team, HERO_PARTY_SLOTS + 1, -1 do
		team[i] = nil
	end

	local candidates = {}

	for _, hero in ipairs(HERO_PARTY_BASE) do
		table.insert(candidates, hero)
	end

	for _, hero in ipairs(HERO_PARTY_EXTRAS) do
		if is_hero_ext_allowed(hero, slot) then
			table.insert(candidates, hero)
		end
	end

	for i = 1, HERO_PARTY_SLOTS do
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

----------------------------------------------------------------------
-- 3. Template injection via kui_db (idempotent)
----------------------------------------------------------------------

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

	-- Clone the last existing button for any missing slot (05, 06, holes).
	for i = 1, HERO_PARTY_SLOTS do
		if not buttons[i] then
			local b = table.deepclone(last)
			b.id = string.format(HERO_PARTY_BUTTON_FMT, i)
			table.insert(group.children, b)
			buttons[i] = b
		end
	end

	-- Keep the template's own spacing/center so the layout adapts if the game
	-- changes the vanilla button positions.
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

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local initialized = false

function M:init()
	if initialized then
		return
	end
	initialized = true

	-- Runs before the map screen is created: HeroRoomView and the level
	-- select popup read GS.number_of_heroes / load templates at view init.
	patch_game_settings()
	patch_storage()

	if rawget(_G, "IS_DESKTOP") == false then
		log.warning("EHcamp %s is desktop-only; skipping UI template hooks", M.version)
	else
		hook_kui_db()
	end


	log.info("EHcamp %s loaded (campaign slots: %d, Hero Party slots: %d)", M.version, CAMPAIGN_SLOTS, HERO_PARTY_SLOTS)
end


return M
