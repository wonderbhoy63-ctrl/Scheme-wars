class_name Shops
extends RefCounted
## Walk up to any shop front on the real map and press SHOP.
## What you can do depends on the kind of shop (ids from tools/osm/shop_names.py):
## eat, drink, buy clothes, get a trim, have a bet, work out, or rob the till.

const PUB := 0
const CHIPPY := 1
const TAKEAWAY := 2
const CAFE := 3
const BAKERY := 4
const CORNER := 5
const BOOKIES := 6
const HAIR := 7
const PHARMACY := 9
const BANK := 10
const CHARITY := 11
const FASHION := 12
const GYM := 17

const MENUS := {
	PUB: [["Pint o' heavy", 4.50, 10], ["Wee dram", 5.00, 8], ["Packet o' crisps", 1.20, 6]],
	CHIPPY: [["Fish supper", 9.50, 50], ["Steak pie supper", 10.00, 55], ["Deep-fried Mars bar", 3.00, 20], ["Pickled onion", 0.80, 3]],
	TAKEAWAY: [["Munchy box", 8.00, 60], ["Spice bag", 7.50, 45], ["Doner meat an' chips", 7.00, 45]],
	CAFE: [["Square sausage roll", 3.50, 25], ["Big plate o' porridge", 4.00, 35], ["Tea, milk, two sugars", 1.80, 8]],
	BAKERY: [["Sausage roll", 1.30, 15], ["Steak bake", 2.10, 20], ["Empire biscuit", 1.20, 8], ["Yum yum", 1.00, 6]],
	CORNER: [["Girder (glass bottle)", 1.50, 20], ["Tunnock's-ish teacake", 0.60, 5], ["Meal deal", 4.00, 30]],
	PHARMACY: [["Paracetamol and a Lucozade", 3.50, 40]],
}

const HEALTHY := ["Big plate o' porridge", "Meal deal"]


static func open(shop: Array) -> void:
	var kid: int = shop[1]
	var nm: String = shop[2]
	var opts: Array = []
	var acts: Array = []
	if MENUS.has(kid):
		for item in MENUS[kid]:
			opts.append("%s  £%.2f" % [item[0], item[1]])
			acts.append(_buy_food.bind(nm, item))
	match kid:
		FASHION, CHARITY:
			opts.append("Browse the clothes")
			acts.append(Wardrobe.open_shop.bind(nm, kid))
		HAIR:
			opts.append("Fresh skin fade  £12")
			acts.append(_haircut.bind(nm))
		BOOKIES:
			opts.append("£10 on the Clovers to win")
			acts.append(_bet.bind(10))
			opts.append("£50 on a three-legged horse")
			acts.append(_bet.bind(50))
		GYM:
			opts.append("Work oot  £5")
			acts.append(_gym.bind(nm))
	if kid == BANK:
		opts.append("ROB THE BANK")
		acts.append(_rob.bind(shop, true))
	elif kid != GYM and kid != HAIR:
		opts.append("Rob the till")
		acts.append(_rob.bind(shop, false))
	if opts.is_empty():
		Events.notify.emit("Naethin' in %s ye need." % nm, 2.0)
		return
	opts.append("Leave")
	Game.hud.ask(nm, opts, func(i: int) -> void:
		if i < acts.size():
			(acts[i] as Callable).call(), 60.0)


## Drive-thru: any chippy, takeaway, cafe or bakery serves ye through the
## window if ye pull up slow enough.
static func drive_thru(shop: Array) -> void:
	var kid: int = shop[1]
	var nm: String = shop[2]
	if not MENUS.has(kid):
		return
	var greet: String = ["Welcome tae %s, whit can ah get ye?" % nm, "%s, go ahead. (Crackle.)" % nm, "Hiya, %s, ye're on the speaker." % nm][randi() % 3]
	Game.hud.say("SPEAKER", greet, 3.0)
	var opts: Array = []
	var acts: Array = []
	for item in MENUS[kid]:
		opts.append("%s  £%.2f" % [item[0], item[1]])
		acts.append(_buy_food.bind(nm + " drive-thru", item))
	opts.append("Grab it an' floor it (dinnae pay)")
	acts.append(_dine_and_dash.bind(nm, MENUS[kid][0]))
	opts.append("Naw, yer awright")
	Game.hud.ask(nm + " DRIVE-THRU", opts, func(i: int) -> void:
		if i < acts.size():
			(acts[i] as Callable).call(), 30.0)


static func _dine_and_dash(nm: String, item: Array) -> void:
	Game.player.heal(float(item[2]))
	Game.hud.say("SPEAKER", "Here! HERE! Ye've no' paid! Ah'm phonin' the polis!", 3.0)
	Events.crime.emit("theft", Game.player.global_position, Game.player, null)
	if Game.wanted:
		Game.wanted.report("theft", Game.player.global_position)
	if Game.behaviour:
		Game.behaviour.add(-3.0, "Dine an' dash at %s" % nm)
	Events.notify.emit("Free %s. Ye absolute weapon." % item[0], 2.5)


static func _buy_food(shop_name: String, item: Array) -> void:
	if not Bank.pay(float(item[1]), shop_name + ": " + str(item[0])):
		Events.notify.emit("Card declined. Mortified.", 2.0)
		return
	Game.player.heal(float(item[2]))
	if Game.audio:
		Game.audio.play("cash", -8.0)
	if HEALTHY.has(item[0]) and Game.behaviour:
		Game.behaviour.add(1.0, "Ate somethin' healthy")
	Events.notify.emit("%s. Barry. +%d health" % [item[0], int(item[2])], 2.5)


static func _haircut(shop_name: String) -> void:
	if not Bank.pay(12.0, shop_name + ": skin fade"):
		Events.notify.emit("Card declined. Ye'll have tae grow it oot.", 2.0)
		return
	Events.notify.emit("Fresh fade. Ye look like a new man (the polis think so tae).", 3.0)
	if Game.wanted and Game.wanted.level > 0:
		Game.wanted.change_clothes()


static func _bet(stake: int) -> void:
	if not Bank.pay(float(stake), "Bookies"):
		Events.notify.emit("Ye've no' got it tae lose. Probably for the best.", 2.0)
		return
	var odds := 2 if stake == 10 else 8
	var chance := 0.45 if stake == 10 else 0.1
	if randf() < chance:
		Bank.receive(float(stake * odds), "Bookies winnings")
		Events.notify.emit("YA DANCER! Won £%d." % (stake * odds), 3.0)
		if Game.audio:
			Game.audio.play("cash")
	else:
		Events.notify.emit("Lost. The bookie's wee smile says it all.", 3.0)


static func _gym(shop_name: String) -> void:
	if not Bank.pay(5.0, shop_name):
		Events.notify.emit("No' even a fiver for the gym?", 2.0)
		return
	var p = Game.player
	if p.max_health >= 160.0:
		Events.notify.emit("Ye're as hench as ye're gettin', big man.", 2.5)
		return
	p.max_health += 5.0
	p.health = p.max_health
	Game.hud.fade(0.8, Color.BLACK)
	Game.skip_hours(1.0)
	Events.notify.emit("Hour on the weights. Max health %d. Ye're feelin' it the morra." % int(p.max_health), 3.0)
	if Game.behaviour:
		Game.behaviour.add(0.5, "Gym")


static func _rob(shop: Array, is_bank: bool) -> void:
	var p = Game.player
	var armed: bool = p.weapon != "fists"
	var nm: String = shop[2]
	var take: int
	if is_bank:
		if not WeaponData.is_gun(p.weapon):
			Events.notify.emit("Ye cannae rob a bank wi' %s. Get a shooter." % ("yer fists" if p.weapon == "fists" else "a " + str(WeaponData.TYPES[p.weapon].name).to_lower()), 3.0)
			return
		take = randi_range(800, 2500)
	else:
		take = randi_range(40, 240) if armed else randi_range(10, 60)
		if not armed and randf() < 0.4:
			Game.hud.say("SHOPKEEPER", "Ye're robbin' me wi' whit, yer patter? Get oot!", 3.0)
			Events.crime.emit("robbery", p.global_position, p, null)
			Game.wanted.add_crime("reported", true)
			return
	Game.hud.say("MICK", ["Empty the till. Noo.", "Naebody needs tae be a hero, pal.", "In the bag. Quick."][randi() % 3], 2.5)
	Game.add_cash(take)
	if Game.audio:
		Game.audio.play("cash")
	Events.crime.emit("robbery", p.global_position, p, null)
	Game.wanted.add_crime("reported", true)
	Game.wanted.add_crime("reported", true)
	if is_bank:
		Game.wanted.add_crime("murder", true)
		Game.wanted.add_crime("reported", true)
	if Game.behaviour:
		Game.behaviour.add(-8.0 if is_bank else -5.0, "Robbery")
	Events.notify.emit("Robbed %s for £%d. Leg it!" % [nm, take], 3.0)
	if Game.phone and Game.phone.has_method("post"):
		Game.phone.post("@GlesgaPolisWatch", "Boy just held up %s. Absolute state." % nm)
