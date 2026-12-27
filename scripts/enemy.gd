class_name MayoEnemy
extends CharacterBody3D

## The thing that walks at you.
##
## Gameplay still uses the original capsule skeleton: health, hits, chase,
## contact reach, sauce-grid coordinates and network state therefore have not
## changed. The capsules' welded render mesh is kept hidden as the stable mask
## target, while the visible body is the animated hamburger-monster GLB.
##
## Everything that decides anything runs on the authority only. A client's
## enemies are placed by the packets the server sends, the same way its players
## are, so the enemy that is about to hit you is in the same place on every
## screen.

const FryStalkerVisualScript := preload("res://scripts/fry_stalker_visual.gd")
const TomatoVisualsScript := preload("res://scripts/tomato_visuals.gd")
const ScarecrowVisualScript := preload("res://scripts/scarecrow_visual.gd")
const EnemyInk := preload("res://scripts/enemy_ink.gd")
const TomatinaEnemyRig := preload("res://scripts/tomatina_enemy_rig.gd")
const CastMotion := preload("res://scripts/cast_motion.gd")
const HAMBURGER_MONSTER := preload(
	"res://assets/enemies/hamburger_monster/hamburger_monster.glb")
## The authored crawler, measured off its meshes at scale 1: fingertip to
## fingertip, ground to crown, front to back. It is a wide, low thing -- nearly
## four times as wide as it is tall -- and every figure below is derived from
## these three so a re-export only has to update this line.
const MODEL_SOURCE_SIZE := Vector3(5.0, 1.35, 2.27)
## How wide the burger stands on the street, which is the one knob. 4.1 m is
## the footprint the festival street was built around: it walks under a 4.54 m
## stall canopy, wedges in the tutorial's escape gap, and a toast pair stands
## beside it inside five metres. Grown to 10 m for a while, and nothing on the
## street fitted it; and for a while the body was declared 10 m *tall* over a
## mesh a quarter of that, so three quarters of it was air that sauce flew
## through. The body is now exactly the mesh.
const BURGER_WIDTH := 4.1
const MODEL_SCALE_FACTOR := BURGER_WIDTH / MODEL_SOURCE_SIZE.x
const MODEL_TARGET_SIZE := MODEL_SOURCE_SIZE * MODEL_SCALE_FACTOR
const MODEL_SCALE := Vector3.ONE * MODEL_SCALE_FACTOR
## The burger stack itself, hands not counted: half its depth, since the stack
## is round and the depth is all stack. The unwrap turns about this, and the
## hands are what `contact_reach` adds beyond it.
const MODEL_BODY_RADIUS := MODEL_SOURCE_SIZE.z * 0.5 * MODEL_SCALE_FACTOR
## Nominal only: the death measures the real thickness off the mesh, see
## `_measure_rest_thickness`. Kept for the body before it has a visual.
const MODEL_REST_RADIUS := MODEL_BODY_RADIUS
## Attack_GroundSlam reaches the ground on frame 16 at 24 fps.
const MODEL_ATTACK_IMPACT_SECONDS := 15.0 / 24.0
const FRY_STALKER_SOURCE_HEIGHT := 4.2
const FRY_STALKER_PLAYER_HEIGHT_MULTIPLE := 2.5

@export_group("Health")
@export_range(10.0, 2000.0, 1.0) var max_health := 240.0
## What `max_health` is for one player. `max_health` itself is rewritten as
## people join and leave, so the figure the scaling multiplies has to be kept
## somewhere it is not: scaling off `max_health` would compound, and a party
## that gained and lost a player would leave a heavy permanently tougher.
var solo_health := 240.0
## Per strand point that lands on it. The nozzle emits `extend_speed /
## point_spacing` points a second -- about 187 at the reference values -- so a
## per-hit figure this small is still roughly 75 damage a second of accurate,
## sustained fire, and about three and a half seconds to put one down. Anything
## per-hit that reads like a normal damage number melts it instantly.
@export_range(0.01, 20.0, 0.01) var sauce_damage_per_hit := 0.4

@export_group("Movement")
## A fraction of the player's walking speed. Set from `MayoPlayer.walk_speed`
## when the world builds one, so it stays that fraction of whatever that becomes.
@export_range(0.1, 20.0, 0.1, "suffix:m/s") var move_speed := 3.64
@export_range(1.0, 60.0, 0.5, "suffix:m/s²") var fall_gravity := 20.0
## How fast it swings round to face where you have moved to. It is not a turret:
## running past one should leave it briefly pointed at where you were.
@export_range(0.5, 20.0, 0.1, "suffix:rad/s") var turn_speed := 2.4
## How often the route is worked out again. Every frame is waste -- a route is
## still good while the player is in the same part of the street -- and never is
## a chase that follows you to where you used to be.
@export_range(0.05, 3.0, 0.05, "suffix:s") var repath_interval := 0.5
## How close to a waypoint counts as having reached it, **as a fraction of a
## lattice cell** rather than in metres.
##
## Metres was wrong, and wrong in a way that only showed when the map changed
## size. 1.6 m was about seven tenths of a cell when a cell was 2.3 m; the
## street was then widened and a cell became 4.6 m, leaving the same 1.6 m at
## barely a third of one. A body could then stand between two waypoints,
## be "not yet at" either, and be handed back a waypoint it had already walked
## past every time the route was redrawn -- so it orbited, at full walking
## speed, never getting closer. Tying it to the cell is what stops the next
## change of scale doing it again.
@export_range(0.2, 2.0, 0.05, "suffix:cells") var waypoint_reached_cells := 0.7

@export_group("What it notices")
## How close a player has to get before it starts coming for them.
##
## Without this every body on the map walks at you from the moment the world
## loads: `_nearest` has no notion of distance beyond picking the closest, so a
## monster three streets away sets off just the same as one in the next doorway.
@export_range(1.0, 200.0, 0.5, "suffix:m") var sight_range := 26.0
## And how far away they have to get before it gives up and settles again.
##
## **Deliberately larger than `sight_range`.** With one distance for both, a
## player standing on the line makes the body start and stop several times a
## second; the gap between the two is what stops that, and it doubles as the
## chase having some commitment to it.
@export_range(1.0, 300.0, 0.5, "suffix:m") var give_up_range := 44.0
## Whether being hit wakes it regardless of range. A body being hosed from
## outside its own sight is being told where you are.
@export var sauce_alerts := true
## Draws the two ranges on the ground as rings, the way a tutorial draws a
## tower's reach. **A development aid** -- it is off in a built game unless
## something turns it on, and `MayoPrototype` does so from one place.
@export var show_sight_rings := false:
	set(value):
		show_sight_rings = value
		_refresh_sight_rings()
		_update_enemy_frame_processing()
@export var sight_ring_color := Color(0.95, 0.15, 0.15, 0.85)
@export var give_up_ring_color := Color(0.95, 0.45, 0.15, 0.35)

@export_group("Its charge")
## How hard a contact hit throws the player, flat and upward. **Zero on the
## bruiser**, which slams with both hands rather than charging; the rusher runs
## into you and the shove is the point of it.
@export_range(0.0, 30.0, 0.1, "suffix:m/s") var impact_push_speed := 0.0
@export_range(0.0, 15.0, 0.1, "suffix:m/s") var impact_lift_speed := 0.0

@export_group("Its attack")
## Weak on purpose. At one hit every `contact_interval` this is about 7 damage a
## second, so a player who walks into one and stays there has a good while to
## notice and get out.
@export_range(0.0, 100.0, 0.5) var contact_damage := 6.0
@export_range(0.1, 5.0, 0.05, "suffix:s") var contact_interval := 0.8
## Beyond the two body radii. The crawler's authored hands already extend the
## attack, so its build leaves this at zero.
@export_range(0.0, 3.0, 0.05, "suffix:m") var contact_reach := 0.5
## A Fry Stalker leaves its front claws buried after a slam. During this
## window it cannot chase or be pushed, giving the player a deliberate opening.
@export_range(0.0, 4.0, 0.05, "suffix:s") var attack_lock_seconds := 0.0
## Time from the start of an attack to its visible contact frame.
@export_range(0.0, 2.0, 0.01, "suffix:s") var attack_impact_delay_seconds := 0.0

## The two kinds a body can be. Minions die to a squirt and never stagger;
## heavies soak a party's worth of sauce and flinch on the way down.
enum Grade { MINION, HEAVY }

## Which of the two bodies this is. The bruiser is the hamburger: slow, heavy,
## and built by `build`. The rusher is the moldy toast: small, quick, low on
## health, and built by `build_moldy_toast_rusher`. They share everything else
## -- the chase, the contamination, the topple and the state packet -- because
## the difference between them is proportions and numbers, not behaviour.
enum EnemyKind {
	BRUISER, MOLDY_TOAST_RUSHER, FRY_STALKER,
	## Stage 2, La Tomatina. Primitive bodies -- see `TomatoVisuals` -- that
	## share the chase, the stain, the topple and the packet with the three
	## above, and add one trick each in `_advance_special`.
	TOMATO_GRUNT, TOMATO_BRUTE, BOWLING_TOMATO, TOMATO_BALL, KETCHUP_SPITTER,
	CAPRESE_CRAWLER, PRESS_KING,
}

@export_group("Its kind")
## What this one counts as. It changes nothing on its own -- what reads it is
## the flinch list below and the world's health scaling -- but it is the one
## place that says which of the two a body is, so neither has to guess from a
## health figure.
@export var grade: Grade = Grade.HEAVY
## Set by whichever builder ran. Read where the two genuinely differ: which
## clip to play, and whether a contact hit shoves the player.
var kind := EnemyKind.BRUISER
## The contamination fractions that make it flinch as they are crossed. **A
## minion's is empty**: small things do not stagger, they just die. A heavy's
## default is a quarter, a half and three quarters.
##
## Crossing two in one frame is still one flinch: what the player did was land
## one burst, and staggering twice for it reads as a stutter.
@export var flinch_thresholds: Array[float] = [0.25, 0.5, 0.75]

@export_group("Going down")
## Long enough to read as toppling rather than as being deleted.
@export_range(0.1, 4.0, 0.05, "suffix:s") var fall_duration := 0.9
## How far back it rocks when it bounces off the ground, as a share of the full
## topple. Zero lands it dead flat with no bounce at all.
@export_range(0.0, 0.5, 0.005) var fall_bounce := 0.06
## And how long that bounce takes to play out, once the body is down.
@export_range(0.0, 2.0, 0.01, "suffix:s") var fall_bounce_seconds := 0.22
## Where the lowest part of the body ends up once it has settled: this far above
## whatever it came to rest on.
@export_range(0.0, 0.2, 0.001, "suffix:m") var ground_clearance := 0.02

@export_group("Being hosed")
## How hard a stream landing on it shoves it back, in metres a second.
##
## **This is the continuous answer to a continuous weapon.** A flinch is an
## event, and a stream has no events -- 187 points land a second and no single
## one of them means anything. Being pushed while the sauce is on you, and
## walking again the moment it comes off, is force the player can read at any
## instant rather than at three arbitrary percentages.
## Above `move_speed` on purpose, so a body being hosed actually goes backwards
## instead of leaning in. Below it the shove is invisible exactly when it is
## wanted -- at full health, on the first engagement -- because the walk simply
## out-runs it.
##
## What keeps it from making a player unkiteable is the **bottle**, not the
## reach: a burst runs about a second and then the nozzle is shut for
## `spent_burst_cooldown`, and the body closes through every one of those gaps.
## The push and the gap are the rhythm of the fight. Worth re-checking whenever
## `stream_range` moves -- it was doubled once already, and a longer reach means
## more of the push happens before the body is out of it.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var shove_speed := 4.8
## Whether the shove is shared out between however many players are hosing it.
##
## **On for a heavy, off for a minion.** A heavy hosed by one player is barely
## slowed and walks through it; hosed by the whole party it is held off. That is
## the co-op the fight has -- there are no roles here, everyone carries the same
## bottle, so what a team does that one player cannot is *arrive together*.
## A minion dies to one squirt and never needed the rule.
@export var shove_needs_party := true
## How quickly the shove dies once the stream comes off. Short: the tell is that
## it starts walking again, and a long tail blurs the moment it does.
@export_range(0.02, 2.0, 0.01, "suffix:s") var shove_decay_seconds := 0.16
## How much of its walk it loses at full contamination. At 0.6 a nearly ruined
## body moves at 40% of its speed -- so the fight visibly winds down rather than
## ending at a threshold.
@export_range(0.0, 1.0, 0.05) var soiled_slowdown := 0.55
## And what mustard does to it, as a fraction of the pace it would have had.
##
## Multiplied into the pace rather than added to `soiled_slowdown`, which is a
## share of how beaten the body is: a fresh monster has no soiling for mustard to
## add to, so adding would have made the sauce do nothing to the one body the
## player most wants slowed. The same two numbers a player gets, so a monster
## wading through a puddle is slowed by what slowed them.
@export_range(0.05, 1.0, 0.01) var mustard_slow_scale := 0.28
@export_range(0.0, 10.0, 0.1, "suffix:s") var mustard_slow_seconds := 3.2

@export_group("Ketchup")
## How long this body has to be under a ketchup stream to take on one more stack.
##
## **A quarter second, because a full bottle's longest squirt is one second.** One
## press is therefore worth four stacks at the very most, and three in practice --
## the stream takes a moment to reach anything, and that moment is a stack. Against
## the six it takes to go off, that means no single press ever sets a body off.
##
## It does not mean one player cannot. Holding the trigger starts the next squirt
## by itself once the pause is up, so a solo player reaches six in about two and a
## half seconds and two presses, on a tank still five-sixths full -- measured. That
## is the intent: several shots rather than one, and a second player hosing the
## same body halves the wait rather than being required for it.
@export_range(0.05, 2.0, 0.01, "suffix:s") var ketchup_stack_seconds := 0.25
## Stacks that make it go off.
@export_range(2, 12, 1) var ketchup_burst_stacks := 6

## How much ketchup is on this body, and when the last stack landed. Stacks do not
## drain: a body that has been half-sauced stays half-sauced, so walking away and
## coming back with a full bottle is a plan rather than a reset.
var ketchup_stacks := 0
var _ketchup_at := -1000.0

@export_group("Flinching")
## How far it rocks back when a threshold is crossed.
@export_range(0.0, 45.0, 0.5, "suffix:°") var flinch_degrees := 12.0
## And how long the whole rock-back-and-recover takes.
@export_range(0.05, 1.0, 0.01, "suffix:s") var flinch_seconds := 0.18

signal defeated
signal simulation_wake_requested

var _simulation_dormant := false

## A practice target (the firing range's scarecrow): it takes every hit and
## shows it, but its health stops at one, so nothing ever puts it down.
var undying := false

var health := 240.0:
	set(value):
		if undying and value < 1.0:
			value = 1.0
		var was_alive := health > 0.0
		health = value
		if was_alive and health <= 0.0:
			# 쌓이던 케첩 덩어리도 함께 없앤다. 죽은 몸은 더 쌓이지도 터지지도 않는다.
			clear_ketchup()
			_request_simulation_wake()
			defeated.emit()
var attack_permission := Callable()
var contact_permission := Callable()
var roster_index := -1
var last_blast_flash := -1
## Clients simulate no enemies at all, exactly as they simulate no bodies.
var authority := true:
	set(value):
		authority = value
		if not authority and is_inside_tree() and kind == EnemyKind.TOMATO_GRUNT:
			# New guests can receive their first pose before the next frame.
			set_process(true)
		else:
			_update_enemy_frame_processing()
var contamination: BodyContamination
## Half the silhouette's width: the arms reach this far out, so it is also the
## capsule that the unwrap wraps around.
var radius := 1.15
var height := MODEL_TARGET_SIZE.y
## Where it is looking, kept separately from `rotation.y` because a body part
## way through falling over is turned about two axes and the yaw can no longer
## be read back off the node.
var facing_yaw := 0.0
## 0 standing, TAU/4 flat on its back.
var fall_angle := 0.0

## Set by the world once the street exists. Without it the enemy walks the
## straight line, which is what it did before there was any routing at all.
var nav: StreetNav

## Something that is not a player and that this body would rather go for.
##
## Set while the tutorial is leading it somewhere, and cleared when it is there. A
## baited body walks, routes, turns and animates through exactly the same code it
## always did -- the only two differences are what it is walking *at* and that it
## cannot land a contact hit on a player while it is doing so.
## It is emphatically not a pause: an enemy that simply stopped would read as the
## AI switching off, which is the thing this is meant to avoid.
var bait: Node3D = null:
	set(value):
		bait = value
		if is_instance_valid(bait):
			_request_simulation_wake()
## Tutorial heavy pinned between the wrecks. The tutorial snapshot replicates
## this latch; the ordinary enemy packet continues to carry its struggling pose.
var tutorial_trapped := false:
	set(value):
		tutorial_trapped = value
		if value:
			_request_simulation_wake()
var _trap_position := Vector3.ZERO
var _trap_clock := 0.0

func set_tutorial_trapped(value: bool, at: Vector3) -> void:
	tutorial_trapped = value
	_trap_position = at


## Counts down while a mustard hit is still dragging this body.
var mustard_slow := 0.0
## True while it is standing in mustard thick enough to drag. Set from outside,
## by whoever is already asking the floor about this body.
var in_mustard := false
var _contact_cooldown := 0.0
var _route := PackedVector3Array()
var _route_step := 0
var _repath_timer := 0.0
var _route_goal := Vector3.ZERO
var _body_mesh: MeshInstance3D
## How far the monster has walked, in metres. The fry carton's steps come off this
## rather than off a clock, so its legs keep pace with the ground instead of
## sliding along it -- which is most of what paddling looks like.
var _ground_covered := 0.0
var _gait_phase := 0.0
var _visual_root: Node3D
## The visual's transform as its builder left it -- the hamburger's scale and
## offset, the toast's turn -- so a flinch can tilt the visual and put it back
## exactly. Taken the first time a tilt is asked for, see `_set_visual_pitch`.
var _visual_rest := Transform3D.IDENTITY
var _visual_rest_known := false
var _visual_pitch := 0.0
var _animation_player: AnimationPlayer
var _idle_animation := &""
var _walk_animation := &""
var _attack_animation := &""
var _attack_animation_active := false
var _attack_target: MayoPlayer
var _attack_impact_left := 0.0
var _fry_visual: Node
var _rolling_fruit: RollingFruit
var _produce_player: AnimationPlayer
const RollingFruit := preload("res://scripts/tomatina_rolling_fruit.gd")
var _tomatina_rig: TomatinaEnemyRig
var _tomatina_contact_left := 0.0
var _contact_prep := 0.
var _fuse_progress := -1.0
var crawl_trail_distance := 0.0
var _remote_brute_charging := false
var _attack_lock_left := 0.0
## How far through the flinch it is, in seconds, counting down. The flinch is
## driven **through `fall_angle`** rather than through a field of its own, so it
## needs nothing added to the state packet: the angle already travels.
## Where the stream is currently pushing it, in metres a second, decaying.
var _skid_left := 0.0
var _skid_duration := 0.0
var _skid_velocity := Vector3.ZERO
var _skid_grace := 0.0

func skid(momentum: Vector3, duration: float) -> void:
	if not authority or not is_alive() or undying or tutorial_trapped or _skid_grace > 0.0 or grade != Grade.MINION:
		return
	_skid_velocity = Vector3(momentum.x, 0, momentum.z).limit_length(11.0)
	_skid_left = duration
	_skid_duration = duration
	_attack_target = null
	_skid_grace = duration + 1.4
	_attack_lock_left = maxf(_attack_lock_left, duration)
	_contact_cooldown = maxf(_contact_cooldown, duration)
	_request_simulation_wake()


var _shove := Vector3.ZERO
## Where a blast is throwing it, and how fast that runs down. See `take_blast`.
const BLAST_PUSH_SECONDS := 0.25
var _blast_push := Vector3.ZERO
var _blast_push_decay := 0.0
var _pressure_left := 0.0
var _pressure_pose := 0.0
var _contact_kick_left := 0.0
## Whether it has noticed anybody. Latched rather than recomputed from the
## distance every frame -- see `give_up_range`.
var _alerted := false
var _sight_ring: MeshInstance3D
var _give_up_ring: MeshInstance3D
var _flinch_left := 0.0
## The highest threshold already crossed, so each one fires once. Held as an
## index into `flinch_thresholds` rather than as a fraction, because the list is
## what the designer edits.
var _flinch_crossed := 0
## Whose hit is landing, as a peer id, and what each peer has taken off this
## body so far. The world names the hitter as it credits the hit; the damage is
## noted here, at the one place health comes off, so nothing has to be added up
## at every site that deals it. Zero is a hit nobody owns.
var hurt_by := 0
var damage_by := {}
## Seconds since the body reached the ground, for the bounce.
var _settled_for := 0.0
## World point the feet were planted on when it died -- the axis it goes over.
var _fall_pivot := Vector3.ZERO
## How far the body reaches behind its node: what it comes to rest on. The
## build writes a nominal figure; the death measures the real one off the
## visual, see `_measure_rest_thickness`.
var _rest_radius := 0.37
## True once the corpse has been dropped onto the ground and found to rest
## there, so `_settle_onto_ground` stops casting rays for it every tick.
var _rested := false

# --- La Tomatina ---------------------------------------------------------------

## How far the juice flies when this body bursts, in metres; zero for a body
## that does not burst. **Assigned by the world at build, deterministically**
## -- from the body's index and the map's seed -- so every peer holds the same
## figure and a client can throw the fragments itself when the packet says the
## body died, without the radius travelling.
var burst_radius := 0.0
## 0 small, 1 medium, 2 large: which of the three a grunt was dealt. The large
## one is drawn bigger and darker so it can be told apart before it goes.
var burst_tier := 0:
	set(value):
		burst_tier = value
		_update_enemy_frame_processing()
## Set by `vanish`: the body is out of the world, in pieces on the road.
var vanished := false
## A bowled tomato that met a wall asks the world to burst it here; INF when
## nothing is pending. See `take_burst_request`.
var _burst_request := Vector3.INF

## The brute's charge: how long is left of it, which way it is going, and how
## long until it may charge again.
const BRUTE_CHARGE_RANGE := 9.0
const SPECIAL_WINDUP := 0.55
const BRUTE_CHARGE_SECONDS := 1.2
## Times its walk. Doubled from 3.3: at that pace a player who saw the wind-up
## could simply run away from it, and a charge you can outrun is a jog.
const BRUTE_CHARGE_SPEED_SCALE := 6.6
const BRUTE_CHARGE_PUSH_SPEED := 9.5
const BRUTE_CHARGE_LIFT_SPEED := 5.0
const BRUTE_CHARGE_COOLDOWN := 4.0
## How long it is stuck for after running into a wall.
const BRUTE_WALL_STUN := 1.25
# Brutes pack the charge flag above the valid fall-angle range in snapshots.
const BRUTE_CHARGE_POSE_FLAG := 8.0
const BRUTE_ALERT_POSE_FLAG := 16.0
const BRUTE_WINDUP_POSE_FLAG := 32.0
# The unused negative range of the existing presentation value carries an
# absolute action frame. No extra packet fields or remotely simulated hits.
const MOTION_STRIDE := 64.
const STRIKE_CODE := 34
# The live bowler's pose carries a quantized animation phase above its pitch.
# The gap between codes leaves room for the full signed flinch angle.
const BOWLER_POSE_STRIDE := 8.0
const BOWLER_ROLL_CODES := 60
const BOWLER_REGROW_CODES := 149
const BOWLER_REGROW_SECONDS := 2.47
var _charge_left := 0.0
var _charge_cooldown := 0.0
var _charge_direction := Vector3.ZERO
var _windup := 0.0
var hidden_in_breakout := false
var _escape_push := Vector3.ZERO
var _escape_left := 0.0
var _escape_source: MayoPlayer
var _escape_collision_left := 0.0

signal special_warning(enemy: MayoEnemy, direction: Vector3, duration: float)
## A charging brute ran into this grunt. The world puts it down, synchronously,
## so the charge goes on through where it stood.
signal trampled(victim: MayoEnemy)

var staged_senses := false
var skip_idle_ground_motion := false
var horde_alert := false:
	set(value):
		horde_alert = value
		if value:
			_request_simulation_wake()
var plaza_sweep_point := Vector3.INF:
	set(value):
		if plaza_sweep_point != value:
			plaza_sweep_point = value
			horde_alert = true
var sense_left := 0.0
var _visible_target: MayoPlayer
var _noticed_for := 0.0
var _memory_left := 0.0
var _last_seen := Vector3.INF
var _player_detection_blocked := false
var _remote_position := Vector3.INF
var _direct_left := 0.0
var near_visuals := true
var _direct_goal := Vector3.INF
var _direct_route := false
var _direct_offset := Vector3.ZERO

## The bowler's lane. It stands still and rolls a ball from its pool every
## `BOWLING_INTERVAL` at whoever it can see down a straight street; the balls
## are bodies of their own (`TOMATO_BALL`), built with it so the enemy list
## stays append-only, parked under the floor between throws.
const BOWLING_INTERVAL := 4.0
const BOWLING_RANGE := 30.0
const BALL_SPEED := 14.0
const BALL_LIFETIME := 6.0
const BALL_PARK := Vector3(0.0, -50.0, 0.0)
const BALLS_PER_BOWLER := 3
var ball_pool: Array = []
var ball_owner: MayoEnemy = null
var _launch_cooldown := 2.0
var _ball_velocity := Vector3.ZERO
var _ball_live := false
var terrain_height: Callable
var bowling_lane := Vector3.ZERO
var bowling_windup := SPECIAL_WINDUP
var _bowler_windup_total := SPECIAL_WINDUP
var bowling_lane_permission: Callable
var _ball_left := 0.0
## Player instance id -> seconds until the ball may knock them down again.
var _ball_hit_cooldown: Dictionary = {}
## 공이 그냥 지나가는 사람들: 넘어져 있거나, 방금 이 공에 맞은 사람. 사람 몸에 걸려 공이 멈춰
## 서지 않게 한다. 다시 일어서고 맞은 지 1초가 지나면 빠진다.
var _ball_passes: Array[MayoPlayer] = []
## 이번 틱에 볼 수 있는 사람들. 볼러가 누구에게 굴릴지 고를 때 쓴다.
var _special_targets: Array = []

## The spitter: holds its distance and fires a ketchup projectile at
## whoever it can see. The spit is a request the world fulfils -- it paints
## the visor, the body and a puddle, and none of that is this body's to do.
const SPIT_RANGE := 18.0
const SPIT_HOLD_RANGE := 11.0
const SPIT_INTERVAL := 3.0
const SPIT_WINDUP := .62
const SPIT_FOLLOW_THROUGH := 1.08
var _spit_windup := 0.0
var _spit_target: MayoPlayer
var _spit_cooldown := 1.5
var _spit_request: MayoPlayer = null

var cheese_cast_left := 0.7


func _ready() -> void:
	_refresh_sight_rings()
	_update_enemy_frame_processing()
	add_to_group("mayo_enemy")
	# What the strand looks for. Being in this group is what makes sauce stick.
	add_to_group("mayo_contaminable")


## The body: its bones as colliders, its bones welded into one mesh, and the
## contamination grid wrapped round the whole silhouette. `body_color` is the
## grid's clean colour, so the stain and the skin are one material.
func build(cell_size: float, brush_radius: float, body_color: Color) -> void:
	# Whatever the scene or the inspector set is the one-player figure; the party
	# scaling multiplies up from here and never from the scaled value.
	solo_health = max_health
	health = max_health
	height = MODEL_TARGET_SIZE.y
	radius = MODEL_BODY_RADIUS
	contact_interval = 1.5
	# The hands reach the rest of the way to the fingertips.
	contact_reach = MODEL_TARGET_SIZE.x * 0.5 - MODEL_BODY_RADIUS
	attack_lock_seconds = 1.5
	attack_impact_delay_seconds = MODEL_ATTACK_IMPACT_SECONDS

	var bones := _bones()
	_rest_radius = MODEL_REST_RADIUS

	# One collider per bone rather than one capsule around the lot. A single
	# capsule wide enough to cover the outstretched arms is a fat pill that
	# nothing could walk past, and sauce aimed at an arm would land on thin air
	# a metre outside it. Per bone, the silhouette you can see is the silhouette
	# you can hit.
	for index in bones.size():
		var bone: Dictionary = bones[index]
		var collision := CollisionShape3D.new()
		collision.name = BONE_NAMES[index] if index < BONE_NAMES.size() else "Part%d" % index
		if bone["kind"] == "disc":
			var disc := CylinderShape3D.new()
			disc.radius = bone["radius"]
			disc.height = bone["height"]
			collision.shape = disc
			collision.transform = Transform3D(Basis(), bone["centre"])
		else:
			var span: Vector3 = bone["b"] - bone["a"]
			var capsule := CapsuleShape3D.new()
			capsule.radius = bone["radius"]
			capsule.height = span.length() + bone["radius"] * 2.0
			collision.shape = capsule
			collision.transform = Transform3D(_aligned_basis(span), (bone["a"] + bone["b"]) * 0.5)
		add_child(collision)

	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "EnemyBody"
	_body_mesh.mesh = _welded_mesh(bones)
	# Keep the old mesh as the deterministic contamination target without
	# drawing the capsule mockup over the authored monster.
	_body_mesh.visible = false
	add_child(_body_mesh)
	_build_visual()

	contamination = BodyContamination.new()
	contamination.name = "BodyContamination"
	contamination.cell_size = cell_size
	contamination.brush_radius = brush_radius
	contamination.axis_offset = Vector3.ZERO
	# A burger has a flat top and a flat bottom, and the side chart cannot
	# draw either: it keeps a point's angle and its height and throws the
	# radius away, so a stain on the crown comes out as a streak from the
	# middle to the rim. The caps are polar charts stacked above and below
	# the side band in the same mask, which is why this costs nothing on the
	# wire. A player leaves this at zero: their ends are hemispheres.
	contamination.cap_depth = _body_radius()
	add_child(contamination)
	# The unwrap maps a surface point by its angle about the body's axis, which
	# is an honest unwrap only for a surface of revolution. A burger very nearly
	# is one -- three stacked discs -- which is the one thing that got easier
	# when the humanoid figure it replaced went away: that one grew arms and
	# stopped being a solid of revolution the moment it did.
	#
	# The radius handed over is the widest the burger gets, the patty. It sets
	# how much grid a metre of surface is worth, so handing over the wrong one
	# silently rescales every stain on the body -- half an arm span instead of
	# a torso once rendered a 0.40 m splat at 0.13 m, which is why a hit on one
	# of these looked nothing like a hit on a player. `probe_enemy` measures
	# the rendered width against a player's rather than trusting the number.
	#
	# What the unwrap still cannot do is a top or a bottom: every point on the
	# crown of the bun at the same angle shares one texel whatever its radius,
	# so a stain up there draws as a radial streak rather than a blob. It does
	# not show while the monster is upright and you are looking at its side. It
	# shows when it topples and the crown turns to face you.
	contamination.configure(self, _body_mesh, _body_radius(), height, body_color)
	EnemyInk.apply(_visual_root)
	contamination.add_visual_overlay(_visual_root)

	health = max_health
	_set_locomotion_animation(false)


## Adds the authored monster as presentation only. Its transform deliberately
## derives from the legacy body height; colliders, reach and spawn placement
## remain exactly as before.
func _build_visual() -> void:
	_visual_root = HAMBURGER_MONSTER.instantiate() as Node3D
	if _visual_root == null:
		push_error("Hamburger monster GLB did not instantiate as Node3D")
		return
	_visual_root.name = "HamburgerMonsterVisual"
	_visual_root.scale = MODEL_SCALE
	_visual_root.position = Vector3(0.0, -height * 0.5, 0.0)
	# The Blender asset faces -Y, which becomes +Z through glTF's Y-up export;
	# this half turn aligns its mouth with MayoEnemy's established -Z front.
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	var players := _visual_root.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("Hamburger monster has no AnimationPlayer")
		return
	_animation_player = players[0] as AnimationPlayer
	_walk_animation = _find_animation("Crawl")
	_idle_animation = &"Idle"
	_attack_animation = _find_animation("Attack_GroundSlam")
	var bank := CastMotion.library("Street_Burger") as CastMotion
	var length := _animation_player.get_animation(_attack_animation).length
	var slap := bank.timed(&"Slam",PackedVector2Array([Vector2.ZERO,
		Vector2(24.,MODEL_ATTACK_IMPACT_SECONDS),Vector2(48.,length)]))
	bank.install(_visual_root,_animation_player,{_idle_animation: bank.get_animation(&"Idle"),_attack_animation: slap})
	_animation_player.animation_finished.connect(_on_animation_finished)


## The moldy toast rusher: small, quick, and it charges rather than bites.
##
## Built beside `build` rather than inside it. The two share every system that
## matters -- the chase, the contamination unwrap, the topple, the state packet
## -- and differ only in proportions, numbers and which clips exist, so the
## fork is kept to the one function that sets those.
##
## It is a **minion**: `flinch_thresholds` is empty. Small things do not
## stagger, they die, and at 52 health a squirt puts one down.
func build_moldy_toast_rusher(cell_size: float, brush_radius: float,
		visual_scene: PackedScene) -> void:
	kind = EnemyKind.MOLDY_TOAST_RUSHER
	grade = Grade.MINION
	flinch_thresholds = []
	radius = 0.675
	height = 1.10
	_rest_radius = 0.15
	max_health = 52.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.65
	turn_speed = 9.0
	contact_damage = 9.0
	contact_interval = 0.9
	contact_reach = 0.18
	fall_duration = 0.55
	# It spots you from further than a bruiser does and it closes at 8.6 m/s,
	# which is what makes it a rusher rather than a small bruiser. The bruiser's
	# 26 m at 3.6 m/s is a long slow walk; this is a charge.
	sight_range = 34.0
	give_up_range = 55.0
	impact_push_speed = 7.5
	impact_lift_speed = 2.0
	# It weighs nothing, so the hose throws it further than it throws a burger --
	# and one player is enough to do it. Sharing the shove out is a rule for
	# bodies a team has to gang up on.
	shove_speed = 9.0
	shove_needs_party = false

	# The toast is a thin slab. Two compact capsules cover its body and feet
	# without turning its collision into the much wider original humanoid.
	for spec in [
		[Vector3(0.0, -0.30, 0.0), Vector3(0.0, 0.30, 0.0), 0.32],
		[Vector3(-0.22, -0.47, -0.04), Vector3(-0.22, -0.47, -0.04), 0.18],
		[Vector3(0.22, -0.47, -0.04), Vector3(0.22, -0.47, -0.04), 0.18],
	]:
		var shape := CapsuleShape3D.new()
		var span: Vector3 = spec[1] - spec[0]
		shape.radius = spec[2]
		shape.height = span.length() + spec[2] * 2.0
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.transform = Transform3D(_aligned_basis(span), (spec[0] + spec[1]) * 0.5)
		add_child(collision)

	# The mask target, hidden, exactly as the bruiser keeps its capsule mock-up:
	# the sauce grid is unwrapped from a shape that does not animate.
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "EnemyBody"
	var slab := BoxMesh.new()
	slab.size = Vector3(radius * 2.0, height, radius * 0.6)
	_body_mesh.mesh = slab
	_body_mesh.visible = false
	add_child(_body_mesh)

	_visual_root = visual_scene.instantiate() as Node3D
	if _visual_root == null:
		push_error("Moldy toast rusher scene did not instantiate as Node3D")
		return
	_visual_root.name = "MoldyToastVisual"
	# Blender assets are ground-origin; MayoEnemy is centre-origin so its fall
	# pivot and contact math stay compatible with the bruiser. The GLB's face
	# points along +Z after Blender's axis conversion, while gameplay moves
	# enemies along their -Z front, so turn only the visual half a revolution.
	_visual_root.position.y = -stand_height()
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	var players := _visual_root.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_animation_player = players[0] as AnimationPlayer
		_idle_animation = _find_animation("Idle", false)
		_walk_animation = _find_animation("Run", false)
		if _walk_animation.is_empty():
			_walk_animation = _find_animation("Walk", false)
		_attack_animation = _find_animation("Ram", false)
		if _attack_animation.is_empty():
			_attack_animation = _find_animation("Attack", false)
		_idle_animation = &"Idle"
		var bank := CastMotion.library("Street_Toast") as CastMotion
		var ram := bank.timed(&"Ram",PackedVector2Array([Vector2.ZERO,Vector2(22.,.36),Vector2(48.,.88)]))
		bank.install(_visual_root,_animation_player,{_idle_animation:bank.get_animation(&"Idle"),_attack_animation:ram})
		_animation_player.animation_finished.connect(_on_animation_finished)

	contamination = BodyContamination.new()
	contamination.name = "BodyContamination"
	contamination.cell_size = cell_size
	contamination.brush_radius = brush_radius
	# A slab, not a burger: no flat crown worth its own polar chart, and the
	# body sits on its own axis, so both corrections the bruiser needs are off.
	add_child(contamination)
	contamination.configure(self, _body_mesh, radius, height, Color("56651b"))
	# The same per-mesh rest matrix the bruiser uses, captured once at build --
	# not a live world-to-body inverse pushed every frame, which slides the
	# stain off anything that animates.
	EnemyInk.apply(_visual_root)
	contamination.add_visual_overlay(_visual_root)
	_play_animation(_idle_animation)


## The Fry Stalker: the supplied 4.2 m carton creature, with eight articulated
## fry legs and a front-pair ground slam. It is a heavy like the hamburger, but
## moves between the hamburger and toast speeds and shares the hamburger's
## sight distance and health budget.
func build_fry_stalker(cell_size: float, brush_radius: float) -> void:
	kind = EnemyKind.FRY_STALKER
	grade = Grade.HEAVY
	flinch_thresholds = [0.25, 0.5, 0.75]
	height = MayoPlayer.CAPSULE_HEIGHT * FRY_STALKER_PLAYER_HEIGHT_MULTIPLE
	var model_scale := height / FRY_STALKER_SOURCE_HEIGHT
	radius = 1.0 * model_scale
	_rest_radius = 0.55 * model_scale
	max_health = 240.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.4
	turn_speed = 4.2
	contact_damage = 10.0
	contact_interval = 1.4
	contact_reach = 0.72 * model_scale
	attack_lock_seconds = 1.4
	# The damage waits for the claws. Without this it landed the instant the
	# slam began, 0.56 s before the visual had lifted a leg -- the one attack
	# built to be read had no telegraph at all.
	attack_impact_delay_seconds = FryStalkerVisualScript.PLANT_AT * attack_lock_seconds
	sight_range = 26.0
	give_up_range = 44.0
	impact_push_speed = 0.0
	impact_lift_speed = 0.0
	shove_speed = 4.8

	# A solid carton and four long lower-body capsules cover the authored
	# silhouette without turning the open spaces between eight legs into a wall.
	var carton_shape := BoxShape3D.new()
	carton_shape.size = Vector3(1.7, 2.15, 1.15) * model_scale
	var carton_collision := CollisionShape3D.new()
	carton_collision.name = "Carton"
	carton_collision.shape = carton_shape
	carton_collision.position = Vector3(0.0, 0.58, 0.0) * model_scale
	add_child(carton_collision)
	for spec in [
		[Vector3(-0.35, 0.10, -0.35), Vector3(-0.83, -1.75, -0.82)],
		[Vector3(0.35, 0.10, -0.35), Vector3(0.83, -1.75, -0.82)],
		[Vector3(-0.35, 0.10, 0.35), Vector3(-0.83, -1.75, 0.82)],
		[Vector3(0.35, 0.10, 0.35), Vector3(0.83, -1.75, 0.82)],
	]:
		var a: Vector3 = spec[0] * model_scale
		var b: Vector3 = spec[1] * model_scale
		var span: Vector3 = b - a
		var shape := CapsuleShape3D.new()
		shape.radius = 0.12 * model_scale
		shape.height = span.length() + shape.radius * 2.0
		var collision := CollisionShape3D.new()
		collision.name = "Leg"
		collision.shape = shape
		collision.transform = Transform3D(_aligned_basis(span), (a + b) * 0.5)
		add_child(collision)

	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "EnemyBody"
	var mask_box := BoxMesh.new()
	mask_box.size = Vector3(1.7, 2.15, 1.15) * model_scale
	_body_mesh.mesh = mask_box
	_body_mesh.position = Vector3(0.0, 0.58, 0.0) * model_scale
	_body_mesh.visible = false
	add_child(_body_mesh)

	_fry_visual = FryStalkerVisualScript.new()
	_fry_visual.name = "FryStalkerVisual"
	_fry_visual.scale = Vector3.ONE * model_scale
	_fry_visual.position.y = -stand_height()
	_visual_root = _fry_visual
	add_child(_visual_root)

	contamination = BodyContamination.new()
	contamination.name = "BodyContamination"
	contamination.cell_size = cell_size
	contamination.brush_radius = brush_radius
	add_child(contamination)
	contamination.configure(self, _body_mesh, radius, height, Color("9e0b06"))
	EnemyInk.apply(_visual_root)
	contamination.add_visual_overlay(_visual_root)


## Turns this body into the firing range's scarecrow: it stands on its post,
## cannot be pushed or put down, and looks like a scarecrow instead of whatever
## it was built as. Everything that lands sauce on a body, counts a hit or
## shows damage still works on it -- it is the same body underneath.
func become_scarecrow() -> void:
	undying = true
	move_speed = 0.0
	shove_speed = 0.0
	impact_push_speed = 0.0
	impact_lift_speed = 0.0
	if _visual_root != null:
		_visual_root.visible = false
	var figure: Node3D = ScarecrowVisualScript.build(radius)
	add_child(figure)
	if contamination != null:
		contamination.add_visual_overlay(figure, true)
	# The collider follows the figure: a trunk from the ground to the hat.
	var body := get_node_or_null("Body") as CollisionShape3D
	if body != null:
		var trunk := CylinderShape3D.new()
		trunk.radius = radius * ScarecrowVisualScript.TRUNK
		trunk.height = radius * (1.0 + ScarecrowVisualScript.TOP)
		body.shape = trunk
		body.position = Vector3(0.0, radius * (ScarecrowVisualScript.TOP - 1.0) * 0.5, 0.0)
		body.rotation = Vector3.ZERO
		var flank := get_node_or_null("MantleFlank") as CollisionShape3D
		if flank != null:
			flank.disabled = true


# --- La Tomatina builders ------------------------------------------------------

## The common tail of every primitive build: the hidden mask mesh, the
## primitive visual at the body's origin, and the contamination grid wrapped
## round the whole thing. Colliders are the builder's own, added before this.
func _finish_primitive_body(cell_size: float, brush_radius: float, mask: Mesh,
		visual: Node3D, skin: Color, use_overlay := true) -> void:
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "EnemyBody"
	_body_mesh.mesh = mask
	_body_mesh.visible = false
	add_child(_body_mesh)
	_visual_root = visual
	add_child(_visual_root)
	contamination = BodyContamination.new()
	contamination.name = "BodyContamination"
	contamination.cell_size = cell_size
	contamination.brush_radius = brush_radius
	add_child(contamination)
	contamination.configure(self, _body_mesh, radius, height, skin)
	EnemyInk.apply(_visual_root, _tomatina_rig != null or kind == EnemyKind.TOMATO_BALL)
	if use_overlay:
		contamination.add_visual_overlay(_visual_root, true)
	_update_enemy_frame_processing()


func _add_sphere_collider(sphere_radius: float, at := Vector3.ZERO) -> void:
	var shape := SphereShape3D.new()
	shape.radius = sphere_radius
	var collision := CollisionShape3D.new()
	collision.name = "Body"
	collision.shape = shape
	collision.position = at
	add_child(collision)


func _add_cylinder_collider(cylinder_radius: float, cylinder_height: float,
		at := Vector3.ZERO) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = cylinder_radius
	shape.height = cylinder_height
	var collision := CollisionShape3D.new()
	collision.name = "Body"
	collision.shape = shape
	collision.position = at
	add_child(collision)


static func _sphere_mask(sphere_radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = sphere_radius
	mesh.height = sphere_radius * 2.0
	return mesh


## The grunt: the horde. A tomato the size of a person that runs at you and
## bumps you. `tier` is which burst it was dealt, which also sizes it.
## Every tomato body is drawn at this fraction of its designed size: the
## street reads better with more, smaller tomatoes than fewer big ones.
const TOMATO_SCALE := 0.7


func _add_tomatina_body(wide_mantle: bool) -> Mesh:
	var shape := TomatinaEnemyRig.body_capsule(radius, height)
	# Rounded horizontal capsules keep the mantle low and let crowds slide
	# along the street without solving arbitrary convex hull contacts.
	var offset := maxf(radius * 0.96 - shape.radius, 0.0) if wide_mantle else 0.0
	var body := CollisionShape3D.new()
	body.name = "Body"
	body.shape = shape
	body.position.x = -offset
	body.rotation.x = PI * 0.5
	add_child(body)
	if offset > 0.0:
		var flank := CollisionShape3D.new()
		flank.name = "MantleFlank"
		flank.shape = shape
		flank.position.x = offset
		flank.rotation.x = body.rotation.x
		add_child(flank)
	return shape.get_debug_mesh()


func _build_tomatina_rig(model: PackedScene) -> Node3D:
	_tomatina_rig = TomatinaEnemyRig.new()
	_tomatina_rig.build(model, radius, stand_height())
	return _tomatina_rig


func build_tomato_grunt(cell_size: float, brush_radius: float, tier := 0, appearance := 0) -> void:
	kind = EnemyKind.TOMATO_GRUNT
	grade = Grade.MINION
	# The horde bodies can resolve the floor, a wall, and another
	# enemy in one tick. Let steering handle the rest of a crowded corner.
	max_slides = 3
	flinch_thresholds = []
	burst_tier = tier
	var size := 1.43 if tier >= 2 else 1.0
	radius = 1.0 * size * TOMATO_SCALE
	_gait_phase = fposmod(appearance * 0.381966 + tier * 0.17, 1.0)
	var model := TomatinaEnemyRig.OVERRIPE if tier >= 2 else TomatinaEnemyRig.GRUNTS[appearance]
	height = radius * (TomatinaEnemyRig.OVERRIPE_HEIGHT if tier >= 2 else TomatinaEnemyRig.GRUNT_HEIGHT)
	_rest_radius = radius
	max_health = 40.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.65
	turn_speed = 8.0
	contact_damage = 6.0
	contact_interval = 0.9
	contact_reach = 0.15
	fall_duration = 0.46 + _gait_phase * 0.11
	sight_range = 30.0
	give_up_range = 50.0
	impact_push_speed = 6.0
	impact_lift_speed = 1.5
	shove_speed = 8.0
	shove_needs_party = false
	_finish_primitive_body(cell_size, brush_radius, _add_tomatina_body(true),
		_build_tomatina_rig(model), TomatoVisualsScript.OVERRIPE if tier >= 2 else TomatoVisualsScript.TOMATO)


## The brute: the tank. Three hundred health and a telegraphed charge
## that knocks a player flat -- see `_advance_special`.
func build_tomato_brute(cell_size: float, brush_radius: float) -> void:
	kind = EnemyKind.TOMATO_BRUTE
	grade = Grade.HEAVY
	flinch_thresholds = [0.25, 0.5, 0.75]
	burst_tier = 2
	radius = 1.8 * TOMATO_SCALE
	height = radius * TomatinaEnemyRig.BRUTE_HEIGHT
	_rest_radius = radius
	max_health = 150.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.4
	turn_speed = 3.0
	contact_damage = 14.0
	contact_interval = 1.6
	contact_reach = 0.4
	fall_duration = 1.1
	sight_range = 28.0
	give_up_range = 46.0
	impact_push_speed = 12.0
	impact_lift_speed = 4.0
	shove_speed = 4.8
	shove_needs_party = true
	var mask := _add_tomatina_body(false)
	for side in [-1.0, 1.0]:
		var hand := SphereShape3D.new()
		hand.radius = radius * 0.33
		var collision := CollisionShape3D.new()
		collision.name = "FistLeft" if side < 0.0 else "FistRight"
		collision.shape = hand
		collision.position = Vector3(side * 1.07, 0.33 - TomatinaEnemyRig.BRUTE_HEIGHT * 0.5, -0.89) * radius
		add_child(collision)
	_finish_primitive_body(cell_size, brush_radius, mask,
		_build_tomatina_rig(TomatinaEnemyRig.BRUTE), TomatoVisualsScript.TOMATO)


## The bowler: stands at the end of a straight and rolls giant tomatoes down
## it. Its balls are built by the world right after it -- `BALLS_PER_BOWLER`
## of them -- and handed over through `ball_pool`.
func build_bowling_tomato(cell_size: float, brush_radius: float) -> void:
	kind = EnemyKind.BOWLING_TOMATO
	grade = Grade.HEAVY
	flinch_thresholds = [0.25, 0.5, 0.75]
	radius = 1.2 * TOMATO_SCALE
	height = TomatinaEnemyRig.BARREL_HEIGHT * radius
	_rest_radius = radius
	# 저격 노즐 한 발(55)에 쓰러지지 않을 만큼(2026-11-28, 32 -> 60).
	max_health = 60.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.4
	turn_speed = 2.5
	contact_damage = 8.0
	contact_interval = 1.2
	contact_reach = 0.3
	sight_range = 36.0
	give_up_range = 60.0
	shove_speed = 2.0
	shove_needs_party = true
	var barrel_radius := radius * TomatinaEnemyRig.BARREL_RADIUS
	_add_cylinder_collider(barrel_radius, height)
	var mask := CylinderMesh.new()
	mask.top_radius = barrel_radius
	mask.bottom_radius = barrel_radius
	mask.height = height
	_finish_primitive_body(cell_size, brush_radius, mask,
		_build_tomatina_rig(TomatinaEnemyRig.BOWLER), TomatoVisualsScript.CRATE)


## The ball: what the bowler rolls. A body so the packet carries it, but not a
## fighter -- it never chases, cannot be killed, and counts for nothing.
func build_tomato_ball(cell_size: float, brush_radius: float, owner: MayoEnemy) -> void:
	kind = EnemyKind.TOMATO_BALL
	grade = Grade.MINION
	flinch_thresholds = []
	ball_owner = owner
	radius = 1.3 * TOMATO_SCALE
	height = radius * 2.0
	_rest_radius = radius
	max_health = 1000.0
	solo_health = max_health
	health = max_health
	sauce_alerts = false
	sight_range = 0.0
	give_up_range = 0.0
	contact_damage = 0.0
	shove_speed = 0.0
	_add_sphere_collider(radius)
	_rolling_fruit = RollingFruit.new()
	_rolling_fruit.setup(TomatinaEnemyRig.BALL.instantiate() as Node3D,radius)
	_finish_primitive_body(cell_size, brush_radius, _sphere_mask(radius), _rolling_fruit, Color("c0281a"))
	contamination.projection_frame = _rolling_fruit


## The spitter: the one that blinds you from range and leaves a puddle under
## you. Slow, and it keeps its distance.
func build_ketchup_spitter(cell_size: float, brush_radius: float) -> void:
	kind = EnemyKind.KETCHUP_SPITTER
	grade = Grade.HEAVY
	flinch_thresholds = [0.25, 0.5, 0.75]
	radius = 0.9
	height = 3.2
	_rest_radius = radius
	# 원거리 엘리트는 체력이 절반이다(120 -> 60, 2026-11-26).
	max_health = 60.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.4
	turn_speed = 4.0
	contact_damage = 6.0
	contact_interval = 1.2
	contact_reach = 0.2
	sight_range = 30.0
	give_up_range = 50.0
	shove_speed = 5.0
	shove_needs_party = false
	_add_cylinder_collider(radius, height)
	var mask := CylinderMesh.new()
	mask.top_radius = radius
	mask.bottom_radius = radius
	mask.height = height
	_finish_primitive_body(cell_size, brush_radius, mask,
		TomatoVisualsScript.spitter(radius, height), TomatoVisualsScript.BOTTLE)
	_produce_player = _visual_root.get_node("AnimationPlayer")


## The crawler places a low mozzarella strand across the street.
func build_caprese_crawler(cell_size: float, brush_radius: float) -> void:
	kind = EnemyKind.CAPRESE_CRAWLER
	grade = Grade.HEAVY
	flinch_thresholds = [0.25, 0.5, 0.75]
	radius = 0.6
	height = 1.2
	_rest_radius = radius
	max_health = 140.0
	solo_health = max_health
	health = max_health
	sauce_damage_per_hit = 0.4
	turn_speed = 5.0
	contact_damage = 7.0
	contact_interval = 1.0
	contact_reach = 0.3
	fall_duration = 0.6
	sight_range = 26.0
	give_up_range = 44.0
	shove_speed = 6.0
	shove_needs_party = false
	const SEGMENTS := 5
	const SPACING := 0.95
	var shape := CapsuleShape3D.new()
	shape.radius = radius * 0.95
	shape.height = SPACING * float(SEGMENTS - 1) + radius * 2.0
	var collision := CollisionShape3D.new()
	collision.name = "Body"
	collision.shape = shape
	# A capsule stands on y; the chain lies along z, so it is turned down flat.
	collision.rotation.x = deg_to_rad(90.0)
	add_child(collision)
	var mask := CapsuleMesh.new()
	mask.radius = radius
	mask.height = height
	_finish_primitive_body(cell_size, brush_radius, mask,
		TomatoVisualsScript.caprese(radius, SEGMENTS, SPACING), TomatoVisualsScript.MOZZARELLA)
	_produce_player = _visual_root.get_node("AnimationPlayer")


func show_cheese_cast(windup: float) -> void:
	if kind == EnemyKind.CAPRESE_CRAWLER and _produce_player and is_alive():
		# The front link pops on frame 14. Each segment follows 2.35 frames later.
		_produce_player.play(&"Act",.08,14./(24.*maxf(.01,windup)))
		_produce_player.seek(0.,true)


## Keep the absolute shot time even if the host is too far to draw it.
func _spit_frame() -> float:
	if _spit_windup > 0.:
		return 16. * (1. - _spit_windup / SPIT_WINDUP)
	if _spit_cooldown > SPIT_INTERVAL - SPIT_FOLLOW_THROUGH:
		return 16. + 32. * (SPIT_INTERVAL - _spit_cooldown) / SPIT_FOLLOW_THROUGH
	return -1.


func _spit_performance() -> void:
	if not _produce_player:
		return
	var frame := _spit_frame()
	if frame >= 0.:
		if _produce_player.assigned_animation != &"Act":
			_produce_player.play(&"Act",.08)
		_produce_player.seek(clampf(frame,0.,48.)/24.,true)
	elif _produce_player.assigned_animation != &"Idle":
		_produce_player.play(&"Idle",.13)


# --- La Tomatina behaviour -----------------------------------------------------

const NO_SPECIAL_MOVEMENT: Dictionary = {}


## The one trick each stage 2 body has, run once a tick on the authority after
## the target is chosen and before the body moves. Returns overrides for the
## walk: "flat", a direction to walk instead of the chase, and "pace", a factor
## on the walking speed. Empty for the bodies that have no trick.
func _advance_special(delta: float, target: MayoPlayer) -> Dictionary:
	match kind:
		EnemyKind.TOMATO_BRUTE:
			return _advance_brute(delta, target)
		EnemyKind.BOWLING_TOMATO:
			return _advance_bowler(delta, target)
		EnemyKind.KETCHUP_SPITTER:
			return _advance_spitter(delta, target)
	return NO_SPECIAL_MOVEMENT


func _can_see_straight(target: MayoPlayer) -> bool:
	return nav == null or nav.line_is_walkable(global_position, target.global_position)


func _has_clear_shot(target: MayoPlayer, origin: Vector3, through_breakables := false) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		origin, target.global_position + Vector3.UP * 0.4, 1)
	var ignored: Array[RID] = [get_rid(), target.get_rid()]
	var space := get_world_3d().direct_space_state
	var skipped := 0
	while through_breakables or skipped < 6:
		query.exclude = ignored
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return true
		if hit.collider is not MayoEnemy and hit.collider is not MayoPlayer \
				and not (through_breakables and hit.collider.has_meta("charge_breakable")):
			return false
		ignored.append(hit.rid)
		skipped += 1
	return false


func _break_props_in_charge(direction: Vector3, delta: float) -> void:
	# Clear the first obstacle before committing motion so the charge can use
	# the rest of this step, including impacts immediately behind the prop.
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.dot(direction) <= 0.0:
		return
	var collision := KinematicCollision3D.new()
	while test_move(global_transform, motion, collision, safe_margin, false, 4):
		var broken := false
		var blocked := false
		for index in collision.get_collision_count():
			var normal := collision.get_normal(index)
			var collider := collision.get_collider(index)
			if normal.dot(direction) < -0.05 \
					and (_smash_charge_collider(collider, direction) or _trample(collider)):
				broken = true
			elif absf(normal.y) < 0.5:
				blocked = true
		if blocked or not broken:
			return


## A brute's charge goes through the grunts in its way. True if this was one and
## it is down.
func _trample(collider: Object) -> bool:
	var other := collider as MayoEnemy
	if kind != EnemyKind.TOMATO_BRUTE or other == null \
			or other.kind != EnemyKind.TOMATO_GRUNT or not other.is_alive():
		return false
	trampled.emit(other)
	return not other.is_alive()


func _smash_charge_collider(collider: Object, direction: Vector3, already_broken := false) -> bool:
	if not is_instance_valid(collider) or not collider.has_meta("charge_breakable"):
		return false
	var prop = collider.get_meta("charge_breakable")
	return prop.smash(direction) or (already_broken and prop.broken)


func _start_warning(direction: Vector3, duration := SPECIAL_WINDUP) -> void:
	_charge_direction = direction
	_windup = duration
	if kind == EnemyKind.BOWLING_TOMATO:
		_bowler_windup_total = duration
		_sample_bowler()
	special_warning.emit(self, direction, _windup)


func is_charging() -> bool:
	return _charge_left > 0.0


func begin_breach_charge(direction: Vector3, distance: float) -> void:
	_charge_direction = direction
	_charge_left = minf(BRUTE_CHARGE_SECONDS,
		distance / maxf(1.0, move_speed * BRUTE_CHARGE_SPEED_SCALE))
	_charge_cooldown = BRUTE_CHARGE_COOLDOWN + _charge_left
	_alerted = true
	_memory_left = _charge_left
	facing_yaw = atan2(-direction.x, -direction.z)
	_apply_pose()


# Only a live head-on rush can be parried. A stationary brute or one still
# telegraphing keeps its attack, so a hose cannot permanently stun it.
func intercept_charge(origin: Vector3) -> bool:
	if not authority or kind != EnemyKind.TOMATO_BRUTE or _charge_left <= 0.0 or undying:
		return false
	var toward := origin - global_position
	toward.y = 0.0
	if toward.normalized().dot(_charge_direction) < 0.60 or not take_blast(origin, 12.0):
		return false
	_contact_kick_left = 0.14
	_attack_lock_left = maxf(_attack_lock_left, BRUTE_WALL_STUN)
	_contact_cooldown = maxf(_contact_cooldown, BRUTE_WALL_STUN)
	return true


func _advance_brute(delta: float, target: MayoPlayer) -> Dictionary:
	_charge_cooldown = maxf(_charge_cooldown - delta, 0.0)
	if _charge_left > 0.0:
		_charge_left = maxf(_charge_left - delta, 0.0)
		return {"flat": _charge_direction, "pace": BRUTE_CHARGE_SPEED_SCALE}
	if _windup > 0.0:
		_windup = maxf(0.0, _windup - delta)
		fall_angle = 0.17 * smoothstep(0.0, 0.24, _windup)
		_apply_pose()
		if _windup <= 0.0:
			_charge_left = BRUTE_CHARGE_SECONDS
			_charge_cooldown = BRUTE_CHARGE_COOLDOWN + BRUTE_CHARGE_SECONDS
		return {"flat": _charge_direction, "pace": BRUTE_CHARGE_SPEED_SCALE if _charge_left > 0.0 else 0.0}
	if target == null or _charge_cooldown > 0.0 or _attack_lock_left > 0.0:
		return {}
	var gap := Vector3(target.global_position.x - global_position.x, 0.0,
		target.global_position.z - global_position.z)
	if gap.length() > BRUTE_CHARGE_RANGE or gap.length() < 0.5 \
			or not _has_clear_shot(target, global_position, true):
		return {}
	if attack_permission.is_valid() and not attack_permission.call(self, target):
		return {}
	_start_warning(gap.normalized())
	return {"flat": _charge_direction, "pace": 0.0}


func _advance_bowler(delta: float, target: MayoPlayer) -> Dictionary:
	_launch_cooldown = maxf(_launch_cooldown - delta, 0.0)
	# It never walks: pace zero keeps it turning to face whoever it is bowling
	# at without stepping towards them.
	var hold := {"pace": 0.0}
	if _windup > 0.0:
		_windup = maxf(0.0, _windup - delta)
		if _windup <= 0.0:
			var ball := _free_ball()
			if ball != null:
				facing_yaw = atan2(-_charge_direction.x, -_charge_direction.z)
				_apply_pose()
				ball.launch(global_position + _charge_direction * (radius + ball.radius + 0.3),
					_charge_direction)
			_launch_cooldown = BOWLING_INTERVAL
		_sample_bowler(delta)
		return {"flat": _charge_direction, "pace": 0.0}
	_sample_bowler(delta)
	if target == null or _launch_cooldown > 0.0:
		return hold
	var ball := _free_ball()
	if ball == null:
		return hold
	target = _bowling_target(target)
	if target == null:
		return hold
	var gap := Vector3(target.global_position.x - global_position.x, 0.0,
		target.global_position.z - global_position.z)
	# Intersecting market lanes alternate their releases.
	if bowling_lane_permission.is_valid() and not bowling_lane_permission.call():
		return hold
	if bowling_lane.is_zero_approx() and attack_permission.is_valid() and not attack_permission.call(self, target):
		return hold
	_start_warning(gap.normalized() if bowling_lane.is_zero_approx() else bowling_lane, bowling_windup)
	return {"flat": _charge_direction, "pace": 0.0}


func _sample_bowler(delta := 0.) -> void:
	if not near_visuals:
		return
	if _windup > 0.0:
		_tomatina_rig.sample(&"Roll", 1.0 - _windup / _bowler_windup_total)
	elif _launch_cooldown > BOWLING_INTERVAL - BOWLER_REGROW_SECONDS:
		_tomatina_rig.sample(&"Regrow", (BOWLING_INTERVAL - _launch_cooldown) / BOWLER_REGROW_SECONDS)
	else:
		_tomatina_rig.rest(delta)


## 누구에게 굴릴지: 굴릴 수 있는 자리에 있는 사람 가운데 서 있는 사람이 먼저고, 그중 가장
## 앞(볼러에게 가까운) 사람이다. 서 있는 사람이 없으면 넘어진 사람 중 가장 앞사람이다.
func _bowling_target(noticed: MayoPlayer) -> MayoPlayer:
	var best: MayoPlayer = null
	var best_standing := false
	var best_gap := INF
	var seen_noticed := false
	for entry in _special_targets:
		var player := entry as MayoPlayer
		if not is_instance_valid(player):
			continue
		seen_noticed = seen_noticed or player == noticed
		if player.state == MayoPlayer.State.DEAD or not _can_bowl_at(player):
			continue
		var standing := not _ball_ignores(player)
		var gap := Vector2(player.global_position.x - global_position.x,
			player.global_position.z - global_position.z).length_squared()
		if best == null or (standing and not best_standing) or (standing == best_standing and gap < best_gap):
			best = player
			best_standing = standing
			best_gap = gap
	if best == null and not seen_noticed and _can_bowl_at(noticed):
		return noticed
	return best


func _can_bowl_at(player: MayoPlayer) -> bool:
	var gap := Vector3(player.global_position.x - global_position.x, 0.0,
		player.global_position.z - global_position.z)
	if gap.length() > BOWLING_RANGE or gap.length() < radius * 2.0:
		return false
	if not bowling_lane.is_zero_approx() and (gap.dot(bowling_lane) <= 0.0 \
			or gap.cross(bowling_lane).length() > 3.6):
		return false
	return _can_see_straight(player)


## 넘어지는 중이거나 누워 있거나 일어나는 중인 사람: 공이 건드리지 않고 지나간다.
static func _ball_ignores(player: MayoPlayer) -> bool:
	return player.state == MayoPlayer.State.FALLING or player.state == MayoPlayer.State.DOWN \
		or player.state == MayoPlayer.State.STANDING_UP or player.state == MayoPlayer.State.DEAD


func _ball_pass(player: MayoPlayer) -> void:
	if _ball_passes.has(player):
		return
	_ball_passes.append(player)
	add_collision_exception_with(player)
	player.add_collision_exception_with(self)


func _ball_release(index: int) -> void:
	var player := _ball_passes[index]
	_ball_passes.remove_at(index)
	if is_instance_valid(player):
		remove_collision_exception_with(player)
		player.remove_collision_exception_with(self)


func _free_ball() -> MayoEnemy:
	for ball in ball_pool:
		if is_instance_valid(ball) and not ball._ball_live:
			return ball
	return null


func _advance_spitter(delta: float, target: MayoPlayer) -> Dictionary:
	_spit_cooldown = maxf(_spit_cooldown - delta, 0.0)
	# Hold the firing line briefly so a sidestep creates an opening.
	if _spit_cooldown > SPIT_INTERVAL - 0.68:
		var recovery := (SPIT_INTERVAL - _spit_cooldown) / 0.68
		fall_angle = 0.30 * (1.0 - smoothstep(0.0, 1.0, recovery))
		_apply_pose()
		return {"pace": 0.0}
	if not is_instance_valid(target) or target != _spit_target:
		_spit_windup = 0.0
		_spit_target = null
	if target == null:
		return {}
	var gap := Vector3(target.global_position.x - global_position.x, 0.0,
		target.global_position.z - global_position.z).length()
	var sees := gap <= SPIT_RANGE and (_spit_cooldown <= 0.0 or gap <= SPIT_HOLD_RANGE) \
		and _has_clear_shot(target, global_position + Vector3.UP * (height * 0.3))
	var toward := Vector3(target.global_position.x - global_position.x, 0.0,
		target.global_position.z - global_position.z)
	if not sees:
		_spit_target = null
		_spit_windup = 0.0
	if _spit_cooldown <= 0.0 and gap <= SPIT_RANGE and sees:
		if _spit_target == null:
			if attack_permission.is_valid() and not attack_permission.call(self, target):
				return {"pace": 0.0}
			_spit_target = target
			_spit_windup = SPIT_WINDUP
			special_warning.emit(self, toward.normalized(), _spit_windup)
		_spit_windup -= delta
		if _spit_windup > 0.0:
			fall_angle = 0.22 * sin(PI * _spit_windup / SPIT_WINDUP)
			_apply_pose()
			return {"flat": toward.normalized(), "pace": 0.0}
		_spit_target = null
		_spit_request = target
		_spit_cooldown = SPIT_INTERVAL
		# It spits where it is looking. Snapped rather than turned: the lump
		# leaves this frame, and one that came out of the side of its head
		# while it finished turning is what this replaced.
		if toward.length_squared() > 0.000001:
			facing_yaw = atan2(-toward.x, -toward.z)
			_apply_pose()
	# Close enough and in sight: stand and spit rather than walk into reach --
	# and keep facing whoever it is spitting at. `flat` with no pace turns the
	# body without moving it, the way the brute's wind-up does.
	if gap <= SPIT_HOLD_RANGE and sees:
		if toward.length_squared() > 0.000001:
			return {"flat": toward.normalized(), "pace": 0.0}
		return {"pace": 0.0}
	return {}


func _advance_ball(delta: float, _targets: Array) -> void:
	if not _ball_live:
		velocity = Vector3.ZERO
		return
	_ball_left -= delta
	if _ball_left <= 0.0:
		_retire_ball()
		return
	for id in _ball_hit_cooldown.keys():
		_ball_hit_cooldown[id] = float(_ball_hit_cooldown[id]) - delta
		if _ball_hit_cooldown[id] <= 0.0:
			_ball_hit_cooldown.erase(id)
	for index in range(_ball_passes.size() - 1, -1, -1):
		var passed := _ball_passes[index]
		if not is_instance_valid(passed) or (not _ball_ignores(passed) \
				and not _ball_hit_cooldown.has(passed.get_instance_id())):
			_ball_release(index)
	if terrain_height.is_valid() and is_on_floor():
		var heading := _ball_velocity.normalized()
		var ahead: float = terrain_height.call(global_position + heading)
		var behind: float = terrain_height.call(global_position - heading)
		var speed := clampf(_ball_velocity.length() + (behind - ahead) * 7.5 * delta,
			BALL_SPEED * 0.8, BALL_SPEED * 1.3)
		_ball_velocity = heading * speed
	velocity.x = _ball_velocity.x
	velocity.z = _ball_velocity.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= fall_gravity * delta
	var before := global_position
	move_and_slide()
	var step := global_position - before
	facing_yaw = atan2(-_ball_velocity.x, -_ball_velocity.z)
	_roll_ball_visual(Vector2(step.x, step.z).length())
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var collider := collision.get_collider()
		if collider is MayoPlayer:
			var player := collider as MayoPlayer
			var id := player.get_instance_id()
			# 닿은 사람은 누구든 지나간다: 맞고 쓰러진 사람 앞에 공이 서 있지 않는다.
			_ball_pass(player)
			if _ball_hit_cooldown.has(id):
				continue
			_ball_hit_cooldown[id] = 1.0
			if _ball_ignores(player):
				continue
			player.apply_enemy_impact(_ball_velocity, 9.0, 3.0)
			if player.can_slip():
				player.begin_slip()
		elif collider is StaticBody3D and collision.get_normal().y < 0.5:
			# A wall, a crate, a truck: not the floor. It bursts here.
			_burst_request = global_position
			_retire_ball()
			return


func _retire_ball() -> void:
	for index in range(_ball_passes.size() - 1, -1, -1):
		_ball_release(index)
	_ball_live = false
	_ball_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	contamination.clear()
	global_position = BALL_PARK


## Rolled from `from` along `direction`, on the ground. Authority only.
func launch(from: Vector3, direction: Vector3) -> void:
	if not authority:
		return
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.000001:
		return
	var ground: float = terrain_height.call(from) if terrain_height.is_valid() else 0.0
	global_position = Vector3(from.x, ground + stand_height() + 0.035, from.z)
	_ball_velocity = flat.normalized() * BALL_SPEED
	_ball_live = true
	_ball_left = BALL_LIFETIME
	_ball_hit_cooldown.clear()
	fall_angle = 0.0
	facing_yaw = atan2(-flat.x, -flat.z)
	_rolling_fruit.reset()
	_apply_pose()


func stop_ball_in_water() -> void:
	if _ball_live:
		_burst_request = global_position
		_retire_ball()


func is_ball_live() -> bool:
	return _ball_live


## Where a ball asked to burst, or INF; cleared on being asked.
func take_burst_request() -> Vector3:
	var at := _burst_request
	_burst_request = Vector3.INF
	return at


## Whom the spitter wants spat at, or null; cleared on being asked.
func take_spit_request() -> MayoPlayer:
	var target := _spit_request
	_spit_request = null
	return target if target != null and is_instance_valid(target) else null


## `required` is false for the rusher, whose rig has a different set of clips:
## a missing one there is a fallback, not a fault.
func _find_animation(suffix: String, required := true) -> StringName:
	if _animation_player == null:
		return &""
	for animation in _animation_player.get_animation_list():
		if String(animation).to_lower().ends_with(suffix.to_lower()):
			return animation
	if required:
		push_error("Hamburger monster is missing the %s animation" % suffix)
	return &""


func _play_animation(animation: StringName) -> void:
	if _animation_player == null or animation.is_empty():
		return
	if _animation_player.current_animation != animation \
			or not _animation_player.is_playing():
		_animation_player.play(animation)


func _set_locomotion_animation(moving: bool) -> void:
	if not is_alive() or _attack_animation_active:
		return
	if moving:
		_play_animation(_walk_animation)
		return
	_play_animation(_idle_animation)


## The little rushers deal damage on contact. Let the approach drive their
## wind-up, so the anticipation costs no extra range or combat time.
func _prepare_contact(target: MayoPlayer, walking: bool) -> void:
	_contact_prep = 0.
	if not walking or _contact_cooldown>0. or not is_instance_valid(target) \
			or _windup>0. or _attack_animation_active or _tomatina_contact_left>0.:
		return
	if kind != EnemyKind.MOLDY_TOAST_RUSHER and not (_tomatina_rig and _tomatina_rig.has_clip(&"Prepare")):
		return
	var gap := target.global_position-global_position
	gap.y = 0.
	var distance := gap.length()-radius-_target_radius(target)-contact_reach
	var approach := clampf(move_speed*.19,.55,1.72)
	if distance >= approach or velocity.dot(gap)<=0. or not _reaches_height(target):
		return
	_contact_prep = 1.-smoothstep(0.,approach,distance)
	if near_visuals and kind == EnemyKind.MOLDY_TOAST_RUSHER and _animation_player:
		if _animation_player.assigned_animation != _attack_animation:
			_animation_player.play(_attack_animation)
		_animation_player.seek(.355*_contact_prep,true)
		_animation_player.pause()


func _play_attack_animation() -> void:
	_contact_prep = 0.
	if _tomatina_rig != null and _tomatina_rig.has_clip(&"Contact"):
		_tomatina_contact_left = TomatinaEnemyRig.FOLLOW_THROUGH
		if near_visuals:
			_tomatina_rig.sample(&"Contact", 0.0)
	if _fry_visual != null:
		_fry_visual.play_slam(attack_lock_seconds)
	if _produce_player and kind == EnemyKind.CAPRESE_CRAWLER and _produce_player.current_animation != &"Act":
		_produce_player.play(&"Act",.055,1.65)
		_produce_player.seek(13./24.)
	if _animation_player == null or _attack_animation.is_empty():
		return
	_attack_animation_active = true
	# A new attack restarts the hand-slam wind-up from its readable first pose.
	_animation_player.stop()
	_animation_player.speed_scale = 1.
	_animation_player.play(_attack_animation)
	if kind == EnemyKind.MOLDY_TOAST_RUSHER:
		_animation_player.seek(.36,true)


## Returns the victim only on the hand-slam contact frame. Leaving the authored
## reach during the wind-up makes the clearly telegraphed attack miss.
func _advance_pending_attack(delta: float) -> MayoPlayer:
	if _attack_target == null:
		return null
	_attack_impact_left = maxf(_attack_impact_left - delta, 0.0)
	if _attack_impact_left > 0.0:
		return null
	var victim := _attack_target
	_attack_target = null
	if not is_instance_valid(victim):
		return null
	var reach := radius + _target_radius(victim) + contact_reach
	return victim if _contact_gap(victim).length() <= reach and _refuge_contact_clear(victim) else null


## Flat, from where this body strikes to the player's middle. A crawler is four
## metres of capsule lying down: measured from its middle, its head was against
## the player and still two metres out of reach. Its tail does not bite.
func _contact_gap(player: MayoPlayer) -> Vector3:
	var gap := player.global_position - global_position
	gap.y = 0.0
	if kind == EnemyKind.CAPRESE_CRAWLER:
		var ahead := -global_basis.z
		gap -= ahead * clampf(gap.dot(ahead), 0.0, CRAWLER_HALF_SPINE)
	return gap


func _refuge_contact_clear(player: MayoPlayer) -> bool:
	if nav == null or nav.refuge_doors.is_empty():
		return true
	var from_room := nav.refuge_at(global_position)
	var to_room := nav.refuge_at(player.global_position)
	return from_room == to_room or _has_clear_shot(player, global_position)


func _play_death_animation() -> void:
	_attack_animation_active = false
	if _produce_player:
		_produce_player.stop()
	if _fry_visual:
		_fry_visual.set_process(false)
	if _visual_root:
		for view: MeshInstance3D in _visual_root.find_children("*","MeshInstance3D",true,false):
			if view.get_meta(CastMotion.LAYER,"") == "accent":
				view.hide()
	if _tomatina_rig != null:
		_tomatina_rig.reset_pose()
	_attack_lock_left = 0.0
	_attack_target = null
	_attack_impact_left = 0.0
	# `fall_angle` turns the gameplay body, its colliders and the visual together.
	# The imported Death clip also translates, rotates and scales the Body bone
	# and throws both arms elsewhere. Playing both made the visible corpse fall a
	# second time inside its already-fallen collision body, so a new hit was
	# recorded at the collider and drawn metres away on the animated mesh.
	#
	# Stop every animation write and put the rig back in the same rest pose its
	# fixed colliders and contamination projection were authored from; the
	# procedural node fall supplies the whole death motion and travels over the
	# network as `fall_angle`.
	if _animation_player != null:
		_animation_player.speed_scale = 1.0
		_animation_player.stop()
	# There is deliberately **no Death clip lookup**. The imported one rocks the
	# body 40 degrees to its own left and stops there, never reaching the floor,
	# while translating and scaling the Body bone -- so played over the node
	# fall it toppled the corpse a second time inside its already-toppled
	# collider, and a hit recorded at the collider was drawn metres away on the
	# mesh. The node fall is the whole death motion.
	if _visual_root != null and _tomatina_rig == null:
		for node in _visual_root.find_children("*", "Skeleton3D", true, false):
			(node as Skeleton3D).reset_bone_poses()


func _on_animation_finished(animation: StringName) -> void:
	if animation == _idle_animation or animation == _walk_animation:
		var moving := Vector2(velocity.x, velocity.z).length_squared() > 0.000001
		_set_locomotion_animation(moving)
		return
	if animation != _attack_animation:
		return
	_attack_animation_active = false
	var moving := Vector2(velocity.x, velocity.z).length_squared() > 0.000001
	_set_locomotion_animation(moving)


## Index of the torso in `_bones()`. It is what the body comes to rest on, so
## its radius is the one measurement the fall needs back out of the skeleton.
const BONE_NAMES := ["BottomBun", "Fillings", "TopBun", "ArmLeft", "ArmRight",
	"HandLeft", "HandRight"]
## Flat on its back: a quarter turn from standing.
const FLAT := TAU * 0.25

## The body, in its own space: y runs from -height/2 at the soles to +height/2
## at the crown, and x is its right.
##
## Measured off the crawler's rest rig in body space, in source units -- see
## `MODEL_SOURCE_SIZE` -- with y running up from the soles. Three stacked discs
## are the bun, the fillings and the bun; a capsule per side is the arm from the
## shoulder to the forearm, and another the hand out to the fingertips, which
## is where the model is widest.
##
## `kind` is "disc" (a cylinder: centre, radius, height) or "limb" (a capsule:
## two ends and a radius). A burger tier needs the cylinder -- a capsule wide
## enough to be a bun is also that tall.
##
## Nothing here reaches below the soles: a hand capsule's radius extends past
## its endpoint, so each hand lies at its own radius above the floor and its
## underside rests exactly on it. Lower, and CharacterBody3D is pushed up off
## the street by its own collider and the whole monster hovers. The hands run
## straight out along x rather than following the slight slant of the forearm,
## so that their boxes are exact: a tilted capsule's bounding box reaches
## below the capsule and past its fingertips, and both the floor check and the
## mask-matches-colliders check read the box.
func _bones() -> Array:
	var s := MODEL_SCALE_FACTOR
	var floor_y := -height * 0.5
	var stack := MODEL_BODY_RADIUS
	var arm_radius := 0.20 * s
	var hand_radius := 0.28 * s
	var up := func(y: float) -> float: return floor_y + y * s
	return [
		{"kind": "disc", "centre": Vector3(0.0, up.call(0.22), 0.0),
			"radius": stack * 0.97, "height": 0.44 * s},
		{"kind": "disc", "centre": Vector3(0.0, up.call(0.62), 0.0),
			"radius": stack, "height": 0.36 * s},
		{"kind": "disc", "centre": Vector3(0.0, up.call(1.05), 0.0),
			"radius": stack * 0.93, "height": 0.50 * s},
		{"kind": "limb", "a": Vector3(-0.72 * s, up.call(0.55), 0.43 * s),
			"b": Vector3(-1.48 * s, up.call(0.43), 0.17 * s), "radius": arm_radius},
		{"kind": "limb", "a": Vector3(0.72 * s, up.call(0.55), 0.43 * s),
			"b": Vector3(1.48 * s, up.call(0.43), 0.17 * s), "radius": arm_radius},
		{"kind": "limb", "a": Vector3(-1.48 * s, floor_y + hand_radius, -0.14 * s),
			"b": Vector3(-(MODEL_SOURCE_SIZE.x * 0.5 - 0.28) * s, floor_y + hand_radius, -0.14 * s),
			"radius": hand_radius},
		{"kind": "limb", "a": Vector3(1.48 * s, floor_y + hand_radius, -0.14 * s),
			"b": Vector3((MODEL_SOURCE_SIZE.x * 0.5 - 0.28) * s, floor_y + hand_radius, -0.14 * s),
			"radius": hand_radius},
	]


## The half-width the unwrap wraps the body around, and what `contact_reach` is
## measured beyond: the widest the burger gets, which is the patty, not a
## shoulder and not the arms.
func _body_radius() -> float:
	return MODEL_BODY_RADIUS


## Every bone's capsule baked into one mesh, in the body's space. Baked rather
## than parented: the shader reads `VERTEX`, which is the mesh's own space, so a
## part left sitting on its own node transform would unwrap about its own centre
## and slide its share of the stain.
func _welded_mesh(bones: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for bone in bones:
		var arrays: Array
		var placement: Transform3D
		if bone["kind"] == "disc":
			var disc := CylinderMesh.new()
			disc.top_radius = bone["radius"]
			disc.bottom_radius = bone["radius"]
			disc.height = bone["height"]
			disc.radial_segments = 16
			disc.rings = 1
			arrays = disc.get_mesh_arrays()
			placement = Transform3D(Basis(), bone["centre"])
		else:
			var span: Vector3 = bone["b"] - bone["a"]
			var capsule := CapsuleMesh.new()
			capsule.radius = bone["radius"]
			capsule.height = span.length() + bone["radius"] * 2.0
			capsule.radial_segments = 12
			capsule.rings = 6
			arrays = capsule.get_mesh_arrays()
			placement = Transform3D(_aligned_basis(span), (bone["a"] + bone["b"]) * 0.5)
		var offset := vertices.size()
		for vertex in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			vertices.push_back(placement * vertex)
		for normal in arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array:
			normals.push_back(placement.basis * normal)
		for index in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			indices.push_back(index + offset)

	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return mesh


## Orthonormal basis whose +y runs along `span`, which is the axis a capsule is
## built on. Right-handed, so the baked normals and winding stay the way the
## capsule generated them.
func _aligned_basis(span: Vector3) -> Basis:
	if span.length_squared() < 0.0000001:
		return Basis()
	var y_axis := span.normalized()
	var reference := Vector3.FORWARD if absf(y_axis.z) < 0.9 else Vector3.RIGHT
	var x_axis := reference.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, x_axis.cross(y_axis))


## A fraction of whatever the players walk at, rather than a speed of its own:
## the interesting number is how it compares to the player, and that stays true
## if the player's speed is retuned.
func match_player_speed(walk_speed: float, fraction: float) -> void:
	move_speed = walk_speed * fraction


## Standing height off the floor, for dropping one in without burying it.
func stand_height() -> float:
	return height * 0.5


func is_alive() -> bool:
	return health > 0.0


## Takes the body out of the world without freeing it. The index still
## addresses it, the packet still carries it, the sauce on it is still
## counted; but nothing is drawn, nothing walks into it and no stream finds
## it. For a tomato that burst: what is left of it is drawn by the world as
## `TomatoDebris`, in pieces, where it fell.
func vanish() -> void:
	collision_layer = 0
	if _visual_root != null and _fuse_progress < 0.0:
		_visual_root.visible = false
	# 케첩 덩어리(`KetchupDollop`)는 그림 뿌리가 아니라 몸에 직접 붙어 있어서, 따로 숨기지 않으면
	# 몸이 사라진 자리의 허공에 그대로 떠 있었다(2026-12-14).
	clear_ketchup()
	var body := get_node_or_null("Body") as CollisionShape3D
	if body != null:
		body.set_deferred("disabled", true)
	if kind == EnemyKind.TOMATO_GRUNT:
		var flank := get_node_or_null("MantleFlank") as CollisionShape3D
		if flank != null:
			flank.set_deferred("disabled", true)
	vanished = true


func show_tomatina_fuse(progress: float) -> void:
	if _tomatina_rig == null or not _tomatina_rig.has_clip(&"Fuse"):
		return
	_fuse_progress = progress
	_visual_root.visible = progress >= 0.0
	_tomatina_rig.set_pulsing(progress >= 0.0 and near_visuals)
	if progress >= 0.0 and near_visuals:
		_tomatina_rig.sample(&"Fuse", progress)


func health_fraction() -> float:
	return clampf(health / maxf(max_health, 0.001), 0.0, 1.0)


## A strand point landed on it. Returns true if that was the hit that killed it,
## so the world can take it out of the fight in one place rather than polling.
## `from` is where the hit came from, so a killing one can turn the body to face
## it. `Vector3.INF` means "not stated", which is what the checks that call this
## without a shooter pass.
func take_sauce_hit(from := Vector3.INF, damage := -1.0) -> bool:
	if not is_alive():
		return false
	# A bowled tomato wears the sauce and is not hurt by it: it is a thing
	# thrown at you, not a thing to fight.
	if kind == EnemyKind.TOMATO_BALL:
		return false
	_request_simulation_wake()
	var before := health
	health = maxf(health - (damage if damage >= 0.0 else sauce_damage_per_hit), 0.0)
	note_damage(before - health)
	# Being hit is being told where you are, whatever the range says.
	if sauce_alerts and not _player_detection_blocked:
		_alerted = true
		if staged_senses and from != Vector3.INF:
			_last_seen = from
			_memory_left = 2.0
	if is_alive():
		_note_flinch()
		return false
	# Turned to face whoever landed the last hit, so the topple -- which is
	# always onto its own back -- takes it away from them rather than in
	# whatever direction it happened to be walking. Done before the pivot is
	# taken, since the pivot is read off the pose.
	if from != Vector3.INF:
		var away := Vector3(from.x - global_position.x, 0.0, from.z - global_position.z)
		if away.length_squared() > 0.000001:
			facing_yaw = atan2(-away.x, -away.z)
	# The soles it is standing on, on the ground: the line it goes over.
	_fall_pivot = global_position - Vector3.UP * (height * 0.5)
	# A flinch under way is abandoned rather than finished: it is going over now.
	# Its tilt comes off the visual too, before the body is measured below.
	_flinch_left = 0.0
	_set_visual_pitch(0.0)
	_settled_for = 0.0
	_rested = false
	_play_death_animation()
	# Grunts disappear or play a fuse. Neither uses the fallen body's bounds.
	if kind == EnemyKind.TOMATO_GRUNT:
		return true
	# Measured after the rig is back in its rest pose, which is what it falls in.
	var thickness := _measure_rest_thickness()
	if thickness > 0.0:
		_rest_radius = thickness
	return true


## Books health that has just come off against whoever is hitting.
func note_damage(amount: float) -> void:
	if amount > 0.0 and hurt_by != 0:
		damage_by[hurt_by] = float(damage_by.get(hurt_by, 0.0)) + amount


## Whether `from` is behind this body: outside the half of the street it is
## looking down, with a margin, so a hit from square on its flank is not one.
func is_behind(from: Vector3) -> bool:
	var toward := Vector3(from.x - global_position.x, 0.0, from.z - global_position.z)
	if toward.length_squared() < 0.000001:
		return false
	var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
	return toward.normalized().dot(forward) < -0.35


## True if this hit crossed a threshold, having started the flinch if it did.
##
## Contamination is counted **up** -- 0 clean, 1 ruined -- so the list reads the
## way the designer wrote it. `health` runs the other way, which is why this is
## one minus the health fraction rather than the fraction itself.
##
## Several thresholds crossed by one hit still start one flinch: `_flinch_crossed`
## walks to the last one passed rather than firing per step.
func _note_flinch() -> bool:
	if flinch_thresholds.is_empty():
		return false
	var soiled := 1.0 - health_fraction()
	var crossed := _flinch_crossed
	while crossed < flinch_thresholds.size() and soiled >= flinch_thresholds[crossed]:
		crossed += 1
	if crossed == _flinch_crossed:
		return false
	_flinch_crossed = crossed
	_flinch_left = flinch_seconds
	return true


## Sauce is landing on it from `from`, so it is pushed away from there.
##
## Set rather than accumulated: every one of the stream's points would otherwise
## pile onto the last, and the shove would depend on the frame rate and the
## point density rather than on whether the stream is on the body. Refreshed
## while it is being hit and decaying the moment it is not is the whole effect.
##
## `strength` is how much of the full shove this hit is worth, 0 to 1. The world
## works it out from how many players are on this body at once -- see
## `shove_needs_party`.
##
## Authority only -- the position it moves is what travels.
func take_shove(from: Vector3, strength := 1.0) -> void:
	if not authority or not is_alive() or undying:
		return
	var away := Vector3(global_position.x - from.x, 0.0, global_position.z - from.z)
	if away.length_squared() < 0.000001:
		return
	_request_simulation_wake()
	# Set from whoever landed the hit, so a body being hosed from two sides is
	# pushed by whichever stream reached it last. At 187 landings a second that
	# alternates fast enough to average out into the middle of them.
	if _pressure_left <= 0.0:
		_contact_kick_left = 0.14
	_pressure_left = 0.14
	_shove = away.normalized() * shove_speed * clampf(strength, 0.0, 1.0)


## A blast went off at `from` and threw it back at `speed` metres a second.
##
## **An impulse, where `take_shove` is a pressure.** The stream sets its shove
## every landing and lets go the moment it comes off; a blast happens once, so
## this is given once and runs itself down over `BLAST_PUSH_SECONDS` -- about
## `speed * BLAST_PUSH_SECONDS / 2` metres for a minion, half that for a heavy,
## and nothing at all for the boss, whose patterns are placed.
##
## It also knocks a brute out of its charge, wind-up included. Returns whether
## the body was actually thrown. Authority only -- the position travels.
func take_blast(from: Vector3, speed: float) -> bool:
	if not authority or not is_alive() or tutorial_trapped or _attack_lock_left > 0.0:
		return false
	# A scarecrow stays on its post whatever goes off beside it.
	if undying:
		return false
	var share := blast_push_share()
	if share <= 0.0 or speed <= 0.0:
		return false
	var away := Vector3(global_position.x - from.x, 0.0, global_position.z - from.z)
	if away.length_squared() < 0.000001:
		return false
	_request_simulation_wake()
	_blast_push = away.normalized() * speed * share
	_blast_push_decay = _blast_push.length() / BLAST_PUSH_SECONDS
	if kind == EnemyKind.TOMATO_BRUTE and (_charge_left > 0.0 or _windup > 0.0):
		_charge_left = 0.0
		_windup = 0.0
		_charge_cooldown = BRUTE_CHARGE_COOLDOWN
	return true


## How much of a blast's throw this body takes: all of it for a minion, half
## for a heavy, none for the boss or for a bowled tomato.
func blast_push_share() -> float:
	if kind == EnemyKind.PRESS_KING or kind == EnemyKind.TOMATO_BALL:
		return 0.0
	return 1.0 if grade == Grade.MINION else 0.5


## Whether it has noticed a player and is coming for them.
func push_for_escape(source: MayoPlayer, direction: Vector3) -> void:
	open_escape_clearance(source)
	_escape_left = 0.30
	_escape_push = direction * 7.0
	_contact_cooldown = maxf(_contact_cooldown, 0.65)
	_contact_kick_left = 0.14


func open_escape_clearance(source: MayoPlayer) -> void:
	_request_simulation_wake()
	_clear_escape_collision()
	_escape_source = source
	add_collision_exception_with(source)
	source.add_collision_exception_with(self)
	_escape_collision_left = 0.45
	_update_enemy_frame_processing()


func _update_escape_clearance(delta: float) -> void:
	if _escape_collision_left > 0.0:
		_escape_collision_left = maxf(0.0, _escape_collision_left - delta)
		if _escape_collision_left <= 0.0:
			_clear_escape_collision()


func _clear_escape_collision() -> void:
	if is_instance_valid(_escape_source):
		remove_collision_exception_with(_escape_source)
		_escape_source.remove_collision_exception_with(self)
	_escape_source = null


func _perceive(targets: Array, delta: float, target_load: Dictionary) -> MayoPlayer:
	sense_left -= delta
	_memory_left = maxf(0.0, _memory_left - delta)
	if sense_left <= 0.0 and (targets.is_empty() or nav == null \
			or nav.spend_enemy_work(StreetNav.EnemyWork.SENSE)):
		sense_left = 0.10
		var previous := _visible_target
		var limit := give_up_range if _alerted else sight_range
		var timed := nav != null and nav.measure_enemy_work
		var started := Time.get_ticks_usec() if timed else 0
		var candidate := _choose_pursuit_target(targets, limit, target_load)
		if timed:
			nav.enemy_visibility_us += Time.get_ticks_usec() - started
		if candidate != previous:
			_noticed_for = 0.0
			if is_instance_valid(previous):
				var old_load := int(target_load.get(previous.peer_id, 0))
				target_load[previous.peer_id] = maxi(0, old_load - 1)
			if candidate != null:
				target_load[candidate.peer_id] = int(target_load.get(candidate.peer_id, 0)) + 1
		_visible_target = candidate
		if candidate != null:
			var distance := global_position.distance_to(candidate.global_position)
			_noticed_for += sense_left
			if horde_alert or _alerted or _noticed_for >= lerpf(0.12, 0.65, distance / limit):
				_alerted = true
				if not horde_alert:
					_last_seen = candidate.global_position
					_memory_left = 2.0
	if is_instance_valid(_visible_target) and _alerted \
			and _visible_target.state != MayoPlayer.State.DEAD:
		return _visible_target
	if _memory_left <= 0.0:
		_last_seen = Vector3.INF
		if _visible_target == null:
			_alerted = false
	return null


func _choose_pursuit_target(targets: Array, limit: float, target_load: Dictionary) -> MayoPlayer:
	var best: MayoPlayer
	var best_score := INF
	var eye := global_position + Vector3.UP * height * 0.30
	for target in targets:
		var player := target as MayoPlayer
		if not is_instance_valid(player) or player.state == MayoPlayer.State.DEAD:
			continue
		var distance_squared := global_position.distance_squared_to(player.global_position)
		if distance_squared > limit * limit:
			continue
		var distance := sqrt(distance_squared)
		var current := player == _visible_target
		var assigned := int(target_load.get(player.peer_id, 0)) - int(current)
		# Grunts favor a nearby player but ease off an already crowded target.
		# Keeping a small preference for the current target avoids jitter.
		var score := distance - (2.5 if current else 0.0)
		if kind == EnemyKind.TOMATO_GRUNT:
			score += float(clampi(assigned, 0, 8)) * 0.85
		if score >= best_score:
			continue
		if not horde_alert and not _has_clear_shot(player, eye, kind == EnemyKind.TOMATO_BRUTE):
			if nav == null or nav.refuge_doors.is_empty():
				continue
			var room := nav.refuge_at(player.global_position)
			var from_room := nav.refuge_at(global_position)
			if room < 0 or from_room == room \
					or nav.refuge_door_between(global_position, player.global_position, from_room, room, radius) == null:
				continue
		best = player
		best_score = score
	return best


func is_alerted() -> bool:
	return _alerted


func set_player_detection_blocked(blocked: bool) -> void:
	_player_detection_blocked = blocked
	if not blocked:
		return
	_visible_target = null
	_attack_target = null
	_last_seen = Vector3.INF
	_memory_left = 0.0
	_noticed_for = 0.0
	_alerted = false
	sense_left = 0.0


func needs_crowd_steering() -> bool:
	return not staged_senses or _alerted or _last_seen != Vector3.INF or is_instance_valid(bait)


## A flat annulus on the XZ plane: the ring itself, not a filled disc, so what
## is inside it stays readable.
static func _ring_mesh(ring_radius: float, thickness: float) -> ArrayMesh:
	const SEGMENTS := 72
	var vertices := PackedVector3Array()
	var inner := maxf(ring_radius - thickness * 0.5, 0.01)
	var outer := ring_radius + thickness * 0.5
	for step in SEGMENTS:
		var a := TAU * float(step) / float(SEGMENTS)
		var b := TAU * float(step + 1) / float(SEGMENTS)
		var a_in := Vector3(cos(a) * inner, 0.0, sin(a) * inner)
		var a_out := Vector3(cos(a) * outer, 0.0, sin(a) * outer)
		var b_in := Vector3(cos(b) * inner, 0.0, sin(b) * inner)
		var b_out := Vector3(cos(b) * outer, 0.0, sin(b) * outer)
		vertices.append_array([a_in, a_out, b_out, a_in, b_out, b_in])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_ring(ring_name: String, ring_radius: float, thickness: float,
		color: Color) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = ring_name
	ring.mesh = _ring_mesh(ring_radius, thickness)
	# **Independent of this node's own transform.** `_apply_pose` turns the
	# whole body -- flinching and toppling included -- and a ring parented
	# normally would roll over with it. `top_level` cuts it loose, and
	# `_process` puts it back on the ground under the body every frame.
	ring.top_level = true
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = material
	add_child(ring)
	return ring


func _refresh_sight_rings() -> void:
	if not is_inside_tree():
		return
	if not show_sight_rings:
		if _sight_ring != null:
			_sight_ring.queue_free()
			_sight_ring = null
		if _give_up_ring != null:
			_give_up_ring.queue_free()
			_give_up_ring = null
		return
	if _sight_ring == null:
		_sight_ring = _make_ring("SightRing", sight_range, 0.35, sight_ring_color)
	if _give_up_ring == null:
		_give_up_ring = _make_ring("GiveUpRing", give_up_range, 0.2, give_up_ring_color)


## The Tomatina rigs are sampled by gameplay and snapshots. Only smoothing
## and the optional range markers need a render-frame callback.
func _update_enemy_frame_processing() -> void:
	if is_inside_tree() and (kind == EnemyKind.TOMATO_GRUNT or _tomatina_rig != null):
		set_process(not authority and (_remote_position != Vector3.INF or _escape_collision_left > 0.0)
			or show_sight_rings)


func update_visual_distance(distance_squared: float, grunt_shadow_distance: float) -> void:
	var near := distance_squared <= 65.0 ** 2
	if near_visuals != near:
		near_visuals = near
		if _tomatina_rig != null:
			_tomatina_rig.set_pulsing(near and (is_alive() or _fuse_progress >= 0.0))
		_update_enemy_frame_processing()
	if _tomatina_rig != null and kind == EnemyKind.TOMATO_GRUNT:
		_tomatina_rig.set_shadow(distance_squared <= grunt_shadow_distance * grunt_shadow_distance)


func _interpolate_remote_position(delta: float) -> void:
	if global_position.distance_squared_to(_remote_position) < 0.000001:
		global_position = _remote_position
		_remote_position = Vector3.INF
	else:
		global_position = global_position.lerp(_remote_position, minf(delta * 24.0, 1.0))


func _process(delta: float) -> void:
	if not authority:
		if _remote_position != Vector3.INF:
			_interpolate_remote_position(delta)
		_update_escape_clearance(delta)
		_update_enemy_frame_processing()
	if not near_visuals and _sight_ring == null:
		return
	if _sight_ring == null:
		return
	# Flat on the ground under the body, whatever the body is doing. A little
	# clear of it so it does not fight the street for the same pixels.
	var under := Vector3(global_position.x, global_position.y - stand_height() + 0.06,
		global_position.z)
	_sight_ring.global_transform = Transform3D(Basis(), under)
	_give_up_ring.global_transform = Transform3D(Basis(), under)
	# Lit up while it is actually coming for someone, so the two states can be
	# told apart at a glance.
	var tint := sight_ring_color
	tint.a = sight_ring_color.a if _alerted else sight_ring_color.a * 0.45
	(_sight_ring.material_override as StandardMaterial3D).albedo_color = tint


## True while it is rocking back from a threshold. The world asks so it can send
## the camera shake to whoever is hitting it.
func is_flinching() -> bool:
	return _flinch_left > 0.0


func is_attack_locked() -> bool:
	return _attack_lock_left > 0.0


## Rocks back and recovers, writing `fall_angle` -- which is why nothing is
## added to the state packet for it. A half-sine: away from upright and back,
## reaching the full angle in the middle rather than at the end.
func _advance_flinch(delta: float) -> void:
	if _flinch_left <= 0.0 and _pressure_left <= 0.0 and _pressure_pose < 0.0001 \
			and _contact_kick_left <= 0.0 and absf(fall_angle) < 0.0001:
		return
	_pressure_left = maxf(_pressure_left - delta, 0.0)
	_pressure_pose = lerpf(_pressure_pose, 1.0 if _pressure_left > 0.0 else 0.0,
		1.0 - exp(-delta / 0.07))
	_contact_kick_left = maxf(_contact_kick_left - delta, 0.0)
	var contact := sin((1.0 - _contact_kick_left / 0.14) * PI) if _contact_kick_left > 0.0 else 0.0
	_flinch_left = maxf(_flinch_left - delta, 0.0)
	var through := 1.0 - _flinch_left / maxf(flinch_seconds, 0.001)
	var flinch := deg_to_rad(flinch_degrees) * sin(through * PI)
	# A brief first-contact recoil, then a restrained lean under sustained pressure.
	# This shares the replicated pose and never stops chasing or contact attacks.
	var tomato := kind in [EnemyKind.TOMATO_GRUNT, EnemyKind.TOMATO_BRUTE, EnemyKind.KETCHUP_SPITTER]
	fall_angle = maxf(flinch, deg_to_rad(8.0 if tomato else 5.0) * contact) + deg_to_rad(4.0 if tomato else 2.5) * _pressure_pose
	_apply_pose()


## Goes over backwards about its own feet. The feet stay where they were planted
## and the body swings up and back over them, so it lands on its back with its
## soles still on the spot it died on -- rather than rotating about its middle,
## which drives its head through the floor and slides its feet out behind it.
##
## The extra lift is what keeps it resting on the ground rather than sunk into
## it: standing, the body's centre is half its height above the soles; flat, it
## is the torso's own thickness above them, and the sine carries it between the
## two in step with the rotation.
func _advance_fall(delta: float) -> void:
	# Past the ground: the one small bounce, and then still.
	if _settled_for > 0.0 or fall_angle >= FLAT:
		_settled_for += delta
		if _settled_for >= fall_bounce_seconds or fall_bounce <= 0.0:
			fall_angle = FLAT
			_apply_pose()
			_settle_onto_ground()
			return
		# Back off the floor and settle again, once. A half sine, so it leaves
		# the ground and returns to it rather than stopping partway.
		var through := _settled_for / maxf(fall_bounce_seconds, 0.001)
		fall_angle = FLAT - FLAT * fall_bounce * sin(through * PI)
		_apply_pose()
		return
	# Fast off the mark and slowing into the floor, rather than the constant
	# rate this turned at before: a body going over accelerates under its own
	# weight at first, and what sells the landing is that it arrives quickly.
	var rate := FLAT / maxf(fall_duration, 0.01)
	var through_fall := fall_angle / FLAT
	fall_angle = minf(fall_angle + rate * (1.6 - 0.9 * through_fall) * delta, FLAT)
	if fall_angle >= FLAT:
		_settled_for = 0.0001
	_apply_pose()


## Walks the body forward by the ground actually covered rather than by the clock.
##
## A monster slowed down or shoved takes shorter steps rather than the same steps
## faster -- its feet stay with the floor instead of skating over it. The clip is
## scaled by the same measure, for the same reason.
func _advance_gait(step: Vector3, walking: bool, delta: float) -> void:
	var covered := Vector2(step.x, step.z).length()
	_ground_covered += covered
	if kind == EnemyKind.KETCHUP_SPITTER and authority and is_alive() and near_visuals:
		_spit_performance()
	if _tomatina_rig != null and kind != EnemyKind.BOWLING_TOMATO and is_alive():
		if authority:
			_tomatina_contact_left = maxf(0.0, _tomatina_contact_left - delta)
		if near_visuals:
			_sample_tomatina_gait(walking and covered > 0.001,delta)
	if _fry_visual != null:
		_fry_visual.set_motion(_ground_covered, walking and _attack_lock_left <= 0.0)
	if _animation_player != null and not _attack_animation_active and is_alive():
		# The clip keeps pace with the ground too: at a standstill it idles at
		# its own rate, and walking it runs at the share of full speed the
		# monster is actually managing.
		var pace := 1.0
		if walking and move_speed > 0.01:
			pace = clampf(covered / maxf(delta, 0.0001) / move_speed, 0.25, 2.0)
			if kind == EnemyKind.MOLDY_TOAST_RUSHER:
				pace = clampf(pace * 2.6, 0.25, 3.0)
		_animation_player.speed_scale = pace


func _sample_tomatina_gait(walking: bool, delta := 0.) -> void:
	if kind == EnemyKind.TOMATO_BRUTE:
		var charging := is_charging() if authority else _remote_brute_charging
		if charging:
			_tomatina_rig.sample(&"Charge", fposmod(_ground_covered / (radius * 2.4), 1.0))
			return
		if _windup > 0.0:
			_tomatina_rig.sample(&"Windup", clampf(1.0 - _windup / SPECIAL_WINDUP, 0.0, 1.0))
			return
	if _tomatina_contact_left > 0.0:
		_tomatina_rig.sample(&"Contact", 1.0 - _tomatina_contact_left / TomatinaEnemyRig.FOLLOW_THROUGH)
	elif _contact_prep > 0. and _tomatina_rig.has_clip(&"Prepare"):
		_tomatina_rig.sample(&"Prepare", _contact_prep)
	elif walking:
		var clip := &"Lumber" if kind == EnemyKind.TOMATO_BRUTE else &"Crawl"
		var stride := (1.8 if kind == EnemyKind.TOMATO_BRUTE else 2.05) * radius
		_tomatina_rig.sample(clip, fposmod(_ground_covered / stride + _gait_phase, 1.0))
	else:
		_tomatina_rig.rest(delta)


## Writes `facing_yaw` and `fall_angle` onto the node. The yaw is applied first
## and the topple second, so the topple is about the body's own right axis --
## it falls onto its own back whichever way it happened to be looking.
func _apply_pose() -> void:
	# **Alive, not `fall_angle <= 0`.** A flinch turns `fall_angle` too, and the
	# pivot below is the spot the feet were planted on when it *died* -- unset
	# while it is still up. Branching on the angle sent a flinching body to the
	# world origin, because that is where an unset pivot is.
	if is_alive():
		# Standing, only the yaw goes on the body; the flinch's tilt goes on
		# the visual alone. Tilting the node tilts its colliders with it, and a
		# cylinder or a disc turned about its own middle puts its lower rim
		# through the floor -- `move_and_slide` then shoves the body up out of
		# it. That is how the bowler and the spitter came to hop 15 cm into the
		# air on every flinch (and dip on every first contact of the stream),
		# while the sphere-shaped grunts, which look the same from any angle,
		# stayed put.
		global_transform = Transform3D(Basis(Vector3.UP, facing_yaw), global_position)
		_set_visual_pitch(fall_angle)
		return
	# Toppling, the whole body goes over, colliders and all: that is what makes
	# a corpse a wall. The visual's own tilt is put back first so the angle is
	# not applied twice.
	_set_visual_pitch(0.0)
	var pose := Basis(Vector3.UP, facing_yaw) * Basis(Vector3.RIGHT, fall_angle)
	global_transform = Transform3D(pose, _fall_pivot
		+ pose.y * (height * 0.5)
		+ Vector3.UP * (_rest_radius * sin(fall_angle)))


## Tilts the visual about the body's own origin by `angle` -- forwards and
## back, the flinch's axis -- on top of whatever transform its builder gave it,
## so the look is exactly what tilting the whole node used to give without the
## colliders coming along. Nothing is touched while the angle stays at zero,
## which is what leaves the bowled tomato alone: `_advance_ball` rolls its
## visual itself, and it is never flinched.
func _set_visual_pitch(angle: float) -> void:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return
	if absf(angle - _visual_pitch) < 0.000001:
		return
	if not _visual_rest_known:
		_visual_rest = _visual_root.transform
		_visual_rest_known = true
	_visual_pitch = angle
	_visual_root.transform = Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO) * _visual_rest


## Drops the settled body onto the ground: lifts it until nothing of it is
## through the floor, lowers it until something of it touches.
##
## The topple is an arc about the feet with an allowance for the body's
## thickness, which is right on flat ground and wrong everywhere else -- a body
## that dies on a kerb, on a ramp or half under a stall counter arrives with
## part of itself inside the geometry. So once it is down, every mesh of the
## visual is dropped onto whatever is under its lowest point and the **whole
## node** is moved by the worst of them.
##
## Off the visual, not off a bone table. This used to read the hamburger's
## `_bones()` -- for every kind of enemy, at the hamburger's scale -- and so
## held every corpse with its centre 4.5 m up: a toast slice floated four
## metres over the street, and the burger itself, two metres thicker in the
## table than in the mesh, hung above its own shadow. The meshes are what the
## player sees resting on the ground, so they are what is measured.
##
## The node, not the mesh. Lifting the mesh alone is what put the visible body
## somewhere the collider was not, which is the fault the death animation was
## taken out for; the colliders and the contamination unwrap are authored
## against this node's own transform and have to move with it.
##
## Authority only, and it changes `global_position`, which is already in the
## state packet -- so every peer gets the corrected pose without anything new
## being sent. Runs until the body is found at rest, then not again.
func _settle_onto_ground() -> void:
	if not authority or _rested or not is_inside_tree():
		return
	var world_3d := get_world_3d()
	if world_3d == null:
		return
	var space := world_3d.direct_space_state
	var worst := -INF
	for mesh_instance in _visual_meshes():
		var aabb: AABB = mesh_instance.get_aabb()
		var lowest := Vector3.INF
		for corner in 8:
			var point: Vector3 = mesh_instance.global_transform * aabb.get_endpoint(corner)
			if point.y < lowest.y:
				lowest = point
		# Cast from inside the body, level with the mesh's centre, so a point
		# already through the floor still finds the surface it is through.
		var centre: Vector3 = mesh_instance.global_transform * aabb.get_center()
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(lowest.x, maxf(centre.y, lowest.y), lowest.z),
			lowest - Vector3.UP * height)
		query.collide_with_areas = false
		# The ground is the street, not whoever is standing in it. A body dies
		# next to the player who killed it as often as not, and a ray that
		# stopped at their shoulder would lay the corpse across their head.
		var exclude: Array[RID] = [get_rid()]
		var hit := {}
		for _attempt in 6:
			query.exclude = exclude
			hit = space.intersect_ray(query)
			if hit.is_empty() or not (hit.collider is CharacterBody3D):
				break
			exclude.append((hit.collider as CollisionObject3D).get_rid())
		if hit.is_empty():
			continue
		# Positive when the mesh's underside is through the surface.
		worst = maxf(worst, (hit.position.y as float) - lowest.y)
	if worst == -INF:
		return
	var lift := worst + ground_clearance
	if absf(lift) < 0.0005:
		_rested = true
		return
	global_position += Vector3.UP * lift
	_fall_pivot += Vector3.UP * lift


## Every mesh of the visual, whatever built it -- an imported GLB or the Fry
## Stalker's primitives.
func _visual_meshes() -> Array:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return []
	return _visual_root.find_children("*", "MeshInstance3D", true, false).filter(
		func(view: Node) -> bool: return not CastMotion.is_decoration(view))


## How far the visual reaches behind the node, along its local +Z: the body goes
## over onto its back, so this is the thickness it lands on, and what
## `_apply_pose` lifts the centre by as it goes. Measured rather than written
## down, because written down it was wrong: the hamburger's nominal 4.5 m was
## its old bone table at 5x, and the mesh is 2.3 m -- so the centre *rose* 1.6 m
## in the middle of the fall and came to rest in the air. Returns 0 when there
## is nothing to measure, and the nominal figure stands.
func _measure_rest_thickness() -> float:
	if not is_inside_tree():
		return 0.0
	var into_body := global_transform.affine_inverse()
	var deepest := 0.0
	for mesh_instance in _visual_meshes():
		var to_body: Transform3D = into_body * mesh_instance.global_transform
		var aabb: AABB = mesh_instance.get_aabb()
		for corner in 8:
			deepest = maxf(deepest, (to_body * aabb.get_endpoint(corner)).z)
	return deepest


## **One more layer of ketchup, if enough time has passed for one.** Returns true
## on the stack that makes it go off; the caller owns what that means, because an
## explosion is a thing that happens to the world rather than to this body.
##
## Rate-limited by time rather than counted per hit, for the reason the floor's
## coats are: a stream lands a hundred points a second on whatever it is pointed
## at, so per hit would set a body off in a tenth of a second and the number six
## would mean nothing.
func soak_ketchup(now: float) -> bool:
	if not is_alive():
		return false
	if now - _ketchup_at < ketchup_stack_seconds:
		return false
	_ketchup_at = now
	ketchup_stacks += 1
	return ketchup_stacks >= ketchup_burst_stacks


## The body went off: the sauce on it is spent.
func clear_ketchup() -> void:
	var dollop := get_node_or_null("KetchupDollop") as MeshInstance3D
	if dollop != null:
		dollop.hide()
	ketchup_stacks = 0
	_ketchup_at = -1000.0


## **Mustard drags a monster the way it drags a player**, and for the same
## reason it is one drag rather than two: hit and standing in it do not multiply.
func mustard_factor() -> float:
	if mustard_slow > 0.0 or in_mustard:
		return mustard_slow_scale
	return 1.0


## A mustard hit landed on this body.
func splash_mustard() -> void:
	mustard_slow = mustard_slow_seconds


func paint_mayo(world_position: Vector3, world_normal: Vector3,
		kind := ContaminationGrid.KIND_MAYO, brush := ContaminationGrid.BRUSH_POOL) -> Vector2i:
	if contamination == null:
		return Vector2i(-1, -1)
	return contamination.paint_mayo(world_position, world_normal, kind, brush)


func paint_mayo_cell(cell: Vector2i, kind := ContaminationGrid.KIND_MAYO,
		brush := ContaminationGrid.BRUSH_POOL) -> void:
	if self.kind == EnemyKind.TOMATO_BALL and global_position.y < -40.0:
		return
	if contamination != null:
		contamination.paint_mayo_cell(cell, kind, brush)


func cells_md5() -> String:
	return contamination.cells_md5() if contamination != null else ""


func snapshot_cells() -> PackedByteArray:
	return contamination.snapshot_cells() if contamination != null else PackedByteArray()


func restore_cells(cells: PackedByteArray) -> bool:
	return contamination != null and contamination.restore_cells(cells)


## Where the server puts it, which way it is looking, how hurt it is, and how
## far over it has gone. The same shape as the player's state packet and for the
## same reason: enough to place the body, plus what the other screens have to
## agree about. The topple travels as its angle rather than as a "it died" flag,
## so a peer that joins or drops a packet mid-fall picks it up where it is
## instead of snapping it upright or flat.
##
## `max_health` travels alongside `health` because a health bar is a fraction,
## and the ceiling is decided by the size of the party -- which the server scales
## and a client has no reliable count of. Sending the numerator without the
## denominator gave the two screens the same hit points and two different bars:
## a heavy on 192 read half gone on the host and four fifths gone on the guest.
## It rides in the packet rather than in a join message because it changes
## whenever somebody joins or leaves, and the cost is one float per body.
func network_state() -> Array:
	return [global_position, facing_yaw, health, network_pose(), max_health]


func network_pose() -> float:
	var pose := fall_angle
	if _fuse_progress >= 0.0:
		return 8.0 + _fuse_progress
	if kind == EnemyKind.BOWLING_TOMATO and is_alive():
		if _windup > 0.0:
			var roll := 1.0 - _windup / _bowler_windup_total
			return pose + BOWLER_POSE_STRIDE * (1 + roundi(roll * (BOWLER_ROLL_CODES - 1)))
		if _launch_cooldown > BOWLING_INTERVAL - BOWLER_REGROW_SECONDS:
			var grow := (BOWLING_INTERVAL - _launch_cooldown) / BOWLER_REGROW_SECONDS
			var code := BOWLER_ROLL_CODES + 1 + roundi(grow * (BOWLER_REGROW_CODES - 1))
			return pose + BOWLER_POSE_STRIDE * code
	if kind == EnemyKind.TOMATO_BRUTE and is_alive() and is_charging():
		pose += BRUTE_CHARGE_POSE_FLAG
	if kind == EnemyKind.TOMATO_BRUTE and is_alive() and _alerted:
		pose += BRUTE_ALERT_POSE_FLAG
	if kind == EnemyKind.TOMATO_BRUTE and is_alive() and _windup > 0.0:
		pose += BRUTE_WINDUP_POSE_FLAG * maxi(1, roundi(_windup / SPECIAL_WINDUP * 32.0))
	if is_alive() and not (kind == EnemyKind.TOMATO_BRUTE and (_windup>0. or is_charging())):
		pose -= MOTION_STRIDE*_performance_code()
	return pose


func _performance_code() -> int:
	if _contact_prep > 0.:
		return 1+roundi(_contact_prep*32.)
	var t := -1.
	if _tomatina_contact_left > 0.:
		t = 1.-_tomatina_contact_left/TomatinaEnemyRig.FOLLOW_THROUGH
	elif _animation_player and _attack_animation_active and _animation_player.current_animation == _attack_animation:
		t = _animation_player.current_animation_position/_animation_player.current_animation_length
	elif _fry_visual and _attack_lock_left>0.:
		t = 1.-_attack_lock_left/attack_lock_seconds
	elif authority and kind == EnemyKind.KETCHUP_SPITTER:
		t = _spit_frame() / 48.
	elif _produce_player and _produce_player.current_animation == &"Act":
		t = _produce_player.current_animation_position/_produce_player.current_animation_length
	return STRIKE_CODE+roundi(clampf(t,0.,1.)*64.) if t>=0. else 0


func _receive_performance(code: int) -> void:
	_contact_prep = 0.
	_tomatina_contact_left = 0.
	var preparing := code>0 and code<STRIKE_CODE
	if preparing:
		_contact_prep = (code-1.)/32.
	var t := maxf(0.,(code-STRIKE_CODE)/64.)
	if _tomatina_rig:
		if code >= STRIKE_CODE:
			_tomatina_contact_left = (1.-t)*TomatinaEnemyRig.FOLLOW_THROUGH
	elif _fry_visual and code>=STRIKE_CODE:
		_fry_visual.play_slam(attack_lock_seconds,t*attack_lock_seconds)
	elif _produce_player:
		if code>=STRIKE_CODE:
			if _produce_player.current_animation != &"Act":
				_produce_player.play(&"Act",.06)
			_produce_player.seek(2.*t,true)
		elif _produce_player.current_animation == &"Act" and kind==EnemyKind.KETCHUP_SPITTER:
			_produce_player.play(&"Idle",.09)
	elif _animation_player and not _attack_animation.is_empty():
		_attack_animation_active = code>0
		if code>0:
			_animation_player.speed_scale = 1.
			_play_animation(_attack_animation)
			_animation_player.seek(.355*_contact_prep if preparing else t*_animation_player.current_animation_length,true)
			if preparing:
				_animation_player.pause()


## Rolled rather than slid: the visual turns by the ground it covered, top
## going forwards, which is what makes it read as a ball. **About the body's own
## axis across its travel.** The body is yawed to face where the ball goes, and
## `rotate` works in the body's space, so the travel there is always -Z and the
## axis always -X. Taking the axis from the world travel instead, as it was,
## turned it a second time by the yaw: the ball spun sideways or backwards on
## any lane but one.
func _roll_ball_visual(covered: float) -> void:
	if covered <= 0.0001 or _visual_root == null or not is_instance_valid(_visual_root):
		return
	_rolling_fruit.roll(covered)


func apply_network_state(new_position: Vector3, yaw: float, new_health: float,
		new_fall_angle: float, new_max_health := 0.0, interpolate := false) -> void:
	# Guarded rather than assigned outright: a zero would make every fraction a
	# division by nothing, and `health_fraction` clamping it away would hide
	# that the ceiling never arrived.
	if new_max_health > 0.0:
		max_health = new_max_health
	var was_alive := is_alive()
	var step := new_position - global_position
	var pose_step := new_position - (_remote_position if _remote_position != Vector3.INF else global_position)
	var walking := Vector2(step.x, step.z).length_squared() > 0.000001
	facing_yaw = yaw
	if new_health>0.:
		var performance := roundi(-new_fall_angle/MOTION_STRIDE) if new_fall_angle < -32. else 0
		new_fall_angle += performance*MOTION_STRIDE
		_receive_performance(performance)
	var priming := kind == EnemyKind.TOMATO_GRUNT and new_health <= 0.0 and new_fall_angle >= 8.0
	var fuse := new_fall_angle - 8.0 if priming else -1.0
	if priming:
		new_fall_angle = 0.0
	if kind == EnemyKind.BOWLING_TOMATO and new_health > 0.0:
		var code := roundi(new_fall_angle / BOWLER_POSE_STRIDE)
		new_fall_angle -= code * BOWLER_POSE_STRIDE
		if code > BOWLER_ROLL_CODES:
			_windup = 0.0
			var grow := float(code - BOWLER_ROLL_CODES - 1) / float(BOWLER_REGROW_CODES - 1)
			_launch_cooldown = BOWLING_INTERVAL - BOWLER_REGROW_SECONDS * grow
		elif code > 0:
			_bowler_windup_total = bowling_windup
			_windup = bowling_windup * (1.0 - float(code - 1) / float(BOWLER_ROLL_CODES - 1))
			# Keep the terminal release pose until the host hands the fruit off.
			_windup = maxf(_windup, 0.00001)
		else:
			_windup = 0.0
			_launch_cooldown = 0.0
		_sample_bowler()
	if kind == EnemyKind.TOMATO_BRUTE:
		var windup_code := floori((new_fall_angle + 4.0) / BRUTE_WINDUP_POSE_FLAG)
		_windup = float(windup_code) * SPECIAL_WINDUP / 32.0
		new_fall_angle -= float(windup_code) * BRUTE_WINDUP_POSE_FLAG
		_alerted = new_health > 0.0 and new_fall_angle >= BRUTE_ALERT_POSE_FLAG
		if _alerted:
			new_fall_angle -= BRUTE_ALERT_POSE_FLAG
	_remote_brute_charging = kind == EnemyKind.TOMATO_BRUTE \
		and new_health > 0.0 and new_fall_angle >= BRUTE_CHARGE_POSE_FLAG
	fall_angle = new_fall_angle - BRUTE_CHARGE_POSE_FLAG if _remote_brute_charging else new_fall_angle
	health = new_health
	# The position is the server's outright, so the pose is written around it
	# rather than derived from a pivot this peer never saw. Split the same way
	# `_apply_pose` is: a standing body carries its flinch on the visual, a
	# fallen one on the whole body.
	_remote_position = Vector3.INF
	if is_alive():
		var step_squared := step.length_squared()
		var smooth := interpolate and kind != EnemyKind.TOMATO_BALL \
			and step_squared >= 0.000001 and step_squared < 16.0
		if smooth:
			_remote_position = new_position
		global_transform = Transform3D(Basis(Vector3.UP, facing_yaw),
			global_position if smooth else new_position)
		_set_visual_pitch(fall_angle)
	else:
		_set_visual_pitch(0.0)
		global_transform = Transform3D(
			Basis(Vector3.UP, facing_yaw) * Basis(Vector3.RIGHT, fall_angle), new_position)
	if was_alive and not is_alive():
		_play_death_animation()
	elif is_alive():
		# A client never runs `_advance_ball`; the packet's step is its roll.
		if kind == EnemyKind.TOMATO_BALL:
			if step.length_squared() < 16.0:
				_roll_ball_visual(Vector2(step.x, step.z).length())
			else:
				_rolling_fruit.reset()
				if new_position.y < -40.0:
					contamination.clear()
		_set_locomotion_animation(walking)
		# Clients do not simulate enemies; this packet is the only ground distance
		# they see. Feed it through the same odometer as the authority so planted
		# hands walk on every peer instead of freezing in the idle pose remotely.
		#
		# TODO: the delta here is a physics tick, but this runs on packet arrival
		# and the enemy state packet is `unreliable_ordered`. The ground covered is
		# a distance and so stays right when one is dropped; the speed read off it
		# is not. Wants the real interval between packets.
		if _tomatina_rig != null and pose_step.length_squared() < 16.0:
			_advance_gait(pose_step, walking, 1.0 / float(Engine.physics_ticks_per_second))
		elif _tomatina_rig == null:
			_advance_gait(step, walking, 1.0 / float(Engine.physics_ticks_per_second))
	if priming or _fuse_progress >= 0.0:
		show_tomatina_fuse(fuse)
	_update_enemy_frame_processing()


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		_request_simulation_wake()


func set_simulation_dormant(dormant: bool) -> void:
	_simulation_dormant = dormant
	# A scripted move of a resting body invalidates its sleeping cell.
	set_notify_local_transform(dormant)


func _request_simulation_wake() -> void:
	if _simulation_dormant:
		simulation_wake_requested.emit()


## Called only when the encounter cannot put any player in this grunt's sight.
func rest_outside_sight(wake_delay := 0.0) -> bool:
	if not authority or not staged_senses or kind != EnemyKind.TOMATO_GRUNT \
			or tutorial_trapped or not is_alive() or _alerted or horde_alert \
			or _visible_target != null or _last_seen != Vector3.INF or _memory_left > 0.0 \
			or is_instance_valid(bait) or _attack_target != null or _attack_lock_left > 0.0 \
			or _contact_cooldown > 0.0 or mustard_slow > 0.0 or _escape_collision_left > 0.0 \
			or _flinch_left > 0.0 or _pressure_left > 0.0 or _pressure_pose >= 0.0001 \
			or _contact_kick_left > 0.0 or absf(fall_angle) >= 0.0001 \
			or not _grounded_at_rest():
		return false
	# Stagger the first checks as a dense pack enters sensing range.
	sense_left = wake_delay
	return true


func _grounded_at_rest() -> bool:
	return _escape_left <= 0.0 and _shove.is_zero_approx() and _blast_push.is_zero_approx() \
		and velocity.is_zero_approx() and has_walk_support()


# In the square, a single empty swept envelope plus a floor ray is enough
# for clear, level steps. At contacts or slopes use the full capsule solver.
var plaza_floor: StaticBody3D
## The whole street's ground, for the same step on its slopes. One mesh of
## 28,000 triangles: a native slide spent most of its time against it.
var street_floor: StaticBody3D
var _plaza_supported := false
var _plaza_clearance: PhysicsShapeQueryParameters3D
var _plaza_ground_ray: PhysicsRayQueryParameters3D
const PLAZA_STEP_LIMIT := 0.45
const PLAZA_CONTACT_LIMIT := 20
## Shorter than the square's, so that a wall in an alley is not always in reach.
const STREET_STEP_LIMIT := 0.2
const STREET_MIN_NORMAL_Y := 0.9
## How far a body may be from resting on the slope and still be stood on it.
const STREET_HEIGHT_SLACK := 0.15
## A body standing still looks for its ground once in this many ticks.
const IDLE_SLIDE_TICKS := 4
## Rolls, or is far from round: `radius` does not say how far to stay off.
const PLAZA_NATIVE_KINDS := [EnemyKind.TOMATO_BALL, EnemyKind.PRESS_KING]
## From the middle of a crawler, a capsule lying down, to the middle of its end.
const CRAWLER_HALF_SPINE := 1.9


func has_walk_support() -> bool:
	return _plaza_supported or is_on_floor()


func _clear_plaza_step(delta: float) -> bool:
	if delta <= 0.0 or velocity.y > 0.0 or velocity.y < -1.0:
		return false
	var ground := plaza_floor if plaza_floor != null else street_floor
	var step_limit := PLAZA_STEP_LIMIT if plaza_floor != null else STREET_STEP_LIMIT
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() > step_limit * step_limit or _escape_collision_left > 0.0:
		return false
	var at := global_position
	var feet := at.y - stand_height()
	var end := at + motion
	var space := get_world_3d().direct_space_state
	if _plaza_ground_ray == null:
		_plaza_ground_ray = PhysicsRayQueryParameters3D.create(at, at, collision_mask, [get_rid()])
		_plaza_clearance = PhysicsShapeQueryParameters3D.new()
		# The ray answers for the ground. A slope would always be in the envelope.
		_plaza_clearance.exclude = [get_rid(), ground.get_rid()]
		_plaza_clearance.collision_mask = collision_mask
		# Once per grunt. Cover both capsules, all yaw angles and a full step.
		_plaza_clearance.shape = BoxShape3D.new()
	var span := 2.0 * (radius * 1.1 + step_limit)
	var envelope := _plaza_clearance.shape as BoxShape3D
	if envelope.size.x != span:
		envelope.size = Vector3(span, height, span)
	_plaza_clearance.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.005)
	var contacts := space.intersect_shape(_plaza_clearance, PLAZA_CONTACT_LIMIT)
	if contacts.size() >= PLAZA_CONTACT_LIMIT:
		return false
	# Keep grounded grunts in the plane instead of climbing each other's
	# rounded backs. A body that did get up on one, a jumping player and the
	# upright specials are walked round like the rest: falling back to native
	# slides beside them made more grunts climb, and the whole crowd slid.
	# Use native slides at scenery, the fallen and height changes. The ray
	# below keeps anything that is not on the ground itself out of here.
	var boxes: Array[ContaminableObject] = []
	for contact in contacts:
		var peer := contact.collider as MayoEnemy
		var offset: Vector3
		var spacing: float
		if peer != null and peer.kind not in PLAZA_NATIVE_KINDS and peer.is_alive():
			offset = at - peer.global_position
			if peer.kind == EnemyKind.CAPRESE_CRAWLER:
				var spine := (peer.get_node("Body") as Node3D).global_basis.y
				offset -= spine * clampf(offset.dot(spine), -CRAWLER_HALF_SPINE, CRAWLER_HALF_SPINE)
			spacing = (radius + peer.radius) * 0.96
		elif contact.collider is MayoPlayer:
			var player := contact.collider as MayoPlayer
			if player.state != MayoPlayer.State.NORMAL:
				return false
			offset = at - player.global_position
			spacing = radius + _target_radius(player)
		elif plaza_floor == null and contact.collider is ContaminableObject:
			# A parked van is its drawn mesh, for whoever climbs on it, and one
			# native slide along that took 8 ms. Its box is what paths go round.
			var wall := contact.collider as ContaminableObject
			offset = _offset_from_box(wall, at)
			if offset == Vector3.ZERO:
				return false
			spacing = radius
			boxes.append(wall)
		else:
			return false
		offset.y = 0.0
		if offset.length_squared() > (spacing + step_limit) ** 2:
			continue
		var distance := offset.length()
		var normal := offset / distance if distance > 0.001 else Vector3.RIGHT * _crowd_side
		var gap := distance - spacing + motion.dot(normal)
		if gap < 0.0:
			# It has whom it came for. What is left of the step would only slide
			# it round them, and its steering lags enough to keep it circling.
			if plaza_floor == null and contact.collider == _visible_target:
				motion = Vector3.ZERO
				gap = distance - spacing
			motion += normal * minf(maxf(0.0, -gap), maxf(0.0, -motion.dot(normal)) + 0.035)
	if not contacts.is_empty():
		motion = motion.limit_length(step_limit)
		end = at + motion
	# Pushed off one thing into a wall, or into a corner: leave that to the solver.
	for wall in boxes:
		if _offset_from_box(wall, end).length_squared() < (radius * 0.96) ** 2:
			return false
	if plaza_floor == null:
		return _stand_on_street(space, at, end, motion, delta)
	_plaza_ground_ray.from = Vector3(end.x, feet + 0.04, end.z)
	_plaza_ground_ray.to = Vector3(end.x, feet - 0.04, end.z)
	var hit := space.intersect_ray(_plaza_ground_ray)
	if hit.is_empty() or hit.collider != plaza_floor or hit.normal.y < 0.99999 or absf(hit.position.y - feet) > 0.002:
		return false
	velocity = motion / delta
	global_position = end
	return true


## Level way out of a wall's box to `at`. Zero inside it, and for anything not
## standing across the body's middle: a kerb underfoot, a deck overhead.
func _offset_from_box(wall: ContaminableObject, at: Vector3) -> Vector3:
	var local := at - wall.global_position
	if absf(local.y) > wall.size.y * 0.5 or not wall.global_basis.is_equal_approx(Basis.IDENTITY):
		return Vector3.ZERO
	var half := wall.size * 0.5
	return Vector3(local.x - clampf(local.x, -half.x, half.x), 0.0, local.z - clampf(local.z, -half.z, half.z))


## Ends the step on the plane under the body's middle, at the height where its
## lying capsules touch that plane.
func _stand_on_street(space: PhysicsDirectSpaceState3D, at: Vector3, end: Vector3, motion: Vector3, delta: float) -> bool:
	var feet := at.y - stand_height()
	_plaza_ground_ray.from = Vector3(end.x, feet + 0.4, end.z)
	_plaza_ground_ray.to = Vector3(end.x, feet - 0.4, end.z)
	var hit := space.intersect_ray(_plaza_ground_ray)
	if hit.is_empty() or hit.collider != street_floor or hit.normal.y < STREET_MIN_NORMAL_Y:
		return false
	var body := get_node("Body") as CollisionShape3D
	var capsule := body.shape as CapsuleShape3D
	# The office's scarecrow targets are grunts with a trunk for a body.
	if capsule == null:
		return false
	var reach := capsule.radius + (capsule.height * 0.5 - capsule.radius) * absf(hit.normal.dot(body.global_basis.y)) \
		+ absf(hit.normal.dot(body.global_position - at))
	var rest: float = hit.position.y + reach / hit.normal.y
	if absf(rest - at.y) > STREET_HEIGHT_SLACK:
		return false
	# The plane changes at once where two triangles meet; the body does not.
	end.y = move_toward(at.y, rest, motion.length() * 0.5 + 0.01)
	velocity = motion / delta
	global_position = end
	return true


# Only ordinary grounded pursuit may wait. Keep contacts, pushes and airborne
# motion at physics rate. Resume immediately when any teammate closes in.
var _plaza_wait_ticks := 0


func plaza_walk_ticks(frame: int, party: Array) -> int:
	var stride := 1
	if has_walk_support() and not party.is_empty() and not tutorial_trapped and bait == null \
			and _attack_lock_left <= 0.0 and _attack_target == null and _skid_left <= 0.0 \
			and _escape_left <= 0.0 and _escape_collision_left <= 0.0 and _flinch_left <= 0.0 \
			and _shove.is_zero_approx() and _blast_push.is_zero_approx() and velocity.y == 0.0:
		var nearest := INF
		var at := global_position
		for player: MayoPlayer in party:
			nearest = minf(nearest, at.distance_squared_to(player.global_position))
		if nearest > 2.4 * 2.4:
			stride = 4 if nearest > 7.0 * 7.0 else (3 if nearest > 4.0 * 4.0 else 2)
			# Keep the full walk within the swept envelope, including low tick rates.
			stride = clampi(floori(PLAZA_STEP_LIMIT * Engine.physics_ticks_per_second / maxf(move_speed, 0.01)), 1, stride)
	if stride > 1 and (frame + roster_index) % stride != 0 and _plaza_wait_ticks < stride - 1:
		_plaza_wait_ticks += 1
		return 0
	var ticks := _plaza_wait_ticks + 1
	_plaza_wait_ticks = 0
	return ticks if stride > 1 else 1


## Walks at `targets`' nearest member and hits it when it gets there. Returns
## the player it damaged this frame, or null -- the world owns what damage does,
## because on a client the answer is "nothing, wait for the packet".
func advance(delta: float, targets: Array, target_load: Dictionary = {}) -> MayoPlayer:
	return advance_walk(delta, targets, target_load, 1)


func advance_walk(delta: float, targets: Array, target_load: Dictionary, walk_ticks: int) -> MayoPlayer:
	if not authority:
		return null
	_update_escape_clearance(delta)
	if not is_alive():
		# Dead ones are not skipped -- they are still going over.
		if not vanished and not _rested:
			_advance_fall(delta)
		return null
	if kind == EnemyKind.TOMATO_BALL:
		_advance_ball(delta, targets)
		return null
	if tutorial_trapped:
		_trap_clock += delta
		global_position = _trap_position
		velocity = Vector3.ZERO
		_shove = Vector3.ZERO
		_blast_push = Vector3.ZERO
		facing_yaw = 0.0
		fall_angle = sin(_trap_clock * 7.0) * 0.045
		_apply_pose()
		_advance_gait(Vector3.ZERO, true, delta)
		return null
	_contact_cooldown = maxf(_contact_cooldown - delta, 0.0)
	_skid_grace = maxf(_skid_grace - delta, 0.0)
	mustard_slow = maxf(mustard_slow - delta, 0.0)
	_attack_lock_left = maxf(_attack_lock_left - delta, 0.0)
	var pending_hit := _advance_pending_attack(delta)
	# Rocking back from a threshold. It keeps walking through it: the flinch is
	# a stagger, not a stun, and stopping the chase would make a steady stream
	# of hits into a hold.
	_advance_flinch(delta)

	# Something in its face outranks the party. It still walks, routes and turns
	# through everything below; it is simply walking at the bait instead.
	var baited := bait != null and is_instance_valid(bait)

	var target: MayoPlayer
	if not _player_detection_blocked:
		target = _perceive(targets, delta, target_load) if staged_senses else _nearest(targets)
	# Noticed, or given up on. Measured flat: a player on a stall roof is as
	# close as one standing under it, and height should not decide a chase.
	if target != null:
		var gap_to_target := Vector2(target.global_position.x - global_position.x,
			target.global_position.z - global_position.z).length()
		if _alerted:
			if gap_to_target > give_up_range:
				_alerted = false
		elif gap_to_target <= sight_range:
			_alerted = true
	elif not staged_senses:
		_alerted = false
	if not _alerted:
		target = null

	# Keep sensing and hit timers running, but a grounded idle grunt has no
	# movement to resolve. A hit, a remembered target or bait wakes it here.
	var sweep := plaza_sweep_point != Vector3.INF and target == null \
		and Vector2(global_position.x - plaza_sweep_point.x, global_position.z - plaza_sweep_point.z).length_squared() > 16.0
	if kind == EnemyKind.TOMATO_GRUNT and target == null and _last_seen == Vector3.INF and not sweep \
			and not baited and _grounded_at_rest():
		return pending_hit

	# The stage 2 tricks: a charge, a throw, or a spit. Run here, with the
	# target decided and the body not yet moved, so a trick can redirect the
	# walk below without a second movement pass.
	var was_charging := is_charging()
	_special_targets = targets
	var special := _advance_special(delta, target)
	var brute_charge_step := was_charging or is_charging()

	var flat := Vector3.ZERO
	_guiding_refuge_entry = false
	if baited:
		# The bait is walked to the same way a player is -- same router, same
		# waypoints -- so it rounds the same corners rather than sliding at it.
		flat = _step_toward(bait.global_position, delta) - global_position
		flat.y = 0.0
	elif _attack_lock_left <= 0.0:
		var goal := target.global_position if target != null else (plaza_sweep_point if sweep else _last_seen)
		if goal != Vector3.INF:
			flat = _step_toward(goal, delta) - global_position
			flat.y = 0.0
	if special.has("flat"):
		flat = special["flat"]
		flat.y = 0.0

	# A body that is more sauce than burger walks like it. Continuous, like the
	# shove: what it reads as is the fight winding down rather than a state
	# change at a percentage.
	var soiled := 1.0 - health_fraction()
	var pace := move_speed * (1.0 - soiled_slowdown * soiled) * mustard_factor() \
		* float(special.get("pace", 1.0))
	if flat.length_squared() > 0.000001:
		var direction := flat.normalized()
		if not special.has("flat") and not _guiding_refuge_entry:
			direction = _crowd_direction(direction, delta)
			pace *= _crowd_speed
		velocity.x = direction.x * pace
		velocity.z = direction.z * pace
		# Turned toward the player rather than snapped: a snap makes it read as
		# a camera-facing sprite, and the stain on its back is worth seeing.
		# A body's front is its -z, so facing a direction is atan2 of its
		# negation -- the same form `debug_aim_at` uses to point the player at
		# something. Facing `atan2(direction.x, direction.z)` instead turns its
		# *back* to the target: it walks at you backwards, and then topples onto
		# that back, which looks for all the world like falling forwards.
		var next_yaw := rotate_toward(facing_yaw,
			atan2(-flat.x, -flat.z), turn_speed * delta)
		if next_yaw != facing_yaw:
			facing_yaw = next_yaw
			_apply_pose()
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	# The shove rides on top of the walk rather than replacing it, so a body
	# being hosed head-on is pushed backwards while still trying to come at you
	# -- which is what leaning into a hose looks like.
	if _attack_lock_left <= 0.0:
		velocity.x += _shove.x
		velocity.z += _shove.z
		# A blast replaces the walk where the shove rides on it: a body that
		# kept walking at you through the throw covers most of it back before
		# it is over, and the knockback reads as a twitch.
		if not _blast_push.is_zero_approx():
			velocity.x = _blast_push.x
			velocity.z = _blast_push.z
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if _skid_left > 0.0:
		_skid_left = maxf(0.0, _skid_left - delta)
		velocity.x = _skid_velocity.x
		velocity.z = _skid_velocity.z
		_skid_velocity = _skid_velocity.move_toward(Vector3.ZERO, delta * 13.0)
		fall_angle = (1.04 + _gait_phase * 0.25) * smoothstep(0.0, 0.14, _skid_duration - _skid_left) * smoothstep(0.0, 0.3, _skid_left)
		_apply_pose()
	_shove = _shove.move_toward(Vector3.ZERO,
		shove_speed / maxf(shove_decay_seconds, 0.01) * delta)
	_blast_push = _blast_push.move_toward(Vector3.ZERO, _blast_push_decay * delta)
	if _escape_left > 0.0:
		velocity.x = _escape_push.x
		velocity.z = _escape_push.z
		_escape_left = maxf(0.0, _escape_left - delta)
	var grounded := has_walk_support()
	if grounded:
		velocity.y = 0.0
	else:
		velocity.y -= fall_gravity * delta
	var stood_at := global_position
	# Off-encounter bodies at rest already have floor contact. Falling,
	# pushed and charging bodies still resolve their collisions every tick.
	var idle_on_floor := grounded and velocity == Vector3.ZERO and not brute_charge_step
	var idle_wait := staged_senses and (targets.is_empty() \
		or (Engine.get_physics_frames() + roster_index) % IDLE_SLIDE_TICKS != 0)
	if not (idle_on_floor and (skip_idle_ground_motion or idle_wait)):
		var measuring := nav != null and nav.measure_enemy_work
		var movement_started := Time.get_ticks_usec() if measuring else 0
		if brute_charge_step:
			_break_props_in_charge(_charge_direction, delta)
		_plaza_supported = (plaza_floor != null or street_floor != null) and _clear_plaza_step(delta)
		if not _plaza_supported:
			# Sweep the whole elapsed walk using the engine's fixed step.
			if walk_ticks > 1:
				velocity *= walk_ticks
			move_and_slide()
			if walk_ticks > 1:
				velocity /= walk_ticks
		if measuring:
			nav.enemy_movement_us += Time.get_ticks_usec() - movement_started
	var charge_hit: MayoPlayer
	if brute_charge_step:
		var hit_wall := false
		for index in get_slide_collision_count():
			var collision := get_slide_collision(index)
			var collider := collision.get_collider()
			var player := collider as MayoPlayer
			if not baited and player != null and player.state != MayoPlayer.State.DEAD \
					and targets.has(player):
				charge_hit = player
				break
			if collider is StaticBody3D and absf(collision.get_normal().y) < 0.5:
				hit_wall = not _smash_charge_collider(collider, _charge_direction, true) or hit_wall
		if charge_hit != null:
			_charge_left = 0.0
			_contact_cooldown = contact_interval
			charge_hit.apply_charge_impact(_charge_direction, BRUTE_CHARGE_PUSH_SPEED, BRUTE_CHARGE_LIFT_SPEED)
		elif hit_wall:
			_charge_left = 0.0
			_charge_cooldown = BRUTE_CHARGE_COOLDOWN
			_contact_kick_left = 0.14
			_attack_lock_left = BRUTE_WALL_STUN
			_contact_cooldown = maxf(_contact_cooldown, BRUTE_WALL_STUN)
	var walking := Vector2(velocity.x, velocity.z).length_squared() > 0.000001
	_prepare_contact(target,walking)
	if not (kind == EnemyKind.MOLDY_TOAST_RUSHER and _contact_prep>0.):
		_set_locomotion_animation(walking)
	_advance_gait(global_position - stood_at, walking, delta)
	if brute_charge_step:
		return charge_hit
	if pending_hit != null:
		return pending_hit

	# Baited: it is swiping at the bait, not at the party. Returning null before
	# the reach tests is what makes that true of the damage *and* of the contact
	# knockback -- neither can happen through a body that is busy elsewhere.
	if baited or target == null or _contact_cooldown > 0.0 or _windup > 0.0:
		return null
	# Measured between the capsule axes, flat: both bodies are capsules, so the
	# gap between their surfaces is the axis distance less the two radii.
	var reach := radius + _target_radius(target) + contact_reach
	var gap := _contact_gap(target)
	if gap.length() > reach:
		return null
	# And it has to be able to reach that high. The chase above is deliberately
	# flat -- a player on a stall roof is still worth walking towards -- but the
	# hit is not the chase, and a body cannot touch what is over its head.
	#
	# What decides it is whether the two bodies' vertical spans meet, not how
	# far apart their two origins are: a burger is 4.1 m of body and a toast
	# slab is 1.1 m, so the same y difference is well inside one's reach and far
	# outside the other's, and any single constant would be wrong for one of
	# them. `contact_reach` stands in for the unmodelled arms here exactly as it
	# does flat.
	if not _reaches_height(target) or not _refuge_contact_clear(target):
		return null
	if contact_permission.is_valid() and not contact_permission.call(self, target):
		return null
	_contact_cooldown = maxf(contact_interval, attack_lock_seconds)
	_attack_lock_left = attack_lock_seconds
	_play_attack_animation()
	if attack_impact_delay_seconds > 0.0:
		_attack_target = target
		_attack_impact_left = attack_impact_delay_seconds
		return null
	# A rusher does not bite, it runs into you: the shove is what it is for, and
	# it is what stops a swarm of them being a stationary damage tick.
	if impact_push_speed > 0.0 or impact_lift_speed > 0.0:
		target.apply_enemy_impact(gap, impact_push_speed, impact_lift_speed)
	return target


## Where to walk this frame to end up at `target`.
##
## Straight at them while the way is clear, which is most of the time on an open
## street and is what keeps a chase from reading as a body pacing out the middle
## of every cell it crosses. Once something is in the way, a route round it,
## recomputed on a timer rather than every frame.
##
## Falling back to the straight line when there is no router at all is
## deliberate: an enemy that stops chasing because nobody handed it a map is a
## worse failure than one that leans on a wall.
##
## Takes the `goal` rather than the player standing on it: the only thing this
## ever read off a target was its position, and a bait is not a player.
## Peers are supplied by this world, never by tree-wide groups (multiplayer).
var crowd_peers: Array = []
## Set by the world on the ticks this body keeps last tick's steering rather
## than working it out again. See `_advance_enemies`.
var crowd_hold := false
var _crowd_side := 1.0
var _passing_side := 1.0
var _passing_left := 0.0
var _crowd_smoothed := Vector3.ZERO
var _crowd_speed := 1.0


func _crowd_direction(forward: Vector3, delta := 1.0 / 60.0) -> Vector3:
	if forward.length_squared() < 0.000001:
		return forward
	_passing_left = maxf(0.0, _passing_left - delta)
	if crowd_hold and _crowd_smoothed.length_squared() >= 0.001:
		return _crowd_smoothed
	var measuring := nav != null and nav.measure_enemy_work
	var crowd_started := Time.get_ticks_usec() if measuring else 0
	_crowd_speed = 1.0
	var direction := forward.normalized()
	var right := direction.cross(Vector3.UP)
	var steering := Vector3.ZERO
	var blocked := false
	var at := global_position
	for peer: MayoEnemy in crowd_peers:
		if peer == self or not is_instance_valid(peer) or not peer.is_alive() \
				or peer.kind == EnemyKind.TOMATO_BALL:
			continue
		var offset := peer.global_position - at
		if absf(offset.y) > (height + peer.height) * 0.5:
			continue
		offset.y = 0.0
		var distance_squared := offset.length_squared()
		if distance_squared < 0.0001 and kind == EnemyKind.TOMATO_GRUNT:
			steering += right * (1.0 if get_instance_id() < peer.get_instance_id() else -1.0)
			continue
		var spacing := radius + peer.radius + 0.7
		var steering_range := spacing * 2.5
		if distance_squared > steering_range * steering_range:
			continue
		var ahead := offset.dot(direction)
		var lateral := offset.dot(right)
		if ahead > 0.0 and ahead < steering_range and absf(lateral) < spacing:
			blocked = true
			# Keep a stable passing side instead of switching every frame.
			if _passing_left <= 0.0:
				_passing_side = -signf(lateral) if absf(lateral) > 0.2 else _crowd_side
				_passing_left = 1.0
			_crowd_speed = minf(_crowd_speed, clampf(ahead / spacing, 0.3, 1.0))
			steering += right * _passing_side * (1.0 - ahead / steering_range) * 1.8
		if distance_squared > 0.0001 and distance_squared < spacing * spacing:
			var distance := sqrt(distance_squared)
			steering -= offset / distance * (1.0 - distance / spacing)
	var desired := direction
	if blocked or steering.length_squared() >= 0.001:
		desired = (direction + steering.limit_length(1.2)).normalized()
	var lookahead := maxf(radius * 2.0, 1.5)
	if not _can_walk_straight_to(at + desired * lookahead):
		# Wait briefly instead of alternating passing sides against a wall.
		desired = direction
		_crowd_speed = minf(_crowd_speed, 0.4)
		if _passing_left <= 0.0:
			_passing_side = -_passing_side
			_passing_left = 1.0
	if _crowd_smoothed.length_squared() < 0.001:
		_crowd_smoothed = desired
	else:
		_crowd_smoothed = _crowd_smoothed.slerp(desired, 1.0 - exp(-delta / 0.22)).normalized()
	# Smoothing must not introduce a shortcut through a corner.
	if _crowd_smoothed != desired and not _can_walk_straight_to(at + _crowd_smoothed * lookahead):
		_crowd_smoothed = direction
	if measuring:
		nav.enemy_crowd_us += Time.get_ticks_usec() - crowd_started
	return _crowd_smoothed


var _guiding_refuge_entry := false


func _step_toward(goal: Vector3, delta: float) -> Vector3:
	if nav == null:
		return goal
	if not nav.refuge_doors.is_empty():
		var from_room := nav.refuge_at(global_position)
		var to_room := nav.refuge_at(goal)
		if from_room != to_room:
			var door = nav.refuge_door_between(global_position, goal, from_room, to_room, radius)
			if door == null:
				return global_position
			goal = door.crossing_target(global_position, from_room >= 0, radius)
			if door.in_reach(global_position):
				_guiding_refuge_entry = true
				return goal
	if staged_senses:
		_direct_left -= delta
		var new_goal := _direct_goal.distance_squared_to(goal) > 4.0
		if (_direct_left <= 0.0 or new_goal) and nav.spend_enemy_work(StreetNav.EnemyWork.CHECK_STRAIGHT):
			_direct_left = 0.13 + sense_left * 0.4
			_direct_goal = goal
			_direct_route = nav.line_is_walkable(global_position, goal)
			_direct_offset = Vector3.ZERO
			var gap := goal - global_position
			gap.y = 0.0
			if _direct_route and gap.length_squared() > 36.0:
				var forward := gap.normalized()
				var side := forward.cross(Vector3.UP)
				var sample := global_position + forward * 3.0
				if nav.is_walkable(StreetMap.cell_at(sample + side * StreetMap.CELL)) \
						and nav.is_walkable(StreetMap.cell_at(sample - side * StreetMap.CELL)):
					var offset := side * _crowd_side * minf(radius * 2.0, 1.5)
					if nav.line_is_walkable(global_position, goal + offset):
						_direct_offset = offset
		if _direct_route and _direct_goal.distance_squared_to(goal) <= 4.0:
			_route.clear()
			_repath_timer = 0.0
			return goal + _direct_offset if global_position.distance_squared_to(goal) > 25.0 else goal
	elif nav.line_is_walkable(global_position, goal):
		_route.clear()
		return goal

	_repath_timer -= delta
	var deferred := false
	# Redone when the timer runs out, or at once if the player has left the part
	# of the street the current route was drawn to.
	if _repath_timer <= 0.0 or (not staged_senses and _route.is_empty()) \
			or StreetMap.cell_at(goal) != StreetMap.cell_at(_route_goal):
		if nav.spend_enemy_work(StreetNav.EnemyWork.REPATH):
			_repath_timer = repath_interval
			_route_goal = goal
			_route = nav.route(global_position, goal, _crowd_side * radius if staged_senses else 0.0)
			_route_step = 0
		else:
			deferred = true

	# Waypoints already passed are dropped rather than walked back to.
	while _route_step < _route.size():
		var flat := _route[_route_step] - global_position
		flat.y = 0.0
		if flat.length() > StreetMap.CELL * waypoint_reached_cells:
			return _route[_route_step]
		_route_step += 1
	return global_position if deferred else goal


## Whether the straight line to that point is walkable, which the router is
## asked rather than a ray.
##
## This was a chest-high raycast, and it was wrong in a way that only showed up
## on the street: a ray at that height passes **under every canopy and over
## every counter**, so it reported a clear road through a stall, the route was
## dropped, and the body walked into something it was never going to fit
## through. Seeing a thing and being able to walk to it are different questions.
func _can_walk_straight_to(point: Vector3) -> bool:
	return nav == null or nav.line_is_walkable(global_position, point)


func _nearest(targets: Array) -> MayoPlayer:
	var best: MayoPlayer = null
	var best_distance := INF
	for candidate in targets:
		var player := candidate as MayoPlayer
		if player == null or not is_instance_valid(player) or player.state == MayoPlayer.State.DEAD:
			continue
		var distance := global_position.distance_squared_to(player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = player
	return best


func _target_radius(player: MayoPlayer) -> float:
	if player.contamination != null:
		return player.contamination.radius
	return 0.64


## How tall the player's body is, from the same place the width comes from: the
## grid is unwrapped around the capsule, so it carries the capsule's figures.
## The fallback is the capsule the world actually builds.
func _target_height(player: MayoPlayer) -> float:
	if player.contamination != null:
		return player.contamination.height
	return 2.56


## Whether this body and the player overlap vertically closely enough to touch.
##
## Both are treated as their own full height centred on their origin, which is
## what the contamination unwrap already assumes and what puts a standing
## burger's span at roughly floor to 4.1 m and a toast slab's at floor to 1.1 m.
## The span is widened by `contact_reach` at both ends for the same reason it is
## added flat -- the arms are not modelled -- so a burger still swats somebody on
## a low kerb and a rusher still rams somebody stepping off one.
##
## Deliberately *not* "off the ground means safe": half of an ordinary jump is
## still inside both bodies' spans. Only genuinely out of reach is out of reach.
func _reaches_height(player: MayoPlayer) -> bool:
	var low := global_position.y - height * 0.5 - contact_reach
	var high := global_position.y + height * 0.5 + contact_reach
	var player_half := _target_height(player) * 0.5
	return player.global_position.y - player_half <= high \
		and player.global_position.y + player_half >= low
