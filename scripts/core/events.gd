extends Node
## Global event bus (autoload "Events").
## Systems emit and listen here instead of holding references to each other,
## which keeps modules decoupled (missions listen for gameplay events, the HUD
## listens for state changes, and so on).

signal player_entered_vehicle(vehicle: Node)
signal player_exited_vehicle(vehicle: Node)
signal cash_changed(amount: int)
signal objective_changed(text: String)
signal notify(text: String, seconds: float)
signal district_changed(district_name: String)
signal weather_changed(state: String)
signal settings_changed
signal player_died
signal player_respawned
signal vehicle_destroyed(vehicle: Node)
