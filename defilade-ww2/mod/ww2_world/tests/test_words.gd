extends "res://tests/gc_test.gd"
## What the player reads: men in their thousands, the course of the war, names of risings and armies.

const Words := preload("res://core/gc_staff_words.gd")
const Say := preload("res://ui/gc_say.gd")
const Tx := preload("res://core/gc_text.gd")
const Campaign := preload("res://core/gc_campaign.gd")
const World := preload("res://core/gc_world.gd")
const Difficulty := preload("res://core/gc_difficulty.gd")

func _new(free: bool):
	Difficulty.free_war = free
	var c = Campaign.new()
	c.new_game("res://data", "world1939/scenario.json", 1, "DEU")
	Difficulty.free_war = false
	return c

func test_men_are_shown_in_thousands() -> void:
	var was: String = Tx.lang
	Tx.lang = "en"
	eq(Words.men(4200), "210,000")
	eq(Words.men(412), "20,600")
	eq(Words.men(3), "150")
	eq(Words.men(4231), "212,000")
	eq(Words.men(29462), "1,470,000")
	eq(Words.men(0), "0")
	eq(Words.men(-12), "−600")
	eq(Say.many("people", 180), "9,000 men")
	eq(Say.many("tank", 1), "1 tank")
	eq(Say.many("ifv", 60), "60 carriers")
	eq(Tx.the("Chinese Communists joins the Allies"), "The Chinese Communists join the Allies")
	eq(Tx.the("Germany declares war on Soviet Union"), "Germany declares war on the Soviet Union")
	eq(Tx.the("Chinese Communists has fallen. Chinese Communists launches a raid"), "The Chinese Communists have fallen. The Chinese Communists launch a raid")
	Tx.lang = was

func test_the_course_of_the_war_is_kept_with_the_campaign() -> void:
	var c = _new(true)
	check(c.world.flags.has("free_history"), "a free war raises the flag")
	eq(c.sim.total.course("SOV", "smolensk"), 1.0, "nothing leans")
	var w = World.new()
	w.from_dict(JSON.parse_string(JSON.stringify(c.world.to_dict())))
	check(w.flags.has("free_history"), "the save keeps it")
	check(not _new(false).world.flags.has("free_history"), "close to history is the rule")

func test_risings_and_armies_have_proper_names() -> void:
	var c = _new(false)
	eq(c.sim.ops._people("DEU"), "German")
	for f in ["DEU", "POL", "JPN"]:
		var numbers: Array = c.world.armies_of(f).map(func(a): return c.sim.command.number(a))
		numbers.sort()
		eq(numbers, range(1, numbers.size() + 1), "every country counts its armies from one, " + f)
	c.sim.total.calm("SVK", ["POL", "FRA"])
	check(str(c.world.log[-1]["text"]).contains("one other country is over"), str(c.world.log[-1]["text"]))
