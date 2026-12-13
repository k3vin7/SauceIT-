extends SceneTree

# 사무실 연습장: 사람의 몸과 안경에 묻는 자국이 팀원 화면으로 가는가(성능 측정 아님).
# 연습장 월드 하나에 팀원의 몸을 세우고(`apply_embedded_peer`), 같이하기처럼 자국을 보내게 한 뒤
# (`sync_embedded_body_splats`) 보내는 것을 받아 둔다. 맞은 사람의 화면은 받은 것을 자기 몸(1번)에
# 칠하는 것으로 흉내 낸다(`OfficeLobby.accept_range_body_splats`가 하는 일).
#   * 소스 줄기로 팀원을 맞히면 그 몸의 자국이 그대로 간다(전부터 되던 것)
#   * 던진 토마토가 팀원을 맞히면 몸과 안경의 자국이 모두 가고, 던진 사람이 폭발에 휘말리면 그 몸의
#     자국도 간다(2026-12-14 전에는 던진 사람의 화면에만 남았다)
#   * 팀원이 일으킨 폭발은 여기서 칠하지 않는다: 그 팀원의 화면이 보내 준다
#   * 혼자일 때는 전처럼 이 화면이 칠한다

const MATE := 2

var failures: Array[String] = []
var forwarded := PackedInt32Array()
var world
var state: PackedFloat32Array


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


## 팀원의 상태를 계속 보내 주며 기다린다: 받는 쪽은 그 상태대로 몸을 세워 둔다.
func _frames(count: int) -> void:
	for _index in count:
		world.apply_embedded_peer(MATE, 1, state)
		await physics_frame


func _count(data: PackedInt32Array, target: int, kind: int) -> int:
	var total := 0
	for i in range(0, data.size(), 4):
		if data[i + 1] == target and (data[i] & 0xff) == kind:
			total += 1
	return total


## 맞은 사람의 화면: 받은 것 가운데 `target`의 것만 자기 몸과 안경에 칠한다.
func _replay_on_victim(target: int) -> Array:
	var me = world._local
	me.player.contamination.clear()
	me.player.visor.clear()
	var data := PackedInt32Array()
	for i in range(0, forwarded.size(), 4):
		if forwarded[i + 1] == target:
			data.append_array(PackedInt32Array([forwarded[i], 1, forwarded[i + 2], forwarded[i + 3]]))
	world.apply_splats(data)
	return [me.player.contamination.cells_md5(), me.player.contamination.painted_cell_count(),
		me.player.visor.cells_md5(), me.player.visor.painted_cell_count()]


func _clear_all(mate) -> void:
	for body in [mate.player, world._local.player]:
		body.contamination.clear()
		body.visor.clear()
	forwarded.clear()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	world = (load("res://office_range.tscn") as PackedScene).instantiate()
	viewport.add_child(world)
	for _index in 1500:
		if world.load_complete:
			break
		await process_frame
	_check(world.load_complete, "the office range world never finished loading")
	world.embedded_enter(PracticeRange.SPAWN, 0.0, 0.0)
	world.sync_embedded_body_splats = true
	world.embedded_body_splats.connect(func(data: PackedInt32Array): forwarded.append_array(data))
	for _index in 10:
		await physics_frame
	state = world.embedded_state()
	# 팀원은 내 앞 3 m에 나를 보고 선다. 같은 캐릭터라 몸의 칸 수가 같다: 받은 칸을 내 몸에 그대로 칠할 수 있다.
	var mate_at := PracticeRange.SPAWN + Vector3(0.0, MayoPlayer.CAPSULE_HEIGHT * 0.5, -3.0)
	state[0] = mate_at.x
	state[1] = mate_at.y
	state[2] = mate_at.z
	state[3] = PI
	for index in [4, 5, 6, 12, 20, 21, 22]:
		state[index] = 0.0
	state[17] = float(world._local.character_index)
	await _frames(20)
	world._local.player.global_position = PracticeRange.SPAWN + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * 0.5
	world._local.player.velocity = Vector3.ZERO
	await _frames(6)
	var id: int = world.EMBEDDED_PEER_BASE + MATE
	var mate = world._shooters.get(id)
	_check(mate != null, "no body for the teammate")
	if mate == null:
		_finish()
		return

	# 1. 소스 줄기(케찹)로 팀원의 가슴을 맞힌다.
	world.apply_refill(1, 2)
	_clear_all(mate)
	var chest: Vector3 = mate.player.global_position + Vector3.UP * 0.1
	for index in 120:
		world.apply_embedded_peer(MATE, 1, state)
		world.debug_aim_at(chest)
		world.debug_set_input(Vector2.ZERO, false, index < 50)
		await physics_frame
	world.debug_set_input(Vector2.ZERO, false, false)
	await _frames(30)
	var stream_body: String = mate.player.contamination.cells_md5()
	_check(mate.player.contamination.painted_cell_count() > 0, "the stream left nothing on the teammate")
	_check(_count(forwarded, id, world.SPLAT_BODY) > 0, "the stream's stain on the teammate was not sent")
	var stream_view := _replay_on_victim(id)
	_check(stream_view[0] == stream_body, "the teammate's own screen would show a different stream stain")
	print("stream: %d cells on the teammate, %d sent" % [mate.player.contamination.painted_cell_count(),
		_count(forwarded, id, world.SPLAT_BODY)])

	# Rotate the same hit around the capsule. A high side or rear hit must
	# reach the shirt on that side, without splashing the front lens.
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK]:
		_clear_all(mate)
		var body: BodyContamination = mate.player.contamination
		var normal: Vector3 = mate.player.global_basis * side
		var hit: Vector3 = mate.player.to_global(body.axis_offset + side * body.radius)
		world._record_splat(mate.player, hit, normal, world._local, true,
			ContaminationGrid.KIND_KETCHUP, -1.0, -normal)
		await _frames(3)
		var shirt := body.debug_to_grid(hit, normal)
		shirt.y = -body.height * 0.14
		_check(body.grid.is_painted(shirt), "missing shirt splash on %s" % side)
		_check(not body.grid.is_painted(shirt + Vector2(PI * body.radius, 0)), "stain crossed the body")
		_check(mate.player.visor.painted_cell_count() == 0, "side or rear hit painted the lens")
		_check(_count(forwarded, id, world.SPLAT_BODY) == 1, "expected one body stamp per hit")
		_check(_replay_on_victim(id)[0] == body.cells_md5(), "shirt differs on the victim for %s" % side)

	# 2. 토마토를 팀원의 가슴에 던진다. 폭발 반경(4.5 m) 안이라 던진 사람도 휘말린다.
	_clear_all(mate)
	var from: Vector3 = world._local.player.global_position + Vector3(0.3, 0.6, -0.6)
	var to: Vector3 = mate.player.global_position + Vector3.UP * 0.1
	world._thrown_tomatoes[999] = {"node": world._make_healing_tomato(from),
		"velocity": (to - from).normalized() * 20.0, "owner": 1, "age": 0.0}
	for _index in 90:
		world.apply_embedded_peer(MATE, 1, state)
		await physics_frame
		if world._thrown_tomatoes.is_empty():
			break
	await _frames(5)
	_check(world._thrown_tomatoes.is_empty(), "the thrown tomato never landed")
	var mate_body: String = mate.player.contamination.cells_md5()
	var mate_visor: String = mate.player.visor.cells_md5()
	var mate_cells: int = mate.player.contamination.painted_cell_count()
	var mate_lens: int = mate.player.visor.painted_cell_count()
	var own_body: String = world._local.player.contamination.cells_md5()
	var own_cells: int = world._local.player.contamination.painted_cell_count()
	_check(mate_cells > 0 and mate_lens > 0, "the tomato did not mark the teammate's body and glasses (%d, %d)"
		% [mate_cells, mate_lens])
	_check(_count(forwarded, id, world.SPLAT_BODY) > 0, "the tomato's stain on the teammate's body was not sent")
	_check(_count(forwarded, id, world.SPLAT_VISOR) > 0, "the tomato's sauce on the teammate's glasses was not sent")
	_check(own_cells > 0, "the thrower standing in the blast got no sauce")
	_check(_count(forwarded, 1, world.SPLAT_BODY) > 0, "the thrower's own stain from the blast was not sent")
	var victim_view := _replay_on_victim(id)
	_check(victim_view[0] == mate_body, "the teammate's own screen would show a different body stain")
	_check(victim_view[2] == mate_visor, "the teammate's own glasses would carry different sauce")
	var thrower_view := _replay_on_victim(1)
	_check(thrower_view[0] == own_body, "the other screens would show the thrower's stain differently")
	print("tomato: teammate %d body cells and %d on the glasses, thrower %d; sent %d body and %d glasses splats"
		% [mate_cells, mate_lens, own_cells, _count(forwarded, id, world.SPLAT_BODY) + _count(forwarded, 1, world.SPLAT_BODY),
		_count(forwarded, id, world.SPLAT_VISOR)])

	# 3. 팀원이 던진 토마토의 폭발: 그 팀원의 화면이 칠해 보내므로 여기서는 칠하지 않는다.
	_clear_all(mate)
	# 폭발이 그 자리에서 칠하고 보낼 것에 쌓는 것만 본다. 몇 프레임 뒤 날아와 앉는 조각은 따로다:
	# 토마토 조각은 어느 폭발이든 이 화면의 1번 몫으로 날아(`_blast_fragments`) 언제 어디 앉을지가
	# 무작위라, 프레임을 기다려 세면 이 검사가 그 조각까지 세어 오락가락한다.
	var near_me: Vector3 = world._local.player.global_position + Vector3(0.0, -0.8, -1.0)
	var queued_before: int = world._embedded_body_splats.size()
	world._explode_thrown_tomato(near_me, mate)
	_check(world._local.player.contamination.painted_cell_count() == 0 \
		and mate.player.contamination.painted_cell_count() == 0,
		"a teammate's blast was painted on this screen as well (%d, %d cells)" % [
			world._local.player.contamination.painted_cell_count(), mate.player.contamination.painted_cell_count()])
	_check(world._embedded_body_splats.size() == queued_before,
		"a teammate's blast was queued to be sent back out from this screen")
	await _frames(3)

	# 4. 혼자일 때(보낼 곳이 없다)는 전처럼 이 화면이 칠한다.
	world.sync_embedded_body_splats = false
	_clear_all(mate)
	near_me = world._local.player.global_position + Vector3(0.0, -0.8, -1.0)
	world._explode_thrown_tomato(near_me, world._local)
	await _frames(3)
	_check(world._local.player.contamination.painted_cell_count() > 0, "alone, the blast no longer marks the thrower")
	_check(forwarded.is_empty(), "alone, stains were sent somewhere")
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("OFFICE_PLAYER_STAINS_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
