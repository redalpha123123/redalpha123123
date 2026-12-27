extends "res://scripts/ui/front_reserve_chip.gd"
## Defilade's row of the reserve with its dashed lines on the ground. While a unit is picked a line runs to the cursor, and where Windows
## gives the game no cursor (a locked or a hidden desktop) that is a chance point millions of kilometres away. Defilade then draws the
## whole line piece by piece: it stands still for half a minute, eats gigabytes of memory and may fall. Such a line is left out here.

const Rear := preload("gc_rear.gd")

func _marks_pass(im, out, armed):
	super(im, Rear.near_lines(out) if out is Array else out, armed)
