extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var importer = load("res://scripts/world_importer.gd").new()
	for path in OS.get_cmdline_user_args():
		if not importer.read_bytes(FileAccess.get_file_as_bytes(path),"test.zip").is_empty():
			printerr("Custom model archive unexpectedly accepted: ",path)
			quit(1)
			return
		print("Rejected ",path.get_file(),": ",importer.error)
	print("PASS: malformed custom model archives rejected")
	quit()
