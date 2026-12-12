class_name SideJobs
extends RefCounted
## The side jobs: wee daft errands from the folk in Mick's life, rung through
## the yellow phone boxes or picked from the Jobs app on his phone.
## The story missions stay exactly as they are; these are extras.
##
## Kinds (see OddJob for how each plays):
##   steal   - nick a certain motor ("want") and drive it to "to"
##   hit     - knock doon one named person ("who") standing near "at"
##   dash    - get to "to" against the clock
##   torch   - blow up a parked motor near "at" (ye get rockets)
##   deliver - drive "cargo" to "to" in any motor; take more than "fragile"
##             damage and it's ruined
##   chase   - a motor ("car") bolts from "at"; wreck it before it gets away
##   rounds  - visit every place in "stops" in order
##   fare    - pick up "who" at "at" (stop the motor beside them), drive to "to"
##   heat    - get "stars" wanted stars and keep them for "hold" seconds
##   rammy   - knock doon "count" of "people" gathered at "at"
##
## Places use the same words as the story ("road:george_square",
## "near:kelvingrove:40:20", "home", "mick"). "pick" is chosen at random.
## "needs": a story flag that must be set before the job's offered.

const JOBS := [
	# --- Big Tam ---------------------------------------------------------------
	{"id": "hackney", "title": "Hackney Hustle", "giver": "BIG TAM", "kind": "steal", "want": "cab", "to": "pick", "reward": 350,
		"intro": [["BIG TAM", "Ma cousin's startin' a taxi firm. He's got a phone and a dream. He needs a black hack."], ["BIG TAM", "Bring it tae the lock-up. Dinnae let the polis see the plates."]],
		"win": "Lovely. He's already painted 'Cheapest In Glesga' on the door. Spelt wrang.", "fail": "Nae cab. Ma cousin's back tae deliverin' kebabs on a bike."},
	{"id": "big_flit", "title": "The Big Flit", "giver": "BIG TAM", "kind": "steal", "want": "van", "to": "pick", "reward": 350,
		"intro": [["BIG TAM", "Ah'm flittin' the night. Moonlight flit, like. Ah need wheels wi' a back."], ["BIG TAM", "Nae questions aboot why it's the night. Or why it's a moonlight wan."]],
		"win": "Perfect. Ma landlord'll wake up tae an empty flat an' a thank-you card.", "fail": "Nae van. Ah'm gonnae have tae carry a wardrobe doon Dumbarton Road masel'."},
	{"id": "bearsden_buyer", "title": "Bearsden Buyer", "giver": "BIG TAM", "kind": "steal", "want": "sports", "to": "pick", "reward": 550,
		"intro": [["BIG TAM", "Ah've a buyer in Bearsden. He wants a Girder GT. Yella. He wants it tae match his pool."], ["BIG TAM", "His POOL, Mick. In Bearsden. It rains three hunner days a year."]],
		"win": "He's chuffed. Paid cash. Asked if we dae boats. We dinnae dae boats.", "fail": "Nae motor. He's bought a Range Rover aff some other fella. Gutted."},
	{"id": "stag_special", "title": "Stag Do Special", "giver": "BIG TAM", "kind": "steal", "want": "police", "to": "pick", "reward": 600,
		"intro": [["BIG TAM", "Aye, a POLIS motor. Ma pal does stag dos. 'Arrest the groom.' Big money."], ["BIG TAM", "Get wan an' bring it tae the lock-up. Try no' tae get arrested. Ironic, that."]],
		"win": "Beautiful. First booking's Saturday. A dentist fae Milngavie.", "fail": "Nae polis motor. He's gonnae use a Corsa wi' a blue bucket on the roof."},
	{"id": "raspberry_ripple", "title": "Raspberry Ripple", "giver": "BIG TAM", "kind": "steal", "want": "icecream", "to": "pick", "reward": 450,
		"intro": [["BIG TAM", "Ah've been tellt there's a fortune in raspberry ripple."], ["BIG TAM", "Get us an ice cream van. An' leave the chime on, it's good for morale."]],
		"win": "Ma first customer wis a polis. Ninety-nine wi' a flake. Didnae look twice.", "fail": "Nae van. Ah'll stick tae the day job. Whitever that is."},
	{"id": "shuggie", "title": "Message for Shuggie", "giver": "BIG TAM", "kind": "hit", "who": "WEE SHUGGIE", "at": "pick", "reward": 300,
		"intro": [["BIG TAM", "Wee Shuggie owes me two grand an' he's been mouthin' aff aboot it doon the bookies."], ["BIG TAM", "He's the wan in the yella jaicket. Put him on his arse. Message delivered."]],
		"win": "He's paid up. Says ye've a lovely right hook. Wants tae know whit gym ye go tae.", "fail": "Shuggie's done a runner. He'll be in Benidorm by the morra."},
	{"id": "mad_rab", "title": "Mad Rab's Telly", "giver": "BIG TAM", "kind": "hit", "who": "MAD RAB", "at": "pick", "reward": 300,
		"intro": [["BIG TAM", "Mad Rab sold me a telly. Fell aff the back o' a lorry, he says."], ["BIG TAM", "It only gets Gaelic channels. Every wan. Go an' have a word. Wi' yer fists."]],
		"win": "Rab's sorry. He's gave us a microwave. It only does defrost.", "fail": "Rab's away. Ah'm learnin' Gaelic oot o' spite noo."},
	{"id": "ticking_parcel", "title": "The Tickin' Parcel", "giver": "BIG TAM", "kind": "dash", "to": "pick", "reward": 250,
		"intro": [["BIG TAM", "There's a parcel needs collectin' an' the guy leaves in a minute."], ["BIG TAM", "Don't open it. Don't shake it. Don't listen tae it. Just GO."]],
		"win": "Parcel collected. It's tickin'. Tam says it's a clock. Probably a clock.", "fail": "Too late. The guy's gone. Wi' the clock. If it wis a clock."},
	{"id": "dinged_escort", "title": "Dinged Escort", "giver": "BIG TAM", "kind": "torch", "at": "pick", "reward": 400,
		"intro": [["BIG TAM", "Some fanny in a gold motor dinged ma Escort in the Asdeh car park an' drove aff."], ["BIG TAM", "Ah've left ye two rockets. Make that motor a memory."]],
		"win": "Ha! That'll learn him tae ding an Escort. Ma Escort's still dinged, mind.", "fail": "The gold motor's gone. Ah'll be lookin' for it for the rest o' ma life."},
	{"id": "polis_distraction", "title": "Polis Distraction", "giver": "BIG TAM", "kind": "heat", "stars": 2, "hold": 50.0, "reward": 450,
		"intro": [["BIG TAM", "The boys are liftin' a wee somethin' fae a warehouse in Govan. Nothin' heavy. Well. Heavy-ish."], ["BIG TAM", "Ah need every polis in Glesga lookin' at YOU. Get two stars an' keep them fifty seconds."]],
		"win": "Job done. The boys got the stuff. It wis a pallet o' Girder. Don't ask.", "fail": "The polis lost interest in ye. The boys got lifted wi' a pallet o' Girder."},
	# --- Maw ---------------------------------------------------------------------
	{"id": "bingo_pie", "title": "Pie for the Bingo", "giver": "MAW", "kind": "deliver", "cargo": "Maw's steak pie", "to": "road:barrowland", "fragile": 30.0, "reward": 200,
		"intro": [["MAW", "Michael, son. Ah've made a steak pie for the bingo raffle. It's the star prize."], ["MAW", "Get it tae the Barras hall. An' if you dent that motor, you've dented ma PIE. Mind that."]],
		"win": "The pie won the raffle. Senga fae the close won it. She's no' been speakin' tae Maw since.", "fail": "You've spilled the gravy. Ah'm no' angry, son. Ah'm DISAPPOINTED."},
	{"id": "auntie_hip", "title": "Auntie Senga's Hip", "giver": "MAW", "kind": "fare", "who": "AUNTIE SENGA", "look": "granny", "at": "near:mick:0:0", "to": "road:cathedral", "reward": 200,
		"intro": [["MAW", "Yer Auntie Senga's hip's away again. She's got an appointment at the Royal."], ["MAW", "Pick her up, drive careful, an' DINNAE let her talk aboot her bunions."]],
		"win": "Senga's in. She tellt the whole waitin' room aboot her bunions anyway.", "fail": "Senga's missed her appointment. She's sayin' it's your fault. It is your fault."},
	{"id": "custard_crisis", "title": "Custard Crisis", "giver": "MAW", "kind": "rounds", "stops": ["pick", "pick", "pick"], "reward": 250,
		"intro": [["MAW", "Michael! The custard machine at the school's packed in. Three hunner weans an' NAE CUSTARD."], ["MAW", "Get roon the corner shops an' buy every tin o' custard in the toon. Three shops. Go."]],
		"win": "The weans got their custard. Wan o' them cried wi' happiness. Or it wis too hot.", "fail": "Nae custard. The weans have rioted. They've took the dinner hall."},
	# --- Thomas ----------------------------------------------------------------
	{"id": "thomas_train", "title": "Thomas's Train", "giver": "THOMAS", "kind": "fare", "who": "THOMAS", "look": "thomas", "at": "near:home:6:4", "to": "road:central_station", "reward": 200,
		"intro": [["THOMAS", "%NAME%! Frightful bother. My train to London leaves Central in a jiffy."], ["THOMAS", "Could you possibly give me a lift? I'll pay. In actual money, not those Scottish ones."]],
		"win": "Made it! Cheerio, %NAME%! Do mind my petunias while I'm away.", "fail": "I've missed it. I shall have to take the Megabus. Like an animal."},
	{"id": "quinoa", "title": "Organic Veg Box", "giver": "THOMAS", "kind": "deliver", "cargo": "Thomas's organic veg box", "to": "home", "fragile": 25.0, "from": "road:byres_road", "reward": 150,
		"intro": [["THOMAS", "%NAME%, my artisan veg box is waiting at a delightful wee deli on Byres Road."], ["THOMAS", "The kale is VERY delicate. Drive gently. Imagine it's a newborn. A leafy newborn."]],
		"win": "The kale's perfect! Would you like some? No? Nobody ever does.", "fail": "The kale's bruised, %NAME%. BRUISED. I can't serve bruised kale at my dinner party."},
	# --- Amy (after the Cathouse) -------------------------------------------------
	{"id": "goth_shopping", "title": "Goth Shopping", "giver": "AMY", "kind": "rounds", "stops": ["pick", "pick", "pick"], "needs": "done_cathouse", "reward": 200,
		"intro": [["AMY", "Mick. Ah need three things. Black candles, black nail varnish, an' a black T-shirt."], ["AMY", "No' THAT black. A slightly blacker black. You'll know it when ye see it."]],
		"win": "Ye got them! The T-shirt's the wrang black, but ah love ye anyway.", "fail": "Ye forgot. Ah'm gonnae have tae wear GREY. Tae a FUNERAL."},
	{"id": "necropolis_sunset", "title": "Necropolis Sunset", "giver": "AMY", "kind": "dash", "to": "near:cathedral:60:-20", "needs": "done_cathouse", "reward": 200,
		"intro": [["AMY", "The sun's settin' ower the Necropolis. It's the only time Glesga's romantic."], ["AMY", "Meet me up there afore it goes. Run, Mick. RUN."]],
		"win": "Ye made it. Look at that. Dead people an' a sunset. Perfect.", "fail": "Ye missed it. It's dark noo. Well. Darker. It's Glesga."},
	# --- McMoanagle's chip boat -------------------------------------------------
	{"id": "supper_express", "title": "Supper Express", "giver": "WEE JEANIE", "kind": "dash", "to": "pick", "reward": 200,
		"intro": [["WEE JEANIE", "McMoanagle's here, hen. We've a fish supper for a big order an' the driver's no' turned up."], ["WEE JEANIE", "It needs tae be there HOT. A cauld chip is a crime in this toon."]],
		"win": "Delivered piping hot. The customer cried. It's a good chippy.", "fail": "The chips are cauld. The customer's left a wan-star review. In capitals."},
	{"id": "sausage_bandit", "title": "The Battered Sausage Bandit", "giver": "WEE JEANIE", "kind": "chase", "car": "hatchback", "at": "near:mick:0:0", "reward": 400,
		"intro": [["WEE JEANIE", "Some chancer's just nicked the float AN' a battered sausage an' jumped in a motor!"], ["WEE JEANIE", "Get him! Ram him aff the road! The sausage is evidence!"]],
		"win": "Got him! The money's back. The sausage, sadly, did not survive.", "fail": "He's away. Wi' the sausage. We'll never see either again."},
	# --- Mrs McGlinchey fae up the close ---------------------------------------
	{"id": "wedding_cake", "title": "The Wedding Cake", "giver": "MRS McGLINCHEY", "kind": "deliver", "cargo": "a four-tier wedding cake", "to": "road:city_chambers", "fragile": 15.0, "reward": 350,
		"intro": [["MRS McGLINCHEY", "Mick, son. Ma granddaughter's weddin's at the City Chambers an' the baker's let her doon."], ["MRS McGLINCHEY", "Ah've made a cake. Four tiers. Every bump ye hit, ah'll feel it in ma heart."]],
		"win": "The cake's perfect! The groom's still got a face like a skelped arse, but the cake's perfect.", "fail": "The cake's collapsed. It's noo a wan-tier cake. A pancake, really."},
	{"id": "bingo_night", "title": "Bingo Night", "giver": "MRS McGLINCHEY", "kind": "fare", "who": "MRS McGLINCHEY", "look": "granny", "at": "near:home:-6:4", "to": "road:barrowland", "reward": 150,
		"intro": [["MRS McGLINCHEY", "It's bingo night, son, an' ma lucky dabber's tellin' me the night's the night."], ["MRS McGLINCHEY", "Gie's a lift? Ah'll gie ye ten percent. Ten percent o' a tenner, but still."]],
		"win": "Eyes doon! If ah win the big wan, ah'm buyin' ye a fish supper.", "fail": "Ah've missed the first hoose. The first HOOSE, Mick."},
	# --- The cooncil -------------------------------------------------------------
	{"id": "pothole_patrol", "title": "Pothole Patrol", "giver": "COUNCIL WORKER", "kind": "rounds", "stops": ["pick", "pick", "pick", "pick"], "reward": 250,
		"intro": [["COUNCIL WORKER", "Ah need somebody tae check four potholes for the cooncil. Ma van's in wan o' them."], ["COUNCIL WORKER", "Ah've tae log them. Ah'm no' FIXIN' them, God no. Ah've a pension tae think aboot."]],
		"win": "Four potholes logged. They'll be fixed by 2041. Well done.", "fail": "Ye didnae get them all. Wan o' them's swallowed a bus."},
	{"id": "cone_recovery", "title": "Cone Recovery", "giver": "COUNCIL WORKER", "kind": "rounds", "stops": ["near:university:30:20", "near:byres_road:20:-30", "near:kelvingrove:-30:10"], "reward": 300,
		"intro": [["COUNCIL WORKER", "Students have nicked three o' oor traffic cones. Again."], ["COUNCIL WORKER", "They're roon the West End. Get them back afore they end up on the Duke. AGAIN."]],
		"win": "Three cones back. Wan o' them's got a wee face drawn on it. We're keepin' him.", "fail": "The cones are gone. The Duke's got three hats noo."},
	# --- Jim (aye, him) ---------------------------------------------------------
	{"id": "jims_moment", "title": "Jim's Big Moment", "giver": "JIM", "kind": "heat", "stars": 2, "hold": 40.0, "reward": 300,
		"intro": [["JIM", "Mick, big man. Ah'm startin' a GlesgaLive channel. Ah need content."], ["JIM", "Get a polis chase goin'. Two stars, forty seconds. Ah'll film it an' say it wis me."]],
		"win": "Ten thousand views! Ah've said it wis me drivin'. Ye don't mind, eh?", "fail": "That's no' content, Mick. That's a man drivin' aboot. Unsubscribe."},
	# --- GlesgaLive ------------------------------------------------------------
	{"id": "selfie_tour", "title": "Selfie Tour", "giver": "KAYLEIGH (GLESGALIVE)", "kind": "rounds", "stops": ["near:george_square:0:0", "near:kelvingrove:0:0", "near:armadillo:0:0"], "reward": 300,
		"intro": [["KAYLEIGH (GLESGALIVE)", "Hiya! Ah'm doin' a 'Real Glesga' series an' ah need a local in the background."], ["KAYLEIGH (GLESGALIVE)", "George Square, Kelvingrove, the Armadillo. Look gritty. Like ye've been in a fight. Have ye?"]],
		"win": "Ah'm trendin'! The comments are all askin' who the bearded guy is. Ah've said ye're ma bodyguard.", "fail": "Ye've ruined the aesthetic. Ah'm goin' tae Edinburgh. They're more grateful."},
	# --- The wedding party --------------------------------------------------------
	{"id": "lost_groom", "title": "The Lost Groom", "giver": "BEST MAN", "kind": "fare", "who": "THE GROOM", "look": "groom", "at": "pick", "to": "road:cathedral", "reward": 350,
		"intro": [["BEST MAN", "Mick! Thank God. The groom's went for 'wan pint' at eleven last night an' never came back."], ["BEST MAN", "He's somewhere in a kilt wi' nae memory. Find him an' get him tae the Cathedral. The bride's no' wan for patience."]],
		"win": "He made it! He's said 'I do' tae the minister by mistake, but they're sortin' it oot.", "fail": "The bride's went aff wi' the photographer. Can't blame her."},
	# --- Auld Hughie and his doos ---------------------------------------------
	{"id": "escaped_doos", "title": "Escaped Doos", "giver": "AULD HUGHIE", "kind": "rounds", "stops": ["pick", "pick", "pick"], "reward": 200,
		"intro": [["AULD HUGHIE", "Ma racin' doos have escaped. Three o' them. Champions. Bred them since 1974."], ["AULD HUGHIE", "They'll be sittin' on a roof somewhere lookin' smug. Fetch them hame."]],
		"win": "Ma boys are back! Wan o' them's brought a girlfriend. Fair play.", "fail": "They've went tae Paisley. They're deid tae me noo."},
	# --- Track Safe ------------------------------------------------------------
	{"id": "stag_train", "title": "Stag on the Line", "giver": "BIG MORAG (TRACK SAFE)", "kind": "rammy", "people": "stag", "count": 5, "at": "near:central_station:20:30", "reward": 350,
		"intro": [["BIG MORAG (TRACK SAFE)", "Mick, hen. A stag do fae Falkirk's wreckin' Central. They've stripped the groom an' put him in a luggage trolley."], ["BIG MORAG (TRACK SAFE)", "We're no' allowed tae hit them. You're no' staff. Know whit ah'm sayin'?"]],
		"win": "Lovely. The groom's in the trolley still. We're postin' him hame tae Falkirk.", "fail": "They've got on the Edinburgh train. Edinburgh's problem noo."},
	{"id": "fare_dodger", "title": "The Fare Dodger", "giver": "BIG MORAG (TRACK SAFE)", "kind": "hit", "who": "TICKETLESS TAM", "at": "near:queen_street:20:20", "reward": 250,
		"intro": [["BIG MORAG (TRACK SAFE)", "There's a fella's no' paid a train fare since 1998. We've a photie on the wall."], ["BIG MORAG (TRACK SAFE)", "He's hangin' aboot Queen Street. Yella jaicket. Have a word."]],
		"win": "Got him. He's paid twenty-eight years o' fares. In coppers.", "fail": "He's away. Ower the barriers like a gazelle. Ye almost have tae respect it."},
	# --- The Young Team come back -------------------------------------------------
	{"id": "young_team_again", "title": "The Young Team's Back", "giver": "THOMAS", "kind": "rammy", "people": "ned", "count": 5, "at": "near:home:15:10", "needs": "done_thomas", "reward": 400,
		"intro": [["THOMAS", "Mick! Those young ruffians are back. They're sitting on my wall. ON my WALL."], ["THOMAS", "One of them called my hedge 'shite'. It's a box hedge, Mick. It took six years."]],
		"win": "Splendid! They've gone. And one of them said sorry about the hedge. Character growth.", "fail": "They're still on my wall, Mick. They're eating crisps. Prawn cocktail. On my WALL."},
]


## "BIG MORAG (TRACK SAFE)" -> "Big Morag (Track Safe)", for lists.
static func nice(name: String) -> String:
	var out: PackedStringArray = []
	for w in name.split(" "):
		var lead := ""
		var word := w
		if word.begins_with("("):
			lead = "("
			word = word.substr(1)
		var low := word.to_lower()
		var cap := low.substr(0, 1).to_upper() + low.substr(1)
		if cap.begins_with("Mc") and cap.length() > 2:
			cap = "Mc" + cap.substr(2, 1).to_upper() + cap.substr(3)
		out.append(lead + cap)
	return " ".join(out)


static func by_id(id: String) -> Dictionary:
	for j in JOBS:
		if j.id == id:
			return j
	return {}


static func available() -> Array:
	var out := []
	for j in JOBS:
		var need: String = j.get("needs", "")
		if need == "" or Game.flags.get(need, false):
			out.append(j)
	return out


static func is_done(id: String) -> bool:
	return bool(Game.flags.get("side_" + id, false))


static func done_count() -> int:
	var n := 0
	for j in JOBS:
		if is_done(j.id):
			n += 1
	return n


## Does this job start or end at Mick's hoose in Dalmuir?
static func at_home(j: Dictionary) -> bool:
	for k in ["at", "to", "from"]:
		if str(j.get(k, "")).contains("home"):
			return true
	return false


## A job nobody's done yet if there is one, else any. The phone boxes only
## offer jobs roon Mick's hoose when he's in Dalmuir/Clydebank.
static func pick(rng: RandomNumberGenerator) -> Dictionary:
	var near_home: bool = Game.player != null and Game.player.global_position.distance_to(Game.main.home_pos) < 3000.0
	var pool := available().filter(func(j): return near_home or not at_home(j))
	if pool.is_empty():
		pool = available()
	var fresh := pool.filter(func(j): return not is_done(j.id))
	var from: Array = fresh if not fresh.is_empty() else pool
	return from[rng.randi() % from.size()]
