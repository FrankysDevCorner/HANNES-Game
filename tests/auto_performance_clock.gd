extends SceneTree
# Exercises the production wall-clock sampling loop, including interruption.
# Headless intervals verify timing mechanics, not real GPU performance.
func _initialize()->void: call_deferred("run")
func run()->void:
	var calibration=load("res://scripts/auto_performance.gd")
	var result:Dictionary=await calibration.measure(self,func(): return true)
	var interrupted:Dictionary=await calibration.measure(self,func(): return false)
	var count:=0
	if not result.is_empty() and result.samples>=12 and result.median>0 and result.p90>=result.median: count+=1
	if interrupted.is_empty():count+=1
	print("R40 CLOCK: ",count,"/2; headless interval sample ",result)
	quit(0 if count==2 else 1)
