class_name VehicleData
extends RefCounted
## Vehicle definitions as data. Speeds in m/s (1 m/s = 2.24 mph), sizes in metres.
## Tune handling here: accel, brake, turn (rad/s at full lock), grip (how fast
## sideways slide is corrected; lower = driftier).

const TYPES := {
	"hatchback": {
		"name": "Kestrel Hatch", "size": Vector3(1.75, 1.45, 3.9), "max_speed": 44.0,
		"accel": 9.0, "brake": 22.0, "turn": 2.3, "grip": 7.0, "coast": 2.0, "health": 100.0,
		"wheel_r": 0.32, "cabin": 0.55, "colors": [Color(0.7, 0.1, 0.1), Color(0.15, 0.3, 0.6), Color(0.8, 0.8, 0.8), Color(0.25, 0.45, 0.3), Color(0.9, 0.75, 0.2)],
	},
	"saloon": {
		"name": "Ardent Saloon", "size": Vector3(1.85, 1.45, 4.7), "max_speed": 52.0,
		"accel": 10.5, "brake": 24.0, "turn": 2.0, "grip": 6.5, "coast": 1.8, "health": 120.0,
		"wheel_r": 0.34, "cabin": 0.5, "colors": [Color(0.1, 0.1, 0.12), Color(0.5, 0.52, 0.55), Color(0.35, 0.1, 0.12), Color(0.85, 0.85, 0.85)],
	},
	"cab": {
		"name": "Hackney Cab", "size": Vector3(1.8, 1.8, 4.6), "max_speed": 40.0,
		"accel": 8.0, "brake": 22.0, "turn": 2.4, "grip": 7.0, "coast": 2.0, "health": 130.0,
		"wheel_r": 0.34, "cabin": 0.62, "colors": [Color(0.05, 0.05, 0.06)],
	},
	"van": {
		"name": "Clydesdale Van", "size": Vector3(2.0, 2.3, 5.2), "max_speed": 36.0,
		"accel": 7.0, "brake": 18.0, "turn": 1.8, "grip": 6.0, "coast": 2.5, "health": 160.0,
		"wheel_r": 0.36, "cabin": 0.3, "colors": [Color(0.92, 0.92, 0.92), Color(0.2, 0.25, 0.5), Color(0.75, 0.2, 0.15)],
	},
	"motorbike": {
		"name": "Thistle 600", "size": Vector3(0.7, 1.2, 2.1), "max_speed": 58.0,
		"accel": 14.0, "brake": 26.0, "turn": 2.9, "grip": 9.0, "coast": 2.0, "health": 60.0,
		"wheel_r": 0.33, "cabin": 0.0, "colors": [Color(0.8, 0.1, 0.1), Color(0.1, 0.1, 0.1), Color(0.1, 0.4, 0.8)],
	},
	"bus": {
		"name": "Clyde Coaches Double-Decker", "size": Vector3(2.55, 4.3, 11.0), "max_speed": 24.0,
		"accel": 3.6, "brake": 12.0, "turn": 1.25, "grip": 5.0, "coast": 2.5, "health": 320.0,
		"wheel_r": 0.5, "cabin": 0.0, "colors": [Color(0.42, 0.14, 0.5)],
	},
	# --- Not road vehicles: "kind" picks the physics in Vehicle. ---
	"boat": {
		"name": "Clyde Rib", "kind": "boat", "size": Vector3(2.4, 1.5, 7.0), "max_speed": 26.0,
		"accel": 6.0, "brake": 7.0, "turn": 1.5, "grip": 1.6, "coast": 2.5, "health": 120.0,
		"wheel_r": 0.3, "cabin": 0.0, "colors": [Color(0.9, 0.9, 0.9), Color(0.85, 0.35, 0.05), Color(0.1, 0.2, 0.4)],
	},
	"train": {
		"name": "Scot Trail Electric", "kind": "train", "size": Vector3(2.8, 3.8, 20.0), "max_speed": 33.0,
		"accel": 1.4, "brake": 3.0, "turn": 0.0, "grip": 1.0, "coast": 0.15, "health": 2000.0,
		"wheel_r": 0.45, "cabin": 0.0, "colors": [Color(0.05, 0.1, 0.3)],
	},
	"plane": {
		"name": "Saltire Air Turboprop", "kind": "plane", "size": Vector3(3.0, 4.0, 22.0), "max_speed": 95.0,
		"accel": 5.5, "brake": 6.0, "turn": 0.6, "grip": 4.0, "coast": 0.8, "health": 250.0,
		"wheel_r": 0.5, "cabin": 0.0, "colors": [Color(0.95, 0.95, 0.97)],
	},
	"police": {
		"name": "Caledon Police Interceptor", "size": Vector3(1.85, 1.5, 4.7), "max_speed": 55.0,
		"accel": 12.0, "brake": 26.0, "turn": 2.2, "grip": 7.5, "coast": 1.8, "health": 150.0,
		"wheel_r": 0.34, "cabin": 0.5, "colors": [Color(0.95, 0.95, 0.95)],
	},
}

## Weights for random parked cars.
const PARKED_ODDS := {"hatchback": 0.35, "saloon": 0.25, "cab": 0.1, "van": 0.15, "motorbike": 0.12, "bus": 0.03}
