extends "res://tools/bench_dig_feel.gd"
## Checks digging against plans/fundamentals.md's bar in the playground, with its own dig style:
## a hole you can step into within 3 swings, 3 swings a metre of tunnel or fewer, never stuck, and a
## bite cheap enough on the main thread. (tools/bench_dig_feel.gd does the digging; this checks it.)
##   godot --headless --path . -s res://tools/test_dig_feel.gd -- --save-root=user://tmp


func _initialize() -> void:
	checking = true
	super._initialize()
