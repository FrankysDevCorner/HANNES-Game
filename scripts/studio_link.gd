extends RefCounted
## Opt-in, local-only, bounded WebSocket transport for World ZIP bytes.
## The existing WorldImporter remains the only parser of received worlds.
signal world_received(data: PackedByteArray, request_id: int)
const PORT := 47628
const ADDRESS := "127.0.0.1"
const PROTOCOL := "hannes-play-world-v1"
const CHUNK := 256 * 1024
const LIMIT := 128 * 1024 * 1024
const HELLO_TIMEOUT := 5000
const BUILD_TIMEOUT := 180000
const CHUNK_TIMEOUT := 15000
var server := TCPServer.new()
var peer: WebSocketPeer
var stream: StreamPeerTCP
var session_code := ""
var error := ""
var phase := ""
var deadline := 0
var expected := 0
var bytes := PackedByteArray()
var request_id := 0

func start(port: int = PORT) -> bool:
	stop()
	error = ""
	if server.listen(port, ADDRESS) != OK:
		error = "Could not open the local Studio link port. Another Game may be using it."
		return false
	session_code = Crypto.new().generate_random_bytes(16).hex_encode()
	if session_code.length() != 32:
		stop()
		error = "Could not create a secure link code."
		return false
	return true

func active() -> bool:
	return server.is_listening()

func stop() -> void:
	server.stop()
	reset_peer()
	session_code = ""

func reset_peer() -> void:
	request_id += 1
	if is_instance_valid(stream):
		stream.disconnect_from_host()
	peer = null
	stream = null
	phase = ""
	deadline = 0
	expected = 0
	bytes = PackedByteArray()

func reply(message: Dictionary) -> bool:
	return peer != null and peer.get_ready_state() == WebSocketPeer.STATE_OPEN and peer.send_text(JSON.stringify(message)) == OK

func reject(message: String) -> void:
	# Leave a short interval for the response to arrive before disconnecting.
	# No world changes are allowed on a rejected or partial transfer.
	bytes = PackedByteArray()
	expected = 0
	if not reply({"type":"error","message":message}):
		reset_peer()
		return
	phase = "done"
	deadline = Time.get_ticks_msec() + HELLO_TIMEOUT

func complete(id: int, ok: bool, message: String) -> void:
	if phase != "importing" or id != request_id:
		return
	if not reply({"type":"result","ok":ok,"message":message}):
		reset_peer()
		return
	phase = "done"
	deadline = Time.get_ticks_msec() + HELLO_TIMEOUT

func poll() -> void:
	if not active():
		return
	if server.is_connection_available():
		var incoming := server.take_connection()
		if incoming != null:
			if peer != null or incoming.get_connected_host() != ADDRESS:
				incoming.disconnect_from_host()
			else:
				stream = incoming
				peer = WebSocketPeer.new()
				peer.supported_protocols = PackedStringArray([PROTOCOL])
				peer.inbound_buffer_size = 2 * CHUNK
				peer.outbound_buffer_size = 65536
				peer.max_queued_packets = 8
				if peer.accept_stream(stream) != OK:
					reset_peer()
					return
				phase = "handshake"
				deadline = Time.get_ticks_msec() + HELLO_TIMEOUT
	if peer == null:
		return
	peer.poll()
	if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED or Time.get_ticks_msec() > deadline:
		reset_peer()
		return
	if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if phase == "handshake":
		if peer.get_selected_protocol() != PROTOCOL or peer.get_requested_url() != ("ws://" + ADDRESS + ":" + str(server.get_local_port()) + "/play-world"):
			reset_peer()
			return
		phase = "auth"
		deadline = Time.get_ticks_msec() + HELLO_TIMEOUT
	# Stop reading as soon as the exact payload is complete. At most four
	# packets per frame; the sender waits for an acknowledgement per chunk.
	for _i in range(4):
		if peer == null or peer.get_available_packet_count() == 0:
			break
		var packet := peer.get_packet()
		handle_packet(packet,peer.was_string_packet())

func handle_packet(packet: PackedByteArray, text: bool) -> void:
	if phase in ["done","importing"]:
		return
	if phase in ["auth","ready"]:
		if not text or packet.size() > 1024:
			reject("Invalid Studio link control message.")
			return
		var message: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not message is Dictionary:
			reject("Invalid Studio link control message.")
			return
		if phase == "auth":
			if message.get("type") != "hello" or message.get("version") != 1 or message.get("token") != session_code:
				reject("Studio link code is invalid. Copy a fresh code from Game.")
				return
			phase = "ready"
			deadline = Time.get_ticks_msec() + BUILD_TIMEOUT
			if not reply({"type":"ready","version":1}):
				reset_peer()
			return
		var size: Variant = message.get("size")
		if message.get("type") != "begin" or not (size is int or size is float) or not is_finite(float(size)) or float(size) != floorf(float(size)) or size < 22 or size > LIMIT:
			reject("World ZIP is outside the allowed 128 MiB transfer limit.")
			return
		expected = int(size)
		bytes = PackedByteArray()
		phase = "upload"
		deadline = Time.get_ticks_msec() + CHUNK_TIMEOUT
		if not reply({"type":"ack","received":0}):
			reset_peer()
		return
	if phase != "upload" or text or packet.is_empty() or packet.size() > CHUNK or bytes.size() + packet.size() > expected:
		reject("Unexpected or oversized Studio world chunk.")
		return
	bytes.append_array(packet)
	deadline = Time.get_ticks_msec() + CHUNK_TIMEOUT
	if not reply({"type":"ack","received":bytes.size()}):
		reset_peer()
		return
	if bytes.size() == expected:
		phase = "importing"
		deadline = Time.get_ticks_msec() + BUILD_TIMEOUT
		var world := bytes
		bytes = PackedByteArray()
		expected = 0
		world_received.emit(world,request_id)
