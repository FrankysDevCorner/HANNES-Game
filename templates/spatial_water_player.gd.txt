extends AudioStreamPlayer3D
## One native positional loop, moved to the closest sampled water surface
## at 5 Hz. No player per river station, no frame-based mesh traversal.
@export var water_points:PackedVector3Array
const UPDATE_SECONDS:=.2
var update_timer:Timer

func _ready() -> void:
	update_source()
	update_timer=Timer.new()
	update_timer.wait_time=UPDATE_SECONDS
	update_timer.timeout.connect(update_source)
	add_child(update_timer)
	update_timer.start()

func nearest(local_listener:Vector3) -> Vector3:
	var point:=water_points[0] if not water_points.is_empty() else Vector3.ZERO
	var best:=INF
	for candidate in water_points:
		var distance:=local_listener.distance_squared_to(candidate)
		if distance<best:
			best=distance
			point=candidate
	return point

func update_source() -> void:
	if water_points.is_empty() or not is_inside_tree(): return
	var world:=get_parent().get_parent() as Node3D
	if world==null: return
	var camera:=get_viewport().get_camera_3d()
	var listener:=camera.global_position if is_instance_valid(camera) else global_position
	global_position=world.to_global(nearest(world.to_local(listener)))
