-- Hero Damage Overlay for KR6
local M = {}
local stats, visible, drag = {}, true, nil
local x, y, width, height = 20, 80, 440, 360
local slots = {"basic", "skill_a", "skill_b", "skill_c", "ultimate", "talent_1", "talent_2", "other"}
local suffix = {"", "SKILL_A_1", "SKILL_B_1", "SKILL_C_1", "ULT", "TALENT_1", "TALENT_2"}
local i18n = require("i18n")
local function ui(pt,en)
    if i18n.current_locale == "pt" then return pt end
    return en
end

-- These scripts credit the hero directly, even after the casting animation ends.
local origins = setmetatable({}, {__mode="k"})
local wrappedDB
local creators = {}
local function trackOrigins()
    local db = require("entity_db")
    local scripts = package.loaded.scripts_game or {}
    creators = {}
    for name, slot in pairs({
        controller_princess_skill_c=4, mod_princess_ulti_lock=5,
        decal_oni_skill_c=4, bullet_hero_myriath_skill_a=2,
    }) do
        local script = scripts[name]
        if script and script.update then creators[script.update] = slot end
    end
    if wrappedDB == db or not debug or not debug.getinfo then return end
    local create = db.create_entity
    function db:create_entity(template)
        local e = create(self,template)
        if template == "damage" and e then
            local caller = debug.getinfo(2,"f")
            if caller then origins[e] = creators[caller.func] end
        end
        return e
    end
    wrappedDB = db
end
local aliases = {
    hero_oni = {attack_strong=6},
    hero_connor = {slash=2},
    hero_osnir = {stampede=4},
    hero_faustus = {breath=3},
    hero_malik = {stun=3, instakill=4},
    hero_ashbite = {breath=2, sneeze=3, feeding_attack=4},
    hero_bolin = {mortarskill=2, powershoot=4},
    hero_drakkan = {clone=4},
}
local function title(s)
    -- Lua's string.lower only handles ASCII. Include Latin-1 accented letters.
    local function latin(c, n)
        local b = c:byte(2)
        if b >= n and b <= n+30 and b ~= n+23 then
            return string.char(195,b+(n == 128 and 32 or -32))
        end
        return c
    end
    s = s:gsub("_"," "):lower():gsub("\195[\128-\158]",function(c) return latin(c,128) end)
    return (s:gsub("[^%s%-]+",function(word)
        if word:byte() == 195 then return latin(word:sub(1,2),160)..word:sub(3) end
        return word:gsub("^%l",string.upper)
    end))
end

-- Some effects (notably aura_oni_ult) are spawned without a source ID.
local effectOwners = {
    aura_illiana_ult_fire_stream="hero_illiana", aura_illiana_ult_ground_fire="hero_illiana",
    bullet_illiana_basic="hero_illiana", bullet_illiana_dragon_basic="hero_illiana",
    bullet_illiana_skill_a="hero_illiana", decal_illiana_dragon="hero_illiana",
    aura_oni_ult="hero_oni", decal_zefira_ultimate_spear="hero_zefira",
    decal_ignus_hit_skill_c="hero_ignus", hero_osnir_stampede_unit="hero_osnir",
    hero_osnir_ulti_unit="hero_osnir", aura_myriath_ult="hero_myriath",
}
local heroes = {}
local function effectOwner(store, source)
    local key = source and effectOwners[source.template_name]
    if not key then return end
    local cached = heroes[key]
    if cached and store.entities[cached.id] == cached then return cached end
    for _,e in pairs(store.entities) do
        if e.template_name == key and e.hero then
            heroes[key] = e
            return e
        end
    end
end

local function owner(store, entity)
    for i = 1, 8 do
        if not entity then break end
        if entity.hero then return entity end
        local id = entity.id_illiana or entity.source_id or (entity.bullet and entity.bullet.source_id)
            or (entity.modifier and entity.modifier.source_id)
            or (entity.aura and entity.aura.source_id) or entity.owner_id
        entity = store.entities[id]
    end
end

-- Sparky's dive deals damage directly. His other attacks use bullets or fire auras.
local illianaSlots = {
    bullet_illiana_basic=1, bullet_illiana_dragon_basic=1,
    bullet_illiana_skill_a=2, bullet_illiana_skill_b=3,
    decal_illiana_dragon=4,
    aura_illiana_ult_fire_stream=5, aura_illiana_ult_ground_fire=5,
}
local basicAnimations = {
    attack=true, melee=true, shoot=true, melee_attack=true, range_attack=true,
    attack_melee=true, attack_range=true, basic_ranged=true,
}
local function classify(hero, source, d)
    if origins[d] then return origins[d] end
    if hero.template_name == "hero_illiana" and source and illianaSlots[source.template_name] then
        return illianaSlots[source.template_name]
    end
    local skills = hero.hero.skills or {}
    local direct = hero == source
    local sprite = direct and hero.render and hero.render.sprites and hero.render.sprites[1]
    local name = d.skill_name or (source and (source.skill_name or source.ability_name))
        or (sprite and sprite.name) or (not direct and source and source.template_name) or ""
    name = tostring(name):lower()
    local token = ("_" .. name .. "_"):gsub("_skill_0([123])_", "_skill_%1_")
    for i = 2, 7 do
        local skill = skills[slots[i]]
        if token:find("_" .. slots[i] .. "_", 1, true)
            or (i <= 4 and token:find("_skill_" .. (i-1) .. "_", 1, true))
            or (skill and (skill.bullet == name or (skill.key and token:find("_" .. skill.key:lower() .. "_", 1, true)))) then
            return i
        end
    end
    if token:find("_ulti_") or token:find("_ult_") then return 5 end
    for key, index in pairs(aliases[hero.template_name] or {}) do
        if token:find("_" .. key .. "_", 1, true) then return index end
    end
    -- A direct hit may also be a delayed effect credited to the hero.
    if direct then
        if basicAnimations[name] or name:match("^attack_%d+$") or name:match("^attack_[ab]$") then
            return 1
        end
        return 8
    end
    for _, attack in ipairs(hero.ranged and hero.ranged.attacks or {}) do
        if attack.bullet == name then return 1 end
    end
    return 8
end

local function record(store, d)
    if not d.damage_applied or d.damage_applied <= 0 then return end
    local source = store.entities[d.source_id]
    local hero = owner(store, store.entities[d.xp_dest_id]) or owner(store, source) or effectOwner(store,source)
    if not hero then return end
    local key = hero.template_name
    local row = stats[key]
    if not row then
        row = {name=_(key:upper() .. "_NAME",title((key:gsub("^hero_", "")))), total=0}
        stats[key] = row
    end
    local index = classify(hero, source, d)
    local part = row[index]
    if not part then
        local skill = (hero.hero.skills or {})[slots[index]]
        local label = ui("Outros danos","Other damage")
        if index == 1 then
            label = ui("Ataque básico","Auto-attack")
        elseif suffix[index] then
            local fallback = skill and skill.key and title(skill.key) or label
            label = _(key:upper() .. "_" .. suffix[index] .. "_TITLE",fallback)
            if index <= 4 then label = label:gsub(" I$","") end
            label = title(label)
        end
        part = {label=label, total=0, hits=0}
        row[index] = part
    end
    row.total = row.total + d.damage_applied
    part.total = part.total + d.damage_applied
    part.hits = part.hits + 1
end

-- Keep completed runs in memory. A restart can reuse the same store.
local history, selected, active, result = {}, 0, nil, nil
local levelAtStart,notice = nil,0
local function finish(store, won)
    if store == active and not result then
        result = {rows=stats, level=levelAtStart, won=won}
    end
end
local events = require("hump.signal")
events.register("game-victory",function(store) finish(store,true) end)
events.register("game-defeat",function(store) finish(store,false) end)

local function beginBattle(store)
    -- A restart can replace the level index before the next game-start.
    if active and not result and next(stats) then
        finish(active,nil)
    end
    if result then
        history[2],history[1] = history[1],result
    end
    selected,active,result = 0,store,nil
    levelAtStart,notice = store.level_idx,0
    stats,drag = {},nil
end

local function arrowX(older)
    return older and x+8 or x+width-46
end

local function navigate(mx,my)
    if my < y+5 or my > y+35 then return false end
    for _,older in ipairs({true,false}) do
        local left = arrowX(older)
        if mx >= left and mx <= left+38 then
            if #history == 0 then
                notice = 3
            else
                selected = (selected + (older and 1 or -1)) % (#history+1)
            end
            drag = nil
            return true
        end
    end
    return false
end

local function caption()
    if notice > 0 then return ui("Sem histórico nesta sessão","No history this session") end
    local item = history[selected] or result
    local label = ui("Atual","Live")
    if item then
        local prefix = selected == 0 and "" or "-"..selected.."  "
        local level = item.level and ui("Fase ","Level ")..item.level.."  " or ""
        local status = item.won and ui("Vitória","Victory") or ui("Derrota","Defeat")
        if item.won == nil then status = ui("Interrompida","Interrupted") end
        label = prefix..level..status
    end
    if not item and active and active.level_idx then label = label.."  /  "..ui("Fase ","Level ")..active.level_idx end
    return label.."  ("..(selected+1).."/"..(#history+1)..")"
end
-- Health removes the previous tick's results before applying new damage.
local collector = {}
function collector:on_update(dt, ts, store)
    if result or store ~= active then return end
    for _, d in ipairs(store.damage_queue) do record(store, d) end
end

local function reset()
    stats, drag = {}, nil
end

local function clamp()
    local w,h = love.graphics.getDimensions()
    width,height = math.min(width,w),math.min(height,h)
    x,y = math.max(0,math.min(x,w-width)),math.max(0,math.min(y,h-height))
end

local font
local function draw()
    if not visible then return end
    clamp()
    local g = love.graphics
    g.push("all")
    g.origin()
    g.setScissor()
    if not font then
        font = g.newFont(15)
        if font.setFallbacks then font:setFallbacks(g.getFont()) end
    end
    g.setFont(font)
    local rows,count,total = {},0,0
    local hits,damage = ui("ACERTOS","HITS"),ui("DANO","DAMAGE")
    local hitW,dmgW = font:getWidth(hits),font:getWidth(damage)
    local view = history[selected]
    for _,row in pairs(view and view.rows or stats) do
        rows[#rows+1] = row
        total = total + row.total
        count = count+1
        row.amount = string.format("%.0f",row.total)
        dmgW = math.max(dmgW,font:getWidth(row.amount))
        for i=1,#slots do
            local part = row[i]
            if part then
                count = count+1
                hitW = math.max(hitW,font:getWidth(tostring(part.hits)))
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.total == b.total then return a.name < b.name end
        return a.total > b.total
    end)
    local amount = string.format("%.0f",total)
    dmgW = math.max(dmgW,font:getWidth(amount))
    local function percent(value)
        local s = string.format("%.1f%%",total > 0 and value*100/total or 0)
        if i18n.current_locale == "pt" then s = s:gsub("%.",",") end
        return s
    end
    local line = math.min(font:getHeight()+10,(height-100)/(1+math.max(1,count)))
    local right = x+width-14
    local pctW = math.min(font:getWidth("100,0%"),width*.16)
    dmgW,hitW = math.min(dmgW,width*.20),math.min(hitW,width*.18)
    local dmgRight = right-pctW-10
    local hitRight = dmgRight-dmgW-10
    local nameW = hitRight-hitW-x-24
    local function cell(value,left,top,w,h,align)
        local size = font:getWidth(value)
        local scale = math.min(1,w/math.max(1,size),(h-1)/font:getHeight())
        if scale <= 0 then return end
        if align then left = left-size*scale end
        g.print(value,math.floor(left),math.floor(top+(h-font:getHeight()*scale)/2),0,scale,scale)
    end
    g.setColor(13,21,32,232)
    g.rectangle("fill",x,y,width,height,7,7)
    g.setColor(81,119,144,255)
    g.setLineWidth(1)
    g.rectangle("line",x,y,width,height,7,7)
    local function arrow(older,enabled)
        local left = arrowX(older)
        if enabled then g.setColor(39,91,105,255) else g.setColor(32,44,56,255) end
        g.rectangle("fill",left,y+5,38,30,5,5)
        if enabled then g.setColor(120,245,209,255) else g.setColor(111,132,150,255) end
        local dx = older and 4 or -4
        g.setLineWidth(2)
        g.line(left+19+dx,y+14,left+19-dx,y+20,left+19+dx,y+26)
        g.setLineWidth(1)
    end
    arrow(true,#history > 0)
    arrow(false,#history > 0)
    local label = caption()
    g.setColor(221,236,249,255)
    cell(label,x+math.max(52,(width-font:getWidth(label))/2),y,width-104,40)
    local columns = y+40
    g.setColor(168,204,231,255)
    cell(ui("HERÓI / HABILIDADE","HERO / ABILITY"),x+14,columns,nameW,28)
    cell(hits,hitRight,columns,hitW,28,true)
    cell(damage,dmgRight,columns,dmgW,28,true)
    cell("%",right,columns,pctW,28,true)
    local top = columns+28
    g.setColor(65,51,32,255)
    g.rectangle("fill",x+5,top,width-10,line,3,3)
    g.setColor(255,219,149,255)
    cell(ui("TOTAL GERAL","TOTAL"),x+14,top,nameW,line)
    cell(amount,dmgRight,top,dmgW,line,true)
    cell(percent(total),right,top,pctW,line,true)
    top = top+line
    for _,row in ipairs(rows) do
        g.setColor(30,58,76,255)
        g.rectangle("fill",x+5,top,width-10,line,3,3)
        g.setColor(107,232,195,255)
        cell(row.name,x+14,top,nameW,line)
        cell(row.amount,dmgRight,top,dmgW,line,true)
        cell(percent(row.total),right,top,pctW,line,true)
        top = top+line
        for i=1,#slots do
            local part = row[i]
            if part then
                g.setColor(218,228,239,255)
                cell(part.label,x+26,top,nameW-12,line)
                g.setColor(153,182,201,255)
                cell(tostring(part.hits),hitRight,top,hitW,line,true)
                g.setColor(255,219,149,255)
                cell(string.format("%.0f",part.total),dmgRight,top,dmgW,line,true)
                cell(percent(part.total),right,top,pctW,line,true)
                top = top+line
            end
        end
    end
    g.setColor(160,192,214,255)
    if count == 0 then cell(ui("Aguardando dano...","Waiting for damage..."),x+14,top,width-28,line) end
    local controls = ui("H Ocultar","H Hide")
    if selected == 0 and not result then controls = controls..ui("   R Zerar","   R Reset") end
    cell(controls,x+14,y+height-32,width-48,32)
    for offset=7,19,6 do
        g.line(x+width-offset,y+height-5,x+width-5,y+height-offset)
    end
    g.pop()
end
local function inside(mx,my)
    return visible and mx >= x and mx <= x+width and my >= y and my <= y+height
end

function M:game_start(store)
    beginBattle(store)
    heroes = {}
    trackOrigins()
    local systems = game.simulation.systems_on_update
    for i, sys in ipairs(systems) do
        if sys.name == "health" then
            if systems[i+1] ~= collector then table.insert(systems,i+1,collector) end
            break
        end
    end
end
function M:draw() draw() end
function M:update(dt)
    if notice > 0 then notice = math.max(0,notice-dt) end
    local outcome = active and active.game_outcome
    if not result and type(outcome) == "table" and type(outcome.victory) == "boolean" then
        finish(active,outcome.victory)
    end
    if not drag then return end
    if not love.mouse.isDown(1) then drag = nil return end
    local mx,my = love.mouse.getPosition()
    if drag.resize then
        local w,h = love.graphics.getDimensions()
        width = math.min(w-x,math.max(300,mx-x+drag.dx))
        height = math.min(h-y,math.max(150,my-y+drag.dy))
    else
        x,y = mx-drag.x,my-drag.y
    end
    clamp()
end

function M:mousepressed(mx,my,button)
    if button == 1 and inside(mx,my) then
        if navigate(mx,my) then return end
        local dx,dy = x+width-mx,y+height-my
        if dx <= 26 and dy <= 26 then
            drag = {resize=true,dx=dx,dy=dy}
        elseif my <= y+68 then
            drag = {x=mx-x,y=my-y}
        end
    elseif button == 3 then
        visible, drag = not visible, nil
    end
end

function M:keypressed(key, repeated)
    if repeated then return end
    if key == "h" then visible, drag = not visible, nil end

    if key == "r" and selected == 0 and not result then reset() end
end

return M
