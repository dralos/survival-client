@tool # This allows the script to run inside the Godot Editor!
extends Node2D

# This creates a toggle button in the inspector panel on the right
@export var trigger_json_export: bool = false:
	set(value):
		# When you click the checkbox in the inspector, it runs this function
		if value == true:
			export_world_to_json()

func export_world_to_json():
	print("Starting map export for Go server...")
	
	var data = {
		"tile_size": 64,
		"trees": [],
		"rocks": [],
	}
	
	# Find your TileMapLayer node (adjust path if necessary)
	var map_layer = get_node_or_null("TileMapLayer")
	if not map_layer:
		print("Error: Could not find TileMapLayer node!")
		return
		
	# Loop through all nodes you painted via the Scenes Collection
	for child in map_layer.get_children():
		# This checks if the node came from your tree/bench/box scenes
		if "tree" in child.name.to_lower():
			data["trees"].append({"x": child.global_position.x, "y": child.global_position.y})
		elif "bench" in child.name.to_lower():
			data["benches"].append({"x": child.global_position.x, "y": child.global_position.y})
		elif "box" in child.name.to_lower() or "chest" in child.name.to_lower():
			data["boxes"].append({"x": child.global_position.x, "y": child.global_position.y})
		elif "rocks" in child.name.to_lower() or "rocks" in child.name.to_lower():
			data["rocks"].append({"x": child.global_position.x, "y": child.global_position.y})
			
	# Save the JSON file directly into your project directory
	# "res://" means it saves right inside your Godot project folder next to your assets!
	var file = FileAccess.open("res://world_data.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t")) # The "\t" makes the JSON pretty/readable
		file.close()
		print("Success! world_data.json has been generated in your project folder.")
	else:
		print("Failed to write file.")
