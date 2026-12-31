extends SceneTree
# No web template or external server: real Godot client/server on loopback.
const Link = preload("res://scripts/studio_link.gd")
var passed := 0
var failed := 0
var app: Node
var harness: Node
var link: Link
func _initialize() -> void:
	call_deferred("run")
func check(condition: bool,label: String) -> void:
	if condition:
		passed+=1
		print("PASS ",label)
	else:
		failed+=1
		push_error("FAIL "+label)
func tick() -> void:
	await process_frame
	OS.delay_msec(1)
func client(path := "/play-world",protocol := Link.PROTOCOL) -> WebSocketPeer:
	var ws := WebSocketPeer.new()
	ws.supported_protocols = PackedStringArray([protocol])
	ws.outbound_buffer_size = 2*Link.CHUNK
	if ws.connect_to_url("ws://127.0.0.1:"+str(link.server.get_local_port())+path) != OK:
		return ws
	var until := Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<until:
		ws.poll()
		if ws.get_ready_state()!=WebSocketPeer.STATE_CONNECTING:
			break
		await tick()
	return ws
func receive(ws: WebSocketPeer, timeout:=5000) -> Dictionary:
	var until := Time.get_ticks_msec()+timeout
	while Time.get_ticks_msec()<until:
		ws.poll()
		if ws.get_available_packet_count()>0:
			var response: Variant = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			return response if response is Dictionary else {}
		if ws.get_ready_state()==WebSocketPeer.STATE_CLOSED:
			break
		await tick()
	return {}
func close_client(ws: WebSocketPeer) -> void:
	ws.close()
	var until := Time.get_ticks_msec()+6000
	while link.peer!=null and Time.get_ticks_msec()<until:
		ws.poll()
		await tick()
func authenticate(ws: WebSocketPeer,code: String) -> Dictionary:
	if ws.get_ready_state()!=WebSocketPeer.STATE_OPEN:
		return {}
	ws.send_text(JSON.stringify({"type":"hello","version":1,"token":code}))
	return await receive(ws)
func send_world(ws: WebSocketPeer,bytes: PackedByteArray) -> Dictionary:
	ws.send_text(JSON.stringify({"type":"begin","size":bytes.size()}))
	var initial := await receive(ws)
	if initial.get("received",-1)!=0:
		return {}
	var n := 0
	while n<bytes.size():
		var end := mini(n+Link.CHUNK,bytes.size())
		if ws.send(bytes.slice(n,end))!=OK:
			return {}
		n=end
		var ack := await receive(ws,15000)
		if ack.get("received",-1)!=n:
			return {}
	return await receive(ws,60000)

func run() -> void:
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	harness=preload("res://tests/studio_link_harness.gd").new()
	harness.app=app
	root.add_child(harness)
	link=harness.link
	check(not link.active() and link.session_code.is_empty(),"Local link is off by default")
	await app.load_demo("valley")
	var original: Node3D = app.current_world
	var snapshot: PackedScene = app.snapshot
	link.start()
	check(link.active() and link.session_code.length()==32,"Explicit enable creates session-only random code")
	if not link.active():
		quit(1)
		return
	var code: String = link.session_code
	var ws := await client()
	var message := await authenticate(ws,"00000000000000000000000000000000")
	check(message.get("type")=="error" and app.current_world==original,"Wrong link code is rejected without replacing the world")
	await close_client(ws)
	ws=await client("/wrong-path")
	check((await authenticate(ws,code)).is_empty() and app.current_world==original,"Unexpected endpoint rejected")
	await close_client(ws)
	ws=await client()
	message=await authenticate(ws,code)
	check(message.get("type")=="ready" and message.get("version")==1,"Authenticated protocol negotiation")
	ws.send_text(JSON.stringify({"type":"begin","size":Link.LIMIT+1}))
	message=await receive(ws)
	check(message.get("type")=="error" and link.bytes.is_empty(),"Oversized archive refused before allocation")
	await close_client(ws)
	ws=await client()
	await authenticate(ws,code)
	ws.send_text(JSON.stringify({"type":"begin","size":22}))
	await receive(ws)
	var oversized:=PackedByteArray()
	oversized.resize(23)
	ws.send(oversized)
	message=await receive(ws)
	check(message.get("type")=="error" and app.snapshot==snapshot,"Reject chunk exceeding the announced length")
	await close_client(ws)
	ws=await client()
	await authenticate(ws,code)
	ws.send_text(JSON.stringify({"type":"begin","size":100}))
	await receive(ws)
	ws.send(PackedByteArray([1,2,3]))
	await receive(ws)
	await close_client(ws)
	check(app.snapshot==snapshot and link.bytes.is_empty(),"Disconnected partial transfer is discarded")
	ws=await client()
	await authenticate(ws,code)
	var invalid:=PackedByteArray()
	invalid.resize(24)
	message=await send_world(ws,invalid)
	check(message.get("type")=="result" and message.get("ok")==false and app.snapshot==snapshot,"Malformed world rejected by existing importer")
	await close_client(ws)
	var fixture:=FileAccess.get_file_as_bytes("res://fixtures/studio-controlled-vegetation.zip")
	var data:Dictionary=app.importer.read_bytes(fixture,"legacy.zip")
	app.asset_choices.path="user://r46-link-legacy-assets.cfg"
	app.audio_store.path="user://r46-link-legacy-audio.cfg"
	app.asset_choices.write(app.asset_choices.key_for(data),{})
	app.audio_store.write_world(load("res://scripts/game_rules.gd").key_for(data),load("res://scripts/audio_profiles.gd").defaults())
	ws=await client()
	await authenticate(ws,code)
	message=await send_world(ws,fixture)
	check(message.get("type")=="result" and message.get("ok")==true,"Actual Studio R7 fixture imported over bounded WebSocket chunks")
	check(app.snapshot!=snapshot and app.current_world!=null,"Success commits real world snapshot")
	check(app.current_world.get_node("Player").enabled,"Successful direct import automatically starts play")
	var terrain: Node = app.current_world.get_node_or_null("Terrain")
	check(terrain!=null and terrain.get_child_count()==64,"All 64 GLB chunks preserved")
	var trees: Node = app.current_world.get_node_or_null("Vegetation")
	check(trees!=null and trees.get_meta("tree_count",0)==66,"Controlled vegetation preserved")
	var current_water: Node = app.current_world.get_node_or_null("Water")
	check(current_water!=null and current_water.get_child_count()==2 and app.current_world.get_node("Buildings").get_child_count()==1 and app.current_world.get_node("Bridges").get_child_count()==1,"Water, bridge and building preserved")
	# R57 exposes seven contextual actions in a single navigation bar.
	var controls: Array[Node] = app.navigation.find_children("*","Button",true,false)
	var tools:Array[Node]=app.world_tools.find_children("*","Button",true,false)
	check(controls.size()==5 and controls.has(app.map_size_button) and controls.has(app.tools_button) and controls.has(app.rules_button) and controls.has(app.resume_button) and tools.size()==3 and tools.has(app.asset_button) and tools.has(app.environment_button) and tools.has(app.audio_button) and controls.has(app.graphics_button) and app.navigation.visible and app.game_mode==0 and app.find_children("*","FileDialog",true,false).is_empty(),"Linked world exposes five main actions and three grouped world tools and no file picker")

	await close_client(ws)
	# A second transfer in play mode reuses the same session code.
	snapshot=app.snapshot
	ws=await client()
	var next_ready:=await authenticate(ws,code)
	message=await send_world(ws,fixture)
	check(next_ready.get("type")=="ready" and message.get("ok")==true and app.snapshot!=snapshot and app.current_world.get_node("Player").enabled,"Repeated Play World succeeds without another pairing or menu click")
	await close_client(ws)
	var standalone_path := "user://Studio-Link-R8.zip"
	check(app.exporter.export_project(app.snapshot,standalone_path),"Actual directly played world exports independently")
	print("STUDIO LINK EXPORT ",ProjectSettings.globalize_path(standalone_path))
	link.stop()
	check(not link.active() and link.session_code.is_empty(),"Disable closes listener and clears code")
	link.start()
	check(link.active() and link.session_code!=code,"New session rotates link code")
	ws=await client()
	message=await authenticate(ws,code)
	check(message.get("type")=="error","Old session code is refused")
	await close_client(ws)
	link.stop()
	print("STUDIO LINK SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
