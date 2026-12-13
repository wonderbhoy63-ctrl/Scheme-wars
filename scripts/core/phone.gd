class_name Phone
extends Node
## Mick's phone: sat nav, ClydeCabs, Scot Trail, the purple bus and
## Clydeside Air. Opened with the PHONE button.

var _open := false


func open() -> void:
	if _open or Game.hud == null:
		return
	_open = true
	await _home()
	_open = false


func open_satnav() -> void:
	if _open:
		return
	_open = true
	await _satnav()
	_open = false


func _home() -> void:
	var apps := ["Sat Nav (pick a place)", "ClydeCabs (call a taxi)", "Scot Trail (trains)", "Purple Bus", "Clydeside Air (flights)", "Side Jobs (%d/%d done)" % [SideJobs.done_count(), SideJobs.JOBS.size()], "Tablet Tins (%d/%d found)" % [Tins.found_count(), Tins.COUNT]]
	var i: int = await Game.hud.menu("MICK'S PHONE\n%s" % Game.clock_text(), apps)
	match i:
		0:
			await _satnav()
		1:
			await _cabs()
		2:
			await _trains()
		3:
			await _buses()
		4:
			await _flights()
		5:
			await _jobs()
		6:
			_tins()


## Tablet Tins: how many found, an' a wee hint where the nearest yin is.
func _tins() -> void:
	var t: Tins = Game.main.tins
	var n := Tins.found_count()
	if n >= Tins.COUNT:
		Game.hud.toast("Ye've found all %d. Tablet King. Go an' brush yer teeth." % Tins.COUNT, 4.0)
		return
	var p: Vector2 = t.nearest_left(Game.player.global_position)
	var v: Vector2 = p - Game.player.global_position
	var dirs := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	var d: String = dirs[posmod(int(round(v.angle() / (PI / 4.0))), 8)]
	Game.hud.toast("%d/%d tins found. A wee birdie says the nearest's aboot %.1f km tae the %s." % [n, Tins.COUNT, v.length() / 1000.0, d], 5.0)


## Side Jobs app: every errand on offer, ticked when done. Pick wan an' the
## giver rings ye there an' then.
func _jobs() -> void:
	var list: Array = SideJobs.available()
	list.sort_custom(func(a, b): return int(SideJobs.is_done(a.id)) < int(SideJobs.is_done(b.id)))
	var labels: Array = []
	for j in list:
		labels.append("%s%s (%s, £%d)" % ["[done] " if SideJobs.is_done(j.id) else "", j.title, SideJobs.nice(str(j.giver)), int(j.reward)])
	var locked := SideJobs.JOBS.size() - list.size()
	var title := "SIDE JOBS  %d/%d done" % [SideJobs.done_count(), SideJobs.JOBS.size()]
	if locked > 0:
		title += "\n%d more unlock as the story goes on" % locked
	var i: int = await Game.hud.menu(title, labels)
	if i < 0:
		return
	if Game.mission != null:
		Game.hud.notify("Finish whit ye're daein' first.", 2.5)
		return
	if Game.player.riding != null:
		Game.hud.notify("Get aff first.", 2.0)
		return
	Game.main._start_job(Game.player.global_position, str(list[i].id))


func _pick_place(title: String) -> Array:
	var list: Array = Game.main.transit.places()
	var labels: Array = []
	for e in list:
		labels.append(e[0])
	var i: int = await Game.hud.menu(title, labels)
	if i < 0:
		return []
	return list[i]


func _satnav() -> void:
	var pick := await _pick_place("SAT NAV\nWhere ye goin'?")
	if pick.is_empty():
		return
	var nav: SatNav = Game.main.satnav
	if pick[1] == Vector2.INF:
		nav.clear_waypoint()
	else:
		nav.set_waypoint(pick[1], String(pick[0]))


func _cabs() -> void:
	var m = Game.player
	if m.car or Game.main.riding_anything():
		Game.notify.emit("Get oot the motor first, ya chancer.", 2.0)
		return
	var nav: SatNav = Game.main.satnav
	var opts: Array = []
	if nav.target != Vector2.INF:
		opts.append("Tae: %s" % (nav.label if nav.label != "" else "the sat nav pin"))
	opts.append("Pick somewhere...")
	if Game.main.taxi.busy() and not Game.main.taxi.riding():
		opts.append("Cancel ma taxi")
	var i: int = await Game.hud.menu("CLYDECABS\nA black hack anywhere in Glesga", opts)
	if i < 0:
		return
	var o: String = opts[i]
	if o.begins_with("Tae:"):
		Game.main.taxi.hail(nav.target)
	elif o.begins_with("Cancel"):
		Game.main.taxi.cancel("Taxi cancelled.")
	else:
		var pick := await _pick_place("CLYDECABS\nWhere tae?")
		if pick.is_empty() or pick[1] == Vector2.INF:
			return
		Game.main.satnav.set_waypoint(pick[1], String(pick[0]))
		Game.main.taxi.hail(pick[1])


func _trains() -> void:
	var tr: Transit = Game.main.transit
	if tr.here() == "train":
		await tr.use_here()
		return
	var st := tr.nearest(tr.stations, Game.player.global_position)
	if st.is_empty():
		return
	Game.main.satnav.set_waypoint(st[1], "%s station" % st[0])
	Game.notify.emit("Nearest station: %s. Follow the blue line, then press TRAIN." % st[0], 3.0)


func _buses() -> void:
	var tr: Transit = Game.main.transit
	if tr.here() == "bus":
		await tr.use_here()
		return
	var bs := tr.nearest(tr.stops, Game.player.global_position)
	if bs.is_empty():
		return
	Game.main.satnav.set_waypoint(bs[1], "Bus stop: %s" % bs[0])
	Game.notify.emit("Nearest bus stop: %s. Follow the blue line, then press BUS." % bs[0], 3.0)


func _flights() -> void:
	var tr: Transit = Game.main.transit
	if tr.here() == "fly":
		await tr.use_here()
		return
	var i: int = await Game.hud.menu("CLYDESIDE AIR", ["Sat nav tae Glesga Airport", "Sat nav tae the City Heliport"])
	if i == 0:
		Game.main.satnav.set_waypoint(tr.airport, "Glesga Airport")
	elif i == 1:
		Game.main.satnav.set_waypoint(tr.heliport, "City Heliport")
