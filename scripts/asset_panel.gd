extends Control
## A non-destructive editor session. The actual world stays on screen.
## Only previews and a temporary camera belong to this editor, never the
## packed world or the exported Godot scene.
signal apply_requested(choices: Dictionary, profile: String, transforms: Dictionary, vegetation_mix: Dictionary, render_settings: Dictionary, pack: String, world_scale: float, height_scale: float)
signal close_requested
signal optimize_requested(choices: Dictionary, profile: String, transforms: Dictionary, vegetation_mix: Dictionary, render_settings: Dictionary, pack: String, world_scale: float, height_scale: float)
const WorldSizePanel=preload("res://scripts/world_size_panel.gd")
const StudioTheme=preload("res://scripts/studio_theme.gd")
const VegetationPanel=preload("res://scripts/vegetation_panel.gd")
const PackStudio=preload("res://scripts/asset_pack_studio.gd")
const Catalog=preload("res://hannes_assets/catalog.gd")
const Placement=preload("res://scripts/placement_asset.gd")
const Builder=preload("res://scripts/world_builder.gd")
const DOCK_WIDTH:=370.0
const MIN_SCALE:=.25
const MAX_SCALE:=4.0
var library: RefCounted
var world: Node3D
var world_bounds:=AABB()
var records: Array=[]
var choices: Dictionary={}
var transforms: Dictionary={}
var initial_choices: Dictionary={}
var initial_transforms: Dictionary={}
var profile:="original"
var pack_id:="default"
var initial_pack:="default"
var pack_picker: OptionButton
var import_pack_button: Button
var create_pack_button: Button
var picking_pack:=false
var no_results: Label
var pack_studio: Control
var pack_callback: JavaScriptObject
var pack_dialog: FileDialog
var vegetation_mix: Dictionary={}
var vegetation_mode:=false
var size_mode:=false
var size_only:=false
var size_panel: VBoxContainer
var title_label: Label
var pack_heading: HBoxContainer
var pack_row: HBoxContainer
var vegetation_panel: VBoxContainer
var vegetation_button: Button
var anchors_button: Button
var anchor_layout: VBoxContainer
var source_data: Dictionary
var rows: Array[Dictionary]=[]
var filtered: Array[Dictionary]=[]
var anchors: Dictionary={}
var markers: Dictionary={}
var previews: Dictionary={}
var preview_ids: Dictionary={}
var preview_bounds: Dictionary={}
var original_visibility: Dictionary={}
var selected_anchor:=-1
var waiting:=false
var syncing:=false
var forest_available:=false
var editor_scene: Node3D
var camera: Camera3D
var marker_layer: Control
var dock: PanelContainer
var toolbar: PanelContainer
var footer: PanelContainer
var anchor_picker: OptionButton
var content: VBoxContainer
var empty_hint: Label
var search: LineEdit
var asset_list: ItemList
var model_label: Label
var rotation_input: SpinBox
var scale_input: SpinBox
var message: Label
var profile_picker: OptionButton
var apply_button: Button
var close_button: Button
var overview_button: Button
var focus_button: Button
var target:=Vector3.ZERO
var yaw:=.35
var pitch:=.9
var distance:=20.0
var orbiting:=false
var panning:=false

func panel_style() -> StyleBoxFlat:
	return StudioTheme.surface(StudioTheme.BG)

func inset(parent: Control,n: int) -> MarginContainer:
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,n)
	parent.add_child(margin)
	return margin

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	theme=StudioTheme.create()
	editor_scene=Node3D.new()
	editor_scene.name="WorldEditPreview"
	add_child(editor_scene)
	camera=Camera3D.new()
	camera.fov=52
	camera.near=.008
	camera.far=3500
	editor_scene.add_child(camera)
	marker_layer=Control.new()
	marker_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marker_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(marker_layer)
	toolbar=PanelContainer.new()
	toolbar.add_theme_stylebox_override("panel",panel_style())
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toolbar.offset_left=12
	toolbar.offset_right=-12
	toolbar.offset_top=10
	toolbar.offset_bottom=64
	add_child(toolbar)
	var header:=HBoxContainer.new()
	header.add_theme_constant_override("separation",10)
	inset(toolbar,8).add_child(header)
	title_label=Label.new()
	title_label.text="Map Size & Height" if size_only else "Assets & Vegetation"
	title_label.add_theme_font_size_override("font_size",19)
	header.add_child(title_label)
	anchors_button=Button.new()
	anchors_button.text="Anchors"
	anchors_button.toggle_mode=true
	anchors_button.pressed.connect(func(): show_vegetation(false))
	header.add_child(anchors_button)
	vegetation_button=Button.new()
	vegetation_button.text="Vegetation"
	vegetation_button.toggle_mode=true
	vegetation_button.pressed.connect(func(): show_vegetation(true))
	header.add_child(vegetation_button)
	var view_spacer:=Control.new()
	view_spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(view_spacer)
	overview_button=Button.new()
	overview_button.text="Reset Camera"
	overview_button.tooltip_text="Frame the entire terrain. Left-drag orbits, right-drag pans, wheel zooms."
	overview_button.pressed.connect(overview)
	header.add_child(overview_button)
	focus_button=Button.new()
	focus_button.text="Focus selected"
	focus_button.disabled=true
	focus_button.hide()
	focus_button.pressed.connect(focus_selected)
	header.add_child(focus_button)
	dock=PanelContainer.new()
	dock.add_theme_stylebox_override("panel",panel_style())
	dock.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	dock.offset_left=-DOCK_WIDTH-12
	dock.offset_right=-12
	dock.offset_top=76
	dock.offset_bottom=StudioTheme.DOCK_BOTTOM
	add_child(dock)
	var dock_body:=VBoxContainer.new()
	inset(dock,12).add_child(dock_body)
	pack_heading=HBoxContainer.new()
	dock_body.add_child(pack_heading)
	var pack_label:=Label.new()
	pack_label.text="Asset pack"
	pack_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pack_heading.add_child(pack_label)
	import_pack_button=Button.new()
	import_pack_button.text="Import pack…"
	import_pack_button.tooltip_text="Install an existing .hannespack file on this device."
	import_pack_button.pressed.connect(pick_pack)
	pack_heading.add_child(import_pack_button)
	create_pack_button=Button.new()
	create_pack_button.text="Create pack…"
	create_pack_button.tooltip_text="Build a new pack from local .glb files or existing models."
	create_pack_button.pressed.connect(open_pack_studio)
	pack_heading.add_child(create_pack_button)
	pack_row=HBoxContainer.new()
	dock_body.add_child(pack_row)
	pack_picker=OptionButton.new()
	pack_picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pack_picker.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	pack_picker.item_selected.connect(select_pack)
	pack_row.add_child(pack_picker)
	pack_picker.fit_to_longest_item=false
	pack_picker.clip_text=true
	var layout:=VBoxContainer.new()
	layout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical=Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation",8)
	dock_body.add_child(layout)
	anchor_layout=layout
	profile_picker=OptionButton.new()
	profile_picker.add_item("Legacy forest: Conifers")
	profile_picker.add_item("Legacy forest: Stylized pines")
	profile_picker.tooltip_text="Default forest for zones without a category mix"
	profile_picker.item_selected.connect(select_profile)
	dock_body.add_child(profile_picker)
	vegetation_panel=VegetationPanel.new()
	vegetation_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	vegetation_panel.changed.connect(func():
		refresh_forest_choice()
		message.text="Vegetation changes on Apply.")
	vegetation_panel.zone_selected.connect(func(index:int):
		refresh_forest_choice()
		focus_zone(index))
	vegetation_panel.optimize_requested.connect(func():
		if not waiting: optimize_requested.emit(choices.duplicate(true),profile,transforms.duplicate(true),vegetation_mix.duplicate(true),vegetation_panel.render_settings.duplicate(true),pack_id,size_panel.scale_factor,size_panel.height_factor))
	dock_body.add_child(vegetation_panel)
	vegetation_panel.hide()
	size_panel=WorldSizePanel.new()
	dock_body.add_child(size_panel)
	size_panel.hide()
	size_panel.changed.connect(func(): message.text="Map dimensions change on Apply.")
	anchor_picker=OptionButton.new()
	anchor_picker.fit_to_longest_item=false
	anchor_picker.clip_text=true
	anchor_picker.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	anchor_picker.item_selected.connect(func(i: int):
		var id: int=anchor_picker.get_item_id(i)
		if id>=0: select_anchor(id)
		elif selected_anchor>=0: anchor_picker.select(anchor_picker.get_item_index(selected_anchor)))
	layout.add_child(anchor_picker)
	empty_hint=Label.new()
	empty_hint.text="Select an anchor from the list or click its numbered marker in the world."
	empty_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(empty_hint)
	content=VBoxContainer.new()
	content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",8)
	layout.add_child(content)
	model_label=Label.new()
	model_label.add_theme_font_size_override("font_size",17)
	model_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(model_label)
	var transform_row:=HBoxContainer.new()
	content.add_child(transform_row)
	var rot_box:=VBoxContainer.new()
	rot_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	transform_row.add_child(rot_box)
	var rotation_label:=Label.new()
	rotation_label.text="Rotation (°)"
	rot_box.add_child(rotation_label)
	rotation_input=SpinBox.new()
	rotation_input.min_value=-180
	rotation_input.max_value=180
	rotation_input.step=1
	rotation_input.value_changed.connect(func(value: float):
		if not syncing and selected_anchor>=0: set_transform(value,float(effective_transform(selected_anchor,transforms).scale)))
	rot_box.add_child(rotation_input)
	var scale_box:=VBoxContainer.new()
	scale_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	transform_row.add_child(scale_box)
	var scale_label:=Label.new()
	scale_label.text="Scale"
	scale_box.add_child(scale_label)
	scale_input=SpinBox.new()
	scale_input.min_value=MIN_SCALE
	scale_input.max_value=MAX_SCALE
	scale_input.step=.01
	scale_input.value_changed.connect(func(value: float):
		if not syncing and selected_anchor>=0: set_transform(float(effective_transform(selected_anchor,transforms).rotation),value))
	scale_box.add_child(scale_input)
	var reset:=Button.new()
	reset.text="Reset to Studio transform"
	reset.pressed.connect(reset_transform)
	content.add_child(reset)
	search=LineEdit.new()
	search.placeholder_text="Search models or categories…"
	search.clear_button_enabled=true
	search.text_changed.connect(func(_value: String): refresh_catalog())
	content.add_child(search)
	no_results=Label.new()
	no_results.text="No models found. Clear the search to see all."
	no_results.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	StudioTheme.muted(no_results)
	no_results.hide()
	content.add_child(no_results)
	asset_list=ItemList.new()
	asset_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	asset_list.item_selected.connect(select_asset)
	content.add_child(asset_list)
	footer=StudioTheme.preview_footer(self)
	var actions:=StudioTheme.action_row(inset(footer,8))
	# Whole-screen reset and alternative commit belong with the other actions.
	size_panel.reset_button.reparent(actions,false)
	size_panel.reset_button.custom_minimum_size.y=36
	size_panel.reset_button.visible=size_only
	vegetation_panel.optimize_button.reparent(actions,false)
	vegetation_panel.optimize_button.custom_minimum_size.y=36
	vegetation_panel.optimize_button.hide()
	message=Label.new()
	message.mouse_filter=Control.MOUSE_FILTER_IGNORE
	message.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	message.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	StudioTheme.muted(message)
	actions.add_child(message)
	close_button=StudioTheme.action_button(actions,"Cancel",func(): close_requested.emit())
	apply_button=StudioTheme.action_button(actions,"Apply",func(): apply_requested.emit(choices.duplicate(true),profile,transforms.duplicate(true),vegetation_mix.duplicate(true),vegetation_panel.render_settings.duplicate(true),pack_id,size_panel.scale_factor,size_panel.height_factor),true)
	apply_button.tooltip_text="Apply changes and return to Free Play."
	content.hide()
	set_process(false)

func configure(asset_library: RefCounted,data: Dictionary,assigned: Dictionary,forest_profile: String,placed_world: Node3D,bounds: AABB,overrides: Dictionary,mixes := {}, rendering := {}, selected_pack := "default", original_size:=Vector2.ZERO, current_scale:=1.0, original_relief:=0.0, current_height:=1.0) -> void:
	library=asset_library
	pack_id=selected_pack
	initial_pack=selected_pack
	refresh_packs()
	source_data=data
	vegetation_mix=mixes.duplicate(true)
	world=placed_world
	world_bounds=bounds
	if original_size==Vector2.ZERO: original_size=Vector2(bounds.size.x,bounds.size.z)
	size_panel.configure(original_size,current_scale,original_relief,current_height)
	records=data.assets
	choices=assigned.duplicate(true)
	transforms=overrides.duplicate(true)
	initial_choices=assigned.duplicate(true)
	initial_transforms=overrides.duplicate(true)
	forest_available=data.has("vegetation") or data.has("vegetation_zones")
	profile=forest_profile
	profile_picker.hide()
	profile_picker.select(1 if profile=="stylized" else 0)
	vegetation_panel.configure_render(rendering)
	if size_only:
		# This is a separate, focused view; it uses the shared camera, apply
		# transaction and exact committed settings, but never builds catalog
		# previews or exposes the asset-editor navigation.
		show_map_size()
		camera.make_current()
		return
	rebuild_catalog()
	anchor_picker.add_item("Select an anchor",-1)
	# The placeholder uses explicit metadata because OptionButton assigns
	# automatic IDs for -1.
	anchor_picker.set_item_id(0,-100)
	var existing:=world.get_node_or_null("Assets")
	if existing!=null:
		for node in existing.get_children():
			if not node.has_meta("anchor_index"): continue
			var index:=int(node.get_meta("anchor_index"))
			anchors[index]=node
			anchor_picker.add_item("Anchor %02d · %s"%[index+1,name_for(selected_id(index))],index)
			var marker:=Button.new()
			marker.text="%02d"%(index+1)
			marker.tooltip_text="Anchor %02d · %s"%[index+1,name_for(selected_id(index))]
			marker.custom_minimum_size=Vector2(35,30)
			marker.pressed.connect(select_anchor.bind(index))
			marker_layer.add_child(marker)
			markers[index]=marker
	anchors_button.visible=not anchors.is_empty() and forest_available
	if anchors.is_empty(): empty_hint.text="Choose a pack above for game modes. To place individual models or paint vegetation, add Asset Anchors or Vegetation in HANNES Studio."
	vegetation_button.visible=forest_available and not anchors.is_empty()
	vegetation_panel.configure_coverage(world.get_node_or_null("Vegetation"))
	if forest_available: vegetation_panel.configure(data,vegetation_mix)
	show_vegetation(forest_available and anchors.is_empty())
	if anchors.size()==1 and not vegetation_mode: select_anchor(int(anchors.keys()[0]))
	camera.make_current()
	message.text="Click a marker • Left-drag to orbit • Right-drag to pan • Scroll to zoom"
	if anchors.is_empty():
		message.text="Choose a vegetation zone and category mix • Apply to regenerate" if forest_available else "Choose a pack, then Apply to use it in this world."
	set_process(true)

func show_vegetation(value: bool) -> void:
	if waiting or size_only: return
	size_mode=false
	size_panel.hide()
	pack_heading.show()
	pack_row.show()
	vegetation_mode=value and forest_available
	vegetation_panel.visible=vegetation_mode
	vegetation_panel.optimize_button.visible=vegetation_mode
	anchor_layout.visible=not vegetation_mode
	anchors_button.set_pressed_no_signal(not vegetation_mode)
	vegetation_button.set_pressed_no_signal(vegetation_mode)
	dock.show()
	refresh_forest_choice()
	anchor_picker.visible=not vegetation_mode and anchors.size()>1
	empty_hint.visible=not vegetation_mode and selected_anchor<0
	focus_button.disabled=vegetation_mode or selected_anchor<0
	focus_button.visible=not focus_button.disabled
	if vegetation_mode:
		for marker in markers.values(): marker.hide()
		message.text="Choose a vegetation zone and category mix • Apply to regenerate"
		focus_zone(vegetation_panel.selected)
	else:
		if not anchors.is_empty(): message.text="Click a marker • Left-drag to orbit • Right-drag to pan • Scroll to zoom"
		overview()

func refresh_forest_choice()->void:
	# Active category mixes do not use the legacy forest profile.
	profile_picker.visible=vegetation_mode and not vegetation_mix.has(str(vegetation_panel.selected))

func show_map_size() -> void:
	if waiting or not size_only: return
	size_mode=true
	vegetation_mode=false
	anchors_button.hide()
	vegetation_button.hide()
	for marker in markers.values(): marker.hide()
	anchor_layout.hide()
	profile_picker.hide()
	vegetation_panel.hide()
	vegetation_panel.optimize_button.hide()
	pack_heading.hide()
	pack_row.hide()
	size_panel.show()
	focus_button.hide()
	message.text="Apply to rebuild · Water follows the terrain"
	overview()

func focus_zone(index: int) -> void:
	if waiting or not vegetation_mode: return
	overview()
	if not source_data.has("vegetation_zones"): return
	var zone: Dictionary=source_data.vegetation_zones.zones[index]
	var r: Array=zone.bounds.duplicate()
	# Focus the painted portion rather than a full-world raster's empty area.
	var w:=int(zone.width)
	var h:=int(zone.height)
	var raw:=Marshalls.base64_to_raw(zone.weights)
	var lo:=Vector2i(w,h)
	var hi:=Vector2i(-1,-1)
	for y in h:
		for x in w:
			if raw[y*w+x]==0: continue
			lo=Vector2i(mini(lo.x,x),mini(lo.y,y))
			hi=Vector2i(maxi(hi.x,x),maxi(hi.y,y))
	if hi.x>=0:
		var origin:=Vector2(float(r[0]),float(r[1]))
		var span_uv:=Vector2(float(r[2])-origin.x,float(r[3])-origin.y)
		var lower:=origin+span_uv*Vector2(maxf(0,(lo.x-.5)/(w-1)),maxf(0,(lo.y-.5)/(h-1)))
		var upper:=origin+span_uv*Vector2(minf(1,(hi.x+.5)/(w-1)),minf(1,(hi.y+.5)/(h-1)))
		r=[lower.x,lower.y,upper.x,upper.y]
	var uv:=Vector2((float(r[0])+float(r[2]))*.5,(float(r[1])+float(r[3]))*.5)
	target=world_bounds.position+Vector3(uv.x*world_bounds.size.x,world_bounds.size.y*.5,uv.y*world_bounds.size.z)
	var span:=Vector2((float(r[2])-float(r[0]))*world_bounds.size.x,(float(r[3])-float(r[1]))*world_bounds.size.z)
	distance=maxf(8,Vector3(span.x,world_bounds.size.y,span.y).length()*1.04)
	update_camera()

func name_for(id: String) -> String:
	id=library.packs.anchor(id,pack_id)
	return "Default crate" if id=="crate" else str(library.catalog.entry(id).get("name",id))

func selected_id(index: int) -> String:
	return choices.get(str(index),"crate")

func effective_transform(index: int,values: Dictionary) -> Dictionary:
	var a: Dictionary=records[index]
	return values.get(str(index),{"rotation":float(a.rotation),"scale":float(a.scale)})

func overview() -> void:
	if waiting: return
	target=world_bounds.get_center()
	pitch=.94
	yaw=.35
	distance=maxf(8,world_bounds.size.length()*1.04)
	update_camera()

func model_bounds(index: int) -> AABB:
	if preview_bounds.has(index):
		var b: AABB=preview_bounds[index]
		var s:=float(effective_transform(index,transforms).scale)
		return AABB(b.position*s,b.size*s)
	var id: String=library.packs.anchor(selected_id(index),pack_id)
	if library.templates.has(id):
		var b: AABB=library.templates[id].bounds
		var s:=float(effective_transform(index,transforms).scale)
		return AABB(b.position*s,b.size*s)
	return Catalog.mesh_bounds(anchors[index])

func focus_selected() -> void:
	if waiting or not anchors.has(selected_anchor): return
	var b:=model_bounds(selected_anchor)
	target=anchors[selected_anchor].global_position+b.get_center()
	distance=clampf(maxf(.55,b.size.length()*2.2),.55,220.0)
	pitch=.55
	update_camera()

func update_camera() -> void:
	if not is_instance_valid(camera): return
	camera.h_offset=distance*.18 if dock.visible else 0.0
	camera.position=target+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(target,Vector3.UP)

func _process(_delta: float) -> void:
	if not is_instance_valid(world) or not is_instance_valid(camera) or vegetation_mode or size_mode: return
	var view:=get_viewport_rect().size
	var limit:=view.x-(DOCK_WIDTH+24 if dock.visible else 0.0)
	for index in markers:
		var button: Button=markers[index]
		var node: Node3D=anchors[index]
		if not is_instance_valid(node) or not node.is_inside_tree():
			button.hide()
			continue
		var p:=node.global_position+Vector3.UP*.15
		var screen:=camera.unproject_position(p)
		var visible_marker:=not camera.is_position_behind(p) and screen.x>=18 and screen.x<=limit-18 and screen.y>=82 and screen.y<=footer.position.y-button.size.y*.5-4
		button.visible=visible_marker
		if visible_marker:
			button.position=screen-button.size*.5
			button.modulate=Color("#8ce5b2") if index==selected_anchor else Color.WHITE

func select_anchor(index: int) -> void:
	if waiting or size_only or vegetation_mode or not anchors.has(index): return
	selected_anchor=index
	for i in anchor_picker.item_count:
		if anchor_picker.get_item_id(i)==index: anchor_picker.select(i)
	empty_hint.hide()
	content.show()
	focus_button.disabled=false
	focus_button.show()
	refresh_controls()
	refresh_catalog()
	focus_selected()
	message.text="Choose a model to preview it in place • Adjust rotation and scale • Apply"

func refresh_controls() -> void:
	if not anchors.has(selected_anchor): return
	syncing=true
	var t:=effective_transform(selected_anchor,transforms)
	rotation_input.value=float(t.rotation)
	scale_input.value=float(t.scale)
	var model_name:=name_for(selected_id(selected_anchor))
	model_label.text=model_name
	model_label.tooltip_text=model_name
	var label:="Anchor %02d · %s"%[selected_anchor+1,model_name]
	markers[selected_anchor].tooltip_text=label
	anchor_picker.tooltip_text=label
	for i in anchor_picker.item_count:
		if anchor_picker.get_item_id(i)==selected_anchor: anchor_picker.set_item_text(i,label)
	syncing=false

func refresh_catalog() -> void:
	if library==null or selected_anchor<0: return
	filtered.clear()
	asset_list.clear()
	var tokens:=search.text.strip_edges().to_lower().split(" ",false)
	var selected:=-1
	for r in rows:
		# Keep the stable anchor ID. Show the model this pack actually places.
		var resolved:String=library.packs.anchor(r.id,pack_id)
		var mapped:bool=resolved!=r.id
		var target_row:Dictionary=library.catalog.entry(resolved) if mapped else r
		var caption:=str(r.name)
		if mapped: caption+=" → "+str(target_row.get("name",resolved))
		var haystack:=(caption+" "+str(r.category)+" "+str(r.id)+" "+str(target_row.get("category",""))+" "+resolved).to_lower()
		if not Array(tokens).all(func(token): return token in haystack): continue
		if r.id==selected_id(selected_anchor): selected=filtered.size()
		filtered.append(r)
		var item:=asset_list.add_item(caption)
		asset_list.set_item_tooltip(item,str(r.category)+" • "+caption)
		if mapped: asset_list.set_item_custom_fg_color(item,StudioTheme.ACCENT)
	no_results.visible=filtered.is_empty()
	asset_list.visible=not filtered.is_empty()
	# Searching/filtering is not an edit. Only an explicit row click assigns.
	if selected>=0:
		asset_list.select(selected)
		asset_list.ensure_current_is_visible()

func select_asset(index: int) -> void:
	if waiting or selected_anchor<0 or index<0 or index>=filtered.size(): return
	var key:=str(selected_anchor)
	var before:=selected_id(selected_anchor)
	var id: String=filtered[index].id
	if id=="crate": choices.erase(key)
	else: choices[key]=id
	if not sync_preview(selected_anchor):
		if before=="crate": choices.erase(key)
		else: choices[key]=before
		message.text="The model could not be previewed."
		refresh_catalog()
		return
	refresh_controls()
	focus_selected()

func set_transform(rotation: float,scale: float) -> void:
	if waiting or not anchors.has(selected_anchor) or not is_finite(rotation) or not is_finite(scale): return
	var key:=str(selected_anchor)
	var original: Dictionary=records[selected_anchor]
	var angle:=clampf(rotation,-180,180)
	var size:=clampf(scale,MIN_SCALE,MAX_SCALE)
	var previous:=effective_transform(selected_anchor,transforms).duplicate()
	if is_equal_approx(angle,float(original.rotation)) and is_equal_approx(size,float(original.scale)): transforms.erase(key)
	else: transforms[key]={"rotation":angle,"scale":size}
	if not sync_preview(selected_anchor):
		transforms[key]=previous
		message.text="The transform could not be previewed."
	refresh_controls()

func reset_transform() -> void:
	if not anchors.has(selected_anchor): return
	var a: Dictionary=records[selected_anchor]
	set_transform(float(a.rotation),float(a.scale))

func clear_preview(index: int) -> void:
	if previews.has(index):
		var node: Node3D=previews[index]
		if is_instance_valid(node): node.free()
		previews.erase(index)
		preview_ids.erase(index)
		preview_bounds.erase(index)
	if original_visibility.has(index):
		if is_instance_valid(anchors.get(index)):
			anchors[index].visible=original_visibility[index]
		original_visibility.erase(index)

func sync_preview(index: int) -> bool:
	var original: Node3D=anchors[index]
	var id: String=library.packs.anchor(selected_id(index),pack_id)
	var t:=effective_transform(index,transforms)
	var old:=effective_transform(index,initial_transforms)
	if id==library.packs.anchor(str(initial_choices.get(str(index),"crate")),initial_pack) and is_equal_approx(float(t.rotation),float(old.rotation)) and is_equal_approx(float(t.scale),float(old.scale)):
		clear_preview(index)
		return true
	if not previews.has(index) or preview_ids[index]!=id:
		var model: Node3D
		if id=="crate":
			model=Node3D.new()
			var b:=Builder.new()
			b.world=model
			Placement.crate_visual(b,model,1.0)
		else: model=library.catalog.instantiate(id)
		if model==null: return false
		# The old preview and real world asset are hidden only after a new
		# candidate has loaded. No physics or exported scene is modified.
		clear_preview(index)
		var holder:=Node3D.new()
		holder.add_child(model)
		editor_scene.add_child(holder)
		previews[index]=holder
		preview_ids[index]=id
		preview_bounds[index]=Catalog.mesh_bounds(model)
		original_visibility[index]=original.visible
		original.hide()
	var preview: Node3D=previews[index]
	preview.global_position=original.global_position
	preview.rotation_degrees.y=float(t.rotation)
	preview.scale=Vector3.ONE*float(t.scale)
	return true

func select_profile(index: int) -> void:
	if waiting: return
	profile="stylized" if index==1 else "original"
	message.text="Default forest for zones without a category mix. Changes on Apply."

func set_waiting(value: bool) -> void:
	waiting=value
	apply_button.disabled=value
	close_button.disabled=value
	overview_button.disabled=value
	focus_button.disabled=value or vegetation_mode or size_mode or selected_anchor<0
	anchors_button.disabled=value
	vegetation_button.disabled=value
	size_panel.set_waiting(value)
	vegetation_panel.set_waiting(value)
	profile_picker.disabled=value
	pack_picker.disabled=value
	import_pack_button.disabled=value
	create_pack_button.disabled=value
	anchor_picker.disabled=value
	search.editable=not value
	rotation_input.editable=not value
	scale_input.editable=not value
	asset_list.mouse_filter=Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP
	for button in markers.values(): button.disabled=value
	if value:
		orbiting=false
		panning=false
		message.text="Applying world changes…"

func finish() -> void:
	set_process(false)
	for index in previews.keys(): clear_preview(index)
	# Restore the player camera on cancel and on successful application.
	# The app selects the newly created player camera after rebuilding.
	if is_instance_valid(world):
		var eyes:=world.get_node_or_null("Player/Eyes") as Camera3D
		if eyes!=null and eyes.is_inside_tree(): eyes.make_current()

func _input(event: InputEvent) -> void:
	if is_instance_valid(pack_studio): return
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT: orbiting=false
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]: panning=false

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(pack_studio): return
	if waiting or picking_pack: return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: orbiting=event.pressed
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]: panning=event.pressed
		if event.pressed and event.button_index==MOUSE_BUTTON_WHEEL_UP: distance=maxf(.2,distance*.84)
		if event.pressed and event.button_index==MOUSE_BUTTON_WHEEL_DOWN: distance=minf(2000,distance*1.19)
		update_camera()
	elif event is InputEventMouseMotion:
		if orbiting:
			yaw-=event.relative.x*.008
			pitch=clampf(pitch+event.relative.y*.008,.12,1.52)
			update_camera()
		elif panning:
			var right:=camera.global_basis.x
			var forward:=Vector3(camera.global_basis.z.x,0,camera.global_basis.z.z).normalized()
			target+=(-right*event.relative.x+forward*event.relative.y)*distance*.0018
			update_camera()

func rebuild_catalog() -> void:
	rows=[{"id":"crate","name":"Default crate","category":"Default"}]
	rows.append_array(library.catalog.entries())
	refresh_catalog()

func refresh_packs() -> void:
	pack_picker.clear()
	for id in library.packs.packs:
		pack_picker.add_item(library.packs.packs[id].name)
		var i:=pack_picker.item_count-1
		pack_picker.set_item_metadata(i,id)
		if id==pack_id: pack_picker.select(i)
		pack_picker.set_item_tooltip(i,library.packs.packs[id].name)
	update_pack_hint()

func update_pack_hint()->void:
	var name_text:String=library.packs.packs[pack_id].name
	pack_picker.tooltip_text=name_text+(" · In use" if pack_id==initial_pack else " · Apply to use in this world")
	pack_picker.add_theme_color_override("font_color",StudioTheme.TEXT if pack_id==initial_pack else StudioTheme.ACCENT)

func pack_item(id:String)->int:
	for i in pack_picker.item_count:
		if pack_picker.get_item_metadata(i)==id: return i
	return -1

func select_pack(index: int) -> void:
	if waiting or picking_pack or is_instance_valid(pack_studio) or size_only or index<0 or index>=pack_picker.item_count: return
	var id:=str(pack_picker.get_item_metadata(index))
	if not library.packs.has_pack(id): return
	var previous:=pack_id
	pack_id=id
	for anchor in anchors:
		if not sync_preview(anchor):
			pack_id=previous
			pack_picker.select(pack_item(previous))
			for restore in anchors: sync_preview(restore)
			message.text="Could not preview this pack. Previous pack kept."
			return
	pack_picker.select(index)
	update_pack_hint()
	for anchor in anchors:
		var label: String="Anchor %02d · %s"%[anchor+1,name_for(selected_id(anchor))]
		markers[anchor].tooltip_text=label
		anchor_picker.set_item_text(anchor_picker.get_item_index(anchor),label)
	refresh_controls()
	refresh_catalog()
	message.text="Current pack restored." if id==initial_pack else "Pack preview · Apply to update the world and vegetation."

func set_pack_picker_active(value:bool)->void:
	picking_pack=value
	# Keep the preview and draft intact until the local file read finishes.
	set_waiting(value)
	if value: message.text="Choose a .hannespack file…"

func finish_pack_picker()->void:
	set_pack_picker_active(false)
	if is_instance_valid(pack_dialog):
		pack_dialog.queue_free()
		pack_dialog=null
	message.text="Pack import cancelled."
	import_pack_button.grab_focus()

func pick_pack() -> void:
	if waiting or picking_pack or size_only or is_instance_valid(pack_studio): return
	set_pack_picker_active(true)
	if OS.has_feature("web"):
		pack_callback=JavaScriptBridge.create_callback(receive_pack)
		JavaScriptBridge.get_interface("window").hannesPickAssetPack(pack_callback)
	else:
		pack_dialog=FileDialog.new()
		pack_dialog.title="Import Asset Pack (.hannespack)"
		pack_dialog.access=FileDialog.ACCESS_FILESYSTEM
		pack_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
		pack_dialog.add_filter("*.hannespack","HANNES asset packs")
		add_child(pack_dialog)
		pack_dialog.file_selected.connect(func(path: String):
			finish_pack_picker()
			var f:=FileAccess.open(path,FileAccess.READ)
			if path.get_extension().to_lower()=="glb": message.text="Use Create pack… to add .glb models."
			elif f==null or f.get_length()>library.packs.MAX_BYTES: message.text="Cannot read pack (maximum 12 MiB)."
			else: install_pack(f.get_buffer(f.get_length()))
		)
		pack_dialog.canceled.connect(finish_pack_picker)
		pack_dialog.popup_centered_ratio(.7)

func receive_pack(args: Array) -> void:
	if not is_inside_tree() or not picking_pack: return
	finish_pack_picker()
	if waiting: return
	if args.size()!=2 or args[0]!=true:
		if args.size()==2: message.text=str(args[1])
		return
	install_pack(JavaScriptBridge.js_buffer_to_packed_byte_array(args[1]))

func install_pack(bytes: PackedByteArray) -> void:
	if bytes.size()>=4 and bytes.slice(0,4)=="glTF".to_ascii_buffer():
		message.text="Use Create pack… to add .glb models."
		return
	var id: String=library.packs.import_bytes(bytes)
	if id.is_empty():
		message.text=library.packs.error
		return
	stage_installed_pack(id)

func stage_installed_pack(id:String)->void:
	rebuild_catalog()
	refresh_packs()
	select_pack(pack_item(id))
	if pack_id==id:
		message.text="Installed locally · Apply to use this pack in the world."

func open_pack_studio() -> void:
	if waiting or picking_pack or size_only or is_instance_valid(pack_studio): return
	orbiting=false
	panning=false
	toolbar.hide()
	dock.hide()
	footer.hide()
	marker_layer.hide()
	set_process(false)
	pack_studio=PackStudio.new()
	pack_studio.configure(library.packs)
	pack_studio.closed.connect(close_pack_studio)
	pack_studio.installed.connect(func(id: String):
		close_pack_studio()
		stage_installed_pack(id))
	add_child(pack_studio)

func close_pack_studio() -> void:
	if not is_instance_valid(pack_studio): return
	remove_child(pack_studio)
	pack_studio.queue_free()
	pack_studio=null
	toolbar.show()
	dock.show()
	footer.show()
	marker_layer.show()
	set_process(true)
	create_pack_button.grab_focus()
