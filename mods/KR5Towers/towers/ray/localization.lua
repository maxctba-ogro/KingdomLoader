local M={title="Eldritch Channeler (KR5)"}
local rows={
  en={"Channels a magic beam for four seconds, dealing increasing damage.","Chain Ray","The beam jumps to up to three more enemies.","Hits up to three extra targets for %d%% damage.","Mutation Hex","Every 20 seconds, turns a regular enemy into a sheep, halving its health and stripping its defenses. Click five times to kill it.","Slow","The beam reduces speed by 20%.","Channeling","The last two seconds deal 70% of the damage."},
  pt={"Canaliza um raio mágico por quatro segundos. O dano aumenta ao longo do ataque.","Raio em cadeia","O raio salta para até três outros inimigos.","Atinge até três alvos extras com %d%% do dano.","Maldição mutante","A cada 20 segundos, transforma um inimigo comum em ovelha, reduzindo sua vida à metade e removendo suas defesas. Clique cinco vezes para eliminá-la.","Lentidão","O raio reduz a velocidade em 20%.","Canalização","Os dois últimos segundos concentram 70% do dano."},
  es={"Canaliza un rayo mágico durante cuatro segundos y aumenta su daño progresivamente.","Rayo en cadena","El rayo salta a hasta tres enemigos más.","Golpea hasta tres objetivos adicionales con un %d%% del daño.","Maleficio mutante","Cada 20 segundos transforma a un enemigo común en oveja, reduciendo su salud a la mitad y eliminando sus defensas. Haz clic cinco veces para derrotarla.","Lentitud","El rayo reduce la velocidad un 20%.","Canalización","Los últimos dos segundos causan el 70% del daño."},
  fr={"Canalise un rayon magique pendant quatre secondes, avec des dégâts croissants.","Rayon en chaîne","Le rayon rebondit sur trois ennemis supplémentaires au maximum.","Touche jusqu’à trois cibles supplémentaires avec %d%% des dégâts.","Malédiction mutante","Toutes les 20 secondes, transforme un ennemi ordinaire en mouton, réduit sa vie de moitié et supprime ses défenses. Cliquez cinq fois pour l’éliminer.","Ralentissement","Le rayon réduit la vitesse de 20%.","Canalisation","Les deux dernières secondes infligent 70% des dégâts."},
  de={"Kanalisert vier Sekunden lang einen magischen Strahl mit steigendem Schaden.","Kettenstrahl","Der Strahl springt auf bis zu drei weitere Gegner über.","Trifft bis zu drei zusätzliche Ziele mit %d%% Schaden.","Mutationsfluch","Verwandelt alle 20 Sekunden einen normalen Gegner in ein Schaf, halbiert seine Lebenspunkte und entfernt seine Verteidigung. Fünf Klicks besiegen es.","Verlangsamung","Der Strahl verringert die Geschwindigkeit um 20%.","Kanalisierung","Die letzten zwei Sekunden verursachen 70% des Schadens."},
  ru={"Четыре секунды удерживает магический луч, постепенно увеличивая урон.","Цепной луч","Луч перескакивает ещё на трёх врагов.","Поражает до трёх дополнительных целей, нанося %d%% урона.","Проклятие мутации","Каждые 20 секунд превращает обычного врага в овцу, уменьшая её здоровье вдвое и снимая защиту. Пять нажатий убивают овцу.","Замедление","Луч снижает скорость на 20%.","Канализация","На последние две секунды приходится 70% урона."},
  ja={"4秒間魔法の光線を放ち、徐々にダメージを増やす。","連鎖光線","光線が追加で最大3体の敵に跳ね返る。","追加で最大3体に%d%%のダメージを与える。","変異の呪い","20秒ごとに通常の敵を羊に変え、体力を半分にして防御を取り除く。5回クリックすると倒せる。","減速","光線が移動速度を20%下げる。","魔力集中","最後の2秒でダメージの70%を与える。"},
  ko={"4초 동안 마법 광선을 발사하며 피해가 점점 증가한다.","연쇄 광선","광선이 최대 세 명의 추가 적에게 튕긴다.","최대 세 대상에게 %d%%의 피해를 준다.","변이 주술","20초마다 일반 적을 양으로 바꾸고 체력을 절반으로 줄이며 방어를 없앤다. 다섯 번 클릭하면 처치한다.","둔화","광선이 이동 속도를 20% 낮춘다.","집중","마지막 2초에 피해의 70%를 준다."},
  ["zh-Hans"]={"持续释放魔法光束四秒，伤害逐渐提高。","连锁光束","光束最多弹射到另外三个敌人。","最多攻击三个额外目标，造成%d%%伤害。","变异诅咒","每20秒将普通敌人变成绵羊，生命减半并移除防御。点击五次即可消灭。","减速","光束使速度降低20%。","引导","最后两秒造成70%的伤害。"},
  ["zh-Hant"]={"持續釋放魔法光束四秒，傷害逐漸提高。","連鎖光束","光束最多彈射到另外三個敵人。","最多攻擊三個額外目標，造成%d%%傷害。","變異詛咒","每20秒將普通敵人變成綿羊，生命減半並移除防禦。點擊五次即可消滅。","減速","光束使速度降低20%。","引導","最後兩秒造成70%的傷害。"}
}
function M.title_for(locale)
  return require("mods.KR5Towers.core.localization").title("ray",locale,M.title)
end
function M.text(locale)
  local r=rows[require("mods.KR5Towers.core.localization").language(locale)] or rows.en
  return r[1].." "..r[8],{
    skill_a={r[2],r[3],"chain",r[4]},skill_b={r[5],r[6],"sheep"},
    
  }
end
function M.strings(messages,locale)
  local description,skills=M.text(locale)
  local base="TOWER_RAY_KR5"
  messages[base.."_NAME"],messages[base.."_DESC"]=M.title_for(locale),description
  for level=1,4 do
    local p=base.."_"..level
    messages[p.."_NAME"]=M.title_for(locale).." "..level
    messages[p.."_DESCRIPTION"],messages[p.."_DESC"]=description,description
  end
  for name,skill in pairs(skills) do
    local p=base.."_4_"..name:upper()
    messages[p.."_NAME"],messages[p.."_DESCRIPTION"]=skill[1],skill[2]
  end
  local r=rows[require("mods.KR5Towers.core.localization").language(locale)] or rows.en
  local indices={7,8,9,10}
  for n=1,2 do
    local p=base.."_4_PASSIVE_"..n
    messages[p.."_NAME"],messages[p.."_DESCRIPTION"]=r[indices[n*2-1]],r[indices[n*2]]
  end
end
return M