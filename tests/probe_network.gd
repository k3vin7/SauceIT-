extends SceneTree

# Two worlds, two MultiplayerAPIs, one process, talking to each other over
# 127.0.0.1. Each world sits under its own SubViewport so it gets its own
# World3D: without that the two floors and four capsules would share a physics
# space and every raycast would hit the wrong world.
#
# This is the acceptance list for the session, in order:
#   * both peers end up with both players
#   * the grid stains land on exactly the same cells on both screens -- the
#     whole floor is compared by hash, not by eye
#   * mayo laid down by A trips B when B runs through it
#   * B going down is visible on A's screen: A's copy of B lies down too
#   * the fall states line up on both screens, every frame, through the
#     stumble, the fall, the slide and standing up
#   * only the server paints: a client's own strand marks nothing by itself
#   * a client cannot move faster than its keys allow, and cannot put a NaN
#     into a body the server owns
#   * both screens agree which way each player is facing and spraying, at an
#     angle picked so that "not replicated at all" would still look plausible
#   * spraying a player marks their body identically on both screens, and puts
#     sauce on the sprayed player's glasses and on nobody else's
#   * a client asking to wipe is decided by the server, plays out on both
#     screens at once, locks their firing while it runs, and clears the lenses
#     for everyone at the end

const PORT := 24777

var failures: Array[String] = []
var server_world
var client_world


func _initialize() -> void:
	# The opening sequence is not what this file is about, and it would change the
	# street under it: it places its own bodies and keeps the standing roster off
	# the map. Switched off here, before the world is built -- the world builds
	# itself in `_ready()`, so there is no later chance to ask for this.
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.physics_object_picking = false
	root.add_child(viewport)
	var world = load("res://main.tscn").instantiate()
	world.name = world_name
	viewport.add_child(world)
	world.set_process_unhandled_input(false)
	return world


## Waits for something to be true rather than for a count of frames, for the
## parts that are waiting on a packet.
func _until(condition: Callable, frames := 600) -> bool:
	for _f in frames:
		if condition.call():
			return true
		await physics_frame
	return false


## Both peers holding both players, and the client actually taking state.
func _settled(server_world, client_world, frames := 900) -> void:
	for _f in frames:
		if server_world.shooter_ids().size() == 2 \
				and client_world.shooter_ids().size() == 2 \
				and client_world._net.debug_state_packets > 0:
			return
		await physics_frame


func _wait(frames: int) -> void:
	for _f in frames:
		await physics_frame


## World position of a cell that is actually painted, nearest the middle of
## everything that is. The centroid itself can easily sit in a gap.
func _painted_cell_position(world) -> Vector3:
	var grid = world._floor.grid
	var total := Vector2.ZERO
	var count := 0
	for y in grid.height:
		for x in grid.width:
			if grid.thickness_of(y * grid.width + x) >= world._floor.slip_thickness:
				total += Vector2(float(x), float(y))
				count += 1
	if count == 0:
		return Vector3.ZERO
	var centroid := total / float(count)
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for y in grid.height:
		for x in grid.width:
			if grid.thickness_of(y * grid.width + x) < world._floor.slip_thickness:
				continue
			var distance := centroid.distance_squared_to(Vector2(float(x), float(y)))
			if distance < best_distance:
				best_distance = distance
				best = Vector2i(x, y)
	var local := Vector2(
		(float(best.x) + 0.5) * grid.cell_size - grid.extent.x * 0.5,
		(float(best.y) + 0.5) * grid.cell_size - grid.extent.y * 0.5)
	return world._floor.to_global(Vector3(local.x, 0.0, local.y))


func _run() -> void:
	server_world = _make_world("ServerView", "World")
	client_world = _make_world("ClientView", "World")
	await physics_frame

	# Each subtree gets its own MultiplayerAPI, so the two peers are as separate
	# as two processes. RPC paths are resolved against these roots, and both
	# worlds are laid out the same way, so "Net" means "Net" on both sides.
	var server_api := SceneMultiplayer.new()
	var client_api := SceneMultiplayer.new()
	set_multiplayer(server_api, ^"/root/ServerView/World")
	set_multiplayer(client_api, ^"/root/ClientView/World")

	_check(server_world._net.host(PORT, true), "the host could not open the port")
	_check(client_world._net.join("127.0.0.1", PORT), "the client could not start connecting")
	# Waits for the session rather than for a fixed 60 frames. The handshake,
	# the avatar spawns and the first state packet are all RPCs, delivered one
	# `multiplayer.poll()` per rendered frame -- and a heavy level runs several
	# physics steps per rendered frame, so a physics-frame count is really a
	# poll count divided by whatever the level costs. It held at 60 frames until
	# the street went in, and then failed about one run in ten.
	await _settled(server_world, client_world)

	var client_id: int = client_world._net.local_id()
	print("session: server=%s / client=%s, ids server%s client%s" % [
		server_world._net.status(), client_world._net.status(),
		str(server_world.shooter_ids()), str(client_world.shooter_ids())])
	_check(server_world.shooter_ids().size() == 2,
		"the host has %d players, expected 2" % server_world.shooter_ids().size())
	_check(client_world.shooter_ids().size() == 2,
		"the client has %d players, expected 2" % client_world.shooter_ids().size())
	_check(client_world.shooter_for(client_id) != null
			and client_world.shooter_for(client_id).is_local,
		"the client is not looking out of its own body")
	_check(client_world.shooter_for(1) != null,
		"the client never got a body for the host")
	# Joining replaces the body the client had been walking around in, and with
	# it the lenses and the texture the screen overlay samples. Bound to the old
	# one, the client's own screen never shows a thing however filthy they get.
	for world in [server_world, client_world]:
		var bound = world._visor_overlay.material.get_shader_parameter("mask_texture")
		_check(bound == world._local.player.visor.grid.texture,
			"the screen overlay is not showing the lenses this player is wearing")
	print("state packets the client has taken: %d" % client_world._net.debug_state_packets)
	_check(client_world._net.debug_state_packets > 0,
		"the client never received a state packet")
	if failures.size() > 0:
		_finish()
		return

	# --- a client's packets cannot ask for more than its keyboard could ---
	# The server simulates both bodies off these values, so an unclamped one is
	# a speed hack and a NaN takes the session down with it.
	var target = server_world.shooter_for(client_id).player
	var start_position: Vector3 = target.global_position
	var rejected_before: int = server_world._net.rejected_packets
	client_world.debug_set_input(Vector2.ZERO, false, false)
	# The client world is stopped for this section so that its own well-behaved
	# packet does not land on top of the hostile one and hide the result: what
	# the server acts on here is only what is sent below.
	client_world.set_physics_process(false)
	for _f in 40:
		await physics_frame
		client_world._net._submit_input.rpc_id(1,
			Vector2(NAN, INF), true, false, true, NAN, INF)
	await _wait(4)
	var after_nan: Vector3 = target.global_position
	print("hostile: %d NaN packets rejected, B at %.2v (started %.2v), speed %.2f m/s" % [
		server_world._net.rejected_packets - rejected_before, after_nan, start_position,
		target.velocity.length()])
	# Not all 40 arrive: the input channel is unreliable by design, and a late
	# one is dropped rather than delivered late. What matters is that every one
	# that did arrive was thrown away, which the two checks below measure.
	# How many arrive varies run to run; what matters is that enough did to be
	# worth concluding from, and that every one was thrown away -- which the two
	# checks below are what actually measure.
	_check(server_world._net.rejected_packets - rejected_before >= 20,
		"only %d of the 40 hostile packets reached the server, too few to conclude from"
			% (server_world._net.rejected_packets - rejected_before))
	_check(after_nan.is_finite() and target.velocity.is_finite(),
		"a NaN reached the body the server owns: position %v" % after_nan)
	_check(after_nan.distance_to(start_position) < 0.01,
		"the rejected packets still moved B %.2f m" % after_nan.distance_to(start_position))

	# A move vector a hundred times longer than a full stick deflection, held
	# long enough that any speed above the run speed would have shown up.
	var top_speed := 0.0
	for _f in 90:
		await physics_frame
		client_world._net._submit_input.rpc_id(1,
			Vector2(0.0, -100.0), true, false, false, 0.0, 0.0)
		# The peak over the run, not the speed at the end of it: B has a wall
		# ahead of them and stalls against it, which says nothing about whether
		# the clamp held.
		top_speed = maxf(top_speed, target.velocity.length())
	var run_speed: float = target.run_speed
	print("hostile: oversized move vector reached %.2f m/s, run speed is %.2f m/s" % [
		top_speed, run_speed])
	_check(top_speed <= run_speed + 0.01,
		"an oversized move vector drove B at %.2f m/s, past the %.2f m/s run speed" % [
			top_speed, run_speed])
	# And it did move: a check that passes because nothing happened proves
	# nothing about the clamp.
	_check(top_speed > run_speed - 0.5,
		"B only reached %.2f m/s, so the oversized packet never drove them at all" % top_speed)
	# Put B back where the rest of the checks expect to find them.
	client_world.set_physics_process(true)
	client_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(30)

	# --- A sprays the floor; both grids must agree cell for cell ---
	client_world.debug_set_input(Vector2.ZERO, false, false)
	# Swept a little while firing, so what lands is a stripe wide enough to run
	# through rather than a single blob.
	#
	# Laid down in four presses rather than one long one. A press now cuts at
	# its allowance and will not restart while the button is still down, so
	# holding the trigger across the whole sweep paints the first stretch and
	# nothing after it -- which is what a player gets too, and how this stopped
	# painting enough floor to run through. The tank is filled first so the
	# stripe does not depend on the tank economy, which `probe_sauce` owns.
	server_world.shooter_for(1).sauce = 1.0
	var sweep := 0
	# Eight presses rather than four: the floor trips someone on how *thick* the
	# mayo is now, and four passes of a sweep leave a stain rather than a hazard.
	for press in 8:
		server_world.debug_set_input(Vector2.ZERO, false, true)
		for _frame in 30:
			server_world.debug_set_aim(-9.0 + 18.0 * float(sweep) / 120.0, -34.0)
			sweep += 1
			await physics_frame
		# Letting go is what re-arms the trigger for the next press.
		server_world.debug_set_input(Vector2.ZERO, false, false)
		await _wait(12)
	await _wait(60)

	var server_hash: String = server_world.grid_md5()
	var client_hash: String = client_world.grid_md5()
	var server_cells: int = server_world._floor.grid.painted_cell_count()
	var client_cells: int = client_world._floor.grid.painted_cell_count()
	print("floor after A fires: server %d cells, client %d cells" % [server_cells, client_cells])
	print("  server grid %s" % server_hash)
	print("  client grid %s" % client_hash)
	_check(server_cells > 100, "A only painted %d cells, too few to test with" % server_cells)
	_check(server_hash == client_hash,
		"the two screens disagree about the grid (%d vs %d cells)" % [server_cells, client_cells])

	# --- both screens agree which way a player is aiming and spraying ---
	# Yaw is the one that can go wrong quietly: the body's rotation travels in
	# the state packet, but _update_aim rewrites the body from the aim every
	# frame, so a yaw that lands on the body alone is overwritten and the remote
	# player sprays down whatever yaw this peer happened to have for them.
	for aim in [[47.0, -20.0], [-133.0, 12.0], [95.0, 0.0]]:
		server_world.debug_set_aim(aim[0], aim[1])
		# Waited for, not counted out: the aim reaches the other screen in a
		# state packet, which lands one poll per rendered frame. Six turns of a
		# loop yielding on physics frames is six polls only while the two run in
		# step, and they do not on a level this size.
		#
		# The wait is on the **numbers the packet carries** -- the yaw and the
		# pitch -- and the checks below are on what each peer built out of them:
		# the body's facing and the direction the strand leaves along. Waiting on
		# those directly would be waiting for the answer and then asserting it.
		# Both numbers, too: waiting on the yaw alone let the pitch still be a
		# packet behind, and a spray twenty degrees out is what that looks like.
		await _until(func() -> bool: return (
			absf(wrapf(server_world.shooter_for(1).aim_yaw
				- client_world.shooter_for(1).aim_yaw, -PI, PI)) < 0.001
			and absf(server_world.shooter_for(1).aim_pitch
				- client_world.shooter_for(1).aim_pitch) < 0.001))
		# And one more tick, so both have run the aim through their own frame.
		await physics_frame
		var here = server_world.shooter_for(1)
		var there = client_world.shooter_for(1)
		var facing_gap := rad_to_deg(absf(wrapf(
			here.player.rotation.y - there.player.rotation.y, -PI, PI)))
		var spray_gap := rad_to_deg(here.attack_direction.angle_to(there.attack_direction))
		print("A aims yaw %.0f pitch %.0f: body differs by %.2f deg, spray by %.2f deg" % [
			aim[0], aim[1], facing_gap, spray_gap])
		_check(facing_gap < 1.0,
			"the two screens have A facing %.1f deg apart at yaw %.0f" % [facing_gap, aim[0]])
		_check(spray_gap < 1.0,
			"the two screens have A spraying %.1f deg apart at yaw %.0f" % [spray_gap, aim[0]])
	# The same check the other way round. The two directions read a player's aim
	# from different messages -- the host takes a client's off the input packet,
	# a client takes the host's off the state packet -- so one of them being
	# right says nothing about the other.
	for aim in [[47.0, -20.0], [-133.0, 12.0], [95.0, 0.0]]:
		client_world.debug_set_aim(aim[0], aim[1])
		await _wait(10)
		var mine = client_world.shooter_for(client_id)
		var theirs = server_world.shooter_for(client_id)
		var facing_gap := rad_to_deg(absf(wrapf(
			mine.player.rotation.y - theirs.player.rotation.y, -PI, PI)))
		var spray_gap := rad_to_deg(mine.attack_direction.angle_to(theirs.attack_direction))
		print("B aims yaw %.0f pitch %.0f: body differs by %.2f deg, spray by %.2f deg" % [
			aim[0], aim[1], facing_gap, spray_gap])
		_check(facing_gap < 1.0,
			"the two screens have B facing %.1f deg apart at yaw %.0f" % [facing_gap, aim[0]])
		_check(spray_gap < 1.0,
			"the two screens have B spraying %.1f deg apart at yaw %.0f" % [spray_gap, aim[0]])
	server_world.debug_set_aim(0.0, -34.0)
	client_world.debug_set_aim(0.0, 0.0)
	await _wait(10)

	# --- a client's own strand paints nothing: the server owns the grid ---
	var before_hash: String = client_world.grid_md5()
	client_world.debug_set_aim(0.0, -34.0)
	# Isolate the local simulation from the server response. On a fast loopback
	# connection the authoritative splat can make the round trip in fewer than
	# eight physics frames, which used to make this check blame a valid server
	# broadcast on the client. Keeping the handshake flag down only suppresses
	# outgoing input; the client still runs its strand and accepts state.
	var joined_before_test: bool = client_world._net._joined
	client_world._net._joined = false
	client_world.debug_set_input(Vector2.ZERO, false, true)
	# Held long enough for the client's own strand to reach the floor and land.
	await _wait(8)
	var client_only_hash: String = client_world.grid_md5()
	# Let the same held input reach the authority now, then wait for its splat to
	# return. This is a separate assertion from the local-authority check above.
	client_world._net._joined = joined_before_test
	await _wait(8)
	client_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(90)
	var settled_hash: String = client_world.grid_md5()
	print("client fires: unchanged mid-flight=%s, matches server afterwards=%s" % [
		str(client_only_hash == before_hash), str(settled_hash == server_world.grid_md5())])
	_check(client_only_hash == before_hash,
		"the client painted its own splat instead of waiting for the server")
	_check(settled_hash == server_world.grid_md5(),
		"the grids diverged once the client's own strand landed")

	# --- A sprays B, and B's body is marked the same on both screens ---
	var b_on_host = server_world.shooter_for(client_id).player
	var stand: float = server_world.spawn_position_for(0).y
	b_on_host.global_position = Vector3(0.0, stand, 0.05)
	server_world.shooter_for(1).player.global_position = Vector3(0.0, stand, 1.55)
	# B turns to face A. Sprayed in the back their glasses would stay clean,
	# which is right but tests nothing about them.
	client_world.debug_set_aim(180.0, 0.0)
	# The spatter thrown off an impact is turned off for this stretch, and it is
	# what the "A stayed clean" check below is about.
	#
	# These two are a metre and a half apart, which is point blank: the lumps
	# thrown off B's chest land back on A, mark A's body, and are projected onto
	# A's glasses from there. That is the impact spray working -- the ring of
	# spatter round a fight is the whole point of it, and it is real sauce that
	# really reached A, so it is allowed. It is simply not what this section is
	# testing. What it is testing is the *stream*: that spraying somebody else
	# does not put sauce on the shooter, and that a hit on B is applied to B and
	# not to whoever fired it. With the spatter off, any cell that turns up on A
	# can only have come from one of those two going wrong.
	#
	# The spatter is switched back on and measured on its own further down.
	server_world.impact_paints = false
	client_world.impact_paints = false
	await _wait(10)
	# Aim at the lens that the host draws on this model's head.
	var b_lens_host: Node3D = b_on_host.visor.get_node("LensMount/LensHinge/Lenses")
	server_world.debug_aim_at(b_lens_host.global_position)
	server_world.debug_set_input(Vector2.ZERO, false, true)
	await _wait(90)
	server_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(30)

	var b_visor_host = server_world.shooter_for(client_id).player.visor
	var b_visor_client = client_world.shooter_for(client_id).player.visor
	var a_visor_host = server_world.shooter_for(1).player.visor
	print("glasses: B %.0f%% blind on the host, %.0f%% on B's screen; A %.0f%%" % [
		b_visor_host.coverage() * 100.0, b_visor_client.coverage() * 100.0,
		a_visor_host.coverage() * 100.0])
	_check(b_visor_host.painted_cell_count() > 0,
		"B was sprayed in the face and their glasses stayed clean")
	_check(b_visor_host.cells_md5() == b_visor_client.cells_md5(),
		"the two screens disagree about B's glasses")
	_check(a_visor_host.painted_cell_count() == 0,
		"A's own stream put sauce on A's glasses for spraying someone else")
	# The same rule on the body, which is the half that catches a hit on B being
	# credited to the wrong player: B's splats are addressed by peer id, and one
	# addressed to A would land here.
	_check(server_world.shooter_for(1).player.contamination.painted_cell_count() == 0,
		"A's own stream marked A's body for spraying someone else")

	var host_body: String = server_world.body_md5(client_id)
	var client_body: String = client_world.body_md5(client_id)
	var host_body_cells: int = server_world.shooter_for(client_id).player.contamination.painted_cell_count()
	var client_body_cells: int = client_world.shooter_for(client_id).player.contamination.painted_cell_count()
	var host_body_coverage: float = server_world.shooter_for(client_id).player.contamination.coverage()
	print("B's body after A sprays them: %d cells on the host (%.1f%%), %d on B's screen" % [
		host_body_cells, host_body_coverage * 100.0, client_body_cells])
	# As a fraction of the body rather than a cell count: the grid is deliberately
	# coarse, and how many cells a splat covers is a property of that coarseness.
	_check(host_body_coverage > 0.005,
		"A sprayed B and only %.2f%% of B's body was marked" % (host_body_coverage * 100.0))
	_check(host_body == client_body,
		"the two screens disagree about B's body (%d vs %d cells)" % [
			host_body_cells, client_body_cells])

	# --- the spatter, switched back on and measured on its own ---
	# The reason the stretch above ran with it off. At a metre and a half the
	# lumps thrown off B come back onto A, and that is allowed: it is sauce that
	# genuinely reached A. What must still hold is that it reached A on every
	# screen the same way -- spray is marked by the host and broadcast down the
	# same splat batch as the stream, so a mask that differs between the peers
	# means the spatter is being decided locally.
	#
	# Checked rather than assumed, so the switch above cannot quietly become a
	# way of skipping the case: if the spatter stopped reaching A altogether,
	# turning it off would no longer be proving anything.
	server_world.impact_paints = true
	client_world.impact_paints = true
	var a_body_before: int = server_world.shooter_for(1).player.contamination.painted_cell_count()
	server_world.debug_aim_at(b_lens_host.global_position)
	server_world.debug_set_input(Vector2.ZERO, false, true)
	await _wait(90)
	server_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(60)
	var a_body_host: int = server_world.shooter_for(1).player.contamination.painted_cell_count()
	print("with the spatter on, A picked up %d cells of their own spray (was %d)" % [
		a_body_host, a_body_before])
	_check(a_body_host > a_body_before,
		"the spatter reached A with impact_paints off and on alike, so switching it off proves nothing")
	# Waited for rather than counted out: the splat batch is a reliable RPC
	# delivered one poll per rendered frame.
	await _until(func() -> bool:
		return client_world.body_md5(1) == server_world.body_md5(1))
	print("A's spattered body: host %s, B's screen %s" % [
		server_world.body_md5(1).substr(0, 8), client_world.body_md5(1).substr(0, 8)])
	_check(server_world.body_md5(1) == client_world.body_md5(1),
		"the two screens disagree about the spatter on A's body")
	await _until(func() -> bool:
		return client_world.body_md5(client_id) == server_world.body_md5(client_id))
	_check(server_world.body_md5(client_id) == client_world.body_md5(client_id),
		"the two screens disagree about B's body once the spatter is on")

	# --- B wipes, A watches it happen ---
	# The request goes from the client to the server, and everything after it is
	# the server's: whether it starts, how long it runs, and the clear at the end.
	var b_player_host = server_world.shooter_for(client_id).player
	var b_player_client = client_world.shooter_for(client_id).player
	# Sauce on B's face, where the glasses sit: the wiping hand takes this off
	# too (2026-12-13). The host marks it and B's screen is sent the same cells.
	var b_shooter_host = server_world.shooter_for(client_id)
	var b_top: Transform3D = b_shooter_host.face_anchor.global_transform * b_shooter_host.face_frame
	var b_forward: Vector3 = (b_top.basis * Vector3.FORWARD).normalized()
	server_world._record_splat(b_player_host, b_top.origin + Vector3.DOWN * b_shooter_host.face_width
		* b_shooter_host.player_visual.scale.x * 0.28, b_forward, server_world.shooter_for(1), false,
		ContaminationGrid.KIND_MAYO, -1.0, -b_forward)
	# A wipe only starts on dirty glasses (`begin_wipe`). If the spray above
	# missed them -- that is its own check, further up -- the same mark goes on
	# both copies of the glasses here, so the wipe itself is still tested.
	if b_player_host.visor.painted_cell_count() == 0:
		b_player_host.visor.paint_from_hit(Vector3(0.0, 0.25, -1.0))
		b_player_client.visor.paint_from_hit(Vector3(0.0, 0.25, -1.0))
	await _until(func() -> bool:
		return client_world.body_md5(client_id) == server_world.body_md5(client_id) \
			and b_player_host.visor.cells_md5() == b_player_client.visor.cells_md5())
	var b_body_before_wipe: int = b_player_host.contamination.painted_cell_count()
	client_world._request_wipe()
	# Waited for rather than counted out in frames. The request goes client ->
	# server and the answer comes back in a state packet, and packets arrive one
	# `multiplayer.poll()` per *rendered* frame -- so four turns of a loop that
	# yields on physics frames is four polls only while the two run in step, and
	# a heavier level puts several physics steps inside one rendered frame.
	await _until(func() -> bool: return (
		b_player_host.is_wiping() and b_player_client.is_wiping()))
	_check(b_player_host.is_wiping(), "B pressed R and the host never started a wipe")
	_check(b_player_client.is_wiping(), "the wipe is not running on B's own screen")
	var timer_gap := 0.0
	var earliest_gap := 0.0
	var lifted_on_a := 0.0
	var fired_while_wiping := false
	client_world.debug_set_input(Vector2.ZERO, false, true)
	var wipe_frames := 0
	while b_player_host.is_wiping() and wipe_frames < 200:
		await physics_frame
		wipe_frames += 1
		# The client's timer comes out of the state packet, so it trails the
		# host's by whatever the delivery took. What would be wrong is the two
		# running at different *rates* -- that is drift -- and what this
		# measures is lag, so only a client that is ahead, or one further behind
		# than a packet can account for, is a problem.
		# Positive when B's screen is *behind* the host, which is what a packet
		# in flight looks like: the timer counts down, so the peer that has not
		# had the latest one yet still holds the larger value.
		var trail: float = b_player_client.wipe_timer - b_player_host.wipe_timer
		timer_gap = maxf(timer_gap, trail)
		earliest_gap = minf(earliest_gap, trail)
		# What A sees of it: B's lenses tipped up on A's screen.
		lifted_on_a = maxf(lifted_on_a, absf(
			server_world.shooter_for(client_id).player.visor.wipe_lift()))
		if server_world.shooter_for(client_id).firing:
			fired_while_wiping = true
	client_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(10)
	print("wipe: %d frames, B's timer trailed the host's by at most %.3f s (ran ahead by at most %.3f), lenses lifted %.0f deg on A's screen" % [
		wipe_frames, timer_gap, maxf(-earliest_gap, 0.0), rad_to_deg(lifted_on_a)])
	print("  after: host %d cells on B's glasses, B's screen %d, fired while wiping=%s" % [
		b_visor_host.painted_cell_count(), b_visor_client.painted_cell_count(),
		str(fired_while_wiping)])
	# A quarter of a second of trailing is the network; more than that, or the
	# client running *ahead* of the host at all, is the two keeping their own
	# time instead of the host keeping it for both.
	_check(timer_gap < 0.25,
		"B's wipe timer trailed the host's by %.3f s: further behind than delivery explains"
			% timer_gap)
	_check(earliest_gap > -0.02,
		"B's wipe timer ran %.3f s ahead of the host's, so it is not the host's timer at all"
			% -earliest_gap)
	_check(lifted_on_a > deg_to_rad(20.0),
		"B's lenses only tipped %.0f deg on A's screen" % rad_to_deg(lifted_on_a))
	_check(not fired_while_wiping, "B kept firing while wiping their glasses")
	_check(b_visor_host.painted_cell_count() == 0, "the host still has B's lenses dirty")
	_check(b_visor_client.painted_cell_count() == 0, "B's own lenses were never cleared")
	# The hand that wipes the glasses wipes the face under them too (2026-12-13):
	# the host decides the cells and B's screen is sent the same ones.
	await _until(func() -> bool:
		return server_world.body_md5(client_id) == client_world.body_md5(client_id))
	var b_body_after_wipe: int = b_player_host.contamination.painted_cell_count()
	print("  B's body: %d cells before the wipe, %d after" % [b_body_before_wipe, b_body_after_wipe])
	_check(server_world.body_md5(client_id) == client_world.body_md5(client_id),
		"the two screens disagree about B's body after the wipe")
	_check(b_body_after_wipe < b_body_before_wipe,
		"wiping B's glasses left the sauce on B's face (%d cells before, %d after)" % [
			b_body_before_wipe, b_body_after_wipe])

	# --- both screens see the same unreliable bottle ---
	# The point of putting the level and the nozzle in the state packet. A catch
	# is a coin toss; tossed on each machine separately, B would see their own
	# stream break at moments A never saw, and the sauce that did or did not land
	# would differ. Here the host tosses it and both read the answer.
	var b_host = server_world.shooter_for(client_id)
	var b_client = client_world.shooter_for(client_id)
	server_world.shooter_for(1).player.global_position = Vector3(-9.0, stand, 9.0)
	b_host.player.global_position = Vector3(0.0, stand, 0.0)
	# Parked in the unreliable band, where the nozzle catches.
	var unreliable: float = (server_world.steady_level + server_world.spluttering_level) * 0.5
	var normal_catch_chance: float = server_world.catch_chance
	server_world.catch_chance = 1.0 # Exercise replication even on a run of good rolls.
	client_world.debug_set_aim(0.0, -12.0)
	var nozzle_frames := 0
	var nozzle_agreed := 0
	var level_worst := 0.0
	var caught_frames := 0
	var seen_modes := {}
	var host_recent_nozzle: Array[int] = []
	for _f in 150:
		# Held *at* the unreliable level, not above it: the bottle drains while
		# it streams, and topping it up to a floor left it in the steady band.
		b_host.sauce = unreliable
		client_world.debug_set_input(Vector2.ZERO, false, true)
		await physics_frame
		nozzle_frames += 1
		# Same rule as the fall state: the client has to be showing something
		# the host has just been in, not the identical frame's value. A nozzle
		# is sent, not derived, so it arrives a packet late by construction.
		host_recent_nozzle.push_back(b_host.nozzle)
		while host_recent_nozzle.size() > 6:
			host_recent_nozzle.remove_at(0)
		if host_recent_nozzle.has(b_client.nozzle):
			nozzle_agreed += 1
		if b_host.nozzle == server_world.Nozzle.CAUGHT:
			caught_frames += 1
		seen_modes[b_host.nozzle] = int(seen_modes.get(b_host.nozzle, 0)) + 1
		level_worst = maxf(level_worst, absf(b_host.sauce - b_client.sauce))
	client_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(10)
	server_world.catch_chance = normal_catch_chance
	print("unreliable bottle over %d frames: B's nozzle was one the host had just been in on %d, caught on %d, level differed by at most %.4f" % [
		nozzle_frames, nozzle_agreed, caught_frames, level_worst])
	print("  host nozzle modes: %s, B firing flag on host=%s" % [
		str(seen_modes), str(b_host.firing)])
	_check(caught_frames > 0,
		"the bottle never caught, so this case did not test what it is for")
	# A frame or two of lag is the network; disagreeing for long is two peers
	# each rolling their own dice.
	_check(nozzle_agreed > nozzle_frames - 12,
		"B's screen showed a nozzle the host had not just been in, on %d of %d frames" % [
			nozzle_frames - nozzle_agreed, nozzle_frames])
	_check(level_worst < 0.02,
		"the bottle level differed between the screens by %.4f" % level_worst)

	# --- B refills at a station, and both screens agree the bottle is full ---
	# The drain is derived everywhere from the firing flag, but a refill is an
	# event: if the broadcast is missing, B fires a full bottle on their own
	# screen and a near-empty one on the host's.
	var b_on_client = client_world.shooter_for(client_id)
	var b_on_server = server_world.shooter_for(client_id)
	b_on_client.sauce = 0.15
	b_on_server.sauce = 0.15
	# Out of reach first: a client saying "I pressed E" is not proof of where it
	# is standing, and the host tests that against its own copy of the body.
	b_on_server.player.global_position = Vector3(-8.0, stand, 8.0)
	client_world._net.request_refill(0)
	await _wait(20)
	print("refill from across the street: host %.2f, B's screen %.2f" % [
		b_on_server.sauce, b_on_client.sauce])
	_check(is_equal_approx(b_on_server.sauce, 0.15) and is_equal_approx(b_on_client.sauce, 0.15),
		"a client refilled without standing at a station")

	var station: Dictionary = server_world._refill_stations[0]
	b_on_server.player.global_position = station["position"] \
		+ station["facing"] * (server_world.refill_reach * 0.6)
	b_on_server.player.global_position.y = stand
	await _wait(4)
	client_world._net.request_refill(0)
	await _wait(20)
	print("refill at the station: host %.2f, B's screen %.2f" % [
		b_on_server.sauce, b_on_client.sauce])
	_check(is_equal_approx(b_on_server.sauce, 1.0),
		"the host did not fill B's bottle at a station: %.2f" % b_on_server.sauce)
	_check(is_equal_approx(b_on_client.sauce, 1.0),
		"B's own screen still shows %.2f after the host filled the bottle" % b_on_client.sauce)

	# --- B runs through A's mayo and goes down ---
	# The enemies go first. This is about whether two screens agree on a fall,
	# and an enemy that walks into B mid-slip changes the fall on the host
	# before the client has been told -- a real disagreement, about something
	# this case is not asking after.
	server_world.debug_clear_enemies()
	client_world.debug_clear_enemies()
	await _wait(4)

	var patch := _painted_cell_position(server_world)
	_check(server_world._floor.is_slippery_at(patch),
		"the patch the run is aimed at is not deep enough to trip anyone")
	var client_player = server_world.shooter_for(client_id).player
	# A is stood well out of the way first: two capsules overlapping would shove
	# B off the line before they reached the patch.
	server_world.shooter_for(1).player.global_position = Vector3(-5.0, stand, 5.0)
	# Dropped in behind the patch, facing it, and told to sprint at it -- from
	# somewhere the mayo has not reached. Starting *on* a painted cell is not a
	# run onto a patch at all: B trips on the frame it appears, and then keeps
	# tripping where it stands, because sprinting on mayo pins you there. Each
	# of those falls is a fresh run through the state machine, and the client is
	# a frame behind the host on every transition, which is what the fall-state
	# comparison below was reporting. The start used to be 1.1 m back and clear
	# by luck; how far back is clear depends on where the stripe happened to
	# land, so it is searched for rather than assumed.
	var run_up := 1.1
	while run_up < 9.0 and server_world._floor.is_slippery_at(patch + Vector3(0.0, 0.0, run_up)):
		run_up += 0.2
	client_player.global_position = patch + Vector3(0.0, stand, run_up)
	client_world.debug_set_aim(0.0, 0.0)
	client_world.debug_set_input(Vector2(0.0, -1.0), true, false)
	print("B starts at %.2v, %.1f m back from patch centre %.2v" % [
		client_player.global_position, run_up, patch])
	_check(not server_world._floor.is_slippery_at(client_player.global_position),
		"B starts standing in the deep mayo, so this is not a run onto a patch")

	var tripped_on_server := false
	var tripped_on_client := false
	var mismatches := 0
	var compared := 0
	var states_seen := {}
	var client_states_seen := {}
	# How far the client may trail the host, in physics frames.
	#
	# This is not a network budget -- both peers are in one process over
	# loopback. It is the delivery gap: state is sent once per *physics* frame
	# and applied once per *rendered* one, so the client can be behind by as
	# many physics steps as fit inside a rendered frame, and a heavier level
	# fits more. Eight was three until the floor got four times bigger.
	const LAG_FRAMES := 8
	var host_recent: Array[int] = []
	var worst_lag := 0
	var server_tilt_peak := 0.0
	var client_tilt_peak := 0.0
	for frame in 240:
		await physics_frame
		var server_copy = server_world.shooter_for(client_id).player
		if frame % 40 == 0:
			# Both columns are the same body seen from the two peers, so they
			# have to read the same.
			print("  frame %3d: B at %.2v on the host, %.2v on B's screen" % [
				frame, server_copy.global_position,
				client_world.shooter_for(client_id).player.global_position])
		var client_copy = client_world.shooter_for(client_id).player
		if client_copy == null:
			break
		if server_copy.is_incapacitated():
			tripped_on_server = true
			client_world.debug_set_input(Vector2.ZERO, false, false)
		if client_copy.is_incapacitated():
			tripped_on_client = true
		# The host's recent states are collected from the first frame of the run,
		# not from the first compared one. The comparison opens on the frame the
		# host trips, when the client has not been told yet and is still walking
		# -- with the history starting there too, that perfectly ordinary frame
		# of lag looked like the client inventing a state.
		host_recent.push_back(server_copy.state)
		while host_recent.size() > LAG_FRAMES + 1:
			host_recent.remove_at(0)
		if tripped_on_server:
			compared += 1
			states_seen[server_copy.state] = true
			client_states_seen[client_copy.state] = true
			# The client has to be following the host through the fall, not
			# matching it on the identical physics frame. State is sent once a
			# physics frame but delivered once a *rendered* frame, and a heavy
			# level runs several physics steps inside one of those -- so
			# demanding they read the same on the same frame is asserting zero
			# latency, which held on a bare floor and does not on this map.
			#
			# What it has to do instead is never show a state the host has not
			# just been in: lagging by a frame is the network, inventing or
			# skipping one is a bug.
			var found := host_recent.rfind(client_copy.state)
			if found < 0:
				mismatches += 1
			else:
				worst_lag = maxi(worst_lag, host_recent.size() - 1 - found)
			# The capsule A watches go over is A's own copy of B.
			server_tilt_peak = maxf(server_tilt_peak,
				absf(server_world.shooter_for(client_id).body_mesh.rotation.x))
			client_tilt_peak = maxf(client_tilt_peak,
				absf(client_world.shooter_for(client_id).body_mesh.rotation.x))
		if tripped_on_server and server_copy.state == MayoPlayer.State.NORMAL and compared > 30:
			break

	print("B on A's mayo: tripped on host=%s, on B's own screen=%s" % [
		str(tripped_on_server), str(tripped_on_client)])
	print("fall states compared for %d frames, %d the host was never in, worst lag %d frame(s) of %d allowed" % [
		compared, mismatches, worst_lag, LAG_FRAMES])
	print("  host went through %s, B's screen through %s" % [
		str(states_seen.keys()), str(client_states_seen.keys())])
	print("capsule pitch peak: host's copy of B %.1f deg, B's own %.1f deg" % [
		rad_to_deg(server_tilt_peak), rad_to_deg(client_tilt_peak)])
	_check(tripped_on_server, "B ran through A's mayo and the host never tripped them")
	_check(tripped_on_client, "B went down on the host but not on B's own screen")
	_check(compared > 40, "only %d frames of the fall were compared" % compared)
	# And the same states, in the same set: a client that lagged its way through
	# without ever entering the stumble would pass the check above by sitting on
	# whatever the host had a moment ago.
	for state in states_seen:
		_check(client_states_seen.has(state),
			"the host went through state %s and B's screen never did" % str(state))
	_check(mismatches == 0,
		"B's screen showed a fall state the host had not been in, on %d of %d frames" % [
			mismatches, compared])
	# Every beat has to show up, not just "not upright": stumble, fall, flat,
	# and standing up again.
	for state in [MayoPlayer.State.STUMBLE, MayoPlayer.State.FALLING,
			MayoPlayer.State.DOWN, MayoPlayer.State.STANDING_UP]:
		_check(states_seen.has(state), "the fall never passed through state %d" % state)
	_check(server_tilt_peak > deg_to_rad(80.0),
		"on A's screen B's capsule only pitched %.1f deg" % rad_to_deg(server_tilt_peak))
	_check(absf(server_tilt_peak - client_tilt_peak) < deg_to_rad(2.0),
		"the capsule lay down differently on the two screens (%.1f vs %.1f deg)" % [
			rad_to_deg(server_tilt_peak), rad_to_deg(client_tilt_peak)])

	# Each transient animation is retained until a snapshot arrives, then deduplicated.
	var motion_peer: int = server_world._local.peer_id
	var remote_motion = client_world._shooters[motion_peer].procedural_motion
	for kind in [1, 2, 3]:
		server_world._record_motion_event(motion_peer, kind, server_world._local.player.global_position + Vector3.FORWARD)
		var snapshot: PackedFloat64Array = server_world.player_motion_state()
		client_world.apply_player_motion_state(snapshot)
		var serial: int = server_world._motion_events[motion_peer].serial
		_check(client_world._motion_seen.get(motion_peer, 0) == serial, "motion event was not received")
		if kind == 1:
			_check(remote_motion.reach_left > 0.0, "remote pickup did not animate")
		elif kind == 2:
			_check(client_world._item_throw_time.get(motion_peer, 0.0) > 0.0, "remote throw did not animate")
		else:
			_check(remote_motion.eat_left > 0.0, "remote eating did not animate")
		remote_motion.reach_left = 0.0
		client_world.apply_player_motion_state(snapshot)
		_check(remote_motion.reach_left == 0.0, "duplicate packet restarted the reach")
	print("PLAYER_MOTION_REPLICATION_OK")

	# --- and the grid still matches after all of that ---
	print("final grid: server %s / client %s" % [server_world.grid_md5(), client_world.grid_md5()])
	_check(server_world.grid_md5() == client_world.grid_md5(),
		"the grids had drifted apart by the end of the session")
	_finish()


func _finish() -> void:
	if is_instance_valid(server_world):
		server_world._net.leave()
	if is_instance_valid(client_world):
		client_world._net.leave()
	if failures.is_empty():
		print("MAYO_NETWORK_OK")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)
