extends RefCounted
## Base for core tests: tiny assertion helpers that report to the runner.

var runner = null

func check(cond: bool, msg := "check failed") -> void:
	if not cond:
		runner.fail(msg)

func eq(a, b, msg := "") -> void:
	if a != b:
		runner.fail("%s expected %s, got %s" % [msg, str(b), str(a)])

func near(a: float, b: float, by: float, msg := "") -> void:
	if absf(a - b) > by:
		runner.fail("%s expected about %s, got %s" % [msg, str(b), str(a)])

func failed() -> bool:
	## Something in this test has gone wrong already: a loop over many cases stops at the first.
	return runner.failures > 0
