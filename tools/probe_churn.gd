extends SceneTree
## Prints the water shader's churn spots (Falls landings) in a fresh world (debug).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 5:
		await process_frame
	for i in 8:
		print("churn_%d " % i, RenderingServer.global_shader_parameter_get(StringName("churn_%d" % i)))
	print("water_time ", RenderingServer.global_shader_parameter_get(&"water_time"), " list ", RenderingServer.global_shader_parameter_get_list())
	for f in get_nodes_in_group("falls"):
		print(f.get_path(), " at ", f.global_position, " lands ", f.call("landing"))
	quit()
