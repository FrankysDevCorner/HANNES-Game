extends SceneTree
# Additional boundary checks against the real Studio vegetation fixture.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var failures:=0
	var Rules=load("res://scripts/game_rules.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.rules_store.path="user://rule-boundary-test.cfg"
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])): quit(1);return
	var minimum: Dictionary=Rules.defaults()
	for id in Rules.MODE_IDS:
		for field in Rules.FIELDS[id]:
			if field.default is bool: minimum[id][field.id]=false
			else: minimum[id][field.id]=field.min
	if not await app.apply_mode_rules(minimum): quit(1);return
	for i in Rules.MODE_IDS.size():
		if not await app.select_game_mode(i+1):
			push_error("Minimum values failed: "+app.status.text);failures+=1;continue
		var mode: Node=app.get(Rules.MODE_IDS[i])
		print("Minimum ",Rules.MODE_IDS[i]," ",mode.mission.rules)
		if i==0 and mode.batteries.size()!=1: failures+=1
		if i==1 and mode.enemies.size()!=1: failures+=1
		if i==2 and (mode.mission.wood.size()!=1 or mode.duration!=30.0): failures+=1
		if i==3 and mode.sites.size()!=2: failures+=1
		await app.select_game_mode(0)
	var maximum: Dictionary=Rules.defaults()
	for id in Rules.MODE_IDS:
		for field in Rules.FIELDS[id]:
			if field.default is bool: maximum[id][field.id]=true
			else: maximum[id][field.id]=field.max
	if not await app.apply_mode_rules(maximum): quit(1);return
	for i in Rules.MODE_IDS.size():
		if not await app.select_game_mode(i+1):
			push_error("Maximum values failed: "+app.status.text);failures+=1;continue
		var mode: Node=app.get(Rules.MODE_IDS[i])
		print("Maximum ",Rules.MODE_IDS[i]," ",mode.mission.rules)
		if i==0 and mode.batteries.size()!=3: failures+=1
		if i==1 and (mode.enemies.size()>10 or mode.enemies.size()<3 or mode.health!=150): failures+=1
		if i==2 and (mode.mission.wood.size()!=6 or mode.duration!=180.0): failures+=1
		if i==3 and mode.sites.size()!=6: failures+=1
		await app.select_game_mode(0)
	DirAccess.remove_absolute(app.rules_store.path)
	print("GAME MODE RULE BOUNDARIES: ",failures," errors")
	quit(failures)
