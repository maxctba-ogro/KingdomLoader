-- Description, skill text and rank-specific battle tooltips.
-- followed by the two rank-specific battle tooltips.
local rows = {
	en={"Blades ricochet between nearby enemies.","Bounty Hunt","Kills with the golden blade earn extra gold.","Whirling Doom","Two spinning blades damage ground enemies and slow them by 25%.","Ricochet","Each tower level adds one more bounce.","Swift Blades","The blade gains speed with each bounce.","%d physical damage. Each kill grants %d extra gold.","Two blades last %d s. Each deals %d–%d physical damage every 0.25 s and slows enemies by 25%% for 0.5 s."},
	pt={"Lâminas que ricocheteiam entre vários inimigos.","Caça à recompensa","Cada abate com a lâmina dourada rende ouro extra.","Redemoinho","Duas lâminas giratórias causam dano e reduzem a velocidade dos inimigos terrestres em 25%.","Ricochete","Cada nível da torre acrescenta um ricochete.","Lâminas velozes","A velocidade aumenta a cada ricochete.","%d de dano físico. Cada abate rende %d de ouro extra.","Duas lâminas por %d s. Cada uma causa %d–%d de dano físico a cada 0,25 s e reduz a velocidade em 25%% por 0,5 s."},
	es={"Las cuchillas rebotan entre enemigos cercanos.","Cazarrecompensas","Cada baja con la cuchilla dorada otorga oro adicional.","Remolino","Dos cuchillas dañan y ralentizan un 25% a los enemigos terrestres.","Rebote","Cada nivel añade un rebote.","Cuchillas veloces","Cada rebote aumenta la velocidad.","%d de daño físico. Cada baja otorga %d de oro adicional.","Dos cuchillas durante %d s. Cada una inflige %d–%d de daño físico cada 0,25 s y ralentiza un 25%% durante 0,5 s."},
	fr={"Les lames rebondissent entre les ennemis proches.","Chasse aux primes","Chaque ennemi tué par la lame dorée rapporte de l’or.","Tourbillon","Deux lames blessent les ennemis au sol et les ralentissent de 25 %.","Ricochet","Chaque niveau ajoute un rebond.","Lames rapides","Chaque rebond accélère la lame.","%d dégâts physiques. Chaque élimination rapporte %d pièces d’or en plus.","Deux lames pendant %d s. Chacune inflige %d–%d dégâts physiques toutes les 0,25 s et ralentit de 25 %% pendant 0,5 s."},
	de={"Klingen prallen zwischen nahen Gegnern ab.","Kopfgeldjagd","Jeder Todesstoß der goldenen Klinge bringt zusätzliches Gold.","Wirbelsturm","Zwei Klingen verletzen Bodengegner und verlangsamen sie um 25 %.","Abpraller","Jede Stufe gewährt einen weiteren Abpraller.","Schnelle Klingen","Jeder Abpraller erhöht das Tempo.","%d physischer Schaden. Jeder Todesstoß bringt %d zusätzliches Gold.","Zwei Klingen für %d s. Jede verursacht alle 0,25 s %d–%d physischen Schaden und verlangsamt Gegner für 0,5 s um 25 %%."},
	ru={"Клинки отскакивают от ближайших врагов.","Охота за головами","Золотой клинок приносит золото за убийства.","Вихрь","Два клинка наносят урон наземным врагам и замедляют их на 25%.","Рикошет","Каждый уровень добавляет один рикошет.","Быстрые клинки","С каждым отскоком скорость растёт.","Физический урон: %d. Дополнительное золото за убийство: %d.","Два клинка на %d с. Каждый наносит %d–%d физического урона каждые 0,25 с и замедляет на 25%% на 0,5 с."},
	ja={"刃が近くの敵の間を跳ね返る。","賞金稼ぎ","黄金の刃で敵を倒すと追加のゴールドを獲得する。","旋風","2枚の刃が地上の敵を攻撃し、移動速度を25%下げる。","跳弾","レベルごとに跳ね返る回数が1回増える。","高速の刃","跳ね返るたびに加速する。","物理ダメージ%d。敵を倒すたびにゴールドを%d追加で獲得。","2枚の刃が%d秒間回転。各刃は0.25秒ごとに%d～%dの物理ダメージを与え、0.5秒間移動速度を25%%下げる。"},
	ko={"칼날이 주변 적 사이를 튕깁니다.","현상금 사냥","황금 칼날로 적을 처치하면 추가 골드를 얻습니다.","회오리","칼날 두 개가 지상 적에게 피해를 주고 이동 속도를 25% 낮춥니다.","도탄","레벨마다 한 번 더 튕깁니다.","빠른 칼날","튕길 때마다 빨라집니다.","물리 피해 %d. 처치할 때마다 추가 골드 %d 획득.","칼날 두 개가 %d초 동안 회전합니다. 각각 0.25초마다 물리 피해 %d~%d을 주고 0.5초 동안 이동 속도를 25%% 낮춥니다."},
	["zh-Hans"]={"飞刃在附近敌人之间弹射。","赏金猎杀","金色飞刃击杀敌人可获得额外金币。","旋风斩","两把旋转飞刃对地面敌人造成伤害并减速25%。","弹射","每级增加一次弹射。","疾速飞刃","每次弹射都会加速。","造成%d点物理伤害，每次击杀额外获得%d金币。","两把飞刃旋转%d秒，每把每0.25秒造成%d至%d点物理伤害，并减速25%%，持续0.5秒。"},
	["zh-Hant"]={"飛刃在附近敵人之間彈射。","賞金獵殺","金色飛刃擊殺敵人可獲得額外金幣。","旋風斬","兩把旋轉飛刃對地面敵人造成傷害並減速25%。","彈射","每級增加一次彈射。","疾速飛刃","每次彈射都會加速。","造成%d點物理傷害，每次擊殺額外獲得%d金幣。","兩把飛刃旋轉%d秒，每把每0.25秒造成%d至%d點物理傷害，並減速25%%，持續0.5秒。"},
}
local M={title="Dune Sentinels (KR5)"}
function M.title_for(locale)
  return require("mods.KR5Towers.core.localization").title("sand",locale,M.title)
end
function M.text(locale)
	local r=rows[locale] or rows[require("mods.KR5Towers.core.localization").language(locale)] or rows.en
	return r[1].." "..r[9],{
		skill_a={r[2],r[3],"skill_gold",r[10]},
		skill_b={r[4],r[5],"skill_big_blade",r[11]},
		
	}
end
function M.strings(messages,locale)
  local description,skills=M.text(locale)
  local base="TOWER_SAND_KR5"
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
  local indices={6,7,8,9}
  for n=1,2 do
    local p=base.."_4_PASSIVE_"..n
    messages[p.."_NAME"],messages[p.."_DESCRIPTION"]=r[indices[n*2-1]],r[indices[n*2]]
  end
end
return M