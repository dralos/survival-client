extends Node

signal welcome_received(id: String)
signal chunk_received(x: int, y: int, tiles: Array)
signal world_update_received(payload: Dictionary)

var socket = WebSocketPeer.new()
var url = "ws://127.0.0.1:8080/ws"
var is_connected_to_server = false
var local_id: String = ""

func _ready():
	socket.connect_to_url(url)

func _process(_delta):
	socket.poll()
	var state = socket.get_ready_state()
	
	if state == WebSocketPeer.STATE_OPEN:
		is_connected_to_server = true
		while socket.get_available_packet_count() > 0:
			_parse_packet(socket.get_packet())
	elif state == WebSocketPeer.STATE_CLOSED:
		is_connected_to_server = false

func send_chunk_request(cx: int, cy: int):
	if not is_connected_to_server: return
	var payload = JSON.stringify({"x": cx, "y": cy})
	var message = JSON.stringify({"action": "chunk_request", "payload": payload})
	socket.send_text(message)

func _parse_packet(packet: PackedByteArray):
	var json_string = packet.get_string_from_utf8()
	var json = JSON.new()
	
	if json.parse(json_string) != OK: 
		return
		
	var wrapper = json.get_data()
	if typeof(wrapper) != TYPE_DICTIONARY or not wrapper.has("type"): 
		return

	# 🛡️ DEFENSIVE FIX: Check if payload exists and is a valid string before parsing
	var data = {}
	if wrapper.has("payload") and typeof(wrapper.payload) == TYPE_STRING:
		var inner_json = JSON.new()
		if inner_json.parse(wrapper.payload) == OK:
			data = inner_json.get_data()
	else:
		# If the server sent a flat dictionary structure directly, fall back to wrapper
		data = wrapper 

	# 🎯 Route the data based on wrapper type
	match wrapper.type:
		"welcome":
			local_id = data.id
			welcome_received.emit(local_id)
			print("🆔 Handshake verified! My client ID registered on server is: ", local_id)
			
		"chunk_data":
			# Safely extracts chunk vectors and tile layout data arrays
			chunk_received.emit(int(data.cx), int(data.cy), data.tiles)
			
		"world_update":
			world_update_received.emit(data)
