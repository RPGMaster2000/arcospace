extends "res://tests/command_camera_test.gd"


func run() -> void:
	await run_cases(["interruptions"])
