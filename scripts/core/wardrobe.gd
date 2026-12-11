class_name Wardrobe
extends RefCounted
## Mick's clothes. Change for free at home (Deepest Darkest Dalmuir) or buy new
## gear in the clothes shops (JB Sports, Sporty Indirect, Primate and the
## charity shops). Changing while the polis are looking for you (stars
## flashing) loses the description: see WantedSystem.change_clothes().

const OUTFITS := {
	"trackie": {"name": "Black trackie (the usual)", "price": 0, "shop": "",
		"look": {"jacket": Color(0.08, 0.08, 0.09), "trousers": Color(0.2, 0.2, 0.22), "stripes": Color(0.92, 0.92, 0.92), "shoes": Color(0.95, 0.95, 0.95)}},
	"grey": {"name": "Full grey trackie", "price": 25, "shop": "Primate",
		"look": {"jacket": Color(0.5, 0.5, 0.52), "trousers": Color(0.48, 0.48, 0.5), "shoes": Color(0.95, 0.95, 0.95), "hat": "cap", "hat_col": Color(0.1, 0.1, 0.1)}},
	"clovers": {"name": "Clovers home top and jeans", "price": 55, "shop": "JB Sports",
		"look": {"jacket": Color(0.05, 0.5, 0.22), "stripes": Color(0.95, 0.95, 0.95), "trousers": Color(0.15, 0.2, 0.35), "shoes": Color(0.1, 0.1, 0.1)}},
	"puffer": {"name": "Big black puffer and a beanie", "price": 70, "shop": "Sporty Indirect",
		"look": {"jacket": Color(0.04, 0.04, 0.05), "trousers": Color(0.12, 0.12, 0.14), "hat": "beanie", "hat_col": Color(0.7, 0.35, 0.05), "build": 1.12}},
	"hivis": {"name": "Council hi-vis", "price": 15, "shop": "Sporty Indirect",
		"look": {"jacket": Color(0.2, 0.22, 0.25), "trousers": Color(0.15, 0.15, 0.18), "vest": "hivis", "hat": "beanie", "hat_col": Color(0.95, 0.45, 0.05)}},
	"track_safe": {"name": "Scot Trail work uniform", "price": 0, "shop": "home",
		"look": {"jacket": Color(0.1, 0.1, 0.18), "trousers": Color(0.1, 0.1, 0.14), "vest": "purple", "shoes": Color(0.05, 0.05, 0.05)}},
	"suit": {"name": "Funeral suit (black)", "price": 60, "shop": "Primate",
		"look": {"jacket": Color(0.05, 0.05, 0.06), "trousers": Color(0.05, 0.05, 0.06), "shoes": Color(0.03, 0.03, 0.03)}},
	"goth": {"name": "Cathouse night oot", "price": 45, "shop": "charity",
		"look": {"jacket": Color(0.03, 0.03, 0.03), "trousers": Color(0.45, 0.05, 0.08), "shoes": Color(0.02, 0.02, 0.02), "coat": Color(0.04, 0.04, 0.04)}},
	"kilt": {"name": "Kilt (for weddings and Hampden)", "price": 80, "shop": "Primate",
		"look": {"jacket": Color(0.9, 0.9, 0.88), "kilt": Color(0.1, 0.3, 0.2), "shoes": Color(0.05, 0.05, 0.05)}},
	"gallifreyan": {"name": "The Fourth Gallifreyan", "price": 0, "shop": "secret",
		"look": {"jacket": Color(0.35, 0.12, 0.12), "coat": Color(0.4, 0.15, 0.12), "trousers": Color(0.3, 0.22, 0.15), "hat": "fedora", "long_scarf": true, "shoes": Color(0.25, 0.15, 0.1)}},
	"arp": {"name": "1940s ARP warden", "price": 0, "shop": "secret",
		"look": {"jacket": Color(0.1, 0.12, 0.2), "trousers": Color(0.1, 0.12, 0.2), "hat": "tin", "shoes": Color(0.05, 0.05, 0.05)}},
}


static func look_for(id: String) -> Dictionary:
	var base: Dictionary = OUTFITS.get(id, OUTFITS["trackie"]).look.duplicate()
	base["beard"] = true
	base["hair_style"] = "short"
	base["hair"] = Color(0.16, 0.11, 0.07)
	base["beard_col"] = Color(0.2, 0.13, 0.08)
	if Game.scarf_on():
		base["scarf"] = "clovers"
	return base


static func wear(id: String) -> void:
	if not OUTFITS.has(id):
		return
	var changed: bool = Game.outfit != id
	Game.outfit = id
	if Game.player:
		Game.player.model.apply_look(look_for(id))
		Game.player.model.set_scarf(Game.scarf_on())
	if changed and Game.wanted and Game.wanted.level > 0:
		var before: int = Game.wanted.level
		Game.wanted.change_clothes()
		if Game.wanted.level < before:
			Events.notify.emit("New gear. The polis are lookin' for somebody else noo.", 3.0)


## The list for the home wardrobe (everything owned) or a shop (what it sells).
static func open_home() -> void:
	var ids: Array = []
	for id in OUTFITS.keys():
		if Game.owned_outfits.has(id):
			ids.append(id)
	_menu("Mick's wardrobe", ids, 0, false)


static func open_shop(shop_name: String, kind_id: int) -> void:
	var ids: Array = []
	for id in OUTFITS.keys():
		var o: Dictionary = OUTFITS[id]
		var where: String = o.shop
		if where == "" or where == "home" or where == "secret":
			continue
		if where == shop_name or (where == "charity" and kind_id == 11) or (kind_id == 12 and not ["JB Sports", "Sporty Indirect", "Primate"].has(shop_name) and where != "charity"):
			ids.append(id)
	if ids.is_empty():
		for id in ["grey", "puffer", "hivis"]:
			ids.append(id)
	_menu(shop_name, ids, 0, true)


static func _menu(title: String, ids: Array, page: int, buying: bool) -> void:
	var per := 5
	var opts: Array = []
	var shown: Array = ids.slice(page * per, page * per + per)
	for id in shown:
		var o: Dictionary = OUTFITS[id]
		var tag := ""
		if Game.outfit == id:
			tag = "  (wearing)"
		elif buying and not Game.owned_outfits.has(id):
			tag = "  £%d" % int(o.price)
		elif buying:
			tag = "  (got it)"
		opts.append(str(o.name) + tag)
	var more: bool = ids.size() > (page + 1) * per
	if more:
		opts.append("More...")
	opts.append("Leave")
	Game.hud.ask(title, opts, func(i: int) -> void:
		if i < shown.size():
			var id: String = shown[i]
			if buying and not Game.owned_outfits.has(id):
				var price: float = float(OUTFITS[id].price)
				if not Bank.pay(price, title + ": " + str(OUTFITS[id].name)):
					Events.notify.emit("Card declined. Away an' work.", 2.5)
					return
				Game.owned_outfits.append(id)
				if Game.audio:
					Game.audio.play("cash", -6.0)
			wear(id)
			Events.notify.emit("Lookin' sharp: " + str(OUTFITS[id].name), 2.0)
		elif more and i == shown.size():
			_menu(title, ids, page + 1, buying), 60.0)
