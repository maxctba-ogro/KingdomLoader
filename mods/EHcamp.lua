-- EHcamp v2.1.0 - 3-Hero Campaign + 6-Hero Party (desktop only)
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
--      not grant paid or star-locked heroes early. The party size the player
--      reduced with the Unequip button (slot.ehcamp_party_max) is never
--      auto-grown again; equipping more heroes raises it.
--   3. Wraps kui_db:get_table to inject template elements in memory:
--      - "group_selected_towers_desktop": injects "button_selected_hero_03"
--        into "group_hero_selected" and redistributes the 3 hero slot buttons
--        inside the roster panel (y = -78.4 / 1.6 / 81.6).
--      - "window_level_select": injects "button_equipped_slot_05/06" into
--        the Hero Party "group_equipped_heroes", re-centers all 6 buttons
--        with the existing spacing and widens "image_equipped_towers_bg_03"
--        by the same amount.
--   4. Unequip buttons (new in v2.1.0): a small minus-style button on the
--      extra slots only (campaign slot 03 and Hero Party slots 05/06) that
--      removes that hero from the save and saves immediately. This replaces
--      the old external EHcamp_cleanup.lua helper: players can now return
--      their save to the vanilla layout from inside the game.
--      - The campaign slot button lives inside "button_selected_hero_03";
--        its click handler and visibility are wired by wrapping
--        BaseRoomView:initialize_selected_buttons / :refresh_selected_units
--        (lazy, retried from M:update until the view classes exist).
--      - The Hero Party buttons live inside "button_equipped_slot_05/06";
--        their handlers are wired by wrapping GG5PopUpLevelSelect:show_mode.
--      - The chosen Hero Party size after a removal is remembered in the
--        save as slot.ehcamp_party_max so the auto-fill does not grow the
--        party back; equipping more heroes raises it again.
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
	version = "2.1.0",
	name = "EHcamp",
	description = "3-Hero Campaign + 6-Hero Hero Party with Unequip buttons (desktop only)",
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
-- Unequip buttons (extra slots only)
----------------------------------------------------------------------

-- The only slots that get an unequip button: the ones EHcamp adds.
local HERO_PARTY_UNEQUIP_SLOTS = { 5, 6 }

local UNEQUIP_BUTTON_PATTERN = "^button_unequip_(%d+)$"

local function unequip_button_id(i)
	return string.format("button_unequip_%02d", i)
end

-- Visual: half-size copy of the vanilla "minus" button (button_level_up_minus
-- template), same room_tower art family as the hero slot buttons. Template
-- values are plain tables (kui_db env.v / env.r produce plain tables too).
-- NOTE: scale must be enforced at runtime (down_bounce = false on the created
-- button): GG5Button:initialize hardcodes down_bounce = true after the table
-- fields are applied, and its on_down/on_up/on_exit tween or force scale to 1,
-- which would resize the button on the first hover/click.
local UNEQUIP_BUTTON = {
	class = "GG5Button",
	default_image_name = "room_tower_image_button_minus_0001",
	focus_image_name = "room_tower_image_button_minus_0003",
	image_offset = { x = -19.3, y = -18.35 },
	hit_rect = { pos = { x = -24, y = -23 }, size = { x = 48, y = 46 } },
	pos = { x = 46, y = 48 },
	scale = { x = 0.4, y = 0.4 }
}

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

	-- Compact nil holes (heroes shift left): the battle deck builder iterates
	-- the team with ipairs (LU.deck_for_mode), so a hole would silently drop
	-- every hero after it from battles.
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

	-- Migrate saves from the previous per-slot marker format: the surviving
	-- party size becomes the target.
	if type(slot.ehcamp_empty_party) == "table" then
		slot.ehcamp_empty_party = nil
		slot.ehcamp_party_max = #team
	end

	-- Fill empty slots up to the player's chosen party size (defaults to all
	-- HERO_PARTY_SLOTS slots). Equipping more heroes through the vanilla
	-- roster flow raises the target automatically.
	local target = math.min(HERO_PARTY_SLOTS, math.max(tonumber(slot.ehcamp_party_max) or HERO_PARTY_SLOTS, #team))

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

----------------------------------------------------------------------
-- Unequip actions (remove the extra heroes from the save)
----------------------------------------------------------------------

local function get_storage()
	local storage = package.loaded.storage

	if type(storage) ~= "table" or type(storage.load_slot) ~= "function" then
		return nil
	end

	return storage
end

-- Removes the hero in the given campaign slot (heroes.team[idx]) from the
-- active save and saves immediately. The game never re-pads heroes.team, so
-- the removal persists (the slot then shows as locked in the Hero Room and
-- vanilla pick mode can fill it again at any time).
-- Uses team[idx] = nil (not table.remove) to keep array indices aligned with
-- visual slots; the UI and vanilla equip_unit handle nil holes correctly.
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

	-- idx is always the last slot (CAMPAIGN_SLOTS), so a trailing nil keeps
	-- the array safe: #team shrinks cleanly, ipairs stops right there and
	-- the vanilla pick flow can fill the slot again at any time.
	team[idx] = nil
	storage:save_slot(slot)

	return true
end

-- Removes the hero in Hero Party slot i from the active save and saves
-- immediately. The team array is kept contiguous (table.remove shifts the
-- remaining heroes left): battle deck building iterates the team with
-- ipairs, so a nil hole would drop every hero after it from battles.
-- slot.ehcamp_party_max records the party size the player chose, so the
-- load_slot auto-fill does not grow the party back; equipping more heroes
-- through the vanilla roster flow raises it again (see fill_hero_party_team).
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

	-- Unequip button on the extra (3rd) slot only. Idempotent: never added
	-- twice to a template override left over from an older EHcamp version.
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

	-- Unequip buttons on the extra slots (05/06) only. Idempotent.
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

----------------------------------------------------------------------
-- 4. Unequip button wiring (runtime view hooks, lazy)
----------------------------------------------------------------------

-- The view classes (BaseRoomView, GG5PopUpLevelSelect) are defined by the map
-- screen code, which may load after this mod's init. The wrappers are there-
-- fore installed from M:update() until they succeed; the flag makes the
-- per-frame cost zero afterwards.
local ui_wired = false

local function click_sound()
	local S = rawget(_G, "S")

	if S and S.queue then
		S:queue("GUIButtonCommon")
	end
end

-- Hero Room: called on every refresh (room init/show/changes). Re-attaches
-- the click handler and shows the button only while the extra campaign slot
-- holds a hero. Also forces the extra slot to show as "empty/available" (not
-- locked) when the hero is removed, because vanilla uses #team to decide
-- locked state and our nil hole shrinks #team.
local function wire_campaign_unequip()
	local BRV = rawget(_G, "BaseRoomView")

	if not BRV or BRV._ehcamp_unequip_hooked then
		return BRV ~= nil
	end
	BRV._ehcamp_unequip_hooked = true

	local original_refresh = BRV.refresh_selected_units

	function BRV:refresh_selected_units()
		original_refresh(self)

		if self.savegame_group ~= "heroes" then
			return
		end

		local ok, user_data = pcall(function()
			return get_storage():load_slot()
		end)
		local team = ok and user_data and user_data.heroes and user_data.heroes.team
		local has_hero = type(team) == "table" and team[CAMPAIGN_SLOTS] ~= nil

		-- Unequip button (✕) on the extra slot
		local xb = self:ci(unequip_button_id(CAMPAIGN_SLOTS))

		if xb then
			xb.hidden = not has_hero
			xb.propagate_on_click = false

			-- GG5Button hardcodes down_bounce = true in its initialize (after
			-- the template fields are applied) and its on_down/on_up/on_exit
			-- tween or force scale to 1, which would resize the button on the
			-- first hover/click. Keep the template scale untouched.
			xb.down_bounce = false

			function xb.on_click()
				click_sound()

				if unequip_campaign_slot(CAMPAIGN_SLOTS) then
					log.info("EHcamp: unequipped campaign hero from slot %d", CAMPAIGN_SLOTS)
				end

				self:refresh_selected_units()

				if self.refresh_roster_upgrade_tree then
					self:refresh_roster_upgrade_tree()
				end
			end
		end

		-- Sync the extra campaign slot visuals on every refresh. Vanilla
		-- refresh_selected_units treats i > #team as locked (set_locked does
		-- not clear the last portrait nor hide the template's lock icon),
		-- and its set_unit sets a new icon image without unhiding it, so we
		-- keep the hidden flags in sync here in both directions.
		local slot_btn = self:get_selected_slot_button(CAMPAIGN_SLOTS)

		if slot_btn then
			-- Hero portrait (UnitSelectionSlotButton uses image_tower_icon).
			local icon = slot_btn:ci("image_tower_icon")

			if icon then
				icon.hidden = not has_hero
			end

			-- Lock icon id used by the room slot buttons
			-- (UnitSelectionSlotButton:set_unit). The extra slot must never
			-- show as locked: it stays available for the vanilla pick flow.
			local lock = slot_btn:ci("image_equipped_unit_slot_locked_icon")

			if lock then
				lock.hidden = true
			end
		end
	end

	return true
end

-- Hero Party popup: show_mode runs on every popup open / mode switch and
-- rebuilds the equipped slot handlers, so this is the right place to wire the
-- 05/06 unequip buttons and update their visibility. Re-calling show_mode
-- after an unequip is the same refresh pattern the vanilla equip flow uses.
local function wire_popup_unequip()
	local PLS = rawget(_G, "GG5PopUpLevelSelect")

	if not PLS or PLS._ehcamp_unequip_hooked then
		return PLS ~= nil
	end
	PLS._ehcamp_unequip_hooked = true

	local original_show_mode = PLS.show_mode

	function PLS:show_mode(game_mode)
		original_show_mode(self, game_mode)

		if game_mode ~= hero_party_mode() then
			return
		end

		local info = self:ci(HERO_PARTY_INFO_ID)
		local eq = info and info:ci(HERO_PARTY_GROUP_ID)

		if not eq then
			return
		end

		local ok, user_data = pcall(function()
			return get_storage():load_slot()
		end)
		local team = ok and user_data and user_data.team_for_mode and user_data.team_for_mode[game_mode]

		for _, i in ipairs(HERO_PARTY_UNEQUIP_SLOTS) do
			local ch = eq.children and eq.children[i]
			local has_hero = type(team) == "table" and team[i] ~= nil

			if ch then
				-- Vanilla show_mode wires the equip on_click for every slot
				-- button, then turns empty ones off (ch._disabled = true and
				-- the lock image visible). The extra slots must stay
				-- clickable when empty so the vanilla roster flow can fill
				-- them again: keep the vanilla on_click and just revert that
				-- state (note the field is _disabled, as in vanilla).
				if not has_hero then
					ch._disabled = false

					local lock = ch:ci("image_equippe_hero_locked")

					if lock then
						lock.hidden = true
					end
				end

				-- Keep the portrait visibility in sync (set_image does not
				-- unhide it, and an emptied slot must not keep the last face).
				local icon = ch:ci("image_equipped")

				if icon then
					icon.hidden = not has_hero
				end

				-- Unequip button (✕) on the extra slots
				local xb = ch:ci(unequip_button_id(i))

				if xb then
					xb.hidden = not has_hero
					xb.propagate_on_click = false

					-- Keep the template scale: see wire_campaign_unequip.
					xb.down_bounce = false

					xb.on_click = function()
						click_sound()

						if unequip_party_slot(i) then
							log.info("EHcamp: unequipped Hero Party hero from slot %02d", i)

							self:show_mode(game_mode)
						end
					end
				end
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

-- The map-screen view classes load after init; keep trying (cheap no-op once
-- wired) until the unequip button handlers are installed.
function M:update()
	try_wire_ui()
end


return M
