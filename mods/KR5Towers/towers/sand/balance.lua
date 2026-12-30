return {
	price = {80,120,170,260},
	stats = {damage=6, range=5, cooldown=8},
	basic = {
		damage_min={3,6,10,18}, damage_max={5,10,16,26}, range={145,155,170,180},
		cooldown=0.8, windup={10,9,9,9}, speed=360, bounces={1,2,3,4},
		bounce_range=140, speed_mult=1.25, damage_mult=0.6,
	},
	gold = {
		price={250,250,250}, cooldown={8,8,8}, damage={56,118,184}, reward={4,8,12},
		bounces=4, windup=17, chance=1,
	},
	blade = {
		price={200,200,200}, cooldown={16,16,16}, damage_min={6,10,13}, damage_max={10,16,19},
		duration={3,4,5}, range=200, min_targets=2, radius=40, interval=0.25,
		slow=0.75, slow_duration=0.5, speed=240, launch={30/30,33/30},
	},
}
