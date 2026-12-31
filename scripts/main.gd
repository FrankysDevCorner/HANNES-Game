extends Node
const Importer = preload("res://scripts/world_importer.gd")
const Builder = preload("res://scripts/world_builder.gd")
const GLBBuilder = preload("res://scripts/glb_builder.gd")
const WorldScale = preload("res://scripts/world_scale.gd")
const Exporter = preload("res://scripts/project_exporter.gd")
const GameAssets = preload("res://scripts/game_asset_library.gd")
const AssetChoices = preload("res://scripts/asset_choices.gd")
const VegetationConfig = preload("res://scripts/vegetation_config.gd")
const AssetPanel = preload("res://scripts/asset_panel.gd")
const HorrorPlanner = preload("res://scripts/horror_planner.gd")
const HorrorMode = preload("res://scripts/horror_mode.gd")
const ActionPlanner = preload("res://scripts/action_planner.gd")
const ActionMode = preload("res://scripts/action_mode.gd")
const SurvivalPlanner = preload("res://scripts/survival_planner.gd")
const SurvivalMode = preload("res://scripts/survival_mode.gd")
const RidgePlanner=preload("res://scripts/ridge_planner.gd")
const RidgeMode=preload("res://scripts/ridge_mode.gd")
const ExplorationPlanner = preload("res://scripts/exploration_planner.gd")
const ExplorationMode = preload("res://scripts/exploration_mode.gd")
const GameRules = preload("res://scripts/game_rules.gd")
const GameModeStudio = preload("res://scripts/game_mode_studio.gd")
const StudioTheme = preload("res://scripts/studio_theme.gd")
const EnvironmentProfiles = preload("res://scripts/environment_profiles.gd")
const EnvironmentLighting = preload("res://scripts/environment_lighting.gd")
const EnvironmentStudio = preload("res://scripts/environment_studio.gd")
const AudioProfiles = preload("res://scripts/audio_profiles.gd")
const AudioMixer = preload("res://scripts/audio_mixer.gd")
const SoundLibrary = preload("res://scripts/sound_library.gd")
const AudioStudio = preload("res://scripts/audio_studio.gd")
const GraphicsSettings = preload("res://scripts/graphics_settings.gd")
const GraphicsPanel = preload("res://scripts/graphics_panel.gd")
const SavedWorld = preload("res://scripts/saved_world.gd")
var original_world_bytes:=PackedByteArray()
var embedded_save: JavaScriptObject
var embedded_load: JavaScriptObject
const MAX_PROJECT_BYTES := 256 * 1024 * 1024
const EXPORT_CHUNK_BYTES := 256 * 1024
var importer := Importer.new()
var builder := Builder.new()
var exporter := Exporter.new()
var glb_builder := GLBBuilder.new()
var busy := false
var current_world: Node3D
var snapshot: PackedScene
var world_title := ""
var import_revision := ""
var world_warnings: Array[String] = []
var status: Label
var hint: Label
var embedded_receive: JavaScriptObject
var embedded_export: JavaScriptObject
var embedded := false
var asset_library := GameAssets.new()
var asset_choices := AssetChoices.new()
var source_world: Dictionary = {}
var anchor_choices: Dictionary = {}
var anchor_transforms: Dictionary = {}
var world_key := ""
var forest_profile := "original"
var pack_id := "default"
var world_scale := 1.0
var world_height_scale := 1.0
const RenderConfig = preload("res://scripts/vegetation_render_config.gd")
const AutoPerformance = preload("res://scripts/auto_performance.gd")
var optimization_active:=false
var optimization_cancelled:=false
var optimization_size:=Vector2.ZERO
var optimization_overlay:Control
var optimization_label:Label
var optimization_button:Button
var render_settings: Dictionary = RenderConfig.defaults()
var vegetation_mix: Dictionary = {}
var ui_root: Control
var navigation: PanelContainer
var navigation_row: HBoxContainer
var resume_button: Button
var tools_button: Button
var world_tools: PanelContainer
var tools_list: VBoxContainer
var world_divider: VSeparator
var editor_return: Button
var play_hint_time:=0.0
var played_free:=false
var mode_confirmation: ConfirmationDialog
var pending_mode:=-1
var pending_edit_tab:=-1
var pending_events:=false
var last_mode_tab:=0
var nav_state: Array=[]
var asset_button: Button
var map_size_button: Button
var asset_panel: Control
var rules_button: Button
var rules_panel: Control
var anchors_panel: Control
var designer_panel: Control
var mode_menu_state: Dictionary={}
var graphics_button: Button
var graphics_panel: Control
var graphics_store:=GraphicsSettings.new()
var graphics_config:Dictionary=GraphicsSettings.defaults()
var graphics_pause:Dictionary={}
var audio_button: Button
var audio_panel: Control
var audio_store:=AudioProfiles.new()
var audio_config:Dictionary=AudioProfiles.defaults()
var sound_records:Dictionary={}
var missing_sounds:=0
var environment_button: Button
var environment_panel: Control
var mode_environment_target:=""
var environment_store:=EnvironmentProfiles.new()
var environment_profile:Dictionary=EnvironmentProfiles.defaults()
var rules_store:=GameRules.new()
var rules_key:=""
var mode_rules: Dictionary=GameRules.defaults()
var horror: Node3D
var action: Node3D
var survival: Node3D
var ridge:Node3D
var exploration: Node3D
var game_mode:=0
var discard_dialog:ConfirmationDialog
var discard_target:Control
var state_callback:JavaScriptObject
var last_host_state:Dictionary={}
var state_interval:=0.0
var state_revision:=""
var state_mode:=-1

# Only the active editor owns Cancel. An atmosphere opened from Game Modes
# must neither close nor discard the parent draft.
func active_editor()->Control:
	if is_instance_valid(anchors_panel): return anchors_panel
	if is_instance_valid(designer_panel): return designer_panel
	if is_instance_valid(environment_panel): return environment_panel
	if is_instance_valid(audio_panel): return audio_panel
	if is_instance_valid(graphics_panel): return graphics_panel
	if is_instance_valid(asset_panel):
		if is_instance_valid(asset_panel.pack_studio): return asset_panel.pack_studio
		if is_instance_valid(asset_panel.browser): return asset_panel.browser
		return asset_panel
	if is_instance_valid(rules_panel):
		return rules_panel.event_panel if is_instance_valid(rules_panel.event_panel) else rules_panel
	return null

func changed_draft(panel:Control)->bool:
	if not is_instance_valid(panel): return false
	if panel==graphics_panel: return panel.draft!=graphics_config
	if panel==environment_panel: return panel.has_changes()
	if panel==rules_panel or panel==anchors_panel or panel==designer_panel: return panel.draft!=panel.initial
	if panel==audio_panel:
		return panel.draft!=panel.initial or SoundLibrary.manifest(panel.sound_draft)!=SoundLibrary.manifest(panel.sound_initial)
	if panel==asset_panel:
		return (panel.library!=asset_library or panel.choices!=anchor_choices or panel.transforms!=anchor_transforms or panel.profile!=forest_profile
			or panel.pack_id!=pack_id or panel.vegetation_mix!=vegetation_mix
			or panel.vegetation_panel.render_settings!=render_settings
			or not is_equal_approx(panel.size_panel.scale_factor,world_scale)
			or not is_equal_approx(panel.size_panel.height_factor,world_height_scale))
	return panel.has_method("has_changes") and panel.has_changes()

func commit_numeric_input()->void:
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is LineEdit and focus.get_parent() is SpinBox:
		focus.get_parent().apply()

func request_editor_close()->void:
	var panel:=active_editor()
	if busy or discard_dialog.visible or panel==null or pack_import_active(): return
	commit_numeric_input()
	if is_instance_valid(asset_panel) and (panel==asset_panel.pack_studio or panel==asset_panel.browser):
		panel.request_close()
		return
	if not changed_draft(panel):
		finish_editor(panel)
		return
	discard_target=panel
	if is_instance_valid(rules_panel) and panel==rules_panel.event_panel:
		discard_dialog.dialog_text="Discard these events? Your other Game Modes edits will stay open."
	elif panel==designer_panel:
		discard_dialog.dialog_text="Discard these mission changes? Your other Game Modes edits will stay open."
	elif panel==anchors_panel:
		discard_dialog.dialog_text="Discard these positions and return to your mission draft?" if is_instance_valid(designer_panel) else "Discard these anchor changes? Your other Game Modes edits will stay open."
	elif panel==rules_panel:
		discard_dialog.dialog_text="Discard changes to these game modes?\n"+"\n".join(panel.changed_modes().values())
	elif panel==environment_panel and not mode_environment_target.is_empty():
		discard_dialog.dialog_text="Discard this atmosphere preview?\nYour other Game Modes edits will stay open."
	else:
		discard_dialog.dialog_text="Your changes in this editor have not been applied."
	discard_dialog.popup_centered(Vector2i(430,150))
	discard_dialog.get_cancel_button().grab_focus()

func finish_editor(panel:Control)->void:
	if not is_instance_valid(panel) or panel!=active_editor() or busy: return
	if is_instance_valid(rules_panel) and panel==rules_panel.event_panel: rules_panel.close_events()
	elif panel==designer_panel: close_designer()
	elif panel==anchors_panel: close_anchors()
	elif panel==environment_panel: close_environment_panel()
	elif panel==audio_panel: close_audio_panel()
	elif panel==graphics_panel: close_graphics_panel()
	elif panel==asset_panel: close_asset_panel()
	elif panel==rules_panel: close_rules_panel()

# Compare only the portable settings. No scene traversal, mesh data, raw
# audio buffers, gameplay progress, presets or local graphics preferences.
func portable_settings()->Dictionary:
	return {"pack":pack_id,"choices":anchor_choices,"transforms":anchor_transforms,"profile":forest_profile,"vegetation":vegetation_mix,"rendering":render_settings,"scale":world_scale,"height":world_height_scale,"environment":environment_profile,"audio":audio_config,"rules":mode_rules,"mode":game_mode}

func refresh_revision()->void:
	var settings:=portable_settings()
	settings["sounds"]=SoundLibrary.manifest(sound_records)
	var hashes:={}
	for id in SavedWorld.required_packs(pack_id,anchor_choices):
		hashes[id]=asset_library.packs.packs.get(id,{}).get("digest","")
	if not hashes.is_empty(): settings["packs"]=hashes
	state_revision=JSON.stringify(SavedWorld.encode(settings),"",true,true).sha256_text()
	state_mode=game_mode

func pack_import_active()->bool:
	return is_instance_valid(asset_panel) and asset_panel.picking_pack

# Measure the committed GLB after Game scaling. These dimensions also work
# for a restored .hannesworld and reflect the actual mesh count.
func dimension_summary()->String:
	if not is_instance_valid(current_world) or current_world.get_meta("geometry","")!="glb": return ""
	var span:Vector3=glb_builder.bounds.size
	var count:=int(current_world.get_meta("source_mesh_count",0))
	if span.x<=0 or span.z<=0 or count<1: return ""
	var x:=String.num(span.x,2).trim_suffix(".0")
	var z:=String.num(span.z,2).trim_suffix(".0")
	return "%s × %s m · %.2f m relief · %d %s"%[x,z,span.y,count,"chunk" if count==1 else "chunks"]

func session_state()->Dictionary:
	var editor:=active_editor()
	if state_revision.is_empty() or state_mode!=game_mode: refresh_revision()
	var dirty:=changed_draft(editor)
	if is_instance_valid(designer_panel) and editor!=designer_panel: dirty=dirty or changed_draft(designer_panel)
	if is_instance_valid(rules_panel) and editor!=rules_panel: dirty=dirty or changed_draft(rules_panel)
	if is_instance_valid(asset_panel) and editor!=asset_panel: dirty=dirty or changed_draft(asset_panel)
	return {"editor":editor!=null,"draft":dirty,"busy":busy or pack_import_active() or optimization_active or (is_instance_valid(mode_confirmation) and mode_confirmation.visible),"revision":state_revision,"name":world_title.left(80),"dimensions":dimension_summary(),"source":import_revision}

func publish_session(id:String="",force:=false)->void:
	if not embedded or not is_instance_valid(current_world): return
	var info:=session_state()
	if not force and info==last_host_state: return
	last_host_state=info
	JavaScriptBridge.get_interface("window").hannesStudioState(id,info.editor,info.draft,info.busy,info.revision,info.name,info.dimensions,info.source)

func answer_session(args:Array)->void:
	if args.size()!=1: return
	commit_numeric_input()
	publish_session(str(args[0]),true)


# R9.1 is intentionally a button-free player. The native source remains usable
# by developer tests, but no demo, file picker, socket or launcher starts here.
func _ready() -> void:
	graphics_config=graphics_store.initialize(get_viewport())
	asset_library.packs.load_local()
	if OS.has_feature("web"):
		embedded = JavaScriptBridge.get_interface("window").hannesStudioEmbedded == true
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var fill := Control.new()
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(fill)
	ui_root=fill
	fill.theme=StudioTheme.create()
	discard_dialog=ConfirmationDialog.new()
	discard_dialog.title="Discard changes?"
	discard_dialog.ok_button_text="Discard changes"
	discard_dialog.cancel_button_text="Keep editing"
	discard_dialog.confirmed.connect(func():
		var target:=discard_target
		discard_target=null
		finish_editor(target))
	discard_dialog.canceled.connect(func(): discard_target=null)
	fill.add_child(discard_dialog)
	status = Label.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.position = Vector2(24,24)
	status.add_theme_color_override("font_outline_color",Color("#111d27"))
	status.add_theme_constant_override("outline_size",6)
	status.text = "Waiting for Studio world…" if embedded else "Start Play World in HANNES Studio."
	fill.add_child(status)
	hint = Label.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_left=24
	hint.offset_right=-24
	hint.offset_top=-36
	hint.offset_bottom=-8
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "WASD move  •  Shift sprint  •  Space jump  •  R reset  •  Esc menu"
	hint.add_theme_color_override("font_outline_color",Color("#152229"))
	hint.add_theme_constant_override("outline_size",6)
	hint.hide()
	fill.add_child(hint)
	if embedded:
		embedded_receive = JavaScriptBridge.create_callback(receive_embedded_world)
		embedded_export = JavaScriptBridge.create_callback(export_embedded_project)
		embedded_save = JavaScriptBridge.create_callback(save_embedded_world)
		embedded_load = JavaScriptBridge.create_callback(receive_saved_world)
		state_callback=JavaScriptBridge.create_callback(answer_session)
		JavaScriptBridge.get_interface("window").hannesStudioRegister(embedded_receive, embedded_export, embedded_save, embedded_load, state_callback)

func _exit_tree() -> void:
	AudioMixer.stop_all(current_world)

func import_studio_world(bytes: PackedByteArray) -> bool:
	if is_instance_valid(graphics_panel) or busy:
		status.text = "Game is busy."
		return false
	var data := importer.read_bytes(bytes,"Studio.world.zip")
	if data.is_empty() or not data.has("glb"):
		status.text = importer.error if data.is_empty() else "Play World requires GLB terrain."
		return false
	if not await accept_world(data):
		return false
	original_world_bytes=bytes
	# Async imports cannot request browser pointer lock. Player clicks canvas.
	play(false)
	update_navigation()
	return true

func receive_embedded_world(args: Array) -> void:
	if not embedded or args.size() != 2 or args[1] == null:
		return
	var request_id := str(args[0])
	var bytes := JavaScriptBridge.js_buffer_to_packed_byte_array(args[1])
	var ok := await import_studio_world(bytes)
	finish_embedded(request_id,ok,world_play_message() if ok else status.text)

func world_play_message() -> String:
	var count:=VegetationConfig.zone_count(source_world)
	var zones:=" · %d vegetation %s"%[count,"zone" if count==1 else "zones"] if count>0 else ""
	var dimensions:=dimension_summary()
	return "Now playing: " + world_title + (" · "+dimensions if not dimensions.is_empty() else "") + zones + (" · Placement warnings: " + " ".join(world_warnings) if not world_warnings.is_empty() else "")

func finish_embedded(request_id: String, ok: bool, message: String) -> void:
	var chunks := 0
	var trees := 0
	if ok and is_instance_valid(current_world):
		chunks = current_world.get_node("Terrain").get_child_count()
		if current_world.has_node("Vegetation"):
			trees = int(current_world.get_node("Vegetation").get_meta("tree_count",0))
	if ok:
		refresh_revision()
		publish_session("",true)
	JavaScriptBridge.get_interface("window").hannesStudioComplete(request_id,ok,message,chunks,trees,world_warnings.size() if ok else 0)

# Developer-only helper, not exposed by the UI or included as an auto-start.
func load_demo(key: String) -> bool:
	return await accept_world(importer.read_path("res://fixtures/"+key+".zip"))

func accept_world(data: Dictionary) -> bool:
	if is_instance_valid(graphics_panel) or busy or (is_instance_valid(audio_panel) and audio_panel.sound_picker_active()):
		return false
	if data.is_empty():
		status.text = importer.error
		return false
	var incoming_key:=GameRules.key_for(data)
	var incoming_environment:=environment_store.read_world(incoming_key)
	var incoming_audio:=audio_store.read_world(incoming_key,data.has("glb"))
	var manifest:=audio_store.read_sound_manifest(incoming_key)
	var incoming_sounds:=SoundLibrary.load_records(audio_store.path,manifest)
	if data.has("glb"):
		var key := AssetChoices.key_for(data)
		var choices := asset_choices.read(key,data,asset_library.catalog)
		var profile := asset_choices.read_profile(key,data)
		var transforms := asset_choices.read_transforms(key,data)
		var mix := asset_choices.read_vegetation(key,data)
		var rendering:=asset_choices.read_render(key)
		var pack := asset_choices.read_pack(key)
		if not asset_library.packs.has_pack(pack): pack="default"
		var incoming_scale:=asset_choices.read_scale(key)
		var incoming_height:=asset_choices.read_height_scale(key)
		var prepared := asset_library.prepare_world(data,choices,profile,transforms,mix,rendering,pack,incoming_scale,incoming_height)
		if prepared.is_empty():
			status.text=asset_library.error
			return false
		if not await accept_glb(prepared,incoming_environment,incoming_audio,incoming_sounds): return false
		original_world_bytes=PackedByteArray()
		source_world=data if not key.is_empty() else {}
		world_key=key
		import_revision=(key+incoming_key).sha256_text()
		anchor_choices=choices
		anchor_transforms=transforms
		forest_profile=profile
		pack_id=pack
		world_scale=incoming_scale
		world_height_scale=incoming_height
		vegetation_mix=mix
		render_settings=rendering
		rules_key=incoming_key
		environment_profile=incoming_environment
		audio_config=incoming_audio
		sound_records=incoming_sounds
		missing_sounds=manifest.size()-incoming_sounds.size()
		mode_rules=rules_store.read(rules_key)
		refresh_asset_controls()
		state_revision=""
		return true
	var candidate := builder.build(data)
	var ok := commit_world(candidate,data,builder.warnings,incoming_environment,incoming_audio,incoming_sounds)
	if ok:
		original_world_bytes=PackedByteArray()
		source_world={}
		world_key=""
		import_revision=""
		anchor_choices={}
		anchor_transforms={}
		forest_profile="original"
		pack_id="default"
		world_scale=1.0
		world_height_scale=1.0
		vegetation_mix={}
		render_settings=RenderConfig.defaults()
		rules_key=incoming_key
		environment_profile=incoming_environment
		audio_config=incoming_audio
		sound_records=incoming_sounds
		missing_sounds=manifest.size()-incoming_sounds.size()
		mode_rules=rules_store.read(rules_key)
		refresh_asset_controls()
		state_revision=""
	return ok

func commit_world(candidate: Node3D,data: Dictionary, messages: Array[String],atmosphere:Dictionary={},audio:Dictionary={},sounds:Dictionary={},replacement:RefCounted=null) -> bool:
	if atmosphere.is_empty(): atmosphere=EnvironmentProfiles.defaults()
	if audio.is_empty(): audio=AudioProfiles.defaults()
	if not EnvironmentLighting.apply(candidate,atmosphere):
		candidate.free()
		status.text="Could not configure world environment."
		return false
	if not AudioMixer.apply(candidate,audio.world,sounds):
		candidate.free()
		status.text="Could not configure world audio."
		return false
	var packed := PackedScene.new()
	if packed.pack(candidate) != OK:
		candidate.free()
		status.text = "Could not pack generated world."
		return false
	if replacement!=null and replacement!=asset_library:
		var changes:=preload("res://scripts/pack_changes.gd").new()
		if not changes.commit(asset_library.packs,replacement.packs):
			candidate.free()
			status.text=changes.error
			return false
		asset_library=replacement
	if is_instance_valid(current_world):
		AudioMixer.stop_all(current_world)
		if current_world.get_parent() == self:
			remove_child(current_world)
		current_world.queue_free()
	current_world = candidate
	last_mode_tab=0
	game_mode=0
	horror=null
	action=null
	survival=null
	ridge=null
	exploration=null
	if current_world.get_parent() != self:
		add_child(current_world)
	current_world.get_node("Player").enabled = false
	snapshot = packed
	world_title = str(data.name)
	world_warnings.assign(messages)
	var t: Dictionary = data.terrain
	var description := "%d preserved GLB meshes" % current_world.get_node("Terrain").get_child_count() if data.has("glb") else "%d × %d samples" % [t.width,t.height]
	status.text = "%s · %.1f × %.1f m\n%d buildings · %d bridges" % [description,t.size_x,t.size_z,current_world.get_node("Buildings").get_child_count(),current_world.get_node("Bridges").get_child_count()]
	if current_world.has_node("Assets"):
		status.text += " · %d assets" % current_world.get_node("Assets").get_child_count()
	if current_world.has_node("Water"):
		status.text += " · %d water surfaces" % current_world.get_node("Water").get_child_count()
	if current_world.has_node("Vegetation"):
		var vegetation:=current_world.get_node("Vegetation")
		status.text += " · %d trees" % int(vegetation.get_meta("tree_count",0))
		var other:=int(vegetation.get_meta("scatter_count",0))-int(vegetation.get_meta("scatter_tree_count",0))
		if other>0: status.text += " · %d other nature assets"%other
	if not messages.is_empty():
		status.text += "\n" + "\n".join(messages)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	status.hide()
	hint.hide()
	return true

func refresh_asset_controls() -> void:
	if is_instance_valid(graphics_panel):
		graphics_panel.hide()
		graphics_panel.queue_free()
	graphics_panel=null
	graphics_pause.clear()
	pending_mode=-1
	mode_menu_state.clear()
	if is_instance_valid(mode_confirmation): mode_confirmation.hide()
	pending_edit_tab=-1
	pending_events=false
	if is_instance_valid(audio_panel):
		audio_panel.hide()
		audio_panel.queue_free()
	audio_panel=null
	if is_instance_valid(environment_panel):
		environment_panel.hide()
		environment_panel.queue_free()
	environment_panel=null
	mode_environment_target=""
	if is_instance_valid(designer_panel): designer_panel.queue_free()
	designer_panel=null
	if is_instance_valid(anchors_panel):
		anchors_panel.queue_free()
	anchors_panel=null
	if is_instance_valid(rules_panel):
		rules_panel.hide()
		rules_panel.queue_free()
	rules_panel=null
	if is_instance_valid(asset_panel):
		asset_panel.finish()
		asset_panel.hide()
		asset_panel.queue_free()
		asset_panel=null
	if is_instance_valid(navigation):
		navigation.hide()
		navigation.queue_free()
	navigation=null
	if is_instance_valid(world_tools):
		world_tools.hide()
		world_tools.queue_free()
	world_tools=null
	tools_button=null
	editor_return=null
	played_free=false
	play_hint_time=0.0
	nav_state=[]
	asset_button=null
	map_size_button=null
	rules_button=null
	environment_button=null
	audio_button=null
	graphics_button=null
	resume_button=null
	if not is_instance_valid(current_world): return
	current_world.get_node("Player/Eyes").make_current()
	navigation=PanelContainer.new()
	navigation.name="GameNavigation"
	navigation.position=Vector2(12,10)
	navigation.add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG,StudioTheme.BORDER,10))
	ui_root.add_child(navigation)
	navigation_row=HBoxContainer.new()
	navigation_row.add_theme_constant_override("separation",8)
	navigation.add_child(navigation_row)
	resume_button=nav_button("Play",resume_play,"ResumePlay")
	StudioTheme.primary(resume_button)
	resume_button.tooltip_text="Click to play. WASD to move, Shift to sprint, Space to jump, R to reset, Esc for menu."
	rules_button=nav_button("Game Modes",open_rules_panel,"GameModes")
	rules_button.tooltip_text="Choose a mode and configure mission settings (F3)."
	world_divider=VSeparator.new()
	navigation_row.add_child(world_divider)
	map_size_button=nav_button("Map Size & Height",open_map_size_panel,"MapSize")
	map_size_button.tooltip_text="Adjust the terrain footprint in metres and the elevation range independently."
	tools_button=nav_button("Edit World",toggle_world_tools,"EditWorld")
	tools_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	tools_button.custom_minimum_size.x=114
	tools_button.draw.connect(draw_tools_indicator)
	tools_button.tooltip_text="Assets & Vegetation, Environment and Audio"
	tools_button.toggle_mode=true
	navigation_row.add_child(VSeparator.new())
	graphics_button=nav_button("Graphics",open_graphics_panel,"Graphics")
	graphics_button.tooltip_text="Display settings for this device."
	world_tools=PanelContainer.new()
	world_tools.name="WorldTools"
	world_tools.hide()
	world_tools.add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG,StudioTheme.BORDER,7))
	ui_root.add_child(world_tools)
	tools_list=VBoxContainer.new()
	tools_list.add_theme_constant_override("separation",4)
	world_tools.add_child(tools_list)
	asset_button=world_tool("Assets & Vegetation",open_asset_panel,"WorldAssets","F2")
	environment_button=world_tool("Environment",open_environment_panel,"EnvironmentStudio","F4")
	audio_button=world_tool("Audio",open_audio_panel,"AudioStudio","F5")
	if not is_instance_valid(mode_confirmation):
		mode_confirmation=ConfirmationDialog.new()
		mode_confirmation.title="Change game mode?"
		mode_confirmation.dialog_text="The current mission progress will be lost. World and saved rule settings will be kept."
		mode_confirmation.ok_button_text="Change mode"
		mode_confirmation.confirmed.connect(confirm_mode)
		mode_confirmation.canceled.connect(cancel_mode)
		ui_root.add_child(mode_confirmation)
	update_navigation()

func nav_button(caption: String,callback: Callable,id: String) -> Button:
	var button:=Button.new()
	button.name=id
	button.text=caption
	button.custom_minimum_size.y=34
	button.pressed.connect(callback)
	navigation_row.add_child(button)
	return button

# Draw the disclosure arrow without relying on glyphs in the web font.
func draw_tools_indicator()->void:
	var center:=Vector2(tools_button.size.x-15,tools_button.size.y*0.5)
	var dy:float=-2.0 if tools_button.button_pressed else 2.0
	tools_button.draw_polyline(PackedVector2Array([center+Vector2(-4,-dy),center+Vector2(0,dy),center+Vector2(4,-dy)]),StudioTheme.TEXT,1.8,true)

func world_tool(caption:String,callback:Callable,id:String,key:String)->Button:
	var button:=Button.new()
	button.name=id
	button.text=caption
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size=Vector2(235,36)
	button.pressed.connect(callback)
	tools_list.add_child(button)
	var shortcut:=Label.new()
	shortcut.text=key
	shortcut.mouse_filter=Control.MOUSE_FILTER_IGNORE
	StudioTheme.muted(shortcut)
	button.add_child(shortcut)
	shortcut.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	shortcut.position.x-=12
	return button

func hide_world_tools(restore_focus:=false)->void:
	if not is_instance_valid(world_tools): return
	world_tools.hide()
	tools_button.set_pressed_no_signal(false)
	tools_button.queue_redraw()
	if restore_focus and tools_button.is_visible_in_tree(): tools_button.grab_focus()

func toggle_world_tools()->void:
	if world_tools.visible:
		hide_world_tools(true)
		return
	if busy or game_mode!=0 or not navigation.visible: return
	world_tools.show()
	tools_button.set_pressed_no_signal(true)
	tools_button.queue_redraw()
	world_tools.reset_size()
	world_tools.position=Vector2(maxf(navigation.position.x,tools_button.global_position.x+tools_button.size.x-world_tools.size.x),navigation.position.y+navigation.size.y+5)
	var first:=asset_button if asset_button.visible else environment_button
	first.grab_focus()

func active_mission() -> Node3D:
	match game_mode:
		1: return horror
		2: return action
		3: return survival
		4: return exploration
		5: return ridge
	return null

# Only the active mission chooser uses this route. The Free Play editor
# uses the existing apply_mode_rules transaction before starting a mission.
func request_mode(index: int) -> void:
	if busy or game_mode==0 or not is_instance_valid(rules_panel) or not is_instance_valid(active_mission()) or index<0 or index>GameRules.MODE_IDS.size() or pending_mode>=0: return
	if index==game_mode:
		close_rules_panel()
		resume_play()
		return
	pending_mode=index
	mode_confirmation.title="Change game mode?"
	mode_confirmation.dialog_text="Return to Free Play? Current mission progress will be lost." if index==0 else "Start "+GameRules.TITLES[index-1]+"? Current mission progress will be lost. World and saved settings will be kept."
	mode_confirmation.ok_button_text="Return to Free Play" if index==0 else "Change mode"
	mode_confirmation.popup_centered()

# Stage the destination only. Cancelling leaves the paused mission intact.
func request_mode_edit(tab:int,events_only:=false)->void:
	if busy or game_mode==0 or pending_mode>=0 or not is_instance_valid(rules_panel): return
	if tab<0 or tab>=GameRules.MODE_IDS.size() or not is_instance_valid(active_mission()): return
	pending_mode=0
	pending_edit_tab=tab
	pending_events=events_only
	mode_confirmation.title="Edit "+GameRules.TITLES[tab]+(" events?" if events_only else "?")
	mode_confirmation.dialog_text="This ends the current "+GameRules.TITLES[game_mode-1]+" run and returns to Free Play. Your world and saved settings are kept."
	mode_confirmation.ok_button_text="End run and edit"
	mode_confirmation.popup_centered()

func confirm_mode() -> void:
	var index:=pending_mode
	var edit_tab:=pending_edit_tab
	var events_only:=pending_events
	cancel_mode()
	if index>=0 and is_instance_valid(rules_panel):
		close_rules_panel()
		var ok:=await select_game_mode(index)
		if ok and edit_tab>=0 and game_mode==0:
			last_mode_tab=edit_tab
			open_rules_panel()
			if events_only and is_instance_valid(rules_panel): rules_panel.open_events(GameRules.MODE_IDS[edit_tab])

func cancel_mode() -> void:
	pending_mode=-1
	pending_edit_tab=-1
	pending_events=false

func resume_play() -> void:
	if is_instance_valid(graphics_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or busy or is_instance_valid(asset_panel) or is_instance_valid(rules_panel): return
	var mission:=active_mission()
	if is_instance_valid(mission) and game_mode!=4 and mission.outcome!="playing": mission.restart()
	if is_instance_valid(current_world):
		current_world.get_node("Player").enabled=true
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		status.hide()
		update_navigation()

# A focused size-only editor shares the transactional rebuild and camera.
func open_map_size_panel() -> void:
	if is_instance_valid(asset_panel): return
	open_asset_panel(true)

func update_navigation() -> void:
	if not is_instance_valid(navigation): return
	var editing:=is_instance_valid(graphics_panel) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel) or is_instance_valid(environment_panel) or is_instance_valid(audio_panel)
	var map_open:bool=is_instance_valid(exploration) and exploration.map_open
	var captured:=Input.mouse_mode==Input.MOUSE_MODE_CAPTURED
	var mission:=active_mission()
	var finished:bool=is_instance_valid(mission) and game_mode!=4 and mission.outcome!="playing"
	var state: Array=[editing,map_open,captured,game_mode,busy,world_key.is_empty(),finished,optimization_active]
	if state==nav_state: return
	nav_state=state
	if embedded: publish_session()
	navigation.visible=not editing and not map_open and not captured and not optimization_active
	if not navigation.visible or busy or game_mode!=0: hide_world_tools()
	world_divider.visible=game_mode==0
	tools_button.visible=game_mode==0 and not editing
	tools_button.disabled=busy
	# Show movement help only during the first few seconds of actual Free Play.
	if captured and game_mode==0 and not played_free and not editing:
		played_free=true
		play_hint_time=6.0
	hint.visible=captured and game_mode==0 and not editing and play_hint_time>0.0
	if not hint.visible: hint.modulate.a=1.0
	if editing:
		if is_instance_valid(rules_panel): editor_return=rules_button
		elif is_instance_valid(graphics_panel): editor_return=graphics_button
		elif is_instance_valid(asset_panel) and asset_panel.size_mode: editor_return=map_size_button
		else: editor_return=tools_button
		asset_button.hide()
		map_size_button.hide()
		rules_button.hide()
		environment_button.hide()
		audio_button.hide()
		graphics_button.hide()
		resume_button.hide()
		return
	asset_button.visible=game_mode==0 and not world_key.is_empty()
	map_size_button.visible=asset_button.visible
	rules_button.show()
	environment_button.visible=game_mode==0
	audio_button.visible=game_mode==0
	graphics_button.show()
	resume_button.show()
	asset_button.disabled=busy
	map_size_button.disabled=busy
	rules_button.disabled=busy
	environment_button.disabled=busy
	audio_button.disabled=busy
	graphics_button.disabled=busy
	resume_button.disabled=busy
	resume_button.text="Replay" if finished else ("Play" if game_mode==0 and not played_free else "Resume")
	navigation.reset_size()
	if is_instance_valid(editor_return) and not busy:
		if editor_return.is_visible_in_tree(): editor_return.grab_focus()
		editor_return=null

func _process(_delta: float) -> void:
	update_navigation()
	if hint.visible and play_hint_time>0.0:
		play_hint_time=maxf(0.0,play_hint_time-_delta)
		hint.modulate.a=minf(1.0,play_hint_time)
		if play_hint_time<=0.0: hint.hide()
	# Poll drafts only while editing. Normal gameplay has no per-frame digest.
	if embedded and (active_editor()!=null or (is_instance_valid(mode_confirmation) and mode_confirmation.visible) or last_host_state.get("busy",false)):
		state_interval-=_delta
		if state_interval<=0:
			state_interval=.2
			publish_session()

func open_graphics_panel() -> void:
	if busy or optimization_active or not is_instance_valid(current_world) or is_instance_valid(graphics_panel) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel) or is_instance_valid(environment_panel) or is_instance_valid(audio_panel): return
	if is_instance_valid(exploration) and exploration.map_open: return
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var player:Node=current_world.get_node("Player")
	var mission:=active_mission()
	graphics_pause={"world":current_world,"mission":mission,"enabled":player.enabled,"hint":hint.visible}
	if is_instance_valid(mission):
		graphics_pause.merge({"input":mission.is_processing_input(),"physics":mission.is_physics_processing(),"hud":mission.hud.visible})
		mission.set_process_input(false)
		mission.set_physics_process(false)
		mission.hud.visible=false
	player.enabled=false
	hint.hide()
	graphics_panel=GraphicsPanel.new()
	ui_root.add_child(graphics_panel)
	graphics_panel.configure(graphics_config,GraphicsSettings.vsync_available())
	graphics_panel.apply_requested.connect(apply_graphics)
	graphics_panel.close_requested.connect(request_editor_close)
	update_navigation()

func apply_graphics(proposed:Dictionary) -> bool:
	if busy or not is_instance_valid(graphics_panel): return false
	if not GraphicsSettings.valid(proposed) or not graphics_store.write(proposed):
		graphics_panel.show_error("Could not save graphics settings.")
		return false
	if not graphics_store.apply(get_viewport(),proposed):
		graphics_panel.show_error("Could not apply graphics settings.")
		return false
	graphics_config=proposed.duplicate()
	close_graphics_panel()
	return true

func close_graphics_panel() -> void:
	if busy or not is_instance_valid(graphics_panel): return
	graphics_panel.hide()
	graphics_panel.queue_free()
	graphics_panel=null
	if is_instance_valid(current_world) and current_world==graphics_pause.get("world"):
		var mission:Variant=graphics_pause.get("mission")
		if is_instance_valid(mission) and mission==active_mission():
			mission.set_process_input(graphics_pause.input)
			mission.set_physics_process(graphics_pause.physics)
			mission.hud.visible=graphics_pause.hud
		current_world.get_node("Player").enabled=graphics_pause.enabled
		hint.visible=graphics_pause.hint
	graphics_pause.clear()
	update_navigation()

func open_asset_panel(size_only:=false) -> void:
	if is_instance_valid(graphics_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or busy or game_mode!=0 or world_key.is_empty() or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel): return
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	current_world.get_node("Player").enabled=false
	asset_button.hide()
	if is_instance_valid(rules_button): rules_button.hide()
	hint.hide()
	asset_panel=AssetPanel.new()
	asset_panel.size_only=size_only
	asset_panel.terrain=glb_builder
	ui_root.add_child(asset_panel)
	asset_panel.configure(asset_library,source_world,anchor_choices,forest_profile,current_world,glb_builder.bounds,anchor_transforms,vegetation_mix,render_settings,pack_id,glb_builder.original_size,world_scale,glb_builder.original_relief,world_height_scale)
	asset_panel.apply_requested.connect(apply_asset_choices)
	asset_panel.optimize_requested.connect(apply_and_optimize)
	asset_panel.close_requested.connect(request_editor_close)
	update_navigation()

func close_asset_panel() -> void:
	if busy: return
	if is_instance_valid(asset_panel):
		asset_panel.finish()
		asset_panel.hide()
		asset_panel.queue_free()
		asset_panel=null
	if is_instance_valid(asset_button): asset_button.show()
	if is_instance_valid(rules_button): rules_button.show()
	if is_instance_valid(current_world):
		current_world.get_node("Player/Eyes").make_current()
	play(false)
	update_navigation()

func environment_bounds() -> AABB:
	if current_world.get_meta("geometry","")=="glb": return glb_builder.bounds
	var terrain:Dictionary=builder.spec.get("terrain",{})
	var width:=float(terrain.get("size_x",100))
	var depth:=float(terrain.get("size_z",100))
	var height:=float(terrain.get("height_scale",20))
	return AABB(Vector3(-width*.5,float(terrain.get("height_offset",0)),-depth*.5),Vector3(width,maxf(1,height),depth))

func open_audio_panel() -> void:
	if is_instance_valid(graphics_panel) or busy or game_mode!=0 or rules_key.is_empty() or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel) or is_instance_valid(environment_panel) or is_instance_valid(audio_panel): return
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	current_world.get_node("Player").enabled=false
	hint.hide()
	audio_panel=AudioStudio.new()
	ui_root.add_child(audio_panel)
	audio_panel.configure(audio_config,audio_store,AudioMixer.water_points(current_world).size(),sound_records)
	audio_panel.preview_requested.connect(preview_audio)
	audio_panel.apply_requested.connect(apply_audio_config)
	audio_panel.close_requested.connect(request_editor_close)
	preview_audio(audio_config.world)
	if missing_sounds>0: audio_panel.show_error("%d local sound replacements unavailable; using built-ins."%missing_sounds)
	update_navigation()

func preview_audio(mix:Dictionary) -> void:
	if busy or not is_instance_valid(audio_panel) or game_mode!=0: return
	if not AudioMixer.apply(current_world,mix,audio_panel.sound_draft): audio_panel.show_error("Could not preview audio.")

func close_audio_panel() -> void:
	if busy or not is_instance_valid(audio_panel): return
	AudioMixer.apply(current_world,audio_config.world,sound_records)
	audio_panel.hide()
	audio_panel.queue_free()
	audio_panel=null
	play(false)
	update_navigation()

func apply_audio_config(proposed:Dictionary) -> bool:
	if is_instance_valid(graphics_panel) or busy or game_mode!=0 or not is_instance_valid(current_world) or snapshot==null or is_instance_valid(rules_panel) or is_instance_valid(asset_panel) or is_instance_valid(environment_panel): return false
	var clean:=AudioProfiles.validated_config(proposed)
	var sounds:Dictionary=audio_panel.sound_draft if is_instance_valid(audio_panel) else sound_records
	if clean!=proposed or not SoundLibrary.valid_records(sounds):
		if is_instance_valid(audio_panel): audio_panel.show_error("Invalid audio mixes or custom sounds.")
		return false
	var manifest:=SoundLibrary.manifest(sounds)
	var changed:=manifest!=SoundLibrary.manifest(sound_records)
	if clean==audio_config and not changed and missing_sounds==0:
		if is_instance_valid(audio_panel): close_audio_panel()
		return true
	var updated:=snapshot
	if clean.world!=audio_config.world or changed:
		var clone:=snapshot.instantiate() as Node3D
		updated=PackedScene.new()
		var ok:=AudioMixer.apply(clone,clean.world,sounds) and updated.pack(clone)==OK
		clone.free()
		if not ok:
			if is_instance_valid(audio_panel): audio_panel.show_error("Could not pack audio resources.")
			return false
	if not SoundLibrary.store_records(audio_store.path,sounds):
		if is_instance_valid(audio_panel): audio_panel.show_error("Could not store custom WAVs (local space or file integrity).")
		return false
	if not audio_store.write_world(rules_key,clean,manifest):
		# Do not swap the live snapshot on write failure.
		if is_instance_valid(audio_panel): audio_panel.show_error("Could not save audio mixes and sounds.")
		return false
	var saved:=ConfigFile.new()
	if saved.load(audio_store.path)==OK: SoundLibrary.prune(audio_store.path,saved)
	snapshot=updated
	audio_config=clean.duplicate(true)
	sound_records=sounds.duplicate()
	missing_sounds=0
	state_revision=""
	if is_instance_valid(audio_panel): close_audio_panel()
	else: AudioMixer.apply(current_world,audio_config.world,sound_records)
	return true

func open_environment_panel() -> void:
	if is_instance_valid(graphics_panel) or busy or game_mode!=0 or rules_key.is_empty() or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel) or is_instance_valid(environment_panel) or is_instance_valid(audio_panel): return
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	current_world.get_node("Player").enabled=false
	hint.hide()
	environment_panel=EnvironmentStudio.new()
	ui_root.add_child(environment_panel)
	environment_panel.configure(environment_profile,environment_store,current_world,environment_bounds(),"",{},mode_rules)
	environment_panel.preview_requested.connect(preview_environment)
	environment_panel.apply_requested.connect(apply_environment)
	environment_panel.close_requested.connect(request_editor_close)
	update_navigation()

func open_mode_environment(mode:String) -> void:
	if busy or game_mode!=0 or not is_instance_valid(rules_panel) or is_instance_valid(environment_panel) or mode not in GameRules.MODE_IDS: return
	mode_environment_target=mode
	var profile:=GameRules.effective_atmosphere(rules_panel.draft,mode,environment_profile)
	var reset:=GameRules.default_atmosphere(mode,environment_profile)
	rules_panel.hide()
	current_world.get_node("Player").enabled=false
	environment_panel=EnvironmentStudio.new()
	ui_root.add_child(environment_panel)
	environment_panel.configure(profile,environment_store,current_world,environment_bounds(),GameRules.TITLES[GameRules.MODE_IDS.find(mode)],reset,rules_panel.draft,mode)
	environment_panel.preview_requested.connect(preview_environment)
	environment_panel.apply_requested.connect(stage_mode_environment)
	environment_panel.close_requested.connect(request_editor_close)
	preview_environment(profile)
	update_navigation()

func stage_mode_environment(proposed:Dictionary) -> bool:
	if busy or not is_instance_valid(rules_panel) or not is_instance_valid(environment_panel) or mode_environment_target.is_empty(): return false
	if EnvironmentProfiles.validated(proposed)!=proposed:
		environment_panel.show_error("Invalid atmosphere.")
		return false
	# An unchanged preview must not freeze inherited world lighting into a copy.
	if environment_panel.restore_link:
		rules_panel.set_atmosphere(mode_environment_target,null)
	elif proposed!=environment_panel.initial:
		rules_panel.set_atmosphere(mode_environment_target,proposed)
	close_environment_panel()
	return true

func preview_environment(proposed:Dictionary) -> void:
	if not is_instance_valid(environment_panel) or busy or game_mode!=0: return
	if not EnvironmentLighting.apply(current_world,proposed): environment_panel.show_error("Invalid atmosphere.")

func close_environment_panel() -> void:
	if busy or not is_instance_valid(environment_panel): return
	EnvironmentLighting.apply(current_world,environment_profile)
	environment_panel.finish()
	environment_panel.hide()
	environment_panel.queue_free()
	environment_panel=null
	if not mode_environment_target.is_empty():
		mode_environment_target=""
		if is_instance_valid(rules_panel):
			rules_panel.refresh_atmosphere_pickers()
			rules_panel.show()
			update_navigation()
			return
	play(false)
	update_navigation()

func apply_environment(proposed:Dictionary) -> bool:
	if is_instance_valid(graphics_panel) or busy or game_mode!=0 or not is_instance_valid(current_world) or snapshot==null or is_instance_valid(rules_panel) or is_instance_valid(asset_panel) or is_instance_valid(audio_panel): return false
	var clean:=EnvironmentProfiles.validated(proposed)
	if clean!=proposed:
		if is_instance_valid(environment_panel): environment_panel.show_error("Invalid atmosphere.")
		return false
	if clean==environment_profile:
		if is_instance_valid(environment_panel): close_environment_panel()
		return true
	# Clone the original spawn snapshot. Never pack the player or preview camera
	# in their live positions and never rebuild terrain for a lighting edit.
	var clone:=snapshot.instantiate() as Node3D
	var updated:=PackedScene.new()
	var ok:=EnvironmentLighting.apply(clone,clean) and updated.pack(clone)==OK
	clone.free()
	if not ok or not environment_store.write_world(rules_key,clean):
		if is_instance_valid(environment_panel): environment_panel.show_error("Could not save atmosphere.")
		return false
	snapshot=updated
	environment_profile=clean.duplicate(true)
	state_revision=""
	if is_instance_valid(environment_panel): close_environment_panel()
	else: EnvironmentLighting.apply(current_world,environment_profile)
	return true

func open_rules_panel() -> void:
	if is_instance_valid(graphics_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or busy or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel): return
	if is_instance_valid(exploration) and exploration.map_open: return
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var player:Node=current_world.get_node("Player")
	var mission:=active_mission()
	mode_menu_state.clear()
	if is_instance_valid(mission):
		# Pause and hide the mission HUD itself so reset/map keys cannot change
		# progress behind the chooser or its confirmation dialog.
		mode_menu_state={"mission":mission,"enabled":player.enabled,"input":mission.is_processing_input(),"physics":mission.is_physics_processing(),"hud":mission.hud.visible}
		mission.set_process_input(false)
		mission.set_physics_process(false)
		mission.hud.visible=false
	player.enabled=false
	if is_instance_valid(asset_button): asset_button.hide()
	if is_instance_valid(rules_button): rules_button.hide()
	hint.hide()
	rules_panel=GameModeStudio.new()
	ui_root.add_child(rules_panel)
	var finished:bool=is_instance_valid(mission) and game_mode!=4 and mission.outcome!="playing"
	rules_panel.configure(mode_rules,world_title,environment_store,game_mode,finished)
	rules_panel.zone_source=event_map_source
	rules_panel.atmosphere_requested.connect(open_mode_environment)
	rules_panel.anchors_requested.connect(open_anchors)
	rules_panel.designer_requested.connect(open_designer)
	rules_panel.close_requested.connect(request_editor_close)
	rules_panel.apply_requested.connect(apply_mode_rules)
	rules_panel.mode_requested.connect(request_mode)
	rules_panel.edit_requested.connect(request_mode_edit)
	rules_panel.events_requested.connect(request_mode_edit.bind(true))
	if game_mode==0: rules_panel.tabs.current_tab=last_mode_tab
	update_navigation()

func event_map_source(mode:String)->Dictionary:
	# Sample the active terrain only when an event actually needs the map.
	if not is_instance_valid(rules_panel) or game_mode!=0 or mode not in GameRules.MODE_IDS: return {}
	var terrain:RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:RefCounted=[HorrorPlanner,ActionPlanner,SurvivalPlanner,ExplorationPlanner,RidgePlanner][GameRules.MODE_IDS.find(mode)].new()
	var rules:Dictionary=rules_panel.draft[mode].duplicate(true)
	rules.erase("sequence")
	rules.erase("events")
	var layout:Dictionary=planner.plan(current_world,terrain,rules)
	var ground:RefCounted=planner if mode=="horror" else planner.planner
	if ground==null or ground.builder==null: return {}
	return {"ground":ground,"layout":layout,"rules":rules}

func open_designer(mode:String)->void:
	if busy or game_mode!=0 or not is_instance_valid(rules_panel) or active_editor()!=rules_panel or mode not in GameRules.MODE_IDS: return
	commit_numeric_input()
	var terrain:RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:RefCounted=[HorrorPlanner,ActionPlanner,SurvivalPlanner,ExplorationPlanner,RidgePlanner][GameRules.MODE_IDS.find(mode)].new()
	var rules:Dictionary=rules_panel.draft[mode].duplicate(true)
	rules.erase("sequence")
	var layout:Dictionary=planner.plan(current_world,terrain,rules)
	designer_panel=preload("res://scripts/mission_designer.gd").new()
	ui_root.add_child(designer_panel)
	rules_panel.hide()
	var ground:RefCounted=planner if mode=="horror" else planner.planner
	designer_panel.configure(mode,rules_panel.draft[mode],layout,ground)
	if layout.is_empty(): designer_panel.show_layout_error(planner.error)
	designer_panel.close_requested.connect(request_editor_close)
	designer_panel.accepted.connect(func(): close_designer(true))
	designer_panel.place_requested.connect(func(slot:String): open_anchors(mode,slot))

func close_designer(accept:=false)->void:
	if not is_instance_valid(designer_panel) or is_instance_valid(anchors_panel): return
	if accept:
		if designer_panel.use.disabled: return
		var draft:Dictionary=designer_panel.draft
		rules_panel.change(designer_panel.mode,"sequence",draft.steps.duplicate() if draft.custom else [])
		if draft.anchors!=designer_panel.initial.anchors:
			rules_panel.change(designer_panel.mode,"anchors",draft.anchors.duplicate(true))
	designer_panel.hide()
	designer_panel.queue_free()
	designer_panel=null
	rules_panel.show()

func open_anchors(mode:String,slot:="")->void:
	if busy or game_mode!=0 or not is_instance_valid(rules_panel) or mode not in GameRules.MODE_IDS or is_instance_valid(anchors_panel): return
	var settings:Dictionary=rules_panel.draft[mode].duplicate(true)
	if is_instance_valid(designer_panel):
		if active_editor()!=designer_panel or designer_panel.mode!=mode or slot.is_empty(): return
		# The route may still be under construction. Validate it in the
		# designer against the returned locations, never against an old route.
		settings.erase("sequence")
		settings.anchors=designer_panel.draft.anchors.duplicate(true)
	elif active_editor()!=rules_panel: return
	commit_numeric_input()
	var terrain:RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:RefCounted=[HorrorPlanner,ActionPlanner,SurvivalPlanner,ExplorationPlanner,RidgePlanner][GameRules.MODE_IDS.find(mode)].new()
	anchors_panel=preload("res://scripts/gameplay_anchor_panel.gd").new()
	ui_root.add_child(anchors_panel)
	rules_panel.hide()
	anchors_panel.configure(current_world,terrain,planner,mode,settings)
	if is_instance_valid(designer_panel):
		designer_panel.hide()
		anchors_panel.focus_target(slot)
	anchors_panel.close_requested.connect(request_editor_close)
	anchors_panel.accepted.connect(func(): close_anchors(true))

func close_anchors(accept:=false)->void:
	if not is_instance_valid(anchors_panel): return
	if accept:
		if anchors_panel.use.disabled: return
		if is_instance_valid(designer_panel):
			designer_panel.stage_positions(anchors_panel.draft,anchors_panel.mission,anchors_panel.ground)
		else:
			rules_panel.change(anchors_panel.mode,"anchors",anchors_panel.draft.duplicate(true))
	anchors_panel.hide()
	anchors_panel.queue_free()
	anchors_panel=null
	if is_instance_valid(designer_panel):
		designer_panel.show()
		designer_panel.place_button.grab_focus()
	else:
		rules_panel.show()

func close_rules_panel() -> void:
	if is_instance_valid(anchors_panel) or is_instance_valid(designer_panel): return
	if busy or is_instance_valid(environment_panel) or is_instance_valid(audio_panel) or not is_instance_valid(rules_panel): return
	last_mode_tab=rules_panel.tabs.current_tab
	rules_panel.hide()
	rules_panel.queue_free()
	rules_panel=null
	if is_instance_valid(current_world):
		current_world.get_node("Player/Eyes").make_current()
	var mission:Variant=mode_menu_state.get("mission")
	if is_instance_valid(mission) and mission==active_mission():
		mission.set_process_input(mode_menu_state.input)
		mission.set_physics_process(mode_menu_state.physics)
		mission.hud.visible=mode_menu_state.hud
		current_world.get_node("Player").enabled=mode_menu_state.enabled
		hint.hide()
	else:
		play(false)
	mode_menu_state.clear()
	update_navigation()

func apply_mode_rules(proposed: Dictionary,play_mode: int=0) -> bool:
	if is_instance_valid(anchors_panel) or is_instance_valid(designer_panel): return false
	if is_instance_valid(graphics_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or busy or game_mode!=0 or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or play_mode<0 or play_mode>GameRules.MODE_IDS.size(): return false
	var clean:=GameRules.validated(proposed)
	if clean!=proposed or ((clean!=mode_rules or play_mode==0) and not rules_store.write(rules_key,clean)):
		if is_instance_valid(rules_panel): rules_panel.show_error("Could not save invalid rules or local preferences.")
		return false
	mode_rules=clean.duplicate(true)
	state_revision=""
	close_rules_panel()
	if play_mode>0: return await select_game_mode(play_mode)
	return true

func apply_asset_choices(choices: Dictionary, profile := "", proposed_transforms: Variant = null, proposed_vegetation: Variant = null, proposed_render: Variant = null, proposed_pack := "", proposed_scale: Variant = null, proposed_height: Variant = null) -> bool:
	if is_instance_valid(graphics_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or busy or source_world.is_empty() or is_instance_valid(rules_panel): return false
	var selected_library:RefCounted=asset_panel.library if is_instance_valid(asset_panel) else asset_library
	var clean := AssetChoices.validated(source_world,choices,selected_library.catalog)
	# Reject unexpected indices and unrecognized catalog IDs; UI omits defaults.
	if clean!=choices:
		if is_instance_valid(asset_panel): asset_panel.message.text="Invalid asset selection."
		return false
	if profile.is_empty(): profile=forest_profile
	if proposed_pack.is_empty(): proposed_pack=pack_id
	if not selected_library.packs.has_pack(proposed_pack): return false
	if proposed_transforms==null: proposed_transforms=anchor_transforms
	var clean_transforms:=AssetChoices.validated_transforms(source_world,proposed_transforms)
	if clean_transforms!=proposed_transforms:
		if is_instance_valid(asset_panel): asset_panel.message.text="Invalid anchor transform."
		return false
	if proposed_vegetation==null: proposed_vegetation=vegetation_mix
	var clean_mix:=VegetationConfig.validated(source_world,proposed_vegetation)
	if clean_mix!=proposed_vegetation:
		if is_instance_valid(asset_panel): asset_panel.message.text="Invalid vegetation recipe."
		return false
	if proposed_render==null: proposed_render=render_settings
	var clean_render:=RenderConfig.validated(proposed_render)
	if clean_render!=proposed_render:
		if is_instance_valid(asset_panel): asset_panel.message.text="Invalid vegetation rendering settings."
		return false
	if proposed_scale==null: proposed_scale=world_scale
	var clean_scale:=WorldScale.validated(proposed_scale)
	if not (proposed_scale is float or proposed_scale is int) or clean_scale!=proposed_scale or not WorldScale.fits(glb_builder.original_size,clean_scale):
		if is_instance_valid(asset_panel): asset_panel.message.text="Choose a map size between the original and 1000 m."
		return false
	if proposed_height==null: proposed_height=world_height_scale
	var clean_height:=WorldScale.validated_height(proposed_height)
	if not (proposed_height is float or proposed_height is int) or clean_height!=proposed_height or not WorldScale.fits_height(glb_builder.original_relief,clean_height):
		if is_instance_valid(asset_panel): asset_panel.message.text="Choose a height scale between 25% and the map's relief limit."
		return false
	if selected_library==asset_library and clean==anchor_choices and profile==forest_profile and clean_transforms==anchor_transforms and clean_mix==vegetation_mix and clean_render==render_settings and proposed_pack==pack_id and clean_scale==world_scale and clean_height==world_height_scale:
		close_asset_panel()
		return true
	var prepared:Dictionary = selected_library.prepare_world(source_world,clean,profile,clean_transforms,clean_mix,clean_render,proposed_pack,clean_scale,clean_height)
	if prepared.is_empty():
		if is_instance_valid(asset_panel): asset_panel.message.text=selected_library.error
		return false
	if is_instance_valid(asset_panel): asset_panel.set_waiting(true)
	var protect_placements:=clean_scale>world_scale or (clean_height!=world_height_scale and not (clean_height==1.0 and clean_scale==1.0))
	if not await accept_glb(prepared,environment_profile,audio_config,sound_records,protect_placements,selected_library):
		if is_instance_valid(asset_panel):
			asset_panel.set_waiting(false)
			asset_panel.message.text=status.text
		return false
	anchor_choices=clean
	anchor_transforms=clean_transforms
	forest_profile=profile
	vegetation_mix=clean_mix
	render_settings=clean_render
	pack_id=proposed_pack
	world_scale=clean_scale
	world_height_scale=clean_height
	state_revision=""
	var saved := asset_choices.write(world_key,clean,profile,clean_transforms,clean_mix,clean_render,pack_id,world_scale,world_height_scale)
	if not saved: world_warnings.append("Asset choices could not be saved locally.")
	close_asset_panel()
	return true

func switch_to_experiment() -> void:
	var restore_atmosphere:=game_mode>0 and GameRules.mode_atmosphere(mode_rules,GameRules.MODE_IDS[game_mode-1]) is Dictionary
	if is_instance_valid(ridge):
		ridge.stop()
		if ridge.get_parent()!=null: ridge.get_parent().remove_child(ridge)
		ridge.queue_free()
	ridge=null
	if is_instance_valid(exploration):
		exploration.stop()
		if exploration.get_parent()!=null: exploration.get_parent().remove_child(exploration)
		exploration.queue_free()
	exploration=null
	if is_instance_valid(survival):
		survival.stop()
		if survival.get_parent()!=null: survival.get_parent().remove_child(survival)
		survival.queue_free()
	survival=null
	if is_instance_valid(action):
		action.stop()
		if action.get_parent()!=null: action.get_parent().remove_child(action)
		action.queue_free()
	action=null
	if is_instance_valid(horror):
		horror.stop()
		if horror.get_parent()!=null: horror.get_parent().remove_child(horror)
		horror.queue_free()
	horror=null
	if restore_atmosphere: EnvironmentLighting.apply(current_world,environment_profile)
	AudioMixer.apply(current_world,audio_config.world,sound_records)
	game_mode=0
	if is_instance_valid(asset_button): asset_button.show()
	if is_instance_valid(rules_button): rules_button.show()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	play(false)
	update_navigation()

func select_game_mode(index: int) -> bool:
	if is_instance_valid(graphics_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or busy or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or is_instance_valid(rules_panel): return false
	if index==0:
		switch_to_experiment()
		return true
	if index<1 or index>GameRules.MODE_IDS.size(): return false
	if game_mode==index and is_instance_valid(active_mission()): return true
	if game_mode!=0: switch_to_experiment()
	if index==2: return await start_action_mode()
	if index==3: return await start_survival_mode()
	if index==5: return await start_ridge_mode()
	if index==4: return await start_exploration_mode()
	set_busy(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	status.position=Vector2(24,72)
	status.text="Preparing survival horror mission…"
	status.show()
	await get_tree().physics_frame
	var terrain_builder: RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:=HorrorPlanner.new()
	var mission:=planner.plan(current_world,terrain_builder,mode_rules.horror)
	var radio:=asset_library.prepare(asset_library.packs.role("relay",pack_id))
	var battery:=asset_library.prepare(asset_library.packs.role("battery",pack_id))
	var actor:=asset_library.prepare(asset_library.packs.role("threat",pack_id),pack_id)
	set_busy(false)
	if mission.is_empty() or radio.is_empty() or battery.is_empty() or actor.is_empty():
		status.text=planner.error if mission.is_empty() else "Survival Horror assets could not be loaded."
		return false
	horror=HorrorMode.new()
	horror.name="HorrorMode"
	horror.mission=mission
	var horror_atmosphere:Variant=GameRules.mode_atmosphere(mode_rules,"horror")
	horror.use_authored_environment=horror_atmosphere!=null
	if not horror.use_authored_environment:
		horror.night_sky=EnvironmentLighting.horror_sky(environment_profile)
	var base: Array=[{"position":Vector3.ZERO,"scale":1.0,"yaw":0.0}]
	horror.relay_mesh=GameAssets.bake_mesh(radio,base)
	horror.battery_mesh=GameAssets.bake_mesh(battery,base)
	horror.enemy_scene=actor.actor
	current_world.add_child(horror)
	if not horror.ready_ok:
		horror.queue_free()
		horror=null
		status.text="Could not start Survival Horror."
		return false
	apply_mode_atmosphere(current_world,"horror")
	AudioMixer.apply(current_world,AudioProfiles.effective(audio_config,"horror"),sound_records)
	game_mode=1
	if is_instance_valid(asset_button): asset_button.hide()
	hint.hide()
	status.hide()
	update_navigation()
	return true

func start_action_mode() -> bool:
	set_busy(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	status.position=Vector2(24,72)
	status.text="Preparing Action FPS encounter…"
	status.show()
	await get_tree().physics_frame
	var terrain_builder: RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:=ActionPlanner.new()
	var encounter:=planner.plan(current_world,terrain_builder,mode_rules.action)
	var actor:=asset_library.prepare(asset_library.packs.role("threat",pack_id),pack_id)
	var weapon:=asset_library.prepare(asset_library.packs.role("weapon",pack_id))
	var ammo:=asset_library.prepare(asset_library.packs.role("ammo",pack_id))
	var medkit:=asset_library.prepare(asset_library.packs.role("medkit",pack_id))
	set_busy(false)
	if encounter.is_empty() or actor.is_empty() or weapon.is_empty() or ammo.is_empty() or medkit.is_empty():
		status.text=planner.error if encounter.is_empty() else "Action FPS assets could not be loaded."
		return false
	action=ActionMode.new()
	action.name="ActionMode"
	action.mission=encounter
	action.enemy_scene=actor.actor
	var base: Array=[{"position":Vector3.ZERO,"scale":1.0,"yaw":0.0}]
	action.weapon_mesh=GameAssets.bake_mesh(weapon,base)
	action.ammo_mesh=GameAssets.bake_mesh(ammo,base)
	action.health_mesh=GameAssets.bake_mesh(medkit,base)
	current_world.add_child(action)
	if not action.ready_ok:
		action.queue_free()
		action=null
		status.text="Could not start Action FPS."
		return false
	apply_mode_atmosphere(current_world,"action")
	AudioMixer.apply(current_world,AudioProfiles.effective(audio_config,"action"),sound_records)
	game_mode=2
	if is_instance_valid(asset_button): asset_button.hide()
	hint.hide()
	status.hide()
	update_navigation()
	return true

func start_survival_mode() -> bool:
	set_busy(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	status.position=Vector2(24,72)
	status.text="Preparing survival expedition…"
	status.show()
	await get_tree().physics_frame
	var terrain_builder: RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:=SurvivalPlanner.new()
	var expedition:=planner.plan(current_world,terrain_builder,mode_rules.survival)
	var models: Dictionary={}
	for slot in ["food","water","wood","camp","campfire"]:
		models[slot]=asset_library.prepare(asset_library.packs.role(slot,pack_id))
	set_busy(false)
	if expedition.is_empty():
		status.text=planner.error
		return false
	for slot in models:
		if models[slot].is_empty():
			status.text="Survival asset could not be loaded: "+slot
			return false
	survival=SurvivalMode.new()
	survival.name="SurvivalMode"
	survival.mission=expedition
	var base: Array=[{"position":Vector3.ZERO,"scale":1.0,"yaw":0.0}]
	survival.food_mesh=GameAssets.bake_mesh(models.food,base)
	survival.water_mesh=GameAssets.bake_mesh(models.water,base)
	survival.wood_mesh=GameAssets.bake_mesh(models.wood,base)
	survival.camp_mesh=GameAssets.bake_mesh(models.camp,base)
	survival.fire_mesh=GameAssets.bake_mesh(models.campfire,base)
	current_world.add_child(survival)
	if not survival.ready_ok:
		survival.queue_free()
		survival=null
		status.text="Could not start Survival."
		return false
	apply_mode_atmosphere(current_world,"survival")
	AudioMixer.apply(current_world,AudioProfiles.effective(audio_config,"survival"),sound_records)
	game_mode=3
	if is_instance_valid(asset_button): asset_button.hide()
	hint.hide()
	status.hide()
	update_navigation()
	return true

func start_ridge_mode() -> bool:
	set_busy(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	status.position=Vector2(24,72)
	status.text="Locating crystal veins and uplinks…"
	status.show()
	await get_tree().physics_frame
	var terrain_builder: RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:=RidgePlanner.new()
	var expedition:=planner.plan(current_world,terrain_builder,mode_rules.ridge)
	var marker:Dictionary={}
	if asset_library.packs.packs[pack_id].roles.has("relay"):
		marker=asset_library.prepare(asset_library.packs.role("relay",pack_id))
	set_busy(false)
	if expedition.is_empty():
		status.text=planner.error
		return false
	ridge=RidgeMode.new()
	ridge.name="RidgeMode"
	ridge.mission=expedition
	var base: Array=[{"position":Vector3.ZERO,"scale":1.0,"yaw":0.0}]
	if not marker.is_empty(): ridge.marker_mesh=GameAssets.bake_mesh(marker,base)
	current_world.add_child(ridge)
	if not ridge.ready_ok:
		ridge.queue_free()
		ridge=null
		status.text="Could not start Ridge."
		return false
	apply_mode_atmosphere(current_world,"ridge")
	AudioMixer.apply(current_world,AudioProfiles.effective(audio_config,"ridge"),sound_records)
	game_mode=5
	if is_instance_valid(asset_button): asset_button.hide()
	hint.hide()
	status.hide()
	update_navigation()
	return true

func ridge_export_snapshot() -> PackedScene:
	if not is_instance_valid(ridge) or snapshot==null: return null
	var root:=snapshot.instantiate()
	if not apply_mode_atmosphere(root,"ridge") or not AudioMixer.apply(root,AudioProfiles.effective(audio_config,"ridge"),sound_records):
		root.free()
		return null
	var mode:=RidgeMode.new()
	mode.name="RidgeMode"
	mode.mission=ridge.mission
	mode.marker_mesh=ridge.marker_mesh
	root.add_child(mode)
	mode.owner=root
	root.set_meta("bundled_assets",true)
	root.set_meta("game_mode","ridge")
	var packed:=PackedScene.new()
	var result:=packed.pack(root)
	root.free()
	return packed if result==OK else null

func start_exploration_mode() -> bool:
	set_busy(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	status.position=Vector2(24,72)
	status.text="Preparing terrain survey and map…"
	status.show()
	await get_tree().physics_frame
	var terrain_builder: RefCounted=glb_builder if current_world.get_meta("geometry","")=="glb" else builder
	var planner:=ExplorationPlanner.new()
	var expedition:=planner.plan(current_world,terrain_builder,mode_rules.exploration)
	var marker:=asset_library.prepare(asset_library.packs.role("survey_marker",pack_id))
	set_busy(false)
	if expedition.is_empty() or marker.is_empty():
		status.text=planner.error if expedition.is_empty() else "Exploration marker could not be loaded."
		return false
	exploration=ExplorationMode.new()
	exploration.name="ExplorationMode"
	exploration.mission=expedition
	var base: Array=[{"position":Vector3.ZERO,"scale":1.0,"yaw":0.0}]
	exploration.marker_mesh=GameAssets.bake_mesh(marker,base)
	current_world.add_child(exploration)
	if not exploration.ready_ok:
		exploration.queue_free()
		exploration=null
		status.text="Could not start Exploration."
		return false
	apply_mode_atmosphere(current_world,"exploration")
	AudioMixer.apply(current_world,AudioProfiles.effective(audio_config,"exploration"),sound_records)
	game_mode=4
	if is_instance_valid(asset_button): asset_button.hide()
	hint.hide()
	status.hide()
	update_navigation()
	return true

# The base scene is always Free Play; only the selected mission receives an
# override. A mode snapshot is resolved once, with embedded resources.
func apply_mode_atmosphere(world:Node3D,mode:String) -> bool:
	var value:Variant=GameRules.mode_atmosphere(mode_rules,mode)
	if value is Dictionary: return EnvironmentLighting.apply(world,value)
	return true

func exploration_export_snapshot() -> PackedScene:
	if not is_instance_valid(exploration) or snapshot==null: return null
	var root:=snapshot.instantiate()
	if not apply_mode_atmosphere(root,"exploration") or not AudioMixer.apply(root,AudioProfiles.effective(audio_config,"exploration"),sound_records):
		root.free()
		return null
	var mode:=ExplorationMode.new()
	mode.name="ExplorationMode"
	mode.mission=exploration.mission
	mode.marker_mesh=exploration.marker_mesh
	root.add_child(mode)
	mode.owner=root
	root.set_meta("bundled_assets",true)
	root.set_meta("game_mode","exploration")
	var packed:=PackedScene.new()
	var result:=packed.pack(root)
	root.free()
	return packed if result==OK else null

func survival_export_snapshot() -> PackedScene:
	if not is_instance_valid(survival) or snapshot==null: return null
	var root:=snapshot.instantiate()
	if not apply_mode_atmosphere(root,"survival") or not AudioMixer.apply(root,AudioProfiles.effective(audio_config,"survival"),sound_records):
		root.free()
		return null
	var mode:=SurvivalMode.new()
	mode.name="SurvivalMode"
	mode.mission=survival.mission
	mode.food_mesh=survival.food_mesh
	mode.water_mesh=survival.water_mesh
	mode.wood_mesh=survival.wood_mesh
	mode.camp_mesh=survival.camp_mesh
	mode.fire_mesh=survival.fire_mesh
	root.add_child(mode)
	mode.owner=root
	root.set_meta("bundled_assets",true)
	root.set_meta("game_mode","survival")
	var packed:=PackedScene.new()
	var result:=packed.pack(root)
	root.free()
	return packed if result==OK else null

func action_export_snapshot() -> PackedScene:
	if not is_instance_valid(action) or snapshot==null: return null
	var root:=snapshot.instantiate()
	if not apply_mode_atmosphere(root,"action") or not AudioMixer.apply(root,AudioProfiles.effective(audio_config,"action"),sound_records):
		root.free()
		return null
	var mode:=ActionMode.new()
	mode.name="ActionMode"
	mode.mission=action.mission
	mode.enemy_scene=action.enemy_scene
	mode.weapon_mesh=action.weapon_mesh
	mode.ammo_mesh=action.ammo_mesh
	mode.health_mesh=action.health_mesh
	root.add_child(mode)
	mode.owner=root
	root.set_meta("bundled_assets",true)
	root.set_meta("game_mode","action_fps")
	var packed:=PackedScene.new()
	var result:=packed.pack(root)
	root.free()
	return packed if result==OK else null

# Export the selected mode in its initial state, never the progressed mission.
# Clone the existing Free Play snapshot, not the live world and its HUD.
func horror_export_snapshot() -> PackedScene:
	if not is_instance_valid(horror) or snapshot==null: return null
	var root:=snapshot.instantiate()
	if not apply_mode_atmosphere(root,"horror") or not AudioMixer.apply(root,AudioProfiles.effective(audio_config,"horror"),sound_records):
		root.free()
		return null
	var mode:=HorrorMode.new()
	mode.name="HorrorMode"
	mode.mission=horror.mission
	mode.night_sky=horror.night_sky
	mode.use_authored_environment=horror.use_authored_environment
	mode.relay_mesh=horror.relay_mesh
	mode.battery_mesh=horror.battery_mesh
	mode.enemy_scene=horror.enemy_scene
	root.add_child(mode)
	mode.owner=root
	root.set_meta("bundled_assets",true)
	root.set_meta("game_mode","survival_horror")
	var packed:=PackedScene.new()
	var result:=packed.pack(root)
	root.free()
	return packed if result==OK else null

func set_busy(value: bool) -> void:
	busy = value
	update_navigation()

func accept_glb(data: Dictionary,atmosphere:Dictionary={},audio:Dictionary={},sounds:Dictionary={},preserve_placements:=false,replacement:RefCounted=null) -> bool:
	set_busy(true)
	status.text = "Importing GLB meshes and collisions…"
	await get_tree().process_frame
	var candidate_builder:=GLBBuilder.new()
	var candidate := candidate_builder.prepare(data)
	if candidate == null:
		status.text = candidate_builder.error
		set_busy(false)
		return false
	var old := current_world
	if is_instance_valid(old):
		remove_child(old)
	add_child(candidate)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var accepted := false
	var complete:=candidate_builder.complete()
	if complete and preserve_placements and is_instance_valid(old):
		var missing:=WorldScale.missing_placement(old,candidate)
		if not missing.is_empty():
			candidate_builder.error="Map dimensions would remove %s. Choose a less extreme size or height."%missing
			complete=false
	if not complete:
		remove_child(candidate)
		candidate.free()
		if is_instance_valid(old):
			add_child(old)
		status.text = candidate_builder.error
	else:
		accepted = commit_world(candidate,candidate_builder.spec.merged({"glb":true}),candidate_builder.warnings,atmosphere,audio,sounds,replacement)
		if accepted: glb_builder=candidate_builder
		if not accepted and is_instance_valid(old):
			add_child(old)
	set_busy(false)
	return accepted

func play(capture: bool = true) -> void:
	if is_instance_valid(graphics_panel) or busy or not is_instance_valid(current_world):
		return
	status.hide()
	current_world.get_node("Player").enabled = true
	if capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	update_navigation()

func _input(event: InputEvent) -> void:
	if discard_dialog.visible: return
	if is_instance_valid(world_tools) and world_tools.visible:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			hide_world_tools(true)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed and not world_tools.get_global_rect().has_point(event.position):
			if not navigation.get_global_rect().has_point(event.position):
				# Dismiss without letting the same click capture the pointer.
				hide_world_tools()
				get_viewport().set_input_as_handled()
				return
	if optimization_active:
		if event is InputEventKey:
			if event.pressed and not event.echo and event.keycode==KEY_ESCAPE and is_instance_valid(optimization_button) and not optimization_button.disabled: cancel_optimization()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if is_instance_valid(mode_confirmation) and mode_confirmation.visible: return
		if is_instance_valid(graphics_panel):
			if event.keycode==KEY_ESCAPE:
				request_editor_close()
				get_viewport().set_input_as_handled()
			return
		if is_instance_valid(audio_panel):
			if audio_panel.confirm_delete.visible: return
			if audio_panel.sound_dialog_visible():
				if event.keycode in [KEY_ESCAPE,KEY_F5] and not audio_panel.sound_picker_active():
					audio_panel.close_sound_library()
					get_viewport().set_input_as_handled()
				return
			if event.keycode in [KEY_ESCAPE,KEY_F5]:
				request_editor_close()
				get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_F5 and game_mode==0 and not is_instance_valid(asset_panel) and not is_instance_valid(rules_panel) and not is_instance_valid(environment_panel):
			open_audio_panel()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(environment_panel):
			if environment_panel.confirm_delete.visible: return
			if event.keycode in [KEY_ESCAPE,KEY_F4]:
				request_editor_close()
				get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_F4 and game_mode==0 and not is_instance_valid(asset_panel) and not is_instance_valid(rules_panel):
			open_environment_panel()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(rules_panel):
			if event.keycode in [KEY_ESCAPE,KEY_F3]:
				request_editor_close()
				get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_F3 and not is_instance_valid(asset_panel):
			open_rules_panel()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(asset_panel) and is_instance_valid(asset_panel.pack_studio) and event.keycode in [KEY_ESCAPE,KEY_F2]:
			request_editor_close()
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_F2 and game_mode==0 and not world_key.is_empty():
			if is_instance_valid(asset_panel): request_editor_close()
			else: open_asset_panel()
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_ESCAPE and is_instance_valid(asset_panel):
			request_editor_close()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and is_instance_valid(current_world):
		# Escape releases the pointer and opens the contextual navigation.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()

func save_project(path: String) -> bool:
	if active_editor()!=null or optimization_active or (is_instance_valid(mode_confirmation) and mode_confirmation.visible):
		status.text="Finish editing or optimizing before exporting."
		return false
	if busy or snapshot == null:
		status.text = "No finished world to export."
		return false
	if path.get_extension().to_lower() != "zip":
		path += ".zip"
	set_busy(true)
	var export_snapshot: PackedScene=snapshot
	match game_mode:
		1: export_snapshot=horror_export_snapshot()
		2: export_snapshot=action_export_snapshot()
		3: export_snapshot=survival_export_snapshot()
		4: export_snapshot=exploration_export_snapshot()
		5: export_snapshot=ridge_export_snapshot()
	var ok := exporter.export_project(export_snapshot,path,game_mode!=0 or (current_world.get_meta("bundled_assets",false) if is_instance_valid(current_world) else false),asset_library.packs.notices(pack_id,anchor_choices),world_title,MAX_PROJECT_BYTES if embedded else 0)
	set_busy(false)
	status.text = "Project exported. Extract the ZIP and open project.godot." if ok else exporter.error
	return ok

# R45: save the original source archive plus applied editing state, never a
# PackedScene or the live mission. Unapplied panel drafts are not serialized.
func save_editable_world(path:String)->bool:
	if busy or not is_instance_valid(current_world) or active_editor()!=null or optimization_active or (is_instance_valid(mode_confirmation) and mode_confirmation.visible):
		status.text="Finish editing or optimizing before saving the world."
		return false
	if original_world_bytes.is_empty():
		status.text="No Studio world archive to save."
		return false
	if missing_sounds>0:
		status.text="Some custom sounds are missing. Apply Audio before saving."
		return false
	var settings:=portable_settings()
	var archive:=SavedWorld.new()
	set_busy(true)
	var ok:=archive.write(path,original_world_bytes,settings,asset_library,sound_records)
	set_busy(false)
	status.text="Saved editable world." if ok else archive.error
	return ok

func load_editable_world(bytes:PackedByteArray)->bool:
	if is_instance_valid(graphics_panel) or busy or is_instance_valid(asset_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or is_instance_valid(rules_panel):
		status.text="Apply or cancel the open editor before loading a world."
		return false
	var archive:=SavedWorld.new()
	var saved:=archive.read(bytes)
	if saved.is_empty():
		status.text=archive.error
		return false
	var library:RefCounted=saved.library
	var prepared:Dictionary=library.prepare_world(saved.data,saved.choices,saved.profile,saved.transforms,saved.vegetation,saved.rendering,saved.pack,saved.scale,saved.height)
	if prepared.is_empty():
		status.text=library.error
		return false
	if not await accept_glb(prepared,saved.environment,saved.audio,saved.sounds): return false
	asset_library=library
	original_world_bytes=saved.world
	source_world=saved.data
	# Avoid overwriting preferences for the source Studio terrain. The archive
	# always wins over local cache values when reopened.
	import_revision=""
	world_key="saved-"+SoundLibrary.digest(bytes)
	rules_key=world_key
	anchor_choices=saved.choices
	anchor_transforms=saved.transforms
	forest_profile=saved.profile
	vegetation_mix=saved.vegetation
	render_settings=saved.rendering
	pack_id=saved.pack
	world_scale=saved.scale
	world_height_scale=saved.height
	environment_profile=saved.environment
	audio_config=saved.audio
	mode_rules=saved.rules
	sound_records=saved.sounds
	missing_sounds=0
	refresh_asset_controls()
	state_revision=""
	play(false)
	if saved.mode!=0 and not await select_game_mode(saved.mode):
		world_warnings.append("Saved mission could not start: "+status.text+". Opened in Free Play instead.")
		play(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	update_navigation()
	return true

func receive_saved_world(args:Array)->void:
	if not embedded or args.size()!=2 or args[1]==null: return
	var request_id:=str(args[0])
	var bytes:=JavaScriptBridge.js_buffer_to_packed_byte_array(args[1])
	var ok:=await load_editable_world(bytes)
	finish_embedded(request_id,ok,world_play_message() if ok else status.text)

func save_embedded_world(args:Array)->void:
	if not embedded or args.size()!=1: return
	var id:=str(args[0])
	var bridge:=JavaScriptBridge.get_interface("window")
	var path:="user://Studio-editable-world.hannesworld"
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if not save_editable_world(path):
		bridge.hannesStudioExportEnd(id,false,status.text)
		return
	transfer_embedded_file(id,path,SavedWorld.MAX_BYTES,"Editable world ready.")

func export_embedded_project(args: Array) -> void:
	if not embedded or args.size() != 1:
		return
	var id := str(args[0])
	var bridge := JavaScriptBridge.get_interface("window")
	var path := "user://Studio-project.zip"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not save_project(path):
		bridge.hannesStudioExportEnd(id,false,status.text)
		return
	transfer_embedded_file(id,path,MAX_PROJECT_BYTES,"Godot project ready.")

func transfer_embedded_file(id:String,path:String,limit:int,success_message:String)->void:
	var bridge:=JavaScriptBridge.get_interface("window")
	var file := FileAccess.open(path,FileAccess.READ)
	var length := file.get_length() if file != null else 0
	var ok := false
	var message := "File is empty or exceeds the Web transfer limit."
	if length > 0 and length <= limit:
		# Transfer bounded base64 chunks, not individual bytes or arbitrary JS.
		# The bridge validates the declared length and sends one exact ArrayBuffer.
		ok = bridge.hannesStudioExportBegin(id,length) == true
		message = "Project ZIP transfer failed."
		while ok and file.get_position() < length:
			var chunk := file.get_buffer(mini(EXPORT_CHUNK_BYTES,length-file.get_position()))
			ok = not chunk.is_empty() and bridge.hannesStudioExportChunk(id,Marshalls.raw_to_base64(chunk)) == true
		if ok:
			message = success_message
	if file != null:
		file.close()
	DirAccess.remove_absolute(path)
	bridge.hannesStudioExportEnd(id,ok,message)

# R40: one action applies the staged world, then compares render methods.
# Trial worlds are transient, never committed/exported, and never written to disk.
func apply_and_optimize(choices:Dictionary,profile:String,transforms:Dictionary,mix:Dictionary,rendering:Dictionary,pack:String,scale:Variant=null,height:Variant=null)->void:
	if await apply_asset_choices(choices,profile,transforms,mix,rendering,pack,scale,height):
		await optimize_world()

func performance_message(text:String)->void:
	if is_instance_valid(optimization_label): optimization_label.text=text

func cancel_optimization()->void:
	optimization_cancelled=true
	performance_message("Stopping optimization…")

func optimization_can_sample()->bool:
	if optimization_cancelled or get_viewport().get_visible_rect().size!=optimization_size: return false
	if OS.has_feature("web"):
		return JavaScriptBridge.get_interface("document").hidden!=true
	return get_window().has_focus()

func show_optimization()->void:
	optimization_overlay=Control.new()
	optimization_overlay.name="PerformanceOptimization"
	ui_root.add_child(optimization_overlay)
	optimization_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	optimization_overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG,StudioTheme.BORDER,12))
	optimization_overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left=-215
	panel.offset_right=215
	panel.offset_top=12
	panel.offset_bottom=92
	var content:=VBoxContainer.new()
	panel.add_child(content)
	optimization_label=Label.new()
	optimization_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	optimization_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	content.add_child(optimization_label)
	optimization_button=Button.new()
	optimization_button.text="Cancel"
	optimization_button.pressed.connect(cancel_optimization)
	content.add_child(optimization_button)

func performance_views(world:Node3D,pose:Transform3D,eye_pose:Transform3D,override:Callable,settings:Dictionary,repeat:bool=false)->Array:
	var player:Node3D=world.get_node("Player")
	var eyes:Camera3D=player.get_node("Eyes")
	player.enabled=false
	player.global_transform=pose
	eyes.transform=eye_pose
	eyes.make_current()
	var baseline:=eyes.global_transform
	var views:Array=[]
	for i in 2:
		eyes.global_transform=Transform3D(Basis(Vector3.UP,PI*float(i))*baseline.basis,baseline.origin)
		var sample:Dictionary
		if override.is_valid():
			sample=override.call(settings,i,repeat)
		else:
			sample=await AutoPerformance.measure(get_tree(),optimization_can_sample)
		if sample.is_empty() or optimization_cancelled:
			views.clear()
			break
		views.append(sample)
	eyes.transform=eye_pose
	print("R40 calibration ",settings.mode," ",settings.divisions," repeated=",repeat," views ",views)
	return views

func performance_trial(settings:Dictionary,pose:Transform3D,eye_pose:Transform3D,override:Callable)->Array:
	var prepared:=asset_library.prepare_world(source_world,anchor_choices,forest_profile,anchor_transforms,vegetation_mix,settings,pack_id,world_scale,world_height_scale)
	if prepared.is_empty(): return []
	var trial_builder:=GLBBuilder.new()
	var candidate:=trial_builder.prepare(prepared)
	if candidate==null: return []
	var original:=current_world
	AudioMixer.stop_all(original)
	remove_child(original)
	add_child(candidate)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var views:Array=[]
	if not optimization_cancelled and trial_builder.complete() and EnvironmentLighting.apply(candidate,environment_profile) and AudioMixer.apply(candidate,audio_config.world,sound_records):
		# Identical population counts required before any measurement.
		var old_veg:=original.get_node_or_null("Vegetation")
		var new_veg:=candidate.get_node_or_null("Vegetation")
		if old_veg!=null and new_veg!=null and old_veg.get_meta("tree_count",0)==new_veg.get_meta("tree_count",0) and old_veg.get_meta("scatter_category_counts",{})==new_veg.get_meta("scatter_category_counts",{}) and old_veg.get_meta("scatter_triangle_count",0)==new_veg.get_meta("scatter_triangle_count",0):
			views=await performance_views(candidate,pose,eye_pose,override,settings)
	AudioMixer.stop_all(candidate)
	remove_child(candidate)
	candidate.free()
	add_child(original)
	original.get_node("Player/Eyes").make_current()
	AudioMixer.apply(original,audio_config.world,sound_records)
	await get_tree().physics_frame
	return views

# Optional injected sampler is used only by the deterministic developer tests.
# A headless renderer never claims an actual performance recommendation.
func optimize_world(sampler:Callable=Callable())->bool:
	if is_instance_valid(graphics_panel) or busy or optimization_active or game_mode!=0 or world_key.is_empty() or not is_instance_valid(current_world) or is_instance_valid(asset_panel) or is_instance_valid(audio_panel) or is_instance_valid(environment_panel) or is_instance_valid(rules_panel): return false
	var veg:=current_world.get_node_or_null("Vegetation")
	if veg==null or int(veg.get_meta("tree_count",0))+int(veg.get_meta("scatter_count",0))==0:
		show_performance_result("No vegetation to optimize.")
		return false
	if not sampler.is_valid() and DisplayServer.get_name()=="headless": return false
	var counts:Dictionary=veg.get_meta("scatter_category_counts",{})
	var grass:=int(counts.get("Grass",0))
	var other:=int(veg.get_meta("scatter_count",0))-grass+int(veg.get_meta("tree_count",0))>0
	var options:=AutoPerformance.candidates(render_settings,grass>0,other)
	var pose:Transform3D=current_world.get_node("Player").global_transform
	var eye_pose:Transform3D=current_world.get_node("Player/Eyes").transform
	var original_velocity:Vector3=current_world.get_node("Player").velocity
	optimization_active=true
	optimization_cancelled=false
	optimization_size=get_viewport().get_visible_rect().size
	set_busy(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	current_world.get_node("Player").enabled=false
	status.hide()
	hint.hide()
	show_optimization()
	performance_message("Checking current performance…")
	await get_tree().process_frame
	var results:Array=[]
	results.append(await performance_views(current_world,pose,eye_pose,sampler,options[0]))
	if not results[0].is_empty():
		for i in range(1,options.size()):
			if optimization_cancelled or (not sampler.is_valid() and not optimization_can_sample()): break
			performance_message("Testing equivalent rendering methods (%d/%d)…"%[i+1,options.size()])
			await get_tree().process_frame
			results.append(await performance_trial(options[i],pose,eye_pose,sampler))
	var repeat:Array=[]
	if results.size()==options.size() and not optimization_cancelled and (sampler.is_valid() or optimization_can_sample()):
		performance_message("Checking consistency…")
		repeat=await performance_views(current_world,pose,eye_pose,sampler,options[0],true)
	var winner:=AutoPerformance.choose(results,repeat) if not optimization_cancelled else 0
	var message:="Current settings kept — no reliable improvement."
	if optimization_cancelled: message="Optimization canceled. Previous rendering kept."
	set_busy(false)
	var changed:=false
	if winner>0:
		performance_message("Applying the faster method…")
		optimization_button.disabled=true
		# The normal transactional commit builds the tested mode and preserves
		# export compatibility and per-world saved preferences.
		changed=await apply_asset_choices(anchor_choices,forest_profile,anchor_transforms,vegetation_mix,options[winner],pack_id)
		message="Performance optimized. World quality unchanged." if changed else "Optimization could not be applied. Previous rendering kept."
	# Restore the same player view even if the winning method rebuilt the scene.
	var player:Node3D=current_world.get_node("Player")
	player.global_transform=pose
	player.velocity=original_velocity
	player.get_node("Eyes").transform=eye_pose
	player.get_node("Eyes").make_current()
	if is_instance_valid(optimization_overlay):
		optimization_overlay.hide()
		optimization_overlay.queue_free()
	optimization_overlay=null
	optimization_active=false
	play(false)
	show_performance_result(message)
	print("R40 calibration result ",message," winner=",winner," viewport=",optimization_size)
	return changed


# Result feedback is separate from the import status (which occupies the
# navigation area). It dismisses itself and does not intercept game input.
func show_performance_result(message:String)->void:
	var previous:=ui_root.get_node_or_null("PerformanceResult")
	if previous!=null:
		ui_root.remove_child(previous)
		previous.queue_free()
	var panel:=PanelContainer.new()
	panel.name="PerformanceResult"
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG,StudioTheme.BORDER,12))
	ui_root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left=-245
	panel.offset_right=245
	panel.offset_top=-100
	panel.offset_bottom=-54
	var label:=Label.new()
	label.text=message
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	await get_tree().create_timer(6.0).timeout
	if is_instance_valid(panel): panel.queue_free()
