extends Node3D
## Stand-in for Defilade's game object, as far as main.gd looks at it.

const Sys := preload("mission/mission_system.gd")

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
var missions := {}              # name -> mission, from the mounted packs

func _start_match(c) -> void:
	campaign = Front.new()
	add_child(campaign)
	campaign.war = War.new()
	var sy := Sys.new()
	sy.setup(c.mission, missions[c.mission])
	campaign.war.systems.append(sy)
	campaign.war.units = sy.units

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
