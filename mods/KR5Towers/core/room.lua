-- Read-only Tower Room entries for innate attack properties.
local M={}
local traits={
 royal_archers={"physical","range"},paladin_covenant={"soldiers","physical"},
 arcane_wizard={"magic","range"},tricannon={"area","burst"},
 ballista={"burst","physical"},arborean_emissary={"vulnerability","magic"},
 demon_pit={"soldiers","explosion"},flamespitter={"true_damage","range"},
 rocket_gunners={"modes","physical"},barrel={"area","range"},
 dark_elf={"physical","range"},dwarf={"soldiers","physical"},
 elven_stargazers={"magic","range"},hermit_toad={"modes","slow"},
 sparking_geode={"bounce","true_damage"},necromancer={"skeletons","magic"},
 ghost={"soldiers","true_damage"},pandas={"true_damage"},dragons={"slow","magic"}
}
local words={
 en={physical="Physical damage|Basic attacks deal physical damage.",magic="Magic damage|Basic attacks deal magic damage.",true_damage="True damage|Basic attacks ignore armor.",range="Attack range|Attacks enemies within the tower's range.",area="Area damage|Basic attacks can hit enemies in an area.",burst="Multiple shots|Fires several projectiles in a volley.",bounce="Chain attack|The attack bounces between nearby enemies.",slow="Slowing attack|Basic attacks slow affected enemies.",vulnerability="Vulnerability|Attacks make enemies more vulnerable to damage.",soldiers="Soldiers|Deploys soldiers to block enemies.",skeletons="Raise skeletons|Enemies killed by the tower can rise as skeletons.",modes="Attack modes|Switch between the tower's available attack modes.",explosion="Explosive damage|Defeated demons explode and damage nearby enemies."},
 pt={physical="Dano físico|Os ataques básicos causam dano físico.",magic="Dano mágico|Os ataques básicos causam dano mágico.",true_damage="Dano verdadeiro|Os ataques básicos ignoram armadura.",range="Alcance|Ataca inimigos dentro do alcance da torre.",area="Dano em área|Os ataques básicos podem atingir inimigos em uma área.",burst="Rajada|Dispara vários projéteis em uma sequência.",bounce="Ataque em cadeia|O ataque ricocheteia entre inimigos próximos.",slow="Ataque lento|Os ataques básicos desaceleram os inimigos atingidos.",vulnerability="Vulnerabilidade|Os ataques tornam os inimigos mais vulneráveis a dano.",soldiers="Soldados|Posiciona soldados para bloquear inimigos.",skeletons="Erguer esqueletos|Inimigos mortos pela torre podem virar esqueletos.",modes="Modos de ataque|Alterna entre os modos de ataque da torre.",explosion="Dano explosivo|Demônios derrotados explodem e ferem inimigos próximos."},
 es={physical="Daño físico|Los ataques básicos causan daño físico.",magic="Daño mágico|Los ataques básicos causan daño mágico.",true_damage="Daño verdadero|Los ataques básicos ignoran la armadura.",range="Alcance|Ataca enemigos dentro del alcance de la torre.",area="Daño en área|Los ataques básicos pueden golpear enemigos en un área.",burst="Ráfaga|Dispara varios proyectiles seguidos.",bounce="Ataque en cadena|El ataque rebota entre enemigos cercanos.",slow="Ralentización|Los ataques básicos ralentizan a los enemigos afectados.",vulnerability="Vulnerabilidad|Los ataques hacen a los enemigos más vulnerables al daño.",soldiers="Soldados|Despliega soldados para bloquear enemigos.",skeletons="Invocar esqueletos|Los enemigos muertos por la torre pueden convertirse en esqueletos.",modes="Modos de ataque|Alterna entre los modos de ataque de la torre.",explosion="Daño explosivo|Los demonios derrotados explotan y dañan a enemigos cercanos."},
 fr={physical="Dégâts physiques|Les attaques de base infligent des dégâts physiques.",magic="Dégâts magiques|Les attaques de base infligent des dégâts magiques.",true_damage="Dégâts bruts|Les attaques de base ignorent l'armure.",range="Portée|Attaque les ennemis à portée de la tour.",area="Dégâts de zone|Les attaques de base peuvent toucher une zone.",burst="Rafale|Tire plusieurs projectiles à la suite.",bounce="Attaque en chaîne|L'attaque rebondit entre les ennemis proches.",slow="Ralentissement|Les attaques de base ralentissent les ennemis touchés.",vulnerability="Vulnérabilité|Les attaques rendent les ennemis plus vulnérables.",soldiers="Soldats|Déploie des soldats pour bloquer les ennemis.",skeletons="Squelettes|Les ennemis tués par la tour peuvent devenir des squelettes.",modes="Modes d'attaque|Alterne entre les modes d'attaque de la tour.",explosion="Explosion|Les démons vaincus explosent et blessent les ennemis proches."},
 de={physical="Physischer Schaden|Basisangriffe verursachen physischen Schaden.",magic="Magischer Schaden|Basisangriffe verursachen magischen Schaden.",true_damage="Reiner Schaden|Basisangriffe ignorieren Rüstung.",range="Reichweite|Greift Gegner in der Reichweite des Turms an.",area="Flächenschaden|Basisangriffe können Gegner in einem Bereich treffen.",burst="Salve|Feuert mehrere Geschosse nacheinander ab.",bounce="Kettenangriff|Der Angriff springt zwischen nahen Gegnern über.",slow="Verlangsamung|Basisangriffe verlangsamen getroffene Gegner.",vulnerability="Verwundbarkeit|Angriffe machen Gegner anfälliger für Schaden.",soldiers="Soldaten|Setzt Soldaten ein, um Gegner aufzuhalten.",skeletons="Skelette erheben|Vom Turm getötete Gegner können zu Skeletten werden.",modes="Angriffsmodi|Wechselt zwischen den Angriffsmodi des Turms.",explosion="Explosionsschaden|Besiegte Dämonen explodieren und verletzen nahe Gegner."},
 ru={physical="Физический урон|Обычные атаки наносят физический урон.",magic="Магический урон|Обычные атаки наносят магический урон.",true_damage="Чистый урон|Обычные атаки игнорируют броню.",range="Дальность|Атакует врагов в пределах радиуса башни.",area="Урон по области|Обычные атаки могут поражать врагов в области.",burst="Залп|Выпускает несколько снарядов подряд.",bounce="Цепная атака|Атака перескакивает между ближайшими врагами.",slow="Замедление|Обычные атаки замедляют поражённых врагов.",vulnerability="Уязвимость|Атаки повышают урон, получаемый врагами.",soldiers="Солдаты|Размещает солдат для блокирования врагов.",skeletons="Призыв скелетов|Убитые башней враги могут стать скелетами.",modes="Режимы атаки|Переключает режимы атаки башни.",explosion="Взрывной урон|Погибшие демоны взрываются и ранят врагов рядом."},
 ja={physical="物理ダメージ|通常攻撃は物理ダメージを与える。",magic="魔法ダメージ|通常攻撃は魔法ダメージを与える。",true_damage="固定ダメージ|通常攻撃は防御を無視する。",range="射程|塔の射程内の敵を攻撃する。",area="範囲攻撃|通常攻撃は範囲内の敵に命中する。",burst="連射|複数の弾を連続で発射する。",bounce="連鎖攻撃|攻撃が近くの敵に跳ね返る。",slow="減速|通常攻撃は命中した敵を減速させる。",vulnerability="弱体化|攻撃は敵の被ダメージを増加させる。",soldiers="兵士|兵士を配置して敵を足止めする。",skeletons="骸骨召喚|塔が倒した敵は骸骨になることがある。",modes="攻撃モード|塔の攻撃モードを切り替える。",explosion="爆発|倒れた悪魔は爆発して周囲の敵にダメージを与える。"},
 ko={physical="물리 피해|기본 공격이 물리 피해를 줍니다.",magic="마법 피해|기본 공격이 마법 피해를 줍니다.",true_damage="고정 피해|기본 공격은 방어력을 무시합니다.",range="사거리|탑의 사거리 안에 있는 적을 공격합니다.",area="범위 피해|기본 공격이 범위 안의 적을 공격합니다.",burst="연사|여러 발의 투사체를 연속 발사합니다.",bounce="연쇄 공격|공격이 근처 적 사이에서 튕깁니다.",slow="둔화|기본 공격이 맞은 적을 느리게 합니다.",vulnerability="취약|공격이 적이 받는 피해를 증가시킵니다.",soldiers="병사|병사를 배치해 적을 막습니다.",skeletons="해골 소환|탑에 쓰러진 적이 해골이 될 수 있습니다.",modes="공격 모드|탑의 공격 모드를 전환합니다.",explosion="폭발|쓰러진 악마가 폭발해 주변 적에게 피해를 줍니다."},
 ["zh-Hans"]={physical="物理伤害|普通攻击造成物理伤害。",magic="魔法伤害|普通攻击造成魔法伤害。",true_damage="真实伤害|普通攻击无视护甲。",range="攻击范围|攻击塔的范围内的敌人。",area="范围伤害|普通攻击可击中范围内的敌人。",burst="连射|连续发射多个投射物。",bounce="连锁攻击|攻击在附近敌人间弹跳。",slow="减速|普通攻击使命中的敌人减速。",vulnerability="易伤|攻击使敌人受到更多伤害。",soldiers="士兵|部署士兵阻挡敌人。",skeletons="召唤骷髅|被塔击杀的敌人可能变成骷髅。",modes="攻击模式|切换塔的攻击模式。",explosion="爆炸|被击败的恶魔会爆炸并伤害附近敌人。"},
 ["zh-Hant"]={physical="物理傷害|普通攻擊造成物理傷害。",magic="魔法傷害|普通攻擊造成魔法傷害。",true_damage="真實傷害|普通攻擊無視護甲。",range="攻擊範圍|攻擊塔的範圍內的敵人。",area="範圍傷害|普通攻擊可擊中範圍內的敵人。",burst="連射|連續發射多個投射物。",bounce="連鎖攻擊|攻擊在附近敵人間彈跳。",slow="減速|普通攻擊使命中的敵人減速。",vulnerability="易傷|攻擊使敵人受到更多傷害。",soldiers="士兵|部署士兵阻擋敵人。",skeletons="召喚骷髏|被塔擊殺的敵人可能變成骷髏。",modes="攻擊模式|切換塔的攻擊模式。",explosion="爆炸|被擊敗的惡魔會爆炸並傷害附近敵人。"}
}
-- Center the visible atlas quad inside the hexagonal skill frame.
function M.center_passive(source,target)
 target=target or {size={100,100},ref_scale=(REF_H or 768)/768}
 local sw=(source.f_quad and source.f_quad[3]) or (source.size[1]-source.trim[1]-source.trim[3])
 local sh=(source.f_quad and source.f_quad[4]) or (source.size[2]-source.trim[2]-source.trim[4])
 if sw<=0 or sh<=0 then return source end
 local w,h=target.size[1],target.size[2]
 local scale=math.min(w*0.78/sw,h*0.78/sh)
 local dx,dy=(w/scale-sw)/2,(h/scale-sh)/2
 local out={}
 for k,v in pairs(source) do out[k]=v end
 out.size={w/scale,h/scale}
 out.trim={dx,dy,dx,dy}
 out.ref_scale=(target.ref_scale or 1)*scale
 return out
end
function M.decorate(upgrades,mapping,prefix,icon,active)
 for name,slot in pairs(mapping) do
  if slot>active then
   local n=slot-active
   local entry=upgrades[name]
   entry.title_key=prefix.."_PASSIVE_"..n.."_NAME"
   entry.description_key=prefix.."_PASSIVE_"..n.."_DESCRIPTION"
   local id=icon:match("^icon_room_tower_(.+)_kr5$")
   entry.img,entry.enc_icon=id and ("kr5_"..id.."_passive_"..n) or icon,slot
  end
 end
end
function M.strings(messages,id,locale)
 local list=traits[id]
 if not list then return end
 local lang=require("mods.KR5Towers.core.localization").language(locale)
 local dict=words[lang] or words.en
 for n,key in ipairs(list) do
  local title,desc=(dict[key] or words.en[key]):match("^(.-)|(.*)$")
  local p="TOWER_"..id:upper().."_KR5_4_PASSIVE_"..n
  messages[p.."_NAME"],messages[p.."_DESCRIPTION"]=title,desc
 end
end
return M