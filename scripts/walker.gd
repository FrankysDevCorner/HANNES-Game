extends CharacterBody3D
## Movement adapted from Beyond the Terrain R6; no horror dependencies.
const WALK_SPEED := 4.5
const SPRINT_SPEED := 8.0
const JUMP_SPEED := 5.2
const MOUSE_SENSITIVITY := 0.0025
var home: Transform3D
var terrain_reset_floor:=INF
var fps_hud: CanvasLayer
var fps_label: Label
var fps_elapsed := 0.0
var web_capture_origin:=Vector2.ZERO
var enabled := true:
	set(value):
		enabled = value
		if is_instance_valid(fps_hud):
			fps_hud.visible = value
		if not value:
			reset_footsteps(true)
			stop_enemy_audio()
@onready var eyes: Camera3D = $Eyes

func _ready() -> void:
	home = global_transform
	var world:=get_parent() as Node3D
	if world!=null and world.has_meta("terrain_min_y"):
		terrain_reset_floor=world.to_global(Vector3(0,float(world.get_meta("terrain_min_y")),0)).y-50.0
	create_fps_hud()

func create_fps_hud() -> void:
	# Player-owned runtime HUD, deliberately not packed into the world scene.
	# Also created in standalone exports using the same walker source.
	fps_hud = CanvasLayer.new()
	fps_hud.name = "FPSHUD"
	fps_hud.layer = 10
	fps_hud.visible = enabled
	add_child(fps_hud)
	fps_label = Label.new()
	fps_label.name = "FPSLabel"
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.add_theme_font_size_override("font_size",18)
	fps_label.add_theme_color_override("font_color",Color.WHITE)
	fps_label.add_theme_color_override("font_outline_color",Color("#111b22"))
	fps_label.add_theme_constant_override("outline_size",6)
	fps_hud.add_child(fps_label)
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps_label.offset_left = -158
	fps_label.offset_right = -16
	fps_label.offset_top = 14
	fps_label.offset_bottom = 44
	update_fps()

func update_fps() -> void:
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func _process(delta: float) -> void:
	if OS.has_feature("web") and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
		web_capture_origin=get_viewport().get_mouse_position()
	if not enabled or not is_instance_valid(fps_label):
		return
	fps_elapsed += delta
	if fps_elapsed >= 0.25:
		fps_elapsed = fmod(fps_elapsed,0.25)
		update_fps()

func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if OS.has_feature("web") and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
			web_capture_origin=event.position
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event.keycode == KEY_R:
			reset_player()
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Chromium can emit a synthetic jump to (0,0) on pointer lock.
		# Only filter that exact initial delta. Normal turns stay untouched.
		if web_capture_origin!=Vector2.ZERO and event.relative!=Vector2.ZERO:
			var warp:bool=web_capture_origin.length()>8 and (event.relative+web_capture_origin).length()<2
			web_capture_origin=Vector2.ZERO
			if warp: return
		rotation.y -= event.relative.x * MOUSE_SENSITIVITY
		eyes.rotation.x = clampf(eyes.rotation.x - event.relative.y * MOUSE_SENSITIVITY, -1.5, 1.5)

func reset_footsteps(stop_sound:bool=false) -> void:
	var stepper:=get_node_or_null("Footsteps")
	if stepper!=null: stepper.reset_stride(stop_sound)

func event_audio() -> Node:
	var world:=get_parent()
	return world.get_node_or_null("EventAudio") if world!=null else null

func play_game_event(id:String) -> void:
	var audio:=event_audio()
	if audio!=null: audio.play_event(id)

func stop_enemy_audio() -> void:
	var audio:=event_audio()
	if audio!=null: audio.stop_enemies()

func reset_player() -> void:
	reset_footsteps(true)
	var audio:=event_audio()
	if audio!=null: audio.stop_all()
	global_transform = home
	velocity = Vector3.ZERO
	eyes.rotation.x = 0

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var direction := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		direction = Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	direction = global_basis * direction.normalized()
	var sprinting:=Input.is_physical_key_pressed(KEY_SHIFT)
	move_player(delta,direction,sprinting,Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and Input.is_physical_key_pressed(KEY_SPACE))

# Shared movement path also supports deterministic physics tests without simulated keys.
func move_player(delta:float,direction:Vector3,sprinting:bool,jumping:bool) -> void:
	if not enabled: return
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	elif jumping:
		velocity.y = JUMP_SPEED
	var before:=global_position
	var was_grounded:=is_on_floor()
	var vertical_speed:=velocity.y
	move_and_slide()
	if global_position.y < minf(home.origin.y-250.0,terrain_reset_floor) or absf(global_position.x) > 550 or absf(global_position.z) > 550:
		reset_player()
		return
	if not was_grounded and is_on_floor() and vertical_speed< -3.4: play_game_event("landing")
	var stepper:=get_node_or_null("Footsteps")
	if stepper!=null:
		var displacement:=global_position-before
		stepper.advance(self,Vector2(displacement.x,displacement.z).length(),was_grounded and is_on_floor(),direction.length_squared()>.01,sprinting)
