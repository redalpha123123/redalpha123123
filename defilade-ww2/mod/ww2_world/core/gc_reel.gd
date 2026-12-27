extends RefCounted
## A clip filmed on the player's own computer (ui/gc_film.gd): small pictures with the moment of each, and the sound.
## One file for a clip: MAGIC, then a Dictionary {"times": seconds, "frames": pictures (WebP), "rate", "sound": 16 bit mono}.

const MAGIC := 0x31524347           # "GCR1"
const DIR := "user://gc_campaign/strikes"     # beside the save: a new version of the mod keeps them
const SIZE := Vector2i(854, 480)
const QUALITY := 0.5
const RATE := 22050

static func path_of(id: String) -> String:
	return DIR.path_join(id + ".reel")

static func shrink(img: Image, crop: Rect2i) -> PackedByteArray:
	## Runs on a worker thread.
	var out := img.get_region(crop)
	out.convert(Image.FORMAT_RGB8)
	out.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	return out.save_webp_to_buffer(true, QUALITY)

static func sound(pcm: PackedByteArray, rate: int, stereo: bool, from: float, to: float) -> PackedByteArray:
	## 16 bit PCM of the whole take -> the stretch from..to, mono, at RATE.
	var step := 4 if stereo else 2
	var have := pcm.size() / step
	var n := int((to - from) * RATE)
	var out := PackedByteArray()
	out.resize(n * 2)
	out.fill(0)
	var ratio := float(rate) / RATE
	for i in n:
		var k := int((from + float(i) / RATE) * rate)
		if k < 0:
			continue
		if k + int(ratio) >= have:
			break
		var sum := 0
		var m := maxi(1, int(ratio))
		for j in m:
			sum += pcm.decode_s16((k + j) * step)
			if stereo:
				sum += pcm.decode_s16((k + j) * step + 2)
		out.encode_s16(i * 2, sum / (m * (2 if stereo else 1)))
	return out

static func write(path: String, reel: Dictionary) -> bool:
	## Whole or not at all: a clip half written when the game closes must not be found later.
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".part"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_32(MAGIC)
	f.store_var(reel)
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		DirAccess.remove_absolute(tmp)
		return false
	DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK

static func read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 8 or f.get_32() != MAGIC:
		return {}
	var d = f.get_var()
	if not (d is Dictionary) or not (d.get("times") is PackedFloat32Array) or not (d.get("frames") is Array) or d["frames"].is_empty() \
			or d["times"].size() != d["frames"].size():
		return {}
	return d

static func frame_at(times: PackedFloat32Array, t: float) -> int:
	## The last picture taken by the moment t.
	return clampi(times.bsearch(t, false) - 1, 0, times.size() - 1)

static func stream(reel: Dictionary) -> AudioStreamWAV:
	var s = reel.get("sound")
	if not (s is PackedByteArray) or s.is_empty():
		return null
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(reel.get("rate", RATE))
	w.stereo = false
	w.data = s
	return w
