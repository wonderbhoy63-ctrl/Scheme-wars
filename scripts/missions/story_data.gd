class_name StoryData
extends RefCounted
## Every story mission as data, run by StoryMission. The full storyboards and
## the plot are in docs/STORY.md. Titles are Scottish sayings.
##
## ORDER is the main story: each one unlocks when the one before is done.
## SPECIALS unlock on their own (see unlocked()).

const ORDER := ["van_chase", "debts", "thomas", "warehouse", "da", "coffin_club", "cathouse", "subway", "finale"]

const SPECIALS := ["haste_ye_back", "keep_the_heid", "slipway", "blitz"]

## Looks for the cast (CharacterModel.apply_look keys).
const DEEK := {"jacket": Color(0.3, 0.32, 0.3), "trousers": Color(0.1, 0.1, 0.12), "hat": "cap", "hat_col": Color(0.9, 0.9, 0.9), "beard": false, "build": 0.92}
const TAM := {"jacket": Color(0.08, 0.08, 0.1), "trousers": Color(0.08, 0.08, 0.1), "hair_style": "bald", "beard": false, "build": 1.18, "skin": Color(0.95, 0.72, 0.62)}
const THOMAS := {"jacket": Color(0.7, 0.6, 0.45), "trousers": Color(0.45, 0.42, 0.38), "hair": Color(0.85, 0.85, 0.85), "glasses": true, "beard": false, "build": 0.95}
const KERR := {"jacket": Color(0.72, 0.62, 0.45), "coat": Color(0.72, 0.62, 0.45), "trousers": Color(0.2, 0.2, 0.25), "hair": Color(0.3, 0.25, 0.2), "beard": false}
const AMY := {"female": true, "hair_style": "fringe", "hair": Color(0.03, 0.03, 0.04), "jacket": Color(0.05, 0.05, 0.06), "trousers": Color(0.5, 0.06, 0.1), "shoes": Color(0.02, 0.02, 0.02), "skin": Color(0.96, 0.86, 0.8), "beard": false}
const NED := {"jacket": Color(0.6, 0.6, 0.62), "trousers": Color(0.55, 0.55, 0.58), "hat": "cap", "hat_col": Color(0.05, 0.05, 0.05), "beard": false, "build": 0.9}
const BOUNCER := {"jacket": Color(0.02, 0.02, 0.02), "trousers": Color(0.02, 0.02, 0.02), "hair_style": "bald", "build": 1.2}

const MISSIONS := {
	# ------------------------------------------------------------------ Chapter 1
	"van_chase": {
		"title": "Clyde Built (part 2)", "start": "byres_road", "reward": 150,
		"blurb": "Last delivery on Byres Road. What could go wrong?",
		"steps": [
			{"title": "CHAPTER 1\nCLYDE BUILT\nPart 2"},
			{"car": "motor", "type": "hatchback", "at": "road:near:mick:8:0"},
			{"spawn": "deek", "kind": "ned", "name": "DEEK MORAN", "look": DEEK, "at": "near:mick:5:4", "face_mick": true},
			{"say": [["BOSS (PHONE)", "Full-time, Mick. Pension an' everything."], ["MICK", "A pension? I'll need tae live that long noo."]]},
			{"car": "van", "type": "van", "at": "road:near:mick:-12:6"},
			{"say": [["DEEK MORAN", "Cheers, pal! Initiative, by the way!"], ["MICK", "...Ah, ye're kiddin' me. That's ma van!"]]},
			{"despawn": ["deek"]},
			{"objective": "Get in the motor. Chase the van!"},
			{"enter": "motor", "obj": "Get in the motor (ENTER)"},
			{"chase": "van", "to": "kelvingrove", "speed": 15.0, "obj": "Chase Deek tae Kelvingrove", "lost_line": "Deek got away wi' the van. Tam's no' gonnae like this."},
			{"spawn": "deek2", "kind": "ned", "name": "DEEK MORAN", "look": DEEK, "at": "kelvingrove", "face_mick": true},
			{"goto": "kelvingrove", "radius": 10.0, "obj": "Get tae Deek", "gps": false},
			{"say": [["DEEK MORAN", "Ye don't know who ma da is!"], ["MICK", "Everybody knows who your da is, Deek. That's the problem."], ["", "The parcel bursts. Sixty grand in fifties flutters intae the Kelvin. A duck takes one."], ["DEEK MORAN", "...He's gonnae kill us."], ["MICK", "He's gonnae kill YOU. I'm just gonnae watch."]]},
			{"say": [["BIG TAM (PHONE)", "See, the way I count it, son, that's a hundred an' twenty grand."], ["BIG TAM (PHONE)", "Plus the dug's dry cleanin'. Ye'll be workin' for me noo, Michael."], ["MICK", "It's Mick."], ["BIG TAM (PHONE)", "It's whit I say it is."]]},
		],
	},
	# ------------------------------------------------------------------ Chapter 2
	"debts": {
		"title": "Gonnae No' Dae That", "start": "george_square", "reward": 300,
		"blurb": "Collect Tam's debts round the Merchant City.",
		"steps": [
			{"title": "CHAPTER 2\nGONNAE NO' DAE THAT"},
			{"say": [["MICK", "Right. Collect a few debts. Be scary. How hard can it be?"]]},
			{"spawn": "barman", "kind": "granny", "name": "AULD BARMAN", "at": "near:george_square:60:-40", "face_mick": true},
			{"goto": "near:george_square:58:-38", "obj": "Collect fae the auld barman", "time": 90},
			{"say": [["MICK", "Tam sent me. Ye owe him two hunner."], ["AULD BARMAN", "Here. Ye've yer da's eyes, son. Shame aboot the rest."]]},
			{"cash": 200},
			{"spawn": "hench", "kind": "worker", "name": "MASSIVE BOY", "look": {"jacket": Color(0.85, 0.1, 0.1), "build": 1.3, "hair_style": "bald"}, "at": "near:queen_street:20:30", "face_mick": true},
			{"goto": "near:queen_street:18:28", "obj": "Next debt: the boy at the gym", "time": 120},
			{"say": [["MASSIVE BOY", "Aye? Whit?"], ["MICK", "...Ye know whit, I'll come back."]]},
			{"spawn": "runner", "kind": "ned", "name": "WEE RAB", "look": NED, "at": "near:cathedral:-30:20", "face_mick": true},
			{"goto": "near:cathedral:-28:18", "obj": "Last one: Wee Rab, near the Cathedral", "time": 150},
			{"say": [["WEE RAB", "Money? Naw, mate. Ye'll need tae catch me first."]]},
			{"fight": ["runner"], "obj": "Get Tam's money aff Wee Rab"},
			{"say": [["WEE RAB", "Awright! AWRIGHT! Take it!"]]},
			{"cash": 150},
			{"spawn": "moped_ned", "kind": "ned", "name": "WEAN ON A MOPED", "look": NED, "at": "near:mick:3:3"},
			{"say": [["WEAN ON A MOPED", "Cheers, big yin!"], ["MICK", "Is there a sign on ma back?"]]},
			{"fight": ["moped_ned"], "obj": "Get the bag back aff the wean"},
			{"say": [["BIG TAM (PHONE)", "Ye were short, Michael."], ["MICK", "I got mugged. By a wean."], ["BIG TAM (PHONE)", "Then ye're shorter. Keep the change. Ye'll need it."]]},
		],
	},
	# ------------------------------------------------------------------ Interlude
	"thomas": {
		"title": "We're A' Jock Tamson's Bairns", "start": "home", "reward": 50,
		"blurb": "Thomas across the landing. Every. Single. Morning.",
		"steps": [
			{"title": "WE'RE A' JOCK TAMSON'S BAIRNS"},
			{"spawn": "thomas", "kind": "punter", "name": "THOMAS", "look": THOMAS, "at": "near:home:3:2", "face_mick": true},
			{"say": [["THOMAS", "Morning, Michael! Madainn mhath! Lovely drizzle today."], ["MICK", "It's Mick, Thomas. Eleven year."], ["THOMAS", "Of course. Michael. Second at the Clydebank show, my dahlias!"], ["MICK", "Second. Aye. Ye'd know aw aboot that. Ye voted Naw."], ["THOMAS", "I'm learning Gaelic, Michael!"], ["MICK", "Tae rub it in."]]},
			{"despawn": ["thomas"]},
			{"time_of_day": 22.5},
			{"say": [["", "A week later. Mick's walkin' hame wi' his chips."]]},
			{"spawn": "thomas2", "kind": "punter", "name": "THOMAS", "look": THOMAS, "at": "near:home:40:25"},
			{"spawn": "n1", "kind": "ned", "name": "YOUNG TEAM", "look": NED, "at": "near:home:42:27"},
			{"spawn": "n2", "kind": "ned", "name": "YOUNG TEAM", "look": NED, "at": "near:home:38:28"},
			{"spawn": "n3", "kind": "ned", "name": "YOUNG TEAM", "look": NED, "at": "near:home:43:22"},
			{"spawn": "n4", "kind": "ned", "name": "YOUNG TEAM", "look": NED, "at": "near:home:37:22"},
			{"goto": "near:home:36:24", "obj": "Whit's goin' on at the bus stop?", "on_foot": true},
			{"say": [["YOUNG TEAM", "Haw, Mr Bean! Gie's yer wallet."], ["THOMAS", "I'd... really rather not, lads."], ["MICK", "Boys. That's ma neighbour."], ["YOUNG TEAM", "Whit's it tae you?"], ["MICK", "I'm the only cunt allowed tae hate him."]]},
			{"fight": ["n1", "n2", "n3", "n4"], "obj": "Gie the young team a scheme bootin'"},
			{"behaviour": 15},
			{"say": [["THOMAS", "I don't know what to say."], ["MICK", "Say naethin'. If anybody asks, ye fell."], ["THOMAS", "Tapadh leat... Mick. That's 'thank you'."], ["MICK", "...I know whit it means, Thomas."], ["", "A gull has eaten Mick's chips."], ["MICK", "Ah, for fuck's sake."]]},
			{"flag": "thomas_calls_mick"},
		],
	},
	# ------------------------------------------------------------------ Chapter 3
	"warehouse": {
		"title": "It's a Braw Bricht Moonlicht Nicht", "start": "armadillo", "reward": 1500,
		"blurb": "A wee job in Finnieston. Deek's driving. God help us.",
		"steps": [
			{"title": "CHAPTER 3\nIT'S A BRAW BRICHT MOONLICHT NICHT"},
			{"time_of_day": 23.0},
			{"spawn": "deek", "kind": "ned", "name": "DEEK MORAN", "look": DEEK, "at": "near:mick:3:2", "face_mick": true},
			{"say": [["DEEK MORAN", "I've watched Heat forty times."], ["MICK", "Did ye watch the end?"]]},
			{"car": "getaway", "type": "saloon", "at": "road:near:mick:8:0"},
			{"enter": "getaway", "obj": "Get in the getaway motor"},
			{"despawn": ["deek"]},
			{"goto": "near:finnieston_crane:-60:-90", "obj": "Drive tae the warehouse", "time": 180},
			{"say": [["", "Twenty minutes later. Crates o' designer trainers in the boot."], ["MICK", "Naebody shouted. Naebody died. I think I'm actually good at this."], ["DEEK MORAN (BACK SEAT)", "Polis! Gie them a wave!"], ["MICK", "Did ye just...?"], ["DEEK MORAN (BACK SEAT)", "It's polite!"]]},
			{"wanted": 3},
			{"lose_polis": true, "obj": "Lose the polis"},
			{"say": [["DS KERR", "Evening, Michael. Nice motor. Shame aboot the trainers."], ["DS KERR", "Size nines? I'm a nine. We're on the same side here, son."]]},
		],
	},
	# ------------------------------------------------------------------ Interlude
	"da": {
		"title": "Ye'll Have Had Yer Tea", "start": "near:home:-6:-6", "reward": 0,
		"blurb": "Da's last shift. A sausage supper to celebrate.",
		"steps": [
			{"title": "YE'LL HAVE HAD YER TEA"},
			{"time_of_day": 21.5},
			{"say": [["DA (PHONE)", "Last shift, son. Forty year. Gettin' a sausage supper fae McMoanagle's, I'm celebratin'."], ["MICK", "Mind yer heart, Da."], ["DA (PHONE)", "My heart's fine. It's ma back that's knackered."]]},
			{"goto": "near:clydebank_station:40:60", "obj": "Meet Da at the lights on Dumbarton Road", "time": 150},
			{"say": [["", "The lights go green. The cab doesnae move."], ["", "It rolls forward, very slowly, intae a bus shelter. The meter's still runnin'. £4.20."], ["MICK", "Da? ...Da!"]]},
			{"wait": 2.0},
			{"teleport": "near:home:4:4"},
			{"time_of_day": 14.0},
			{"say": [["", "The wake. Sandwiches. Everybody in black."], ["MAW", "He'd have hated this. No' enough pies."], ["DA (NOTE)", "If anything happens tae me, it wisnae the supper. Well. Maybe a wee bit the supper."], ["DA (NOTE)", "They've had their money, son. Don't let them tell ye different."], ["MAW", "Then go an' get it back, son."]]},
			{"outfit": "suit"},
		],
	},
	# ------------------------------------------------------------------ Chapter 4
	"coffin_club": {
		"title": "Haud Yer Wheesht", "start": "near:city_chambers:120:60", "reward": 500,
		"blurb": "Tam's office is above a goth club. Amy knows the back door.",
		"steps": [
			{"title": "CHAPTER 4\nHAUD YER WHEESHT"},
			{"time_of_day": 23.5},
			{"spawn": "amy", "kind": "goth", "name": "AMY", "look": AMY, "at": "near:mick:3:2", "face_mick": true},
			{"say": [["AMY", "Tam's office is above the Coffin Club. Goth night. Ye'll need tae wear black."], ["MICK", "I'm wearin' a green an' white scarf."], ["AMY", "Aye. That's the problem."]]},
			{"outfit": "goth"},
			{"say": [["MICK", "If anybody fae work sees this I'm movin' tae Spain."], ["AMY", "Ye look like a sad vampire. It's perfect."]]},
			{"spawn": "b1", "kind": "worker", "name": "BOUNCER", "look": BOUNCER, "at": "near:barrowland:12:6"},
			{"spawn": "b2", "kind": "worker", "name": "BOUNCER", "look": BOUNCER, "at": "near:barrowland:14:9"},
			{"goto": "near:barrowland:-18:-14", "obj": "Round the back. Fire exit. Keep the heid doon", "on_foot": true, "time": 240},
			{"say": [["AMY", "I love a fire exit. Very underrated, a fire exit."], ["", "Tam's office. Torchlight on the ledger."], ["MICK", "'Rab Reid. Paid in full. 2019.' ...He paid it. He PAID it."], ["AMY", "Second signature. 'A. Kerr.' Is that who I think it is?"], ["MICK", "Aye. Ma pal fae the polis."], ["", "Princess the dug trots in. Barks once."], ["MICK", "Naw. Naw, Princess. Good girl. Please."]]},
			{"wanted": 2},
			{"fight": ["b1", "b2"], "obj": "The bouncers are comin'. Deal wi' them"},
			{"lose_polis": true, "obj": "Lose the polis"},
			{"flag": "amy_unlocked"},
			{"despawn": ["amy"]},
		],
	},
	# ------------------------------------------------------------------ Merged: Amy
	"cathouse": {
		"title": "Gie's Peace", "start": "near:central_station:-120:-160", "reward": 100,
		"blurb": "A night at the Cathouse with Amy (and Stevie, uninvited). Don't spill the pints.",
		"steps": [
			{"title": "GIE'S PEACE"},
			{"time_of_day": 22.0},
			{"spawn": "amy", "kind": "goth", "name": "AMY", "look": AMY, "at": "near:mick:2:3", "face_mick": true},
			{"say": [["AMY", "Ye're buyin'. Four pints. Doon the big stairs. Don't spill a drop."], ["MICK", "I've carried a sausage supper through a derby crowd. I can handle stairs."], ["AMY", "Prove it."]]},
			{"pint": 4, "obj": "Carry the pints doon the Cathouse stairs: tap PUNCH when the pint's level"},
			{"say": [["AMY", "No' a drop. Ah'm impressed. Ye might be a keeper, Mick Reid."], ["MICK", "Might?"], ["AMY", "Don't push it."], ["STEVIE", "See, that's what they WANT ye tae think."]]},
			{"fade": "Later..."},
			{"say": [["AMY", "That wis... fine."], ["MICK", "FINE?"], ["AMY", "Fine's good fae a goth, Mick. Fine's practically a sonnet."]]},
			{"behaviour": 3},
		],
	},
	# ------------------------------------------------------------------ Chapter 5
	"subway": {
		"title": "Gaun Yersel'", "start": "near:home:-8:4", "reward": 800,
		"blurb": "Kerr's lifted Shannon. Get his phone.",
		"steps": [
			{"title": "CHAPTER 5\nGAUN YERSEL'"},
			{"say": [["MAW", "Sit doon. We're havin' a nice tea, like a normal family."], ["", "A knock at the door. DS Kerr an' two uniforms."], ["DS KERR", "Found somethin' in Shannon's locker. Terrible. Teenagers, eh?"], ["MICK", "She's never touched anythin' stronger than a Girder in her life."]]},
			{"say": [["SHANNON (TEXT)", "kerrs driver has his phone. hes at partick. gettin the subway in"], ["MICK", "Right. Maw, keep ma tea warm."], ["MAW", "Ye've no' even started it!"]]},
			{"teleport": "near:riverside_museum:120:40"},
			{"car": "motor", "type": "saloon", "at": "road:near:mick:10:0"},
			{"car": "kerr_car", "type": "saloon", "at": "road:near:mick:-14:4"},
			{"enter": "motor", "obj": "Get in the motor. Kerr's driver's got the phone!"},
			{"chase": "kerr_car", "to": "queen_street", "speed": 18.0, "obj": "Follow Kerr's driver intae the toon", "lost_line": "Lost him. Shannon's still in a cell."},
			{"spawn": "driver", "kind": "worker", "name": "KERR'S DRIVER", "look": {"jacket": Color(0.1, 0.1, 0.12), "trousers": Color(0.1, 0.1, 0.12)}, "at": "near:queen_street:4:4"},
			{"goto": "queen_street", "radius": 12.0, "obj": "Catch him before the Subway"},
			{"fight": ["driver"], "obj": "Get Kerr's phone aff him"},
			{"say": [["MICK", "Got it. Every text. Every payment. Every 'size nine'."], ["AULD WUMMAN", "Is this your stop, son? Because it's mine."]]},
			{"flag": "have_kerrs_phone"},
		],
	},
	# ------------------------------------------------------------------ Chapter 6
	"finale": {
		"title": "Here's Tae Us, Wha's Like Us", "start": "titan_crane", "reward": 5000,
		"blurb": "It ends where it started. The Titan, at dusk.",
		"steps": [
			{"title": "CHAPTER 6\nHERE'S TAE US, WHA'S LIKE US"},
			{"time_of_day": 21.6},
			{"weather": "clear"},
			{"say": [["MICK", "See when it's like this? Ye'd never leave."], ["BIG TAM", "I liked your da, Michael. That's why I'm doin' this masel'."]]},
			{"give": ["pistol", 60]},
			{"give": ["armour", 1]},
			{"spawn": "tam", "kind": "worker", "name": "BIG TAM", "look": TAM, "weapon": "pistol", "at": "near:titan_crane:18:10"},
			{"spawn": "g1", "kind": "worker", "name": "MORAN HEAVY", "look": BOUNCER, "weapon": "pistol", "at": "near:titan_crane:14:16"},
			{"spawn": "g2", "kind": "worker", "name": "MORAN HEAVY", "look": BOUNCER, "weapon": "bat", "at": "near:titan_crane:22:4"},
			{"spawn": "g3", "kind": "worker", "name": "MORAN HEAVY", "look": BOUNCER, "weapon": "pistol", "at": "near:titan_crane:10:22"},
			{"spawn": "deek", "kind": "ned", "name": "DEEK MORAN", "look": DEEK, "weapon": "knife", "at": "near:titan_crane:24:18"},
			{"fight": ["tam", "g1", "g2", "g3", "deek"], "obj": "Take doon the Moran firm"},
			{"car": "kerr_car", "type": "saloon", "at": "road:near:titan_crane:30:-20"},
			{"say": [["DS KERR", "Michael! Son! We can share it!"], ["MICK", "Naw, Alan. You can share a cell."]]},
			{"car": "motor", "type": "saloon", "at": "road:near:mick:-8:6"},
			{"enter": "motor", "obj": "Kerr's runnin'. Get a motor"},
			{"chase": "kerr_car", "to": "dalmuir", "speed": 19.0, "obj": "Stop Kerr afore he hits the Erskine Bridge (ram him!)", "lost_line": "Kerr got away. He'll be in Marbella by Tuesday."},
			{"say": [["DS KERR", "Awright! Awright. I'll come quietly."], ["MICK", "Ye've never done anythin' quietly in yer life, Alan."]]},
			{"ending": true},
		],
	},
	# ------------------------------------------------------------------ Specials
	"haste_ye_back": {"title": "Haste Ye Back", "start": "near:titan_crane:6:6", "reward": 200, "blurb": "Amsterdam away day. Flight's at six.", "steps": [
			{"title": "HASTE YE BACK"},
			{"say": [["TEXT – STEVIE", "AMSTERDAM. CLOVERS AWAY. FLIGHT'S AT SIX. WHERE ARE YE"], ["MICK", "Six? It's... aw naw."], ["TEXT – MAW", "Yer passport's in the bread bin. Bring me back cheese. NOT the smelly one."], ["MICK", "Bread bin. Course it is. Paisley. Airport. Five minutes. Easy. Ish."]]},
			{"goto": "airport_drop_off", "radius": 14.0, "obj": "Get tae Glasgow Airport before the flight", "time": 300, "timeout_line": "Ye missed the flight. The boys are in Amsterdam. You're in Clydebank."},
			{"spawn": "stag", "kind": "punter", "name": "STAG", "look": {"jacket": Color(0.2, 0.35, 0.2), "trousers": Color(0.55, 0.15, 0.12), "fire": true}, "at": "near:airport_drop_off:6:4", "one_punch": true, "panic": true},
			{"spawn": "bestman", "kind": "punter", "name": "BEST MAN", "look": {"jacket": Color(0.95, 0.95, 0.95), "trousers": Color(0.2, 0.3, 0.2)}, "at": "near:airport_drop_off:10:-2", "face_mick": true},
			{"say": [["STAG", "AAAAAAAAH! MA KILT! MA GOOD KILT!"], ["BEST MAN", "He tried tae drink a flamin' sambuca wi' his eyes shut!"], ["STAG", "IT WIS A DARE!"], ["MICK", "He's runnin' aboot in front o' the doors. I'm no' missin' this flight for a man on fire."]]},
			{"knock": "stag", "obj": "Punch the burning man tae put him on the deck", "on_foot": true},
			{"look": "stag", "set": {"fire": false}},
			{"say": [["MICK", "Stop, drop an' roll, big man. Mainly drop."], ["STAG", "...Cheers, pal. Ye've saved ma life. An' ma sporran."]]},
			{"cash": -20},
			{"title": "-£20\nHe charged ye for the sambuca"},
			{"spawn": "jim", "kind": "punter", "name": "JIM", "look": {"jacket": Color(0.15, 0.2, 0.45), "trousers": Color(0.25, 0.25, 0.28)}, "at": "near:airport_drop_off:3:-3", "face_mick": true},
			{"spawn": "reporter", "kind": "worker", "name": "REPORTER", "look": {"jacket": Color(0.6, 0.1, 0.15), "female": true, "hair_style": "long"}, "at": "near:airport_drop_off:5:-5", "face_mick": true},
			{"title": "STV CLYDESIDE – LIVE"},
			{"say": [["REPORTER", "Dramatic scenes at Glasgow Airport. With me is the hero of the hour."], ["JIM", "Aye, that wis me. Jim. I seen the flames, an' I just... reacted."], ["JIM", "Put him oot wi' ma bare hands. Didnae even think aboot it. That's Glasgow, by the way."], ["REPORTER", "And did you know the man?"], ["JIM", "Naw. But I'd dae it again. For anybody. That's who I am."], ["MICK", "Ye were stood at the Costa wi' a flat white, Jim."], ["JIM", "Aye, an' I nearly dropped it. That's how brave I wis."], ["MICK", "Ah've no' got time for this. Ah've a plane tae catch."]]},
			{"title": "Jim's tryin' tae take the credit.\nThe internet's no' havin' it. #NotJim"},
			{"behaviour": 10},
			{"goto": "glasgow_airport", "radius": 6.0, "obj": "Get through the departures doors", "on_foot": true},
			{"fade": "FLIGHT SA 1888 TO AMSTERDAM"},
			{"say": [["MICK", "Made it. Window seat. Wee bottle o' wine. This is the life, Mick."], ["CAPTAIN", "Ladies and gentlemen, due to fog in Amsterdam we'll be diverting to... Prestwick."], ["MICK", "...Prestwick."], ["TEXT – AMY", "Jim's on the news sayin he saved a man. Ye're in the background punchin him. Ye're trendin x"]]},
			{"despawn": ["stag", "bestman", "jim", "reporter"]},
		]},
	"keep_the_heid": {
		"title": "Keep the Heid", "start": "near:duke_statue:-20:10", "reward": 150,
		"blurb": "Somebody's nicked the cone aff the Duke.",
		"steps": [
			{"title": "KEEP THE HEID"},
			{"time_of_day": 6.0},
			{"spawn": "s1", "kind": "student", "name": "STUDENT", "at": "near:duke_statue:6:4", "walk_to": "near:duke_statue:140:-60", "one_punch": true},
			{"spawn": "s2", "kind": "student", "name": "STUDENT", "at": "near:duke_statue:8:2", "walk_to": "near:duke_statue:150:-40", "one_punch": true},
			{"spawn": "s3", "kind": "student", "name": "STUDENT WI' THE CONE", "at": "near:duke_statue:5:6", "walk_to": "near:duke_statue:130:-80", "one_punch": true},
			{"say": [["STUDENT", "Fur the DISSERTATION!"], ["MICK", "Naw. Naw. Some things are sacred."]]},
			{"fight": ["s1", "s2", "s3"], "obj": "Get the cone back aff the students"},
			{"goto": "duke_statue", "radius": 4.0, "obj": "Put the cone back on the Duke's heid", "on_foot": true},
			{"say": [["MICK", "As God intended."], ["COUNCIL WORKER", "Health an' safety, pal. It's comin' doon."], ["MICK", "...It'll be back by teatime."], ["COUNCIL WORKER", "Oh aye. Always is."]]},
			{"behaviour": 5},
		],
	},
	"slipway": {
		"title": "Away an' Bile Yer Heid", "start": "near:riverside_museum:-60:-40", "reward": 200,
		"blurb": "The amber stroll's blocking the road again. Mick has a council van and an idea.",
		"steps": [
			{"title": "AWAY AN' BILE YER HEID"},
			{"outfit": "hivis"},
			{"say": [["MICK", "Forty minutes stuck behind a flute band. Forty. Right."], ["MICK", "Council van. Hi-vis. Nobody questions a man in hi-vis."]]},
			{"spawn": "a1", "kind": "amber", "name": "AMBER STROLLER", "at": "near:mick:14:0"},
			{"spawn": "a2", "kind": "amber", "name": "AMBER STROLLER", "at": "near:mick:15:2"},
			{"spawn": "a3", "kind": "amber", "name": "AMBER STROLLER", "at": "near:mick:16:-2"},
			{"spawn": "a4", "kind": "amber", "name": "AMBER STROLLER", "at": "near:mick:17:1"},
			{"spawn": "a5", "kind": "amber", "name": "AMBER STROLLER", "at": "near:mick:18:-1"},
			{"spawn": "a6", "kind": "amber", "name": "AMBER STROLLER", "at": "near:mick:19:2"},
			{"say": [["MICK (MEGAPHONE)", "DIVERSION! Follow the man in the hi-vis, please! Lovely tune, lads!"]]},
			{"escort": ["a1", "a2", "a3", "a4", "a5", "a6"], "to": "near:riverside_museum:10:40", "obj": "Lead the band doon the boat slipway", "time": 240},
			{"say": [["", "The whole band marches straight doon the slipway an' intae the Clyde. Shallow end. Naebody's hurt."], ["", "They wade back oot, soakin', still playin'."], ["MICK", "Cleanest they've been in years. Ye're welcome, lads!"]]},
			{"despawn": ["a1", "a2", "a3", "a4", "a5", "a6"]},
			{"behaviour": -3},
			{"say": [["GLESGALIVE", "#SlipwayStroll is trending number one in Scotland."]]},
		],
	},
	"blitz": {
		"title": "Mony a Mickle Maks a Muckle", "start": "geo:-4.2541:55.8613", "reward": 0,
		"blurb": "A red phone box on Buchanan Street that's bigger on the inside.",
		"steps": [
			{"title": "THE BUCHANAN TIME BOX"},
			{"say": [["MICK", "Since when has there been a phone box here? ...It's bigger on the inside. Naw it's no'. Aye it is."], ["MICK", "There's a dial. Every phone box needs a dial. Whit's the worst that can happen?"], ["", "The dial spins on its own. 13 . 03 . 1941. Clydebank."]]},
			{"era": "1941"},
			{"teleport": "near:clydebank_station:20:-40"},
			{"time_of_day": 20.8},
			{"weather": "clear"},
			{"title": "MONY A MICKLE MAKS A MUCKLE\nClydebank, 13 March 1941"},
			{"outfit": "arp"},
			{"say": [["MICK", "Where's the Asda? Where's... everythin'? Who's wearin' a tin hat?"], ["WARDEN", "You are, son. Ye're the new warden. Don't ask me, the office sent ye."], ["WARDEN", "Jerry's comin' up the Clyde the night. The yards an' Singer's are the target, an' this toon's lit up like the Barras at Christmas."], ["WARDEN", "Every light oot. Noo. Or ah'll be writin' tae yer maw."]]},
			{"lights": 6, "around": "mick", "radius": 70.0, "time": 150, "obj": "Blackout: put oot the street lamps"},
			{"say": [["WARDEN", "Better. But the closes an' the shops are on the mains. Pull the master fuses at the substation boxes."], ["MICK", "Is this whit health an' safety looked like before health an' safety?"]]},
			{"fuses": 3, "around": "mick", "radius": 80.0, "hold": 1.5, "time": 150, "obj": "Pull the master fuses (stand at each box)"},
			{"say": [["WARDEN", "Ye've done it. The whole toon's black. Listen..."], ["", "A low drone, like a thousand bees wi' a grudge."]]},
			{"sirens": true},
			{"raid": 0.35},
			{"shelter": "a", "at": "pave:near:mick:-55:45"},
			{"say": [["WARDEN", "Sirens! Here they come. There's weans oot in the street still. Anderson shelter's in the back green, that way."], ["MICK", "Weans first. Then ah'm havin' a word wi' whoever's drivin' that dial."]]},
			{"spawn": "w1", "kind": "student", "name": "WEAN", "look": {"build": 0.7, "jacket": Color(0.45, 0.3, 0.2), "beard": false, "hat": "cap", "hat_col": Color(0.25, 0.2, 0.15)}, "at": "pave:near:mick:14:8"},
			{"spawn": "w2", "kind": "student", "name": "WEAN", "look": {"build": 0.7, "jacket": Color(0.3, 0.35, 0.45), "beard": false}, "at": "pave:near:mick:-12:10"},
			{"spawn": "w3", "kind": "student", "name": "WEAN", "look": {"build": 0.7, "jacket": Color(0.5, 0.15, 0.15), "beard": false, "female": true, "hair_style": "long"}, "at": "pave:near:mick:10:-14"},
			{"spawn": "w4", "kind": "student", "name": "WEAN", "look": {"build": 0.7, "jacket": Color(0.25, 0.4, 0.25), "beard": false}, "at": "pave:near:mick:-8:-12"},
			{"say": [["WEAN", "Mister! Ma maw's at the munitions an' ma da's at the yards. Whit dae we dae?"], ["MICK", "Stay wi' me. Hold hands. Naebody stops for sweeties."], ["WEAN", "Ye talk funny, mister."]]},
			{"raid": 0.55},
			{"escort": ["w1", "w2", "w3", "w4"], "to": "spot:a", "obj": "Get the weans tae the shelter", "time": 180},
			{"say": [["WEAN", "It's dark in here. An' it smells o' tatties."], ["MICK", "That's the smell o' bein' alive, wee man. Stay put."], ["WARDEN", "The tenement on the corner's took a hit. There's folk under it. Dig, son!"]]},
			{"raid": 0.7},
			{"rubble": 3, "around": "mick", "radius": 45.0, "hold": 2.5, "time": 150, "obj": "Dig folk oot the rubble (stand at each pile)"},
			{"shelter": "b", "at": "pave:near:mick:60:-50"},
			{"spawn": "w5", "kind": "student", "name": "WEAN", "look": {"build": 0.65, "jacket": Color(0.4, 0.38, 0.3), "beard": false, "female": true, "hair_style": "long"}, "at": "pave:near:mick:-70:-30"},
			{"spawn": "w6", "kind": "student", "name": "WEAN", "look": {"build": 0.7, "jacket": Color(0.2, 0.25, 0.4), "beard": false, "hat": "cap", "hat_col": Color(0.2, 0.2, 0.25)}, "at": "pave:near:mick:-74:-26"},
			{"spawn": "w7", "kind": "student", "name": "WEAN", "look": {"build": 0.6, "jacket": Color(0.55, 0.45, 0.2), "beard": false}, "at": "pave:near:mick:-66:-34"},
			{"say": [["WARDEN", "Three mair weans hidin' in a close doon the road, an' the first shelter's full. There's another by the canal."], ["MICK", "Course there is. Nae bother. Ah love a wee jog under the Luftwaffe."]]},
			{"raid": 0.9},
			{"escort": ["w5", "w6", "w7"], "to": "spot:b", "obj": "Find the weans in the close, get them tae the second shelter", "time": 210},
			{"raid": 1.3},
			{"say": [["", "The ground shakes. The sky over the yards is orange."], ["WEAN", "Mister, are you a angel?"], ["MICK", "Naw, hen. Ah'm fae Dalmuir. Close enough."]]},
			{"wait": 4.0},
			{"raid": 0.0},
			{"sirens": false},
			{"say": [["WARDEN", "That's them away. For the night. Ye did good, son. Whoever ye are."], ["", "On 13 and 14 March 1941 the Clydebank Blitz killed 528 people. Of about 12,000 homes, only 7 were left undamaged."], ["", "Thousands were saved by wardens, firemen, neighbours and shelters like these. The town rebuilt. The Titan crane survived."]]},
			{"unlock_outfit": "gallifreyan"},
			{"unlock_outfit": "arp"},
			{"behaviour": 20},
			{"era": ""},
			{"teleport": "geo:-4.2541:55.8613"},
			{"time_of_day": 14.0},
			{"outfit": "trackie"},
			{"say": [["MICK", "...Ah need a seat. An' a Girder. An' a long talk wi' that phone box."], ["", "Unlocked in yer wardrobe: The Fourth Gallifreyan an' the ARP warden uniform. The Time Box is aye there if ye want tae go back."]]},
		],
	},
}


## Is mission `id` available to start right now?
static func unlocked(id: String) -> bool:
	var f: Dictionary = Game.flags
	if id == "blitz":
		return true             # the Time Box is aye on Buchanan Street
	if f.get("done_" + id, false) and id != "keep_the_heid" and id != "blitz":
		return false
	if not f.get("chapter1_done", false):
		return false
	var i := ORDER.find(id)
	if i == 0:
		return true
	if i > 0:
		return f.get("done_" + ORDER[i - 1], false)
	match id:
		"haste_ye_back":
			return true
		"keep_the_heid":
			return f.get("done_debts", false) and not f.get("done_keep_the_heid", false)
		"slipway":
			return f.get("done_haste_ye_back", false)
		"blitz":
			return not f.get("done_blitz", false)
	return false
