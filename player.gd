extends CharacterBody2D

@onready var coords_label: Label = $CoordsLabel
var last_sent_position: Vector2 = Vector2.ZERO

const SPEED = 150.0
const HARVEST_RANGE = 40.0 # How close in pixels you must be to hit a tree/rock
const MOVEMENT_THRESHOLD: float = 0.5

func _physics_process(_delta):
	# 1. HANDLE MOVEMENT INPUTS
	var direction = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction != Vector2.ZERO:
		velocity = direction * SPEED
	else:
		velocity = velocity.move_toward(Vector2.ZERO, SPEED)

	move_and_slide()
	
	# updating our position 
	var pixel_x = round(global_position.x)
	var pixel_y = round(global_position.y)
	coords_label.text = "(" + str(pixel_x) + ", " + str(pixel_y) + ")"
		
	# 🚀 NETWORK OPTIMIZATION: Only send if we actually moved!
	if global_position.distance_to(last_sent_position) > MOVEMENT_THRESHOLD:
		# Replace with whatever your exact send function is named:
		_send_position_to_server()
		
		# Lock in this position as the new baseline
		last_sent_position = global_position

	# 2. HANDLE HARVEST INPUT (Spacebar / Enter by default in Godot)
	if Input.is_action_just_pressed("ui_accept"):
		print("harvesting")
		_attempt_harvest()

func _send_position_to_server():
	if NetworkManager.is_connected_to_server:
		var payload = {
			"action": "move",
			"x": global_position.x,
			"y": global_position.y
		}
		NetworkManager.socket.send_text(JSON.stringify(payload))

func _attempt_harvest():
	# 🛡️ BULLETPROOF: Grab the absolute root node of the active scene
	var game_node = get_tree().current_scene
	
	# 🕵️ DEBUG PRINT 1: Check what node Godot actually found
	print("\n[Harvest Debug] --- Harvest Triggered ---")
	if not game_node:
		print("[Harvest Debug] ❌ ERROR: Active scene root could not be found!")
		return
	else:
		print("[Harvest Debug] 🎯 Found scene root node named: '", game_node.name, "'")
		
	# 🕵️ DEBUG PRINT 2: Check if game.gd is actually attached here
	if not "spawned_objects" in game_node:
		print("[Harvest Debug] ❌ ERROR: The node '", game_node.name, "' does not have a 'spawned_objects' dictionary! Check if game.gd is attached to this root node.")
		return
	else:
		print("[Harvest Debug] 📦 Memory verified! Total objects tracked in dictionary: ", game_node.spawned_objects.size())

	# 🧭 DISTANCE LOOKUP: Increase range to 80 pixels to ensure target acquisition
	const MAX_RANGE = 80.0 
	var closest_object_id = ""
	var closest_distance = MAX_RANGE

	for obj_id in game_node.spawned_objects.keys():
		var obj_node = game_node.spawned_objects[obj_id]
		if is_instance_valid(obj_node):
			var dist = global_position.distance_to(obj_node.global_position)
			if dist < closest_distance:
				closest_distance = dist
				closest_object_id = obj_id

	# 🕵️ DEBUG PRINT 3: Output selection criteria results
	if closest_object_id != "":
		print("[Harvest Debug] 🪓 SUCCESS! Target locked: ", closest_object_id, " | Distance: ", closest_distance, " pixels.")
		var payload = {
			"action": "harvest",
			"object_id": closest_object_id
		}
		NetworkManager.socket.send_text(JSON.stringify(payload))
	else:
		print("[Harvest Debug] ❌ FAILED: No valid resources were found within ", MAX_RANGE, " pixels of your current position.")
