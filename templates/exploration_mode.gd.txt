extends Node3D
## An independent, relaxed terrain survey. The four station coordinates
## and the sampled map are embedded; no editor or network is needed.
var world_events:RefCounted
var sequence:RefCounted
@export var mission: Dictionary={}
@export var marker_mesh: ArrayMesh
const RANGE:=2.1
const UNSURVEYED:=Color("#e9bf76")
const SURVEYED:=Color("#80dca8")
var player: CharacterBody3D
var experiment_home: Transform3D
var positions: PackedVector3Array
var sites: Array[Dictionary]=[]
var guidance_enabled:=true
var surveyed:=0
var complete:=false
var ready_ok:=false
var map_open:=false
var survey_requested:=false
var hud_timer:=0.0
var feedback:=""
var feedback_time:=0.0
var hud: CanvasLayer
var objective_label: Label
var direction_label: Label
var prompt_label: Label
var altitude_label: Label
var map_overlay: Panel
var map_panel: Panel
var map_frame: Panel
var goal_marker:Panel
var map_texture: TextureRect
var map_markers: Array[Panel]=[]
var player_marker: Panel
var journal_labels: Array[Label]=[]
var journal_title: Label
var map_position_label: Label
var close_button: Button

func _ready() -> void:
	if mission.is_empty() or marker_mesh==null: return
	positions=mission.get("positions",PackedVector3Array())
	var indices: PackedInt32Array=mission.get("sites",PackedInt32Array())
	var names: PackedStringArray=mission.get("names",PackedStringArray())
	var resolution:=int(mission.get("map_resolution",0))
	var pixels: PackedByteArray=mission.get("map_pixels",PackedByteArray())
	if indices.is_empty() or indices.size()!=names.size() or positions.is_empty() or resolution<2 or resolution>128 or pixels.size()!=resolution*resolution*4: return
	if not mission.has("map_size") or mission.map_size.x<=0 or mission.map_size.y<=0: return
	guidance_enabled=bool(mission.get("rules",{}).get("guidance",true))
	player=get_parent().get_node("Player")
	experiment_home=player.home
	for i in indices.size():
		if indices[i]<=0 or indices[i]>=positions.size(): return
		create_station(i,indices[i],names[i])
	if mission.has("objectives"):
		sequence=load("res://scripts/mission_sequence.gd").new()
		sequence.setup(self,mission,guidance_enabled)
	create_hud()
	if mission.get("rules",{}).has("events"):
		world_events=load("res://scripts/world_events.gd").new()
		world_events.setup(self,"exploration")
	ready_ok=true
	restart()

func create_station(number: int,index: int,caption: String) -> void:
	var station:=Node3D.new()
	station.name="SurveyStation_%02d"%(number+1)
	station.position=positions[index]
	add_child(station)
	# A small grounded pedestal, bright ring and replaceable survey prop.
	var stand:=MeshInstance3D.new()
	var post:=CylinderMesh.new()
	post.top_radius=.20
	post.bottom_radius=.32
	post.height=.65
	stand.mesh=post
	var stand_mat:=StandardMaterial3D.new()
	stand_mat.albedo_color=Color("#56636d")
	stand.material_override=stand_mat
	stand.position.y=.325
	station.add_child(stand)
	var ring:=MeshInstance3D.new()
	var disc:=CylinderMesh.new()
	disc.top_radius=.32
	disc.bottom_radius=.32
	disc.height=.065
	ring.mesh=disc
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=UNSURVEYED
	ring.material_override=mat
	ring.position.y=.67
	station.add_child(ring)
	var visual:=MeshInstance3D.new()
	visual.mesh=marker_mesh
	var bounds:=marker_mesh.get_aabb()
	var factor:=.48/maxf(.001,maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z)))
	visual.scale=Vector3.ONE*factor
	var pivot:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	visual.position=Vector3.UP*.705-pivot*factor
	station.add_child(visual)
	var label:=Label3D.new()
	label.position.y=1.48
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.007
	label.font_size=32
	label.outline_size=8
	station.add_child(label)
	sites.append({"number":number,"index":index,"name":caption,"node":station,"label":label,"material":mat,"visited":false})
	refresh_station(sites[-1])

func refresh_station(site: Dictionary) -> void:
	site.material.albedo_color=SURVEYED if site.visited else UNSURVEYED
	site.label.modulate=SURVEYED if site.visited else UNSURVEYED
	site.label.text=("%02d  ·  %s"%[int(site.number)+1,site.name]) if site.visited else "SURVEY  %02d"%(int(site.number)+1)

func hud_label(parent: Node,caption: String,size: int,color:=Color.WHITE) -> Label:
	var label:=Label.new()
	label.text=caption
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_outline_color",Color("#111b22"))
	label.add_theme_constant_override("outline_size",5)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func panel_style(color: Color,radius: int=8,border_color:=Color.TRANSPARENT,border: int=0) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	style.border_color=border_color
	style.set_border_width_all(border)
	return style

func create_hud() -> void:
	hud=CanvasLayer.new()
	hud.layer=5
	add_child(hud)
	var content:=Control.new()
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var objective:=VBoxContainer.new()
	objective.mouse_filter=Control.MOUSE_FILTER_IGNORE
	objective.position=Vector2(26,76)
	content.add_child(objective)
	objective_label=hud_label(objective,"",23,Color("#f5dba5"))
	direction_label=hud_label(objective,"",17,Color("#dce8f4"))
	altitude_label=hud_label(objective,"",16,Color("#cddbe0"))
	prompt_label=hud_label(content,"",20,Color("#fff0ba"))
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt_label.offset_left=-350
	prompt_label.offset_right=350
	prompt_label.offset_top=48
	prompt_label.offset_bottom=92
	prompt_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var controls:=hud_label(content,"WASD  •  Shift sprint  •  Space jump  •  E record station  •  M map  •  R restart  •  Esc release",16)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_left=26
	controls.offset_right=-26
	controls.offset_top=-36
	controls.offset_bottom=-8
	create_map(content)

func create_map(content: Control) -> void:
	map_overlay=Panel.new()
	map_overlay.add_theme_stylebox_override("panel",panel_style(Color(.05,.075,.09,.78),0))
	map_overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	content.add_child(map_overlay)
	map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_panel=Panel.new()
	map_panel.add_theme_stylebox_override("panel",panel_style(Color("#202d35"),12,Color("#51656e"),1))
	map_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	map_overlay.add_child(map_panel)
	map_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	map_panel.offset_left=-510
	map_panel.offset_right=510
	map_panel.offset_top=-310
	map_panel.offset_bottom=310
	var title:=hud_label(map_panel,"Expedition map",28)
	title.position=Vector2(24,16)
	var subtitle:=hud_label(map_panel,"Terrain elevation  ·  North is −Z",15,Color("#afc3cd"))
	subtitle.position=Vector2(26,56)
	close_button=Button.new()
	close_button.text="Close [M]"
	close_button.position=Vector2(884,558)
	close_button.size=Vector2(110,36)
	close_button.pressed.connect(func(): set_map_open(false))
	map_panel.add_child(close_button)
	map_frame=Panel.new()
	map_frame.position=Vector2(24,86)
	map_frame.size=Vector2(638,464)
	map_frame.add_theme_stylebox_override("panel",panel_style(Color("#121e25"),6,Color("#435862"),1))
	map_panel.add_child(map_frame)
	var img:=Image.create_from_data(int(mission.map_resolution),int(mission.map_resolution),false,Image.FORMAT_RGBA8,mission.map_pixels)
	map_texture=TextureRect.new()
	map_texture.texture=ImageTexture.create_from_image(img)
	map_texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	map_texture.stretch_mode=TextureRect.STRETCH_SCALE
	map_texture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var terrain_size: Vector2=mission.map_size
	var fit:=minf((map_frame.size.x-32.0)/terrain_size.x,(map_frame.size.y-32.0)/terrain_size.y)
	map_texture.size=terrain_size*fit
	map_texture.position=(map_frame.size-map_texture.size)*.5
	map_frame.add_child(map_texture)
	if sequence!=null:
		goal_marker=Panel.new()
		goal_marker.size=Vector2(38,38)
		goal_marker.add_theme_stylebox_override("panel",panel_style(Color.TRANSPARENT,19,Color.WHITE,3))
		map_frame.add_child(goal_marker)
	for site in sites:
		var dot:=Panel.new()
		dot.mouse_filter=Control.MOUSE_FILTER_IGNORE
		dot.size=Vector2(24,24)
		dot.position=map_point(site.node.global_position)-dot.size*.5
		dot.add_theme_stylebox_override("panel",panel_style(UNSURVEYED,12,Color("#102029"),2))
		map_frame.add_child(dot)
		var number:=hud_label(dot,str(int(site.number)+1),15,Color("#18262c"))
		number.add_theme_constant_override("outline_size",0)
		number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		map_markers.append(dot)
	player_marker=Panel.new()
	player_marker.size=Vector2(12,12)
	player_marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	player_marker.add_theme_stylebox_override("panel",panel_style(Color("#f7fcff"),6,Color("#1a4568"),2))
	map_frame.add_child(player_marker)
	var north:=hud_label(map_frame,"N ↑",18,Color("#dce8f4"))
	north.position=Vector2(12,8)
	var legend_you:=hud_label(map_panel,"● You",15,Color("#f7fcff"))
	legend_you.position=Vector2(24,558)
	var legend_station:=hud_label(map_panel,"● Survey station",15,UNSURVEYED)
	legend_station.position=Vector2(102,558)
	var legend_recorded:=hud_label(map_panel,"● Recorded",15,SURVEYED)
	legend_recorded.position=Vector2(258,558)
	var scale_label:=hud_label(map_panel,"%d × %d m  ·  elevation %.1f to %.1f m"%[roundi(terrain_size.x),roundi(terrain_size.y),mission.map_min,mission.map_max],15,Color("#afc3cd"))
	scale_label.position=Vector2(24,584)
	journal_title=hud_label(map_panel,"Survey journal",22,Color("#f5dba5"))
	journal_title.position=Vector2(686,86)
	var journal_step: float=83.0 if sites.size()<=4 else 330.0/sites.size()
	for i in sites.size():
		var entry:=hud_label(map_panel,"",17,Color("#c9d6dc"))
		entry.position=Vector2(686,132+i*journal_step)
		entry.size=Vector2(302,70.0 if sites.size()<=4 else journal_step-7.0)
		entry.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		journal_labels.append(entry)
	map_position_label=hud_label(map_panel,"",16,Color("#c9d6dc"))
	map_position_label.position=Vector2(686,474)
	map_position_label.size=Vector2(302,70)
	map_position_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	map_overlay.hide()

func map_point(pos: Vector3) -> Vector2:
	var terrain_size: Vector2=mission.map_size
	var uv:=Vector2(clampf(pos.x/terrain_size.x+.5,0,1),clampf(pos.z/terrain_size.y+.5,0,1))
	return map_texture.position+uv*map_texture.size

func restart() -> void:
	if not ready_ok: return
	if world_events!=null: world_events.restart()
	if sequence!=null: sequence.restart()
	surveyed=0
	complete=false
	survey_requested=false
	feedback=""
	feedback_time=0.0
	hud_timer=0.0
	for site in sites:
		site.visited=false
		refresh_station(site)
	var home:=experiment_home
	home.origin=positions[0]+Vector3.UP*1.1
	player.home=home
	player.enabled=true
	player.reset_player()
	set_map_open(false)
	update_map()
	update_hud()

func stop() -> void:
	if world_events!=null: world_events.restore()
	if not ready_ok: return
	set_map_open(false)
	ready_ok=false
	survey_requested=false
	player.enabled=true
	player.home=experiment_home
	player.reset_player()

func set_map_open(value: bool) -> void:
	map_open=value
	map_overlay.visible=value
	survey_requested=false
	player.enabled=not value
	if value:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		update_map()
	update_hud()

func _input(event: InputEvent) -> void:
	if ready_ok and world_events!=null and not complete and not map_open and world_events.try_device(event):
		get_viewport().set_input_as_handled()
		return
	if not ready_ok or not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode==KEY_M or (map_open and event.keycode==KEY_ESCAPE):
		set_map_open(not map_open)
		get_viewport().set_input_as_handled()
	elif event.keycode==KEY_R:
		restart()
		get_viewport().set_input_as_handled()
	elif event.keycode==KEY_E:
		if not map_open and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: survey_requested=true
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if not ready_ok: return
	if world_events!=null and not complete and not map_open and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: world_events.tick(delta)
	elif world_events!=null: world_events.pause_devices()
	if survey_requested:
		survey_requested=false
		if not map_open and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: record_nearby()
	if not map_open and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: tick_sequence(delta)
	feedback_time=maxf(0.0,feedback_time-delta)
	hud_timer+=delta
	if hud_timer>=.12:
		hud_timer=0.0
		update_hud()

func feet() -> Vector3:
	return player.global_position-Vector3.UP*1.0

func nearest_site(max_dist: float=INF,unvisited_only: bool=true) -> Dictionary:
	var foot:=feet()
	var picked: Dictionary={}
	var distance:=max_dist
	for site in sites:
		if unvisited_only and site.visited: continue
		var d: float=foot.distance_to(site.node.global_position)
		if d<=distance:
			distance=d
			picked=site
	return picked

func tick_sequence(delta:float)->void:
	if sequence==null or complete or map_open: return
	if sequence.tick(feet(),delta):
		player.play_game_event("objective")
		next_goal()

func next_goal()->void:
	sequence.advance()
	complete=sequence.done()
	if complete: feedback="Mission complete — free exploration"
	else: feedback="Step complete"
	feedback_time=1.5
	update_hud()
	update_map()

func record_nearby() -> bool:
	if not ready_ok or map_open: return false
	var site:=nearest_site(RANGE)
	if sequence!=null and not complete:
		if sequence.kind!="record":
			feedback="Follow the current objective first"
			feedback_time=1.5
			update_hud()
			return false
		site=sites[sequence.current.slot]
		if feet().distance_to(site.node.global_position)>RANGE:
			feedback="Find station %02d first"%(sequence.current.slot+1)
			feedback_time=1.5
			update_hud()
			return false
	if site.is_empty():
		feedback="Already recorded" if not nearest_site(RANGE,false).is_empty() else "Move closer to a survey station"
		feedback_time=2.0
		update_hud()
		return false
	site.visited=true
	surveyed+=1
	if world_events!=null: world_events.milestone(site.node.global_position)
	player.play_game_event("objective")
	refresh_station(site)
	feedback="Recorded: %s"%site.name
	feedback_time=2.5
	if sequence!=null and not complete:
		next_goal()
		return true
	complete=complete or surveyed==sites.size()
	if complete: feedback="Survey complete — free exploration"
	update_hud()
	update_map()
	return true

func compass(target: Vector3) -> String:
	var offset:=target-feet()
	var local:=player.global_basis.inverse()*Vector3(offset.x,0,offset.z).normalized()
	var arrow:="↑" if local.z<-.6 else ("↓" if local.z>.6 else ("→" if local.x>0 else "←"))
	return "%s  ·  %d m"%[arrow,roundi(offset.length())]

func update_map() -> void:
	if not is_instance_valid(map_texture): return
	if goal_marker!=null:
		goal_marker.visible=not sequence.done()
		goal_marker.position=map_point(sequence.target)-goal_marker.size*.5
	journal_title.text="Survey journal  %d/%d"%[surveyed,sites.size()]
	for i in sites.size():
		var site: Dictionary=sites[i]
		var dot: Panel=map_markers[i]
		dot.add_theme_stylebox_override("panel",panel_style(SURVEYED if site.visited else UNSURVEYED,12,Color("#102029"),2))
		var label: Label=journal_labels[i]
		label.text=("%02d · %s\nElevation %.1f m"%[i+1,site.name,positions[int(site.index)].y]) if site.visited else "%02d · Not recorded"%[i+1]
		label.add_theme_color_override("font_color",SURVEYED if site.visited else Color("#c9d6dc"))
	player_marker.position=map_point(feet())-player_marker.size*.5
	var p:=feet()
	map_position_label.text="Your position\nX %.1f m   Z %.1f m\nElevation %.1f m"%[p.x,p.z,p.y]

func update_hud() -> void:
	if not is_instance_valid(objective_label): return
	objective_label.text="SURVEY COMPLETE  ·  FREE EXPLORATION" if complete else "EXPLORE  ·  %d / %d recorded"%[surveyed,sites.size()]
	var target:=nearest_site()
	direction_label.text="All stations recorded" if target.is_empty() else ("Station %02d  %s"%[int(target.number)+1,compass(target.node.global_position)] if guidance_enabled else "Find the remaining stations using your map")
	altitude_label.text="Elevation %.1f m   ·   Map [M]"%feet().y
	var prompt:=""
	if feedback_time>0.0: prompt=feedback
	elif not nearest_site(RANGE).is_empty(): prompt="E — record survey station"
	if sequence!=null:
		objective_label.text=sequence.heading() if not complete else "MISSION COMPLETE  ·  FREE EXPLORATION"
		if not complete:
			direction_label.text=sequence.hint(player)
			if feedback_time<=0:
				prompt="E — record survey station" if sequence.kind=="record" and feet().distance_to(sequence.target)<=RANGE else ""
	prompt_label.text=prompt
