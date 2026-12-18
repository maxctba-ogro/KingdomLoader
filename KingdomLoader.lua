-- Kingdom Loader | KR6 desktop
local log = require("klua.log"):new("KingdomLoader")
local signal = require("hump.signal")
local loader = {name="Kingdom Loader", version="0.1.0", mods={}}
local started, hooked

local function fail(entry, event, reason)
    entry.error = tostring(reason)
    log.error("[Kingdom Loader] %s / %s: %s",entry.name,event,entry.error)
end

local function dispatch(event,...)
    for _,entry in ipairs(loader.mods) do
        if not entry.error then
            local fn = entry.mod[event]
            if fn then
                local ok,err = pcall(fn,entry.mod,...)
                if not ok then fail(entry,event,err) end
            end
        end
    end
end

local function onStart(store)
    dispatch("game_start",store)
    if hooked == game then return end
    hooked = game
    local original = game.draw
    function game:draw(...)
        original(self,...)
        dispatch("draw")
    end
end

local function preserveSettings()
    local ioModule = require(require("features").storage_io or "storage_io_generic")
    local write = ioModule.write_file
    function ioModule:write_file(filename,data,...)
        if filename == "settings.lua" and type(data) == "table" then
            data.custom_script = "KingdomLoader"
        end
        return write(self,filename,data,...)
    end
end

function loader:init()
    if started then return end
    started = true
    local config = require("KingdomLoaderConfig")
    local seen = {}
    for _,spec in ipairs(config) do
        if spec.enabled and not seen[spec.name] then
            seen[spec.name] = true
            local entry = {name=spec.name}
            table.insert(self.mods,entry)
            local ok,result = pcall(require,"mods." .. spec.name)
            custom_script = self
            if ok and type(result) == "table" then
                entry.mod = result
            else
                fail(entry,"require",ok and "expected module table" or result)
            end
        end
    end
    preserveSettings()
    signal.register("game-start",onStart)
    dispatch("init")
    custom_script = self
end

for _,name in ipairs({"update","keypressed","mousepressed","gamepadpressed"}) do
    local event = name
    loader[event] = function(self,...) dispatch(event,...) end
end

custom_script = loader
return loader
