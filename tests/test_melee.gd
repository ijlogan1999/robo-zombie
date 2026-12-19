extends Node
## Melee: always there, so running out of ammo with no scrap is never a dead end.

const LEVEL := preload("res://scenes/levels/heap.tscn")
const SCRAPPER := preload("res://scenes/enemies/scrapper.tscn")

var fails := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + what)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var level: Node3D = LEVEL.instantiate()
	level.get_node("NavigationRegion3D/Section").layout_seed = 5
	var rounds: RoundManager = level.get_node("RoundManager")
	rounds.first_break_time = 9999.0
	add_child(level)
	var player: Player = level.get_node("Player")
	var holder := player.weapon_holder
	holder.require_mouse_capture = false
	await level.get_node("NavigationRegion3D").baked
	for i in 10:
		await get_tree().physics_frame

	# A robot right in front of the player.
	var robot: Robot = SCRAPPER.instantiate()
	robot.configure(140.0, 0.0) # A tougher robot, so it survives the first swing.
	var forward: Vector3 = -(player.get_node("Head/Camera3D") as Camera3D).global_transform.basis.z
	forward.y = 0.0
	robot.position = player.global_position + forward.normalized() * 1.8
	level.add_child(robot)
	for i in 3:
		await get_tree().physics_frame
	var before := robot.health.health
	var start := robot.global_position
	check(holder.melee() == 1, "melee hits the robot in front")
	check(robot.health.health < before, "and hurts it (%.0f -> %.0f)" % [before, robot.health.health])
	for i in 10:
		await get_tree().physics_frame
	var pushed := Vector2(robot.global_position.x - start.x, robot.global_position.z - start.z).length()
	check(pushed > 0.5, "and knocks it back (%.1f m)" % pushed)
	check(holder.melee() == 0, "there's a short cooldown between swings")
	await get_tree().create_timer(holder.melee_cooldown + 0.05).timeout
	robot.global_position = start # It walks back in (speed 0 here).
	for i in 3:
		await get_tree().physics_frame
	holder.melee()
	await get_tree().physics_frame
	check(robot.health.dead, "two swings destroy it (health %.0f, at %.1f m)" % [robot.health.health, robot.global_position.distance_to(player.global_position)])

	# Early rounds: one swing, like the knife in CoD Zombies. Later it keeps pace.
	check(holder.melee_damage_now() >= rounds.robot_health_for_round(1), "one swing destroys a round-1 robot")
	rounds.round_number = 20
	check(holder.melee_damage_now() >= rounds.robot_health_for_round(20) * 0.5, "melee damage scales with the round (%.0f at round 20)" % holder.melee_damage_now())
	rounds.round_number = 0

	# Bone dry: the trigger bashes.
	holder.magazine = 0
	holder.reserve = 0
	holder.ammo_changed.emit(0, 0)
	check(not holder.has_any_ammo(), "an empty gun has no ammo")
	check((player.get_node("HUD/Ammo") as Label).text.contains("Melee"), "the HUD says how to melee when you're dry")

	print("\n%d/%d checks passed" % [checks - fails, checks])
	get_tree().quit(1 if fails else 0)
