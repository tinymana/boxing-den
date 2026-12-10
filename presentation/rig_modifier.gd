class_name RigModifier
extends SkeletonModifier3D
## Runs after the animation has been applied to the skeleton each frame and
## lets the FighterRig adjust bones (lean, punch aim) on top of the clip.

var rig: Node


func _process_modification_with_delta(_delta: float) -> void:
	if rig != null:
		rig.call("after_animation")
