extends RefCounted
## F2 owns a private catalog after the first edit. Share existing meshes but
## rebuild fitted templates so reused IDs can never show the previous geometry.
const Assets=preload("res://scripts/game_asset_library.gd")
var error:=""

func revised(current:RefCounted,id:String,bytes:PackedByteArray)->RefCounted:
	error=""
	var old:Dictionary=current.packs.packs.get(id,{})
	if not old.has("source"):
		error="Bundled packs cannot be changed."
		return null
	var next:=Assets.new()
	next.packs.store=current.packs.store
	next.packs.deferred=true
	for key in current.packs.packs:
		if key!=id: next.packs.packs[key]=current.packs.packs[key]
	current.catalog.copy_external_except(next.catalog,id)
	if not bytes.is_empty():
		var result:=next.packs.import_bytes(bytes,false)
		if result!=id:
			error=next.packs.error if result.is_empty() else "Pack ID cannot change during an update."
			return null
		if old.has("path"): next.packs.packs[id].path=old.path
	return next

func local_files(manager:RefCounted)->Dictionary:
	var files:={}
	for p in manager.packs.values():
		if p.has("path"): files[p.path]=p.source
	return files

func matches(path:String,data:PackedByteArray)->bool:
	var f:=FileAccess.open(path,FileAccess.READ)
	return f!=null and f.get_length()==data.size() and f.get_buffer(data.size())==data

func prepare(path:String,data:PackedByteArray)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null: return false
	f.store_buffer(data)
	f.close()
	return matches(path,data)

# Write only after world construction succeeds. Keep old files available
# until every replacement has been verified and moved into place.
func commit(before:RefCounted,after:RefCounted)->bool:
	error=""
	var old:=local_files(before)
	var new:=local_files(after)
	var all:=old.duplicate()
	all.merge(new)
	var work:Array[Dictionary]=[]
	var token:=".edit-"+str(Time.get_ticks_usec())
	for path in all:
		if old.get(path)==new.get(path): continue
		if (old.has(path) and not matches(path,old[path])) or (not old.has(path) and FileAccess.file_exists(path)):
			error="A local pack changed outside this editor. Reopen the world before editing."
			return false
		work.append({"path":path,"temp":path+token,"backup":path+token+".bak","moved":false,"written":false})
	if not work.is_empty() and DirAccess.make_dir_recursive_absolute(after.store)!=OK:
		error="Could not open local pack storage."
		return false
	for op in work:
		if new.has(op.path) and not prepare(op.temp,new[op.path]):
			error="Could not save pack. Check free space and retry."
			break
	if error.is_empty():
		for op in work:
			if old.has(op.path):
				op.moved=DirAccess.rename_absolute(op.path,op.backup)==OK
				if not op.moved:
					error="Could not move the original pack."
					break
			if new.has(op.path):
				op.written=DirAccess.rename_absolute(op.temp,op.path)==OK
				if not op.written:
					error="Could not install the revised pack."
					break
	for op in work:
		if FileAccess.file_exists(op.temp): DirAccess.remove_absolute(op.temp)
		if error.is_empty():
			if op.moved: DirAccess.remove_absolute(op.backup)
		else:
			if op.written: DirAccess.remove_absolute(op.path)
			if op.moved and DirAccess.rename_absolute(op.backup,op.path)!=OK:
				error="Restore failed. Original retained at "+op.backup
	if not error.is_empty(): return false
	after.deferred=false
	return true
