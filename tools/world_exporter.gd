@tool
extends EditorScript

# ⚠️ MATCH YOUR TILESET: 
# Your rock says ID: 1 at the bottom of the screen. 
# Click your tree tile to check its ID, and update these two numbers!
const TREE_SOURCE_ID = 0  
const ROCK_SOURCE_ID = 1  

const CHUNK_SIZE = 64
const SAVE_PATH = "res://data/chunks/" 

func _run():
	var scene_root = get_scene() # Built-in Godot 4 way to grab the open scene
	if not scene_root:
		print("❌ Error: No active scene open in the editor workspace!")
		return
		
	var tilemap = scene_root.find_child("TileMapLayer", true, false) as TileMapLayer
	if not tilemap:
		print("❌ Error: Could not find a TileMapLayer node named 'TileMapLayer' in this scene.")
		return

	print("⏳ Reading TileMap Layer boundaries...")
	var used_rect = tilemap.get_used_rect()
	
	if used_rect.size == Vector2i.ZERO:
		print("❌ Error: The TileMapLayer is completely empty. Paint something first!")
		return
		
	print("📦 Found painted boundaries: ", used_rect)

	var start_chunk_x = floor(used_rect.position.x / float(CHUNK_SIZE))
	var start_chunk_y = floor(used_rect.position.y / float(CHUNK_SIZE))
	var end_chunk_x = ceil((used_rect.position.x + used_rect.size.x) / float(CHUNK_SIZE))
	var end_chunk_y = ceil((used_rect.position.y + used_rect.size.y) / float(CHUNK_SIZE))

	var files_created = 0

	for cx in range(start_chunk_x, end_chunk_x):
		for cy in range(start_chunk_y, end_chunk_y):
			if _export_single_chunk(tilemap, cx, cy):
				files_created += 1

	print("🎉 Success! Baked ", files_created, " binary chunk files into ", SAVE_PATH)

func _export_single_chunk(tilemap: TileMapLayer, cx: int, cy: int) -> bool:
	var has_data = false
	var tile_data_array = PackedInt32Array()
	tile_data_array.resize(CHUNK_SIZE * CHUNK_SIZE)
	tile_data_array.fill(0) 

	var start_x = cx * CHUNK_SIZE
	var start_y = cy * CHUNK_SIZE

	for ly in range(CHUNK_SIZE):
		for lx in range(CHUNK_SIZE):
			var gx = start_x + lx
			var gy = start_y + ly
			var cell_coords = Vector2i(gx, gy)
			
			var source_id = tilemap.get_cell_source_id(cell_coords)
			if source_id == -1:
				continue
				
			var array_index = (ly * CHUNK_SIZE) + lx
			has_data = true

			if source_id == TREE_SOURCE_ID:
				tile_data_array[array_index] = 1 
			elif source_id == ROCK_SOURCE_ID:
				tile_data_array[array_index] = 2 
			else:
				tile_data_array[array_index] = 0

	if has_data:
		var file_name = SAVE_PATH + "chunk_" + str(cx) + "_" + str(cy) + ".bin"
		var file = FileAccess.open(file_name, FileAccess.WRITE)
		if file:
			for id in tile_data_array:
				file.store_16(id) 
			file.close()
			print("💾 Saved file: ", file_name)
			return true
	return false
