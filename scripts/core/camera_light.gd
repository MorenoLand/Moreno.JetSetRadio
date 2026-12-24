class_name CameraLight
extends RefCounted
# The light of the garage, which goes along with the camera (FUN_00462F40).
var camera: Camera3D
var way: Vector3:
	get:
		return camera.global_basis * Vector3(0.0, -0.4, -0.34).normalized()
