extends Node3D
## Stand-in for Defilade's game object, as far as main.gd looks at it.

const Sys := preload("mission/mission_system.gd")
const Menu := preload("ui/tester_menu.gd")

class Cfg extends RefCounted:
	var mission := ""
	var mode := 0
	var mapgen := ""
	var campaign_seed := 0
	var factions := [0, 1]
	var style := 0
	var campaign_continue := false
	var campaign_start := ""

class War extends RefCounted:
	var units := []
	var systems := []

class Front extends Node3D:
	var war = null
	var full := false
	func camera_front() -> Vector2:
		return Vector2(1400, 1400)
	func set_full_control(on: bool) -> void:
		full = on
	func save() -> void:
		pass

class Hud extends RefCounted:
	var ui_on := false

var cfg = Cfg.new()
var campaign = null
var hud = Hud.new()
var vehicles := []
var pits := []
var looked := []                # where the camera was sent
var left := 0
var supply = null               # logistics/supply_net.gd; tests that need a rear bring one
var missions := {}              # name -> mission, from the mounted packs
var tester_menu = null          # Defilade's main menu; null during a match

func _start_match(c) -> void:
	tester_menu = null
	campaign = Front.new()
	add_child(campaign)
	campaign.war = War.new()
	var sy := Sys.new()
	sy.setup(c.mission, missions[c.mission])
	campaign.war.systems.append(sy)
	campaign.war.units = sy.units

func save_game(new_ids := false):
	return sys().copy(new_ids)

func load_game(saved) -> bool:
	## A save of Defilade: the field as it was. It needs the mission it was made from.
	if not missions.has(saved.mf.mission_name()):
		return false
	if campaign != null:
		campaign.queue_free()
	if tester_menu != null:
		tester_menu.visible = false         # the node stays, as in the game: whoever shows it again lays it over the battle
	tester_menu = null
	campaign = Front.new()
	add_child(campaign)
	campaign.war = War.new()
	var sy = saved.copy()
	campaign.war.systems.append(sy)
	campaign.war.units = sy.units
	return true

func quit_to_menu() -> void:
	## The player leaves by Defilade's own pause menu.
	campaign.queue_free()
	campaign = null
	open_menu()

func open_menu() -> void:
	tester_menu = Menu.new()
	add_child(tester_menu)

func sys():
	return campaign.war.systems[0] if campaign != null else null

func camera_focus() -> Vector3:
	return Vector3.ZERO

func look_at_ground(p: Vector3) -> void:
	looked.append(p)

func leave_match() -> void:
	left += 1
	campaign.queue_free()
	campaign = null
