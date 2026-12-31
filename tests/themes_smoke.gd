extends SceneTree
# Test both the authoring path and a playable export with the same rule.
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(what)
func settle()->void:
	for tick in 5: await process_frame

func exercise(m:Node)->void:
	var e:RefCounted=m.world_events
	var world:Node=m.get_parent()
	var node:WorldEnvironment=world.get_node("Environment")
	var initial:=node.environment
	var start:=initial.fog_density if initial.fog_enabled else 0.0
	e.tick(3)
	check(e.live_env!=null and e.fired.has(0),"fog started")
	e.tick(3)
	check(is_equal_approx(e.live_env.fog_density,(start+.024)*.5),"half fade")
	e.tick(3)
	check(is_equal_approx(e.live_env.fog_density,.024),"explicit density")
	m.restart()
	check(node.environment==initial and e.fired.is_empty(),"restart restores environment")

func editor(app:Node,args:PackedStringArray)->void:
	var events=load("res://scripts/world_events.gd")
	var packs=load("res://scripts/asset_packs.gd")
	var manager:RefCounted=app.asset_library.packs
	var rule:Dictionary=events.make_rule()
	for bad in [null,{},{"density":101,"seconds":2},{"density":0,"seconds":2},{"density":12,"seconds":0},{"density":.5,"seconds":4},{"density":24,"seconds":31},{"density":24,"seconds":"2"},{"density":24,"seconds":2,"extra":1}]:
		rule.fog=bad
		check(events.validated([rule]).is_empty(),"invalid fog rejected")
	rule.fog={"density":24,"seconds":6}
	rule.effect="quiet"
	check(events.validated([rule]).is_empty(),"fog data not allowed on other effects")
	check(manager.accepts_pool(1,"Trees","Palms") and not manager.accepts_pool(2,"Trees","Palms"),"v1 preserves family, v2 exact")
	var malformed:={"format":"hannes-asset-pack","version":2,"id":"bad","name":"Bad","author":"Test","license":"MIT","notice":"Test","vegetation":{"Trees":["nature.dead_tree_1"]}}
	check(not manager.validate_bytes(JSON.stringify(malformed).to_utf8_buffer()),"v2 wrong tree type")
	malformed.vegetation={"Dead trees":["nature.dead_tree_1","nature.dead_tree_1"]}
	check(not manager.validate_bytes(JSON.stringify(malformed).to_utf8_buffer()),"duplicate")
	malformed.erase("vegetation")
	malformed.style=123
	check(not manager.validate_bytes(JSON.stringify(malformed).to_utf8_buffer()),"bad style")
	for name in ["Ember-Vale","Frost-Relay"]:
		var bytes:=FileAccess.get_file_as_bytes(args[0].path_join(name+".hannespack"))
		var id:String=manager.import_bytes(bytes,false)
		check(id==name.to_lower(),"pack load "+manager.error)
		var data:Dictionary=manager.packs[id]
		var report:Dictionary=packs.coverage(data)
		check(report.other.is_empty() and report.vegetation==10 and report.props==12,"local coverage")
		var draft:RefCounted=load("res://scripts/asset_pack_draft.gd").new(manager)
		check(draft.reopen(bytes) and draft.manifest.models.size()==117 and draft.manifest.style==data.style,"reopen 117 models")
		check(not draft.build_bytes().is_empty(),"round trip")
		for c in data.vegetation:
			var row:Dictionary=manager.catalog.entry(data.vegetation[c][0])
			check(row.category==c and row.pack==id,"same-category vegetation")
		for slot in packs.ROLES:
			var model:Dictionary=app.asset_library.prepare(manager.role(slot,id))
			check(not model.is_empty() and (slot=="threat" or model.id.begins_with("pack."+id+".")),slot)
		check(manager.anchor("survival.radio",id)==manager.role("relay",id),"neutral radio follows pack")
	app.rules_store.path=args[2].path_join("settings.cfg")
	app.asset_choices.path=args[2].path_join("assets.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1].path_join("studio-neutral-anchors.zip"))),"terrain")
	app.open_asset_panel()
	var panel:Control=app.asset_panel
	panel.select_pack(panel.pack_item("ember-vale"))
	check(panel.pack_summary.visible and panel.pack_summary.text.contains("10/10"),"visible coverage")
	panel.open_pack_studio("ember-vale")
	var studio:Control=panel.pack_studio
	studio.tabs.current_tab=2
	await settle()
	studio.coverage_filter.button_pressed=true
	check(studio.slot_list.item_count==0,"no hidden standard slots")
	studio.draft.assign("vegetation","Grass",[])
	studio.refresh_slots()
	check(studio.slot_list.item_count==1 and studio.selected_slot=="Grass","filter reveals missing grass")
	studio.draft.assign("roles","ammo",[])
	studio.tabs.current_tab=1
	studio.select_model("ammo-tin")
	for i in range(1,studio.role_picker.item_count):
		if studio.role_picker.get_item_metadata(i)=="ammo": studio.role_picker.item_selected.emit(i)
	check(studio.draft.manifest.roles.get("ammo")=="local:ammo-tin","assign gameplay prop")
	panel.close_pack_studio()
	app.close_asset_panel()
	check(await app.apply_asset_choices({},"original",null,null,null,"ember-vale"),"apply pack")
	app.open_rules_panel()
	var p:Control=app.rules_panel
	p.tabs.current_tab=3
	p.event_buttons.exploration.pressed.emit()
	var ui:Control=p.event_panel
	ui.add_button.pressed.emit()
	check(ui.fog_row.visible and not ui.draft[0].has("fog"),"auto default")
	ui.fog_preset.item_selected.emit(1)
	check(ui.draft[0].fog.density==12,"light preset")
	ui.fog_seconds.value=6
	ui.fog_density.value=24
	check(ui.draft[0].fog=={"density":24,"seconds":6},"custom")
	ui.effect.item_selected.emit(1)
	check(not ui.fog_row.visible and not ui.draft[0].has("fog"),"remove stale values")
	ui.effect.item_selected.emit(0)
	ui.fog_seconds.value=6
	ui.fog_density.value=24
	ui.accept_button.pressed.emit()
	check(await app.apply_mode_rules(p.draft,4),"play")
	var file:=args[2].path_join("play.hannesworld")
	check(app.save_editable_world(file) and await app.load_editable_world(FileAccess.get_file_as_bytes(file)),"save and reopen")
	exercise(app.exploration)
	check(app.save_project(args[2].path_join("play.zip")),"export")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var standalone:=args[0]=="standalone"
	root.size=Vector2i(1024,576)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var app:Node=load("res://world.scn" if standalone else "res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	if standalone: exercise(app.get_node("ExplorationMode"))
	else: await editor(app,args)
	app.queue_free()
	await create_timer(.5).timeout
	print("R86 THEMES: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
