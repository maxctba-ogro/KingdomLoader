-- The UI page and selection voice stay available on the map. Battle assets
-- are released once, when game:destroy() finishes.
local M = {}

function M.release_audio(sound, owned)
	for file, id in pairs(owned) do
		local pool = sound.sources[file]
		if pool then
			for _, source in pairs(pool) do source:stop() end
			sound.sources[file],sound.source_uses[file] = nil,nil
		end
		sound.sounds[id],sound.sound_extras[id] = nil,nil
		owned[file] = nil
	end
end

function M.release_animations(db, definitions, group)
	if db.db then
		for key,animation in pairs(definitions) do
			if db.db[key]==animation then db.db[key]=nil end
		end
	end
	-- animation_db:unload also clears the shared main/all groups.
	if KR_NATIVE then require("krn").ani_db_unload({group}) end
end

return M
