extends Node
## Soft-locks: robots left behind when players change section, and rounds with nowhere
## to spawn. Neither may leave a round stuck at "1 robot left" forever.

const LEVEL := preload("res://scenes/levels/heap.tscn")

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
	level.get_node("CrucibleNav/Section").layout_seed = 106
	var rounds: RoundManager = level.get_node("RoundManager")
	rounds.first_break_time = 9999.0
	rounds.stranded_time = 2.0 # Faster than in play, same rule.
	rounds.stranded_check_interval = 0.5
	add_child(level)
	var player: Player = level.get_node("Player")
	player.health.max_health = 100000.0
	player.health.reset()
	await level.get_node("CrucibleNav").baked
	for i in 30:
		await get_tree().physics_frame

	# Round 1 starts with the player in the Heap; let a few robots spawn there.
	rounds._first_break_left = 0.0
	for i in 240:
		await get_tree().physics_frame
		if rounds._alive >= 3:
			break
	var heap_robots: Array[Robot] = []
	for robot: Robot in get_tree().get_nodes_in_group("robots"):
		if robot.global_position.y > -50.0:
			heap_robots.append(robot)
	check(heap_robots.size() >= 3, "robots spawn in the Heap on round 1 (%d)" % heap_robots.size())
	var total := rounds.remaining()

	# Drop into the Crucible: the Heap robots can't follow (separate navmesh, 200 m down).
	level.get_node("PitDrop").enabled = true
	player.global_position = Vector3(0, -19, 0)
	for i in 12:
		await get_tree().physics_frame
	check(player.global_position.y < -150.0, "the player is in the Crucible")
	var players: Array[Node3D] = [player]
	var still_there := heap_robots.filter(func(r: Robot) -> bool: return is_instance_valid(r))
	check(not still_there.is_empty() and rounds.is_stranded(still_there[0], players), "a robot left in the Heap counts as stranded")

	await get_tree().create_timer(4.0).timeout
	var left_behind := 0
	for robot: Robot in heap_robots:
		if is_instance_valid(robot) and not robot.is_queued_for_deletion():
			left_behind += 1
	check(left_behind == 0, "stranded Heap robots are taken away (%d left)" % left_behind)
	check(rounds.remaining() == total, "and they go back in the queue, not off the count (%d of %d)" % [rounds.remaining(), total])
	var in_crucible := 0
	for robot: Robot in get_tree().get_nodes_in_group("robots"):
		if robot.global_position.y < -150.0:
			in_crucible += 1
	check(in_crucible > 0, "they come back near the player, in the Crucible (%d)" % in_crucible)

	# Kill everything that turns up: the round has to end.
	var ended := false
	for i in 1800:
		for robot: Robot in get_tree().get_nodes_in_group("robots"):
			if not robot.health.dead:
				robot.take_damage(99999.0, robot.global_position, player)
		await get_tree().physics_frame
		ended = rounds.phase == RoundManager.Phase.BREAK and rounds.round_number == 1
		if ended:
			break
	check(ended, "the round still ends after the player changed section mid-round (left %d, alive %d, queued %d, held %s, no spawns %s)" % [rounds.remaining(), rounds._alive, rounds._to_spawn, rounds.is_held(), rounds.no_spawn_points])

	# A round with no live spawn point near the player waits, it doesn't break.
	for section: Section in get_tree().get_nodes_in_group("section"):
		section.spawns_enabled = false
	await get_tree().create_timer(0.7).timeout
	rounds.start_countdown(null)
	rounds.countdown_left = 0.0
	await get_tree().create_timer(2.5).timeout
	check(rounds.phase == RoundManager.Phase.ROUND and rounds.no_spawn_points, "with no live spawns the round waits and says so")
	check(rounds._alive == 0 and rounds.remaining() > 0, "nothing spawns from anywhere else")
	for section: Section in get_tree().get_nodes_in_group("section"):
		section.spawns_enabled = true
	await get_tree().create_timer(2.5).timeout
	check(rounds._alive > 0 and not rounds.no_spawn_points, "spawning resumes once there's somewhere to spawn")

	print("\n%d/%d checks passed" % [checks - fails, checks])
	get_tree().quit(1 if fails else 0)
