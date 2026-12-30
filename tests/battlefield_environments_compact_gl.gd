extends "res://tests/battlefield_environments_test.gd"


func run() -> void:
	await run_cases([Vector2i(960,540)], false)
