@tool
extends Node

@export var trigger_json_export: bool = false:
	set(value):
		if value == true:
			export_world_fast()
			notify_property_list_changed()

func export_world_fast():
	trigger_json_export = false
	
	print("\n==========================================")
	print("[FAST EXPORTER] Starting optimized file export...")
	print("==========================================")
	
	var map_layer = get_parent().get_node_or_null("TileMapLayer")
	if not map_layer:
		print("[ERROR] Could not find TileMapLayer node via parent!")
		return
		
	var data = {
		"tile_size": 64,
		"trees": [],
		"benches": [],
		"boxes": [],
		"rocks": []
	}
	
	var total_nodes = map_layer.get_child_count()
	var current_index = 0
	
	for child in map_layer.get_children():
		current_index += 1
		
		# Pull the source path name directly from the file system metadata
		var scene_path = ""
		if child.scene_file_path != "":
			scene_path = child.scene_file_path.get_file().to_lower()
		else:
			scene_path = child.name.to_lower()
			
		# Look for CollisionShape2D properties safely
		var shape_type = "point"
		var radius = 0.0
		var size_x = 0.0
		var size_y = 0.0
		var offset_x = 0.0
		var offset_y = 0.0
		
		for sub_child in child.get_children():
			if sub_child is CollisionShape2D:
				offset_x = sub_child.position.x
				offset_y = sub_child.position.y
				if sub_child.shape:
					if sub_child.shape is CapsuleShape2D:
						shape_type = "capsule"
						radius = sub_child.shape.radius
					elif sub_child.shape is RectangleShape2D:
						shape_type = "rectangle"
						size_x = sub_child.shape.size.x
						size_y = sub_child.shape.size.y
				break
				
		# Build a tightly structured entity dictionary
		var entity_entry = {
			"x": snapped(child.global_position.x + offset_x, 0.1),
			"y": snapped(child.global_position.y + offset_y, 0.1),
			"st": shape_type
		}
		
		# Only append shape parameters if they aren't default empty values
		if shape_type == "capsule":
			entity_entry["r"] = radius
		elif shape_type == "rectangle":
			entity_entry["w"] = size_x
			entity_entry["h"] = size_y
			
		# Categorize lightning fast based on filename match strings
		if "tree" in scene_path:
			data["trees"].append(entity_entry)
		elif "rock" in scene_path or "stone" in scene_path:
			data["rocks"].append(entity_entry)
		elif "bench" in scene_path:
			data["benches"].append(entity_entry)
		elif "box" in scene_path or "chest" in scene_path:
			data["boxes"].append(entity_entry)
			
		if current_index % 100 == 0 or current_index == total_nodes:
			print(" -> Processed ", current_index, "/", total_nodes, " items...")

	# Write out the JSON file minified (no whitespace spacing) so it saves instantly
	var file = FileAccess.open("res://world_data.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data)) # Removed the "\t" parameter to stop formatting lags
		file.close()
		print("[SUCCESS] Saved! Trees: ", data["trees"].size(), " | Rocks: ", data["rocks"].size())
	else:
		print("[ERROR] Could not write map data file to disk.")
	print("==========================================\n")
