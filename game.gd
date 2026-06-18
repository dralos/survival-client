extends Node2D

@onready var tilemap: TileMapLayer = $TileMapLayer

# 📦 PRELOAD SCENES: Load them into memory so we can spawn them dynamically
const PLAYER_SCENE = preload("res://player.tscn")
const REMOTE_PLAYER_SCENE = preload("res://scenes/remote_player_placeholder.tscn")

const OBJECT_REGISTRY = {
	"tree": preload("res://objects/tree.tscn"),
	"rock": preload("res://objects/rock.tscn"),
}

const CHUNK_SIZE = 64
const TILE_SIZE = 32
const CHUNK_PIXELS = CHUNK_SIZE * TILE_SIZE

# --- MULTIPLAYER TRACKING ---
var local_player: CharacterBody2D = null
var local_id: String = "" # Will be assigned when the server welcomes us

var remote_players = {} # Tracks other players: {"player_XYZ": NodePointer}
var spawned_objects = {} # Tracks trees/rocks: {"tree_10_12": NodePointer}
var loaded_chunks = {}
var current_chunk = Vector2i(-999, -999)

func _ready():
	# Wait for the network confirmation before spawning our local player avatar
	NetworkManager.welcome_received.connect(_on_welcome_received)
	NetworkManager.chunk_received.connect(_on_chunk_data_received)
	NetworkManager.world_update_received.connect(_on_server_broadcast_update)
	print("⏳ Game Manager initialized. Awaiting server welcome packet...")

func _on_welcome_received(assigned_id: String):
	print("[Network] 🟢 Welcome packet received! Player ID: ", assigned_id)
	local_id = assigned_id
	# 🌟 Safe to spawn now! The server handshake is complete.
	_spawn_local_player(Vector2(200, 200))
	
func _process(_delta):
	# 🛑 SAFETY: If our local player hasn't been spawned yet, stop and wait.
	if not local_player: 
		return
		
	# Calculate chunk position based on our dynamically spawned local player
	var p_chunk = Vector2i(
		floor(local_player.global_position.x / CHUNK_PIXELS),
		floor(local_player.global_position.y / CHUNK_PIXELS)
	)
	
	if p_chunk != current_chunk:
		current_chunk = p_chunk
		_request_nearby_chunks(current_chunk)

# --- SPAWNING FUNCTIONS ---

func _spawn_local_player(spawn_position: Vector2):
	if local_player: return
	local_player = PLAYER_SCENE.instantiate() as CharacterBody2D
	local_player.global_position = spawn_position
	
	var camera = local_player.find_child("Camera2D", true, false)
	if camera: camera.enabled = true
	add_child(local_player)
	print("[Game] 🛠️ Local player spawned at: ", spawn_position)

func _spawn_remote_player(id: String, spawn_position: Vector2):
	if remote_players.has(id): return
	
	# ✅ FIX 1: Instantiates the dedicated placeholder scene instead of clone player
	var r_player = REMOTE_PLAYER_SCENE.instantiate()
	r_player.global_position = spawn_position
	r_player.name = id
	
	# Safety checks to disable background loops if placeholder uses complex nodes
	if r_player.has_method("set_physics_process"):
		r_player.set_physics_process(false) 
	var camera = r_player.find_child("Camera2D", true, false)
	if camera: camera.enabled = false
		
	add_child(r_player)
	remote_players[id] = r_player
	print("[Game Sync] 👥 Spawned remote player puppet: ", id)

# --- NETWORK PACKET HANDLING ---
func _request_nearby_chunks(center: Vector2i):
	print("[Chunks] 🗺️ Player entered chunk ", center, ". Checking surrounding map grid...")
	for x in range(center.x - 1, center.x + 2):
		for y in range(center.y - 1, center.y + 2):
			var pos = Vector2i(x, y)
			if not loaded_chunks.has(pos):
				loaded_chunks[pos] = false
				print("[Network] 📤 Outbound: Requesting chunk data for grid position: ", pos)
				NetworkManager.send_chunk_request(x, y)

func _on_chunk_data_received(cx: int, cy: int, tiles: Array):
	print("[Network] 📥 Inbound: Received chunk (", cx, ", ", cy, ") containing ", tiles.size(), " tiles.")
	
	loaded_chunks[Vector2i(cx, cy)] = true
	var start_gx = cx * CHUNK_SIZE
	var start_gy = cy * CHUNK_SIZE
	var debug_spawn_counter = 0

	for i in range(tiles.size()):
		var tile_id = tiles[i]
		if tile_id == 0: continue 

		var lx = i % CHUNK_SIZE
		var ly = i / CHUNK_SIZE
		var gx = start_gx + lx
		var gy = start_gy + ly

		var obj_type = "tree" if tile_id == 1 else "rock"
		var unique_id = obj_type + "_" + str(gx) + "_" + str(gy)

		if spawned_objects.has(unique_id): continue

		if OBJECT_REGISTRY.has(obj_type):
			var obj_instance = OBJECT_REGISTRY[obj_type].instantiate()
			obj_instance.global_position = Vector2(gx * TILE_SIZE, gy * TILE_SIZE)
			
			if obj_instance.has_method("init_object"):
				obj_instance.init_object(unique_id)

			add_child(obj_instance)
			spawned_objects[unique_id] = obj_instance
			debug_spawn_counter += 1

	print("[Game Sync] 🔨 Finished parsing chunk (", cx, ", ", cy, "). Spawned ", debug_spawn_counter, " assets.")

func _on_server_broadcast_update(data: Dictionary):
	# ✅ FIX 2: Wrapped checks inside clean, separate if-blocks so they don't block each other.
	
	# 👥 --- PLAYER SYNC LOOP ---
	if data.has("players"):
		var server_players = data["players"]
		
		# Step A: Spawn new players or track positional vectors
		for pid in server_players.keys():
			if pid == local_id: 
				continue # Never spawn a puppet copy of our own self!
				
			var p_info = server_players[pid]
			var server_pos = Vector2(p_info.get("x", 0.0), p_info.get("y", 0.0))
			
			if not remote_players.has(pid):
				_spawn_remote_player(pid, server_pos)
			else:
				if is_instance_valid(remote_players[pid]):
					remote_players[pid].global_position = server_pos

		# Step B: Clean up network entities that disconnected from the cluster
		for pid in remote_players.keys():
			if not server_players.has(pid):
				if is_instance_valid(remote_players[pid]):
					remote_players[pid].queue_free()
				remote_players.erase(pid)
				print("[Game Sync] 🚫 Removed disconnected player puppet: ", pid)

	# 🪵 --- ENVIRONMENTAL OBJECTS SYNC LOOP ---
	if data.has("objects"):
		var server_objects = data["objects"]
		
		for obj_id in server_objects.keys():
			var obj_data = server_objects[obj_id]
			var obj_type = obj_data.get("type", "")
			var is_dead = obj_data.get("is_dead", false)

			# If an object is harvested, wipe it from existence cleanly
			if is_dead:
				if spawned_objects.has(obj_id):
					if is_instance_valid(spawned_objects[obj_id]):
						spawned_objects[obj_id].queue_free()
					spawned_objects.erase(obj_id)
				continue

			# Dynamic factory lookup to build rocks or trees live
			if not spawned_objects.has(obj_id) and OBJECT_REGISTRY.has(obj_type):
				var new_node = OBJECT_REGISTRY[obj_type].instantiate()
				new_node.global_position = Vector2(obj_data.get("x", 0.0), obj_data.get("y", 0.0))
				add_child(new_node)
				
				spawned_objects[obj_id] = new_node
				print("[Game Sync] ✨ Live update spawned object: ", obj_type, " ID: ", obj_id)
