extends RefCounted
## Which portrait belongs to whom. Real people keep their real photographs (data/world2026/photos) or a silhouette:
## an invented face never goes to a real name. Invented people take one from data/world2026/portraits by a fixed rule,
## so the same man has the same face in every save. Paths are given for gc_campaign.photo_path().

const DIR := "portraits/"
const INVENTED_LEADERS := ["New president", "Newly elected president", "New government", "Opposition leader"]
const EAST := ["RUS", "BLR"]
## Rows of the sheets by country: first cells for the generals, the last row (42-48) is civilians.
const EUR := {"NOR": 0, "FIN": 1, "SWE": 2, "DNK": 3, "EST": 4, "LVA": 5, "LTU": 6, "DEU": 7, "AUT": 8, "POL": 9, "CZE": 10, "HUN": 11, "SVK": 12, "CHE": 13,
	"FRA": 14, "BEL": 15, "NLD": 16, "GBR": 17, "IRL": 18, "ESP": 21, "PRT": 22, "ITA": 23, "GRC": 25, "SRB": 28, "HRV": 29, "BIH": 30, "ALB": 31, "BGR": 32, "ROU": 33, "MKD": 34}
const SOUTH := {"TUR": 0, "ARM": 7, "GEO": 8, "AZE": 9, "ISR": 14, "LBN": 15, "SYR": 16, "JOR": 17, "IRQ": 21, "SAU": 22, "IRN": 23, "EGY": 35, "LBY": 36, "TUN": 37, "DZA": 38, "MAR": 39, "PSE": 19}

## Three men were painted in a tunic of the First World War, with a standing collar: these are shown in their place.
const OLD_TUNICS := {"staff_09": "rus_40", "eur_00": "eur_26", "eur_06": "eur_30"}

static func _file(sheet: String, i: int) -> String:
	var name := "%s_%02d" % [sheet, i]
	return "%s%s.jpg" % [DIR, OLD_TUNICS.get(name, name)]

static func general(g: Dictionary, f: String) -> String:
	var real := str(g.get("photo", ""))
	if real not in ["", "<null>"]:
		return real
	if not g.get("fictional", false):
		return ""
	var n := maxi(1, int(str(g.get("id", "")).get_slice("-G", 1))) - 1
	if f in EAST:
		return _file("rus", 29 + (n + (0 if f == "RUS" else 11)) % 20)
	if f == "UKR":
		return _file("ukr", (n * 5) % 42)
	if SOUTH.has(f):
		return _file("south", (int(SOUTH[f]) + n * 7) % 42)
	return _file("eur", (int(EUR.get(f, absi(hash(f)) % 42)) + n * 7) % 42)

static func leader(l: Dictionary, f: String) -> String:
	var real := str(l.get("photo", ""))
	if real not in ["", "<null>"]:
		return real
	if str(l.get("name", "")) == "Matvei Ratnikov":
		return chief()
	if not (str(l.get("name", "")) in INVENTED_LEADERS):
		return ""
	if f in EAST:
		return _file("rus", 5)
	return _file("ukr" if f == "UKR" else ("south" if SOUTH.has(f) else "eur"), 42 + absi(hash(f + str(l["name"]))) % 7)

static func advisor(f: String) -> String:
	## The chief of staff who speaks to the player.
	return {"RUS": _file("rus", 33), "BLR": _file("rus", 33), "UKR": _file("ukr", 8)}.get(f, _file("eur", 8))

static func chief() -> String:
	return _file("staff", 15)

static func staff(p: Dictionary, book: Dictionary) -> String:
	## A man of the General Staff's tree: the first fifteen were painted from their characters, the rest by the lists of names.
	for i in book["people"].size():
		if book["people"][i]["name"] == p.get("name", ""):
			return _file("staff", i)
	for i in book["spare"].size():
		if book["spare"][i][1] == p.get("name", ""):
			return _file("rus", i)
	for i in book["honest"].size():
		if book["honest"][i][1] == p.get("name", ""):
			return _file("rus", 14 + i)
	return ""
