-- Adds gold during active battles.
local M = {}
local battle
function M:game_start(store)
  battle = store
end
function M:game_end()
  battle = nil
end
function M:keypressed(key, repeated)
  if key ~= "f11" or repeated or not battle then return end
  if not game or game.store ~= battle or battle.game_outcome then return end
  if type(battle.player_gold) == "number" then
    battle.player_gold = battle.player_gold + 300
  end
end
return M
