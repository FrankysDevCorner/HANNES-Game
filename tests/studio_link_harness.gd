extends Node
# R8 transport is retained as a developer regression only. Production player
# has no listener, pairing, native launch or network control.
const Link = preload("res://scripts/studio_link.gd")
var link := Link.new()
var app: Node
func _ready() -> void:
	link.world_received.connect(receive)
func _process(_delta: float) -> void:
	if link.active():
		link.poll()
func _exit_tree() -> void:
	link.stop()
func receive(bytes: PackedByteArray, request_id: int) -> void:
	var ok: bool = await app.import_studio_world(bytes)
	link.complete(request_id,ok,"Now playing: " + app.world_title if ok else app.status.text)
