local log = require("klua.log"):new("KingdomLoader")
local signal = require("hump.signal")
local loader = { name = "Kingdom Loader", version = "0.1.0", mods = {} }
local started, hooked_game

local function mark_failed(entry, event, reason)
	entry.error = tostring(reason)
	log.error("[Kingdom Loader] %s / %s: %s", entry.name, event, entry.error)
end

local function dispatch(event, ...)
	for _, entry in ipairs(loader.mods) do
		if not entry.error then
			local callback = entry.mod[event]
			if callback then
				local ok, err = pcall(callback, entry.mod, ...)
				if not ok then
					mark_failed(entry, event, err)
				end
			end
		end
	end
end

local function watch_entities()
	for _, entry in ipairs(loader.mods) do
		if not entry.error and entry.mod.entities_loaded then
			local db = require("entity_db")
			local original_load = db.load
			local function after_load(self, ...)
				dispatch("entities_loaded", self)
				return ...
			end
			function db:load(...)
				return after_load(self, original_load(self, ...))
			end
			-- The custom script may start after the initial database load.
			if db.entities and next(db.entities) then
				dispatch("entities_loaded", db)
			end
			return
		end
	end
end

local function on_game_start(store)
	dispatch("game_start", store)
	if hooked_game == game then
		return
	end
	hooked_game = game
	local original_destroy = game.destroy
	if original_destroy then
		function game:destroy(...)
			local function after_destroy(...)
				dispatch("game_end")
				return ...
			end
			return after_destroy(original_destroy(self, ...))
		end
	end
	local original_draw = game.draw
	function game:draw(...)
		original_draw(self, ...)
		dispatch("draw")
	end
end

local function preserve_settings()
	local storage_io = require(require("features").storage_io or "storage_io_generic")
	local original_write = storage_io.write_file
	function storage_io:write_file(filename, data, ...)
		if filename == "settings.lua" and type(data) == "table" then
			data.custom_script = "KingdomLoader"
		end
		return original_write(self, filename, data, ...)
	end
end

local function load_mod(self, name)
	local entry = { name = name }
	table.insert(self.mods, entry)
	local ok, result = pcall(require, "mods." .. name)
	custom_script = self
	if ok and type(result) == "table" then
		entry.mod = result
	else
		mark_failed(entry, "require", ok and "expected module table" or result)
	end
end

function loader:init()
	if started then
		return
	end
	started = true
	local config = require("KingdomLoaderConfig")
	local seen = {}
	for _, spec in ipairs(config) do
		if spec.enabled and not seen[spec.name] then
			seen[spec.name] = true
			load_mod(self, spec.name)
		end
	end
	preserve_settings()
	signal.register("game-start", on_game_start)
	dispatch("init")
	watch_entities()
	custom_script = self
end

for _, name in ipairs({ "update", "keypressed", "mousepressed", "gamepadpressed" }) do
	local event = name
	loader[event] = function(self, ...)
		dispatch(event, ...)
	end
end

custom_script = loader
return loader

