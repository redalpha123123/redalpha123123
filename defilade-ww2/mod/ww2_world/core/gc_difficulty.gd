extends RefCounted
## How hard the campaign is. One table; the rules ask it at a few places and know nothing of levels:
##   own       income of supplies (and with it the works) and of men of the player's country       gc_nation.income
##   foe       the same for the states at war with the player                                      gc_nation.income
##   strain    how fast the country tires (gc_home.tire), how fast the Kremlin and the officers lose patience (gc_staff._add)
##   field     share of the enemy's men and machines that comes to a battle fought by hand
##   crack     how readily Russia breaks under the blows of a player's Ukraine (gc_giant.pressure)
## "officer" is the campaign as it is measured and written; everything there is 1. A save without a level is played as an officer.
## The start screen sets `chosen` before gc_campaign.new_game(); the world keeps the level and saves it.

const Words := preload("gc_staff_words.gd")
const LEVELS := ["recruit", "officer", "general"]
const NORMAL := "officer"
const RULES := {
	"recruit": {"own": 1.15, "foe": 0.8, "strain": 0.75, "field": 0.8, "crack": 1.12},
	"officer": {"own": 1.0, "foe": 1.0, "strain": 1.0, "field": 1.0, "crack": 1.0},
	"general": {"own": 1.0, "foe": 1.2, "strain": 1.15, "field": 1.0, "crack": 0.88}}

static var chosen := NORMAL          # for the next new campaign
## The course of the war of the next new campaign, chosen on the start page too. Free: gc_campaign.new_game() raises the flag "free_history",
## which is saved with the world and read by gc_total.course() and gc_ai.gd.
static var free_war := false

static func course_about() -> String:
	return "Every front goes where the strength of the armies takes it, and landings may come anywhere. Governments still decide around the real dates." if free_war \
		else "The fronts you do not fight on lean toward what happened in the real war. What you do can still change it."

static func of(w) -> String:
	return w.difficulty if RULES.has(w.difficulty) else NORMAL

static func name_of(id: String) -> String:
	match id:
		"recruit": return Words.pick("Новобранец", "Recruit")
		"general": return Words.pick("Генерал", "General")
	return Words.pick("Офицер", "Officer")

static func about(id: String) -> String:
	match id:
		"recruit": return Words.pick("Враг получает меньше людей и техники, поражения реже приводят к отставке. Подходит для первой кампании.",
			"The enemy gets fewer men and machines, defeats are forgiven more often. Suits a first campaign.")
		"general": return Words.pick("Враг получает больше людей и техники, страна быстрее устаёт от войны, за ошибки приходится платить дороже.",
			"The enemy gets more men and machines, the country tires of the war sooner, and mistakes cost more.")
	return Words.pick("Обычные условия. Исход войны зависит прежде всего от боёв, которые вы проведёте сами.", "Normal conditions. The outcome of the war depends above all on the battles you fight yourself.")

static func _human(w, f: String) -> bool:
	return not w.factions.get(f, {}).get("ai", true)

static func income(w, f: String) -> float:
	var r: Dictionary = RULES[of(w)]
	if of(w) == NORMAL:
		return 1.0
	if _human(w, f):
		return r["own"]
	return r["foe"] if w.enemies_of(f).any(func(e): return _human(w, e)) else 1.0

static func strain(w, f: String) -> float:
	return RULES[of(w)]["strain"] if _human(w, f) else 1.0

static func crack(w) -> float:
	return RULES[of(w)]["crack"]

static func foe_on_field(w) -> float:
	return RULES[of(w)]["field"]
