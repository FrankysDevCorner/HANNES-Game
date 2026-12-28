@tool
extends MultiMeshInstance3D
## A shared source mesh and CPU placements are the portable scene data.
## Recreate the renderer-specific buffer on entry, including standalone projects.
@export var source_mesh: ArrayMesh
@export var batch_bounds: AABB

func _ready() -> void:
	if source_mesh == null: return
	var placements: Array = get_meta("scatter_instances",[])
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = source_mesh
	batch.instance_count = placements.size()
	batch.custom_aabb = batch_bounds
	for i in placements.size():
		var item: Dictionary = placements[i]
		var fit := Transform3D(Basis(Vector3.UP,float(item.yaw)).scaled(Vector3.ONE*float(item.scale)),item.position)
		batch.set_instance_transform(i,fit)
	multimesh=batch
