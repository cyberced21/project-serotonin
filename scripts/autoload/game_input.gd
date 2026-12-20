extends Node
## Registers input actions in code so the prototype works without editing the Input Map.
## Once you're happy with the bindings you can move them into Project Settings > Input Map.

const BINDINGS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"gather": [KEY_E],
	# also E: on a villager it talks instead of gathering (see player.gd)
	"interact": [KEY_E],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"crouch": [KEY_CTRL, KEY_C],
	# swap the fishing tool: spear <-> rod
	"swap_fishing": [KEY_Q],
	# the seed you plant (Goldmeadow's farm: plans/goldmeadow-farm.md)
	"cycle_seed": [KEY_R],
	# the Skills page (levels, XP, perks, talents), straight from play
	"skills": [KEY_K],
	# the satchel: every resource, found or not, and the HUD pins (plans/satchel.md)
	"satchel": [KEY_I],
	# the world map (scripts/map)
	"map": [KEY_M],
	# the lantern you carry: light it / put it out, hold to raise it (scripts/lantern.gd)
	"lantern": [KEY_L],
	"raise_lantern": [KEY_F],
	# the voxel test hill (scripts/voxel_hill): hold to dig a tidy square block; put down / take up a lamp
	"careful_dig": [KEY_R],
	"place_lamp": [KEY_T],
	# the grappling hook (scripts/grapple.gd): hold to reel in, let go to fly on; also right mouse
	"grapple": [KEY_G],
	# debug builds only
	"debug_menu": [KEY_F1],
	"debug_skip_time": [KEY_F6],
	"debug_give_items": [KEY_F7],
	"debug_village_tier": [KEY_F8],
	"debug_give_xp": [KEY_F9],
	"debug_reset_save": [KEY_F10],
}

func _enter_tree() -> void:
	for action in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("gather", click)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("grapple", right)
