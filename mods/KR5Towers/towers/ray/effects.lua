local M={}
local function beam(g,x,y,u,v)
	for _,c in ipairs({{9,82,29,191,85},{4,185,87,255,230},{1.5,237,248,255,255}}) do
		g.setColor(c[2],c[3],c[4],c[5])
		g.setLineWidth(c[1])
		g.line(x,y,u,v)
	end
	g.circle("fill",u,v,3)
end
local function sheep(g,x,y)
	g.setColor(61,40,83,255)
	g.circle("fill",x,y,9)
	g.setColor(248,228,255,255)
	for i=0,5 do g.circle("fill",x+math.cos(i)*5,y+math.sin(i)*4,5) end
	g.setColor(57,32,73,255)
	g.circle("fill",x+7,y+2,5)
	g.setColor(255,255,255,255)
	g.circle("fill",x+8,y+3,1.4)
end
function M.draw(store)
	if not game or not game.game_scale or not store.entities then return end
	local g,c=love.graphics,game.camera
	local s=game.game_scale
	local x,y
	if c then
		x,y=game.screen_w/2-c.x*c.zoom,game.screen_h/2-c.y*c.zoom
		s=s*c.zoom
	else x,y=game.game_ref_origin.x,game.game_ref_origin.y end
	if store.world_offset then x,y=x+store.world_offset.x,y+store.world_offset.y end
	g.push("all")
	g.translate(x,y+REF_H*s)
	g.scale(s,-s)
	for _,e in pairs(store.entities) do
		if e.ray_targets and not e.ray_art then
			local u,v=e.pos.x,e.pos.y+({55,62,75,85})[e.tower.level]
			for _,target in ipairs(e.ray_targets) do
				if not store.entities[target.id] or target.health.dead then break end
				local p=target.pos
				local offset=target.unit and target.unit.hit_offset
				local a,b=p.x+(offset and offset.x or 0),p.y+(offset and offset.y or 10)
				beam(g,u,v,a,b)
				u,v=a,b
			end
		end
		if e.ray_sheep and not e.ray_original_art and not e.health.dead then sheep(g,e.pos.x,e.pos.y+12) end
	end
	g.pop()
end
return M

