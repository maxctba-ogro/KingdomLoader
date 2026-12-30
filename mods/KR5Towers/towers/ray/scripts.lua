local cfg=require("mods.KR5Towers.towers.ray.balance")
local E,U,S=require("entity_db"),require("utils"),require("sound_db")
local M={}
local art=require("mods.KR5Towers.towers.ray.visuals")
local function distance(a,b)
	local x,y=a.x-b.x,a.y-b.y
	return x*x+y*y
end
function M.walk(e,store)
	local SU=require("script_utils")
	local clicks=0
	while not e.health.dead do
		if e.ui.clicked then
			e.ui.clicked=nil
			clicks=clicks+1
		end
		if clicks>=e.clicks_to_destroy then
			e.health.hp=0
			coroutine.yield()
		elseif e.unit.is_stunned then
			U.animation_start(e,"idle",nil,store.tick_ts,-1,1)
			coroutine.yield()
		else
			SU.y_enemy_walk_until_blocked(store,e,true,function() return e.ui.clicked end)
		end
	end
	SU.y_enemy_death(store,e)
end
local function mutate(e,t)
	if t.ray_art and E.entities.mod_ray_kr5_ground then
		local flying=bit.band(e.vis.flags,F_FLYING)~=0
		local mod=E:create_entity(flying and "mod_ray_kr5_flying" or "mod_ray_kr5_ground")
		mod.modifier.target_id,mod.modifier.source_id=e.id,t.id
		simulation:queue_insert_entity(mod)
		return
	end
	local h=e.health
	e.ray_sheep=true
	e.ray_original_art=t.ray_art~=nil
	h.hp_max=math.max(1,math.ceil(h.hp_max/2))
	h.hp=math.min(h.hp_max,math.ceil(h.hp/2))
	h.armor,h.magic_armor=0,0
	if e.motion then e.motion.max_speed=28 end
	if e.ui then e.ui.can_click,e.ui.clicked=true,nil end
	local watch=E:create_entity("controller_ray_kr5_sheep")
	watch.target_id,watch.source_id=e.id,t.id
	simulation:queue_insert_entity(watch)
end
function M.sheep(watch,store)
	local e=store.entities[watch.target_id]
	local clicks=0
	local x,y,started=nil,nil,store.tick_ts
	local function pose(name,flip)
		local s=watch.render.sprites[1]
		if s.name~=name or s.flip_x~=flip then U.animation_start(watch,name,flip,store.tick_ts,-1,1) end
	end
	if watch.render then watch.render.sprites[2].ts=started end
	while e and store.entities[e.id]==e and not e.health.dead do
		if watch.render then
			watch.pos.x,watch.pos.y=e.pos.x,e.pos.y
			local dx,dy=e.pos.x-(x or e.pos.x),e.pos.y-(y or e.pos.y)
			local name="idle"
			if math.abs(dx)+math.abs(dy)>0.001 then
				name=math.abs(dy)>math.abs(dx)*1.5 and (dy>0 and "walk_up" or "walk_down") or "walk"
			end
			pose(name,dx<0)
			x,y=e.pos.x,e.pos.y
			watch.render.sprites[2].hidden=store.tick_ts-started>=16/30
		end
		if e.render then
			for _,sprite in ipairs(e.render.sprites) do sprite.hidden=true end
		end
		if e.ui and e.ui.clicked then
			e.ui.clicked=nil
			clicks=clicks+1
			if clicks==5 then
				local d=E:create_entity("damage")
				d.source_id,d.target_id=watch.source_id,e.id
				d.damage_type,d.value=DAMAGE_INSTAKILL,e.health.hp
				table.insert(store.damage_queue,d)
				clicks=0
			end
		end
		coroutine.yield()
	end
	if watch.render and x and e.health.dead then
		local now=store.tick_ts
		watch.render.sprites[2].hidden=true
		U.animation_start(watch,"death",false,now,1,1)
		while store.tick_ts-now<12/30 do coroutine.yield() end
	end
	simulation:queue_remove_entity(watch)
end
local function channel(t,store,primary,rank,base,voices)
    local start=store.tick_ts
    local links,used={},{}
    t.ray_targets={}
    local function attach(e)
        local i=#links+1
        links[i]={enemy=e,ts=store.tick_ts,next_search=store.tick_ts+0.1,
            cycles=0,done=0,raw=math.ceil(base*(i==1 and 1 or cfg.chain.mult[rank]))}
        t.ray_targets[i],used[e.id]=e,true
    end
    local function drop(i)
        for j=#links,i,-1 do
            used[links[j].enemy.id]=nil
            links[j],t.ray_targets[j]=nil,nil
        end
    end
    attach(primary)
    while #links>0 and not t.tower.blocked do
        local now=store.tick_ts
        voices()
        for i,link in ipairs(links) do
            local e=link.enemy
            local origin=i==1 and t.pos or links[i-1].enemy.pos
            local reach=(i==1 and t.attacks.range or cfg.chain.range)+cfg.extra
            if store.entities[e.id]~=e or e.health.dead or distance(origin,e.pos)>reach^2 then
                drop(i)
                break
            end
            while link.cycles<16 and now+0.00001>=link.ts+(link.cycles+1)*cfg.interval do
                link.cycles=link.cycles+1
                local tier=math.ceil(link.cycles/4)
                local amount=math.floor(link.raw*cfg.weights[tier]/400)
                local d=E:create_entity("damage")
                d.source_id,d.target_id,d.xp_dest_id=t.id,e.id,t.id
                d.damage_type,d.value,d.track_damage=bit.bor(DAMAGE_MAGICAL,DAMAGE_ONE_SHIELD_HIT),amount,true
                table.insert(store.damage_queue,d)
                link.done=link.done+U.predict_damage(e,d)
                if link.cycles%4==0 then
                    local sum=0
                    for k=1,tier do sum=sum+cfg.weights[k] end
                    local probe=E:create_entity("damage")
                    probe.source_id,probe.target_id,probe.damage_type=t.id,e.id,d.damage_type
                    probe.value=math.floor(link.raw*sum/100)
                    local missing=U.predict_damage(e,probe)-link.done
                    probe.value=link.raw*cfg.weights[tier]/100
                    if missing>0 or U.predict_damage(e,probe)==0 then
                        probe.value,probe.damage_type=missing>0 and math.floor(missing) or 1,DAMAGE_TRUE
                        probe.track_damage,probe.xp_dest_id=true,t.id
                        table.insert(store.damage_queue,probe)
                        if missing>0 then link.done=link.done+U.predict_damage(e,probe) end
                    end
                end
                local slow=E:create_entity("mod_ray_kr5_slow")
                slow.modifier.source_id,slow.modifier.target_id,slow.modifier.level=t.id,e.id,1
                simulation:queue_insert_entity(slow)
            end
        end
        if #links==0 then break end
        local last=links[#links]
        if rank>0 and #links<4 and now>last.next_search and now<start+4 then
            local p=last.enemy.pos
            local best,dist=nil,math.huge
            for _,e in pairs(U.find_enemies_in_range(store.entities,p,0,cfg.chain.range,F_RANGED,F_NIGHTMARE) or {}) do
                local r=distance(p,e.pos)
                if not used[e.id] and not e.health.dead and r<dist then best,dist=e,r end
            end
            if best then attach(best) else last.next_search=last.next_search+0.25 end
        end
        if last.cycles==16 or now>=start+4+(#links-1)*(0.1+4/30) then break end
        art.frame(t,now)
        coroutine.yield()
    end
    t.ray_targets=nil
end
local function animate(t,name,now,target)
	local sid=t.render.sid_shooter
	local up=target and target.pos.y>t.pos.y+40
	U.animation_start(t,name..(up and "up" or ""),target and target.pos.x<t.pos.x or false,now,-1,sid)
end
function M.update(t,store)
	local a=t.attacks.list[1]
	local ready,hex=store.tick_ts+math.max(0,cfg.shared_min_cooldown-cfg.cooldown),0
	local sounds=t.ray_sounds or {}
	local function voices()
		if not t.powers then return end
		for _,p in pairs(t.powers) do
			if p.changed and p.sound then S:queue(p.sound) p.changed=nil end
		end
	end
	while true do
		voices()
		local now=store.tick_ts
		art.frame(t,now)
		local powers=t.powers
		if not t.tower.blocked and now>ready then
			if powers and powers.sheep and powers.sheep.level>0 and now>=hex then
				local victim=U.find_foremost_enemy(store.entities,t.pos,0,cfg.sheep.range,false,
					F_POLYMORPH,F_BOSS+F_MINIBOSS+F_NIGHTMARE+((t.ray_art and E.entities.mod_ray_kr5_ground) and 0 or F_FLYING),function(e) return not e.ray_sheep and e.health.hp>=2 end)
				if victim then
					art.hex(t,now)
					if sounds.TowerRayMutationHexCast then S:queue(sounds.TowerRayMutationHexCast) end
					hex=now+cfg.sheep.cooldown
					if t.ray_art then
						while store.tick_ts-now<0.3 and store.entities[victim.id]==victim and not victim.health.dead do
							art.projectile(t,victim,(store.tick_ts-now)/0.3)
							coroutine.yield()
						end
						art.projectile(t,victim,1)
						now=store.tick_ts
					end
					if store.entities[victim.id]==victim and not victim.health.dead and victim.health.hp>=2 then
						mutate(victim,t)
						if t.ray_art then coroutine.yield() now=store.tick_ts end
						ready=now+cfg.shared_min_cooldown
					end
				end
			end
			local enemy=now>ready and U.find_foremost_enemy(store.entities,t.pos,0,t.attacks.range,false,a.vis_flags,a.vis_bans)
			if enemy and not t.tower.blocked then
				local attack_started,start=now,now
				local rank=powers and powers.chain and powers.chain.level or 0
                if t.ray_art then art.begin(t,now,enemy) else animate(t,"shootloop",now,enemy) end
                while store.tick_ts-now+0.00001<cfg.basic_windup and not t.tower.blocked and not enemy.health.dead and store.entities[enemy.id]==enemy do
                    if t.ray_art then art.frame(t,store.tick_ts) end
                    coroutine.yield()
                end
                start=store.tick_ts
                if t.ray_art then art.channel(t,start) end
				local fired=not t.tower.blocked and not enemy.health.dead and store.entities[enemy.id]==enemy
				if fired then S:queue(sounds.TowerRayBasicAttackCast or "TowerScholarMageBasicAttack") end
				if fired then channel(t,store,enemy,rank,a.damage_min*(t.tower.damage_factor or 1),voices) end
                if fired and sounds.TowerRayBasicAttackOffset then S:queue(sounds.TowerRayBasicAttackOffset) end
				if t.ray_art then art.finish(t,store.tick_ts) else animate(t,"idle",store.tick_ts) end
				ready=attack_started+cfg.shared_min_cooldown
			elseif now>ready then ready=now+0.1 end
		end
		coroutine.yield()
	end
end
return M





