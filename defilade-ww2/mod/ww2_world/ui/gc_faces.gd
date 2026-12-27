extends RefCounted
## Which portrait belongs to whom. The world of 1939 comes without photographs: a "photo" in the data (a file under <data>/photos) is shown
## when somebody puts one there, everybody else gets the print Look.Photo draws, an officer or a civilian nobody could name.
## An invented face never goes to a real name. Paths are given for gc_campaign.photo_path().

static func _photo(p: Dictionary) -> String:
	var file := str(p.get("photo", ""))
	return "" if file == "<null>" else file

static func general(g: Dictionary, _f: String) -> String:
	return _photo(g)

static func leader(l: Dictionary, _f: String) -> String:
	return _photo(l)

static func advisor(_f: String) -> String:
	## The chief of staff who speaks to the player.
	return ""

static func chief() -> String:
	return ""

static func staff(_p: Dictionary, _book: Dictionary) -> String:
	return ""
