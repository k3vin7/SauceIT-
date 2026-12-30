extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")
const Drink := preload("res://scripts/office_drink.gd")
signal drink_used(slot: int, code: int, action: int)
var _drink_sips: Dictionary = {}
var office_balance := 0

const StreamVisualScript := preload("res://scripts/stream_visual.gd")
const OfficeMirror := preload("res://scripts/office_mirror.gd")
const FloorScript := preload("res://scripts/floor_contamination.gd")
const PlayerScript := preload("res://scripts/player_controller.gd")
const WallScript := preload("res://scripts/contaminable_object.gd")
const MeshPaintScript := preload("res://scripts/texas_fair_paint_mesh.gd")
const CrosshairScript := preload("res://scripts/crosshair.gd")
const NetPanelScript := preload("res://scripts/net_panel.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const SauceParts := preload("res://scripts/sauce_parts.gd")
const SauceAimFeedback := preload("res://scripts/sauce_aim_feedback.gd")
const BodyContaminationScript := preload("res://scripts/body_contamination.gd")
const VisorScript := preload("res://scripts/visor_contamination.gd")
const VisorOverlayScript := preload("res://scripts/visor_overlay.gd")
const HealthHudScript := preload("res://scripts/health_hud.gd")
const MissionHud := preload("res://scripts/mission_hud.gd")
const RescueHudScript := preload("res://scripts/rescue_hud.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const KeyLegendScript := preload("res://scripts/key_legend.gd")
const CastSpray := preload("res://scripts/cast_spray.gd")
const PLAYER_CHARACTERS: Array[PackedScene] = [
	preload("res://assets/players/SquadRig/Player1.tscn"),
	preload("res://assets/players/SquadRig/Player2.tscn"),
	preload("res://assets/players/SquadRig/Player3.tscn"),
	preload("res://assets/players/SquadRig/Player4.tscn"),
]
const PLAYER_CHARACTER_NAMES := ["Character_1", "Character_2", "Character_3", "Character_4"]
## Authored mesh bounds in Blender metres. Gameplay stays on the same 2.56 m
## capsule whichever presentation is selected.
const PLAYER_CHARACTER_SOURCE_HEIGHTS := [2.56, 2.56, 2.56, 2.56]
## Character 4 is much wider for its height than the first three. Scaling its
## whole presentation and capsule to 72% gives it a comparable gameplay read
## while preserving the authored proportions.
const PLAYER_CHARACTER_SIZE_MULTIPLIERS := [1.0, 1.0, 1.0, 0.72]
const SAUCE_TUBE_SCENE: PackedScene = preload(
	"res://assets/props/Production_SauceTube_S1/Production_SauceTube_S1.glb")
const StallRoofScript := preload("res://scripts/stall_roof.gd")
const TutorialScript := preload("res://scripts/tutorial.gd")
const TutorialCourseScript := preload("res://scripts/tutorial_course.gd")
const TutorialHudScript := preload("res://scripts/tutorial_hud.gd")
const FESTIVAL_ENVIRONMENT := preload("res://assets/cartoon/festival_environment.tres")
const TOMATINA_ENVIRONMENT := preload("res://assets/cartoon/tomatina_environment.tres")
const TUTORIAL_ENVIRONMENT := preload("res://assets/cartoon/tutorial_environment.tres")
const FESTIVAL_PROP_SHADER := preload("res://assets/cartoon/festival_prop_toon.tres")
const PropMetal := preload("res://scripts/prop_metal.gd")
const SHOWER_WATER := preload("res://assets/cartoon/shower_water.tres")
const WaterSpray := preload("res://scripts/water_spray.gd")
const FOOD_BOOTH_SCENES: Array[PackedScene] = [
	preload("res://assets/food_booths/food_booth_s1.glb"),
	preload("res://assets/food_booths/food_booth_s2.glb"),
	preload("res://assets/food_booths/food_booth_s3.glb"),
	preload("res://assets/food_booths/food_booth_s4.glb"),
]
const FOOD_TRUCK_SCENE: PackedScene = preload(
	"res://assets/food_booths/food_truck_s1.glb")
## Loaded rather than preloaded: it is an imported `.scn`, and a fresh clone has
## not built it yet when this script is first parsed.
const MOLDY_TOAST_RUSHER_SCENE_PATH := \
	"res://assets/enemies/Stage1_MoldyToastRusher/Stage1_MoldyToastRusher.scn"

# Splat batch entry kinds. Four ints per splat: kind, target, cell x, cell y.
# What `target` means is the kind's business -- a wall packs its index and the
# face it was hit on, a body carries the peer id whose body it is.
const SPLAT_FLOOR := 0
const SPLAT_WALL := 1
const SPLAT_BODY := 2
## Sauce on a player's glasses, and the wipe that takes it off again. The wipe
## is a grid change like any other, so it travels the same way the splats do.
const SPLAT_VISOR := 3
const SPLAT_VISOR_CLEAR := 4
## Addressed by the enemy's index in `_enemies`, which every peer builds in the
## same order from the same spawn list, exactly as the walls are.
const SPLAT_ENEMY := 5
## Addressed by the roof's index in `_roofs`, built in the same order everywhere.
const SPLAT_ROOF := 6
const SPLAT_FLOOR_CLEAR := 7
const SPLAT_BODY_WASH := 8
## Local water contact uses the same target and cell as a paint splat.
const SPLAT_BODY_HOSE := 9
const SPLAT_WALL_CLEAR := 10
const SPLAT_VISOR_HOSE := 11
const SPLAT_ROOF_CLEAR := 12
const SPLAT_ENEMY_CLEAR := 13
## 안경을 다 닦은 손이 얼굴 앞면의 몸 자국을 지운 칸(2026-12-13). 지울 원의 크기는 받는 쪽도 그
## 캐릭터의 얼굴에서 잰다(`_face_wipe_radius`).
const SPLAT_FACE_WIPE := 14

## What the nozzle is doing this frame. The **authority decides it and it
## travels in the state packet**, because it is the one part of firing that
## cannot be worked out independently: everything else about a squirt follows
## from the trigger flag every peer already has, but a catch is a coin toss, and
## a coin tossed separately on each machine gives every player a different fight.
## The three bands a bottle can be in.
enum SauceStage { STEADY, SPLUTTERING, EMPTY }

enum Nozzle {
	IDLE,    ## trigger up, or the squirt has run its allowance out
	STREAM,  ## sauce is coming out
	CAUGHT,  ## trigger down, nozzle held back: the unreliable bottle catching
	AIR,     ## trigger down, bottle all but empty: air and nothing else
}

## Fired on every peer when a press produces air rather than sauce. Deliberately
## its own signal rather than a flag on the shot: knockback is going to hang off
## this later, and it wants a single place to hang off.
signal air_shot_fired(peer_id: int, from: Vector3, direction: Vector3)

## Fired on every peer when a bottle crosses between steady, spluttering and
## empty, so sound and the bottle's own look can follow it.
signal sauce_stage_changed(peer_id: int, stage: int)
signal menu_requested
signal tutorial_completed
signal stage_cleared
signal fair_missions_changed
signal embedded_body_splats(data: PackedInt32Array)
var sync_embedded_body_splats := false
var _embedded_body_splats := PackedInt32Array()
## Floats per enemy in an enemy state packet: position xyz, yaw, health, and
## how far over it has fallen.
const ENEMY_STATE_STRIDE := 7
## Ints per entry in a splat batch: kind, target, cell x, cell y.
const SPLAT_STRIDE := 4
## The sauce rides in the splat code's high bits rather than in a fifth int.
##
## A splat is four ints, and that number is the point of the whole scheme: the
## centre cell and the surface are enough for every peer to reproduce the
## server's grid exactly, so the cell list never goes over the wire. A fifth int
## for the sauce would be a quarter more traffic on the busiest message the game
## sends, to carry two bits. The surface codes above are single digits and the
## sauces are four, so both fit in one int with room to spare.
## Sauce bar keys 1–3 and network indices use this order.
const STATION_SAUCES: Array[int] = [
	ContaminationGrid.KIND_MAYO,
	ContaminationGrid.KIND_MUSTARD,
	ContaminationGrid.KIND_KETCHUP,
]
## What each of them is called, for the prompt at the machine.
const SAUCE_NAMES: Array[String] = ["마요네즈", "머스타드", "케찹"]
const BOTTLE_PICKUP_SECONDS := 0.28
## What a full bottle of each sauce looks like, indexed by the sauce.
const SAUCE_TINTS: Array[Color] = [
	Color("fff0a8"),  # mayo
	Color("e8c53a"),  # mustard
	Color("c8342a"),  # ketchup
	Color("fff0a8"),  # the fourth kind is unused and reads as mayo
]
## Indexed by ContaminationGrid sauce kind, including the legacy mayo alias.
const SAUCE_STREAM_MATERIALS: Array[ShaderMaterial] = [
	preload("res://assets/cartoon/mayonnaise_stream.tres"),
	preload("res://assets/cartoon/mustard_stream.tres"),
	preload("res://assets/cartoon/ketchup_stream.tres"),
	preload("res://assets/cartoon/mayonnaise_stream.tres"),
]
## A MultiMesh instance with `use_colors` on is twelve floats of transform and
## then four of colour, so every slot is sixteen wide and the colour sits at the
## end of it. Named rather than spelled 16 at five call sites, because the number
## that used to be there was 12 and a missed one writes a droplet's colour over
## the next droplet's basis.
const MULTIMESH_STRIDE := 16
const MULTIMESH_COLOR_OFFSET := 12
const SPLAT_SAUCE_SHIFT := 8
const SPLAT_BRUSH_SHIFT := SPLAT_SAUCE_SHIFT + ContaminationGrid.KIND_BITS
## Drink stamps only. Leave all ordinary sauce and brush packets unchanged.
const SPLAT_DRINK_SHIFT := 20
const SPLAT_SURFACE_MASK := 0xFF
const FACES_PER_WALL := 6

enum PointPhase { AIR, LANDING }

class MayoPoint:
	var position := Vector3.ZERO
	var last_collision_position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var launch_direction := Vector3.FORWARD
	var age := 0.0
	var distance_travelled := 0.0
	var powered := true
	var phase := PointPhase.AIR
	var landing_age := 0.0
	var collision_slot := 0
	## True when this point settled on the floor rather than on a wall or a
	## player. Only the floor throws droplets by default.
	var landed_on_floor := false
	## True once this point has come away from the one before it in the array.
	## Latched: sauce that has parted does not join back up, and without the
	## latch it did -- the threshold a pair is held to loosens when the pressure
	## leaves it, so a strand torn by a whip healed the moment it stopped being
	## a jet.
	var severed := false
	var burst_index := 0
	var sauce := -1
	var range_scale := 1.0
	## Where the point is drawn from, relative to where it really is, when it
	## was emitted, to match the local first-person prop at the strand root only.
	var draw_offset := Vector3.ZERO
	var draw_lateral := Vector3.ZERO
	var first_step := -1.0
	var release_time := -1.0
	var release_speed_scale := 1.0
	var aimed_until := 0.0
	var sight_origin := Vector3.ZERO
	var sight_time := 0.0
	var draw_curve := 0.0
	var first_collision := true

class RibbonPoint:
	var position := Vector3.ZERO
	var opacity := 1.0
	var width_scale := 1.0

class NozzleRibbonEnd:
	var anchor: MayoPoint
	var path: Array = []
	var floor_contact := false
	var release_tick := -1

const Jab := preload("res://scripts/player_jab.gd")

## Everything that belongs to one player rather than to the world: their body,
## their aim, and their own strand. Offline there is exactly one, the local
## player; in a session there is one per peer, and every peer simulates all of
## them. Only the strand's landings are authoritative, and only on the server.
class Shooter:
	var jab := Jab.new()
	var throwing_drink := false
	var drink_raise := 0.0
	var peer_id := 1
	var debug_player_options := 0
	var debug_infinite_sauce: bool:
		get: return (debug_player_options & (1 << SauceDebug.PlayerOption.INFINITE_SAUCE)) != 0
	var is_local := false
	var player: MayoPlayer
	var nozzle_ribbon_ends: Array[NozzleRibbonEnd] = []
	var player_collision: CollisionShape3D
	var body_mesh: MeshInstance3D
	var player_visual: Node3D
	var spray: CastSpray
	var camera_viewmodel: Node3D
	var first_person_arms: Node3D
	var procedural_motion: SkeletonModifier3D
	var player_animation: AnimationPlayer
	var player_animation_name := StringName()
	var character_index := 0
	## Kept separately for the local player so an older server state arriving
	## between the C press and its input packet cannot undo the requested swap.
	var requested_character_index := 0
	var walk_animation := StringName()
	var run_animation := StringName()
	var death_animation := StringName()
	var character_muzzle: Node3D
	var character_bottle_origin: Node3D
	var stream_target := Vector3.INF
	var free_stream_speed_floor := 0.0
	## The character's head bone, and where on it the glasses go: the middle of
	## their top edge in that bone's own space, and how wide they are in the
	## model's units. See `_measure_face`.
	var face_anchor: BoneAttachment3D
	var visor_hitbox: Area3D
	var face_frame := Transform3D.IDENTITY
	var face_width := 0.0
	var viewmodel_muzzle: Marker3D
	var character_gauge: MeshInstance3D
	var character_gauge_scale := Vector3.ONE
	## Where the gauge sits at full, and the depth of the tube's base along the
	## axis it shrinks on, so it can shrink towards the base rather than towards
	## its own origin. See `_rigid_sauce_fill`.
	var character_gauge_material: StandardMaterial3D
	var spawn_slot := 0
	var aim_pivot: Node3D
	var weapon: Node3D
	var muzzle: Node3D
	var points: Array[MayoPoint] = []
	## 3갈래 노즐의 왼쪽·오른쪽 가닥. 가운데 가닥은 `points` 그대로다. 줄기를 다루는 함수들은
	## `points` 하나만 알기 때문에, 옆 가닥을 다룰 때는 잠깐 `points`에 바꿔 끼운다
	## (`_for_each_lane`). `lane_angle`은 그때 새 점이 벌어져 나갈 각도.
	var side_points: Array = []
	var lane_angle := 0.0
	var coins := 0
	var owned_parts := 1
	var sauce_part := 0
	var part_trigger_down := false
	## A press made while the part is still cooling down is remembered for this
	## long, so a click a moment early fires when the part comes back.
	var part_press_left := 0.0
	var part_shots_left := 0
	var burst_range := 0.0
	var part_cooldown := 0.0
	var part_tip: Node3D
	var part_shown := 0
	## The same part on the bottle in the character's hands, which is the one
	## everybody else sees -- `part_tip` hangs off the first-person bottle, and
	## that is only ever drawn on its owner's screen.
	var character_part_tip: Node3D
	var character_part_shown := 0
	var emit_distance := 0.0
	## Where the eyes look, and where the bottle sends its sauce. They part when a wall makes the body
	## raise the bottle: the sauce goes up with it (`_update_aim`).
	var view_direction := Vector3.FORWARD
	var attack_direction := Vector3.FORWARD
	var attack_basis := Basis.IDENTITY
	var burst_index := 0
	## The coat this shooter's current burst is laying down, and the burst it
	## was cut for. Numbered by the server; clients take it off the wire.
	var coat_id := -1
	var coat_burst := -1
	## The physics frame the current coat was opened on. A coat that has been
	## open longer than `coat_seconds` is closed and the next one started, so a
	## stream held on one spot goes on layering instead of stopping at one.
	var coat_frame := 0
	var was_firing := false
	var firing := false
	## Counts down after the trigger is let go, so a tap still puts out a
	## stream rather than a couple of points.
	var fire_hold := 0.0
	## And counts down after that, with the trigger dead, so hammering the
	## button gives separate squirts rather than one stream.
	var fire_cooldown := 0.0
	## Whether the trigger has come up since this squirt began. A squirt that is
	## still being held carries on; one that was let go runs out its minimum and
	## then locks. Without this, hammering re-armed the minimum on every press
	## and the stream never ended, so the lock never started either.
	var trigger_released := true
	## How much is left in the tank, 1 at full and 0 dry.
	var sauce := 1.0
	## And which sauce that is. A bottle holds one at a time; the stall that
	## fills it decides which, so this changes at a refill and nowhere else.
	var sauce_kind := ContaminationGrid.KIND_MAYO
	## This shooter's own copies of the ribbon materials, so its stream can be a
	## different sauce from everyone else's.
	## How long the squirt under way has been running.
	var burst_time := 0.0
	## And how long sauce has actually been *coming out* of it.
	##
	## Kept apart from `burst_time` above, which only the authority advances --
	## every peer has to work the emission speed out for itself, because nothing
	## about the strand goes over the wire. This one is advanced wherever the
	## nozzle is delivering, and the nozzle state is replicated, so every peer
	## reaches the same number.
	var burst_elapsed := 0.0
	## What the nozzle is doing, from the enum above. The authority works it out;
	## everyone else is told.
	var nozzle := 0
	## Which of the three bands the bottle is in, so a change can be noticed.
	var sauce_stage := 0
	var bottle_contents: MeshInstance3D
	var bottle_contents_scale := Vector3.ONE
	var bottle_material: StandardMaterial3D
	## Counts down to the next puff of air from an empty bottle.
	var air_puff := 0.0
	## Counts down while a catch is holding the sauce back.
	var catch_hold := 0.0
	## Counts down to the next roll of the dice.
	var catch_roll := 0.0
	## How many rolls in a row have caught, for the cap on consecutive ones.
	var catches_in_a_row := 0
	## How long it is allowed to run, fixed when it started. Worked out once
	## rather than every frame because the tank is draining *during* the squirt:
	## re-deriving it would shorten the allowance as the squirt spent it, so a
	## press that was promised three seconds would cut at about two and a half.
	var burst_allowance := 0.0
	var next_collision_slot := 0
	var aim_yaw := 0.0
	var aim_pitch := 0.0
	var stream_recoil_pitch := 0.0
	var stream_recoil_yaw := 0.0
	var stream_recoil_time := 0.0
	var last_stream_recoil := Vector2.ZERO
	var last_stream_aim := Vector2.ZERO
	var stream_return_pitch := 0.0
	var stream_return_elapsed := 0.0
	var aim_recoil_pitch := 0.0
	var aim_recoil_pending := 0.0
	var aim_recoil_rise_speed := 0.0
	var aim_recoil_hold := 0.0
	var aim_recoil_return_speed := 0.0
	## This kick is handed over if the player moves the view (`SauceParts.RECOIL_TAKEOVER_PARTS`).
	var aim_recoil_takeover := false
	## The player has moved the view since the shot: the kick stays where it is.
	var aim_recoil_free := false
	## Mouse travel since the shot (the player holding the bottle), and the aim
	## the shot left from (the host, watching somebody else's).
	var aim_recoil_look := 0.0
	var aim_recoil_from := Vector2.ZERO
	var rng := RandomNumberGenerator.new()
	## The nozzle's own dice, kept apart from `rng` above on purpose.
	##
	## `rng` is fixed-seeded, because the strand's jitter has to be reproducible
	## -- `probe_determinism` rests on it. Drawing the catch rolls from the same
	## stream would make the pattern of catches identical in every session, and
	## would couple it to how many strand points happened to be emitted first,
	## since emission draws from it too. Neither is wanted, and neither has to
	## be: only the host rolls, and the answer travels in the state packet, so
	## this one is free to be random.
	var catch_rng := RandomNumberGenerator.new()
	var bottle_pressure := 0.0
	var part_recoil := -1
	var part_recoil_time := 0.0
	var part_recoil_pitch_scale := 1.0
	var bottle_pickup_left := 0.0
	## How hard this player is shaking the bottle right now, 0 to 1. Read off
	## the mouse for the local player and off the input packet on the host.
	var bottle_shake_input := 0.0
	## The shake gauge, 0 to 1; how long it holds before it starts to drain;
	## whether the shot now being fired is the one it was spent on, and how full
	## it was when spent. The authority's -- the gauge and the boost ride one
	## float in the state packet, see `bottle_state_code`.
	var bottle_charge := 0.0
	var bottle_charge_hold := 0.0
	var bottle_boosting := false
	var bottle_boost_time := 0.0
	var bottle_boost_strength := 0.0
	## The shake as drawn, on the bottle and on the character holding it.
	var bottle_shake_show := 0.0
	## How far the bottle has been stood on end for it, 0 level and 1 upright.
	## Eased, where the shake itself follows the hand.
	var bottle_shake_pose := 0.0
	## The fire main opening: a pitch the nozzle and (for the local player)
	## the view are thrown up by, fed in over `HOSE_KICK_ATTACK` and settled
	## by `_update_hose_visuals`. `hose_was_open` is the edge it fires on.
	var hose_kick_pitch := 0.0
	var hose_kick_pending := 0.0
	var hose_rumble_time := 0.0
	var hose_was_open := false
	var hose_flow_age := 0.0
	var hose_impact_anchor := Vector2i(-1, -1)
	var hose_impact_age := 0.0
	var hose_brace := 0.0
	var hose_path_frame := -1
	var hose_path_limit := -1.0
	var hose_path: Dictionary = {}
	## Seconds of credit left on "this stream is landing on a body". Held as a
	## short countdown rather than as a flag because the stream lands in points
	## and a raw per-frame flag flickers several times a second on a target
	## being held perfectly still.
	var on_target_left := 0.0
	## The same thing faded to 0..1, which is what the reticle and the sound
	## actually read.
	var connection := 0.0
	var weapon_sway: Node3D
	## The hit shake: how much is left of it, how long it ran for, and which way
	## the enemy that caused it was. Driven by an RPC rather than by the enemy
	## state packet -- see `shake_from_enemy`.
	var shake_left := 0.0
	var last_weak_spot_ms := -1000
	var shake_span := 0.0
	var shake_degrees := 0.0
	var shake_direction := Vector3.ZERO
	var air_visual: StreamVisual
	var last_ribbon_tick := -1
	var nozzle_visual: StreamVisual
	var landing_visual: StreamVisual
	var shadow_visual: StreamVisual


## One thrown piece of an impact: the fat blob that comes off the hit, or one of
## the small specks around it. Unlike a landing droplet, which is settled sauce
## sitting where it landed, these fly -- so they carry a velocity and fall.
class MayoSpeck:
	## As `LandingDropletPool.Droplet.sauce`, and for the same reason.
	var sauce := ContaminationGrid.KIND_MAYO
	var active := false
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var radius := 0.02
	## Per-axis multipliers on `radius`, drawn once. Mayonnaise does not come
	## off a surface as beads: it comes off in lumps, and a lump is not round.
	var lumps := Vector3.ONE
	## Which way it was thrown, kept so it can be drawn stretched along its own
	## travel without renormalising a velocity that gravity is bending.
	var heading := Vector3.FORWARD
	## Where it was when it was last tested for landing: the swept ray runs from
	## here, so a lump moving faster than its own size cannot pass through a
	## floor between two frames.
	var last_tested := Vector3.ZERO
	## Whose squirt threw it, so the mark it leaves belongs to the same coat as
	## the strand that caused it. Held as a peer id rather than as the `Shooter`
	## so a player leaving mid-flight cannot keep a freed one alive.
	var peer_id := 1
	## Which frame it is allowed to cast on, spreading the tests over the stride
	## exactly as `MayoPoint.collision_slot` does for the strand.
	var cast_slot := 0
	## The two axes across `heading`, already rolled and already scaled by this
	## lump's own uneven proportions.
	##
	## **Worked out once, at spawn.** `heading` never changes after the lump is
	## thrown, so the two cross products, two normalises and the roll's sine and
	## cosine that used to run per lump per frame were recomputing a constant
	## sixty times a second.
	var axis_x := Vector3.RIGHT
	var axis_y := Vector3.UP
	## And `heading` scaled by the third proportion, for the same reason.
	var axis_z := Vector3.FORWARD
	var expires_at := 0.0

@export_group("Mayo Stream — Reference Values")
@export_range(0.2, 12.0, 0.01, "suffix:m") var stream_range := 5.88
@export_range(0.5, 25.0, 0.1, "suffix:m/s") var extend_speed := 20.0
## Point delivery stays fixed when travel speed changes, preserving damage and flow.
@export_range(0.5, 25.0, 0.1, "suffix:m/s") var emission_speed := 14.0
## A tap keeps firing for at least this long. Emission is a couple of points a
## frame, so a click held for one frame put out two of them -- not enough to be
## a strand, or to leave anything but a dot.
@export_range(0.0, 0.5, 0.01, "suffix:s") var minimum_fire_time := 0.1
## And the trigger is dead for this long afterwards. Without it the minimum
## above re-arms on every press, so holding the button down and hammering it
## came out the same: one unbroken stream. With it, taps are separate squirts.
@export_range(0.0, 1.0, 0.01, "suffix:s") var fire_cooldown_time := 0.15
## How far apart the strand's points are, which is also how finely it samples
## what it hits: a sweep across someone's face only marks them where a point
## lands, so at 0.09 a quick flick left three dots rather than a line.
@export_range(0.025, 0.25, 0.005, "suffix:m") var point_spacing := 0.075
@export_range(0.02, 0.2, 0.001, "suffix:m") var strand_thickness := 0.093
@export_range(0.0, 0.5, 0.01, "suffix:m") var muzzle_forward_offset := 0.15
## Reference powered lifetime at emission_speed; travel-speed changes scale it
## in _simulate_points so the pressure envelope retains the same reach.
@export_range(0.02, 1.5, 0.001, "suffix:s") var point_time_lifetime := 0.42
@export var use_time_lifetime := true
@export var use_distance_lifetime := true
@export_range(0.0, 30.0, 0.1, "suffix:m/s²") var gravity_acceleration := 9.8

@export_subgroup("Squeeze Pressure")
## How much of its speed the stream loses by the end of a squirt.
##
## A squeeze bottle is not a tap. The first of a squirt is the bottle at full
## pressure and it carries; by the time the hand has closed there is almost
## nothing behind it and what comes out drops at your feet. Without this the
## emission speed was a flat `extend_speed` from the first frame of a burst to
## the last, so a squirt reached exactly as far at the end as at the start and
## then stopped dead.
##
## 0 restores that flat behaviour.
@export_range(0.0, 0.95, 0.01) var burst_pressure_falloff := 0.72
## How long the squeeze takes to run down to that. Defaults to the length of a
## full-tank burst, so a squirt held to its limit ends at the bottom of the
## curve -- which is the case this is for.
@export_range(0.1, 10.0, 0.05, "suffix:s") var burst_pressure_seconds := 1.0
## The shape of the run-down. 1 is a straight line; above 1 holds the pressure
## and drops it late, below 1 loses it early.
@export_range(0.2, 4.0, 0.05) var burst_pressure_curve := 1.7

@export_group("Tutorial")
enum MapKind { FESTIVAL_STREET, TUTORIAL_RECTANGLE, TOMATINA, TEXAS_FAIR }

const TexasFair := preload("res://scripts/texas_fair.gd")
const LooseProp := preload("res://scripts/texas_loose_prop.gd")
const FairBoard := preload("res://scripts/texas_mission_board.gd")
const TexasFairEncounters := preload("res://scripts/texas_fair_encounters.gd")
const FairSectors := preload("res://scripts/texas_fair_sectors.gd")
const PigOrder := preload("res://scripts/texas_pig_order.gd")
const POPCORN_DAMAGE := 12.0
const POPCORN_PUSH_SPEED := 14.0
const POPCORN_LIFT_SPEED := 9.0
@export var stream_texas_fair_sectors := false
var _fair_guest_wall_start := 0
var _fair_guest_paint: Dictionary[int, PackedByteArray] = {}
var _fair_sector_ticket := 0
var _fair_pending_sector := -1
var _fair_debug_reset_on_return := -1
var _fair_door_votes: Dictionary[int, int] = {}
var _fair_sector_ready: Dictionary[int, bool] = {}
var _fair_sector_scene: PackedScene
var _fair_sector_cover: ColorRect
var _texas_fair: TexasFair
var _fair_board: FairBoard
var _fair_board_lower := 0.
var _texas_encounters: TexasFairEncounters
## The combat/player implementation is shared. Only this small map profile changes
## the floor, boundaries, spawn markers and tutorial obstacles.
@export var map_kind: MapKind = MapKind.FESTIVAL_STREET
## 토마티나 전용: 노드로 편집한 맵 씬(루트 = TomatinaMapEditor). 비워 두면 원래 코드 맵.
@export var tomatina_map_scene: PackedScene
@export var festival_street_map_scene: PackedScene
const FestivalLayout := preload("res://scripts/festival_street_layout.gd")
var _festival_street_map: Node3D
var _festival_layout: FestivalLayout
## Whether this world runs the opening sequence.
##
## **Per world, not per process.** A scene that embeds `main.tscn` to get a real
## street and a real player -- the two scale-comparison scenes do exactly that --
## gets its own copy of this and can turn the sequence off in the scene file,
## without touching whether it runs anywhere else. An exported property is set
## while the instance is being built, which is before `_ready()` and therefore
## before `_build_tutorial` looks at it.
##
## `MayoTutorial.disabled` is the other switch, and it is process-wide: it exists
## for the headless probes, which have no scene file to put an override in. Either
## one being set keeps the sequence out of this world.
@export var tutorial_enabled := true
## A stage world starts with normal equipment, shows a kill objective and lets
## the authority decide when the initial enemy roster has been eliminated.
@export var stage_mode := false
## 사격 연습장으로 띄운다(`PracticeRange`). `map_kind`는 TOMATINA여야 한다: 사격·파츠·반동이
## 전부 스테이지 2의 것 그대로이고, 맵과 표적과 장비 고르는 법만 다르다.
@export var practice_range := false
## 스테이지 2의 일반 토마토를 미리 세워 두지 않고, 일행이 지나가는 동안 상자·토마토 트럭·
## 지붕에서 주기적으로 소환한다 (`TomatinaSpawner`). 끄면 예전처럼 처음부터 서 있다.
@export var tomatina_dynamic_spawns := true
## 다른 공간(사무실)이 이 월드를 품고 있다. 하늘·해·음악·마우스·카메라를 스스로 잡지 않고,
## 품은 쪽이 `set_embedded_active`로 넘겨줄 때만 움직인다. Esc와 캐릭터 바꾸기도 품은
## 쪽의 것이다.
@export var embedded := false
## The shipped app owns networking outside the replaceable play world. Legacy
## development scenes may keep the in-world F2 panel by leaving this enabled.
@export var network_ui_enabled := true

@export_group("Enemies")
## How fast they walk, as a fraction of the player's walking speed. Under 1 they
## can always be walked away from, which is what makes a chase a decision rather
## than a fight you cannot leave -- and the player can still run at twice their
## walk, so the escape is always there. It is the comparison that matters, so it
## is stored as the fraction and not as a speed.
@export_range(0.1, 2.0, 0.05) var enemy_speed_fraction := 0.7
## The toast rushers can be outrun, but not merely walked away from. Their low
## health makes turning to spray one down the intended answer to the charge.
@export_range(0.1, 3.0, 0.05) var toast_rusher_speed_fraction := 1.65
## Between the 0.70 bruiser and 1.65 toast: threatening, but its planted-claw
## recovery can still be exploited on foot.
@export_range(0.1, 3.0, 0.05) var fry_stalker_speed_fraction := 1.10
## Draws every enemy's sight and give-up ranges on the ground. **`F3` toggles
## it.** A development aid: the ranges are invisible otherwise, so tuning them
## is guesswork about why a body did or did not set off.
@export var show_enemy_sight := false:
	set(value):
		show_enemy_sight = value
		_apply_enemy_sight_rings()

@export_group("Sauce Supply")
## How fast the bottle empties while sauce is actually coming out, as a fraction
## of a full tank per second. A full tank therefore lasts `1 / flow` seconds of
## delivery, and what is left lasts `sauce / flow` -- which is what
## `sauce_seconds_left` reports and what the HUD counts down.
@export_range(0.005, 1.0, 0.005, "suffix:tank/s") var sauce_flow_per_second := 1.0 / 12.0
## The three points the squirt-length curve is pinned to: how long one press
## runs on a full tank, on a half one, and on the last of it. Straight lines
## between them, and it keeps getting shorter the whole way down -- there is no
## level at which it stops falling and settles.
@export_range(0.2, 10.0, 0.05, "suffix:s") var full_burst_seconds := 1.0
@export_range(0.1, 10.0, 0.05, "suffix:s") var half_burst_seconds := 0.45
## What is left at the very bottom. Kept clear of `minimum_fire_time`, which
## every press is owed anyway, so the last squirt is still a squirt -- there is
## only 0.1 s between the two now, so shortening this much further would hand
## the whole bottom of the curve over to the minimum.
@export_range(0.05, 10.0, 0.05, "suffix:s") var empty_burst_seconds := 0.2
## Which tank level counts as "half" for the middle point above.
@export_range(0.05, 0.95, 0.01) var burst_midpoint := 0.5
## The pause after a press has run its allowance out. The trigger comes back on
## its own at the end of it -- holding the button through the pause starts the
## next squirt without letting go -- so firing on a full bottle settles into a
## second on, half a second off, with the on half shrinking as the tank drains.
## Longer than `fire_cooldown_time`, which is the much shorter gap between two
## squirts the player ended themselves by letting go.
@export_range(0.0, 3.0, 0.05, "suffix:s") var spent_burst_cooldown := 0.5
## **Shaking the bottle.** Hold the right button and shake the mouse: the view
## stays put, the bottle goes up and down, and a gauge fills from the first
## shake -- all the way after `bottle_charge_seconds` of full-strength shaking.
## Stop, and the gauge holds for `bottle_charge_hold_seconds`, then runs down at
## the rate that would empty a full one in `bottle_charge_fade_seconds`; shake
## again while it is running down and it climbs from whatever is left. The next
## shot spends the whole gauge, whatever it holds, and is boosted by that much:
## it throws further, and delivers like a full bottle however little is in it.
##
## How fast the mouse has to travel to count as a full-strength shake.
@export_range(200.0, 10000.0, 50.0, "suffix:px/s") var bottle_shake_full_speed := 2200.0
## How long a full-strength shake takes to fill an empty gauge.
@export_range(0.1, 10.0, 0.05, "suffix:s") var bottle_charge_seconds := 1.0
## How long the gauge holds once the shaking stops, before it starts to drain.
@export_range(0.0, 20.0, 0.1, "suffix:s") var bottle_charge_hold_seconds := 3.0
## How long a full gauge takes to drain; a part-full one drains at the same rate.
@export_range(0.1, 10.0, 0.05, "suffix:s") var bottle_charge_fade_seconds := 3.0
## What a full gauge adds to the speed the sauce leaves at, and to how far it
## is carried before the pressure leaves it. A part-full one adds its share.
@export_range(0.0, 1.0, 0.01) var bottle_charge_speed_bonus := 0.3
@export_range(0.0, 2.0, 0.01) var bottle_charge_range_bonus := 0.5
## Refills while not firing. Off: the stations hand the sauce out now, so the
## tank is a thing you walk back to fill rather than something that quietly
## fills itself while you stand around. Left exported because turning it up is
## the one-line way to try the game without the walk.
@export_range(0.0, 1.0, 0.005, "suffix:tank/s") var sauce_refill_per_second := 0.0
## How close to a stall you have to be for it to serve you, measured flat from
## the front of its counter. The player is 1.28 m across, so this is a step or
## two back from the counter rather than a room-sized trigger.
@export_range(0.5, 8.0, 0.1, "suffix:m") var refill_reach := 2.6

@export_group("Mustard")
## **Mustard as a set of scales on the mayo numbers, not a second set of them.**
##
## Everything mayo does is tuned against everything else it does -- the squirt
## length against the drain rate, the pause against the minimum every press is
## owed -- and a parallel copy of those numbers is a second thing to keep in
## step with the first. Three scales say what mustard *is* instead: slower out
## of the nozzle, a shorter squirt, and longer between them.
@export_range(0.2, 1.0, 0.01) var mustard_speed_scale := 0.68
@export_range(0.2, 1.0, 0.01) var mustard_burst_scale := 0.75
@export_range(1.0, 4.0, 0.05) var mustard_pause_scale := 1.8

@export_group("Ketchup")
## How far the blast reaches. Damage and sauce both stop here, and every body
## inside it takes the same hit -- see the note in `_burst_ketchup`.
@export_range(0.5, 16.0, 0.1, "suffix:m") var ketchup_burst_radius := 6.5
## What it takes off a body inside that, at full strength at the centre and
## nothing at the rim. Six stacks is two bottles or two players, so this is worth
## more than the squirting that built it -- otherwise the sauce is a worse way of
## doing what the stream already does.
@export_range(0.0, 60.0, 0.5) var ketchup_burst_damage := 12.0
## What a *tomato* going off takes off the tomatoes inside its own burst
## radius, flat to the rim like the ketchup blast. A fraction of that blast:
## a death is free, a six-stack is earned. Enough that a pack set off in the
## middle chains, not enough that one kill clears a street. Players are
## never hurt by it, for the same reason they are not hurt by the blast.
@export_range(0.0, 60.0, 0.5) var tomato_burst_damage := 8.0
## The overripe tomato is the exception: it is a bomb, it says so for
## `OVERRIPE_BURST_DELAY` before it goes, and it does not care whose side
## anybody is on. What it takes off every other tomato in its radius -- one
## hit, flat to the rim, stopped by a wall -- is more than a grunt has, so
## popping one inside a pack takes the pack with it.
@export_range(0.0, 200.0, 0.5) var overripe_burst_damage := 45.0
## And what it takes off a player standing in it: this share of that player's
## own maximum health, the same anywhere inside the radius. The throw still
## falls off towards the rim -- see `_blast_players`.
@export_range(0.0, 1.0, 0.01) var overripe_burst_player_health_share := 0.4
## How many pieces fly, and how fast. Decoration and a warning: what the blast
## marks is decided by the blast, not by where a fragment happens to land.
@export_range(0, 64, 1) var ketchup_fragments := 28
@export_range(0.5, 30.0, 0.5, "suffix:m/s") var ketchup_fragment_speed := 7.0
## How big a piece is, drawn between these two. Fatter than the spray a strand
## throws: this is a body coming apart, and pieces the size of stream spatter read
## as the stream rather than as the thing that just happened.
@export_range(0.01, 0.4, 0.005, "suffix:m") var ketchup_fragment_radius_min := 0.05
@export_range(0.01, 0.4, 0.005, "suffix:m") var ketchup_fragment_radius_max := 0.11
## How many splats the blast leaves on the ground, out to the radius. Scaled with
## the radius rather than kept: the disc at 6.5 m is two and a half times the area
## it was at 4 m, and the same count over it is a scatter rather than a mess.
@export_range(0, 160, 1) var ketchup_ground_splats := 68

## Landing a jump in juice kicks it up, and so does every stride of a run through
## it, at a third of the count and half the height. This many pieces fly off a
## jump, each thrown outward from the feet and upward at a speed drawn between
## the two lifts, so they top out anywhere from the ankle to above the head.
## None of it lands on the jumper: the ring starts outside the capsule and
## travels away from it. Pure decoration, thrown on every peer from its own
## dice off the jump or the run it can see in the player packet -- see
## `_update_juice_kickup`.
@export_group("Juice Jump")
@export_range(0, 48, 1) var juice_jump_pieces := 18
@export_range(0.0, 12.0, 0.1, "suffix:m/s") var juice_jump_lift_min := 2.0
@export_range(0.0, 16.0, 0.1, "suffix:m/s") var juice_jump_lift_max := 6.5
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var juice_jump_spread := 2.4

## What the spitter fires: a lump that crosses the street rather than a
## hitscan, so it can be seen coming and stepped out of. A touch faster than
## the player's own stream leaves the nozzle (`emission_speed`), so it still
## wins a straight trade at range but is a dodge up close.
@export_group("Ketchup Spit")
@export_range(1.0, 40.0, 0.5, "suffix:m/s") var spit_speed := 16.0
## What it takes off whoever it lands on. A grunt's bump is six, a brute's
## fourteen; this is a ranged hit every three seconds, so it sits between.
@export_range(0.0, 60.0, 0.5) var spit_damage := 10.0
@export_range(0.05, 1.0, 0.01, "suffix:m") var spit_radius := 0.22

@export_group("Sauce Reliability")
## Above this the bottle is dependable: the stream starts the instant the
## trigger does and does not break.
@export_range(0.0, 1.0, 0.01) var steady_level := 0.20
## Between `spluttering_level` and `steady_level` the nozzle is unreliable --
## it catches, and the stream breaks up. Below it, only air comes out.
@export_range(0.0, 1.0, 0.01) var spluttering_level := 0.05
## Chance that a single roll, while unreliable, catches instead of delivering.
@export_range(0.0, 1.0, 0.01) var catch_chance := 0.35
## How often the nozzle is put to the test while the trigger is down. The first
## roll of a press happens immediately, which is what makes a press at a low
## bottle start late rather than straight away.
@export_range(0.02, 2.0, 0.01, "suffix:s") var catch_roll_interval := 0.22
## How long a catch holds the sauce back for.
@export_range(0.0, 2.0, 0.01, "suffix:s") var catch_delay_min := 0.08
@export_range(0.0, 2.0, 0.01, "suffix:s") var catch_delay_max := 0.30
## How many rolls in a row may catch. At 2 a third consecutive catch cannot
## happen: the bottle is unreliable, not broken, and a run of them long enough
## to feel like the trigger has stopped working is not the intent.
@export_range(0, 10, 1) var max_consecutive_catches := 2
## How often an empty bottle puffs. This is what a sound and a puff of vapour
## hang off, so it is a rate rather than every frame.
@export_range(0.02, 2.0, 0.01, "suffix:s") var air_puff_interval := 0.12

@export_group("Emission Shape")
## Both are absolute, while the spacing between points is not, so what they do
## to the look of the line depends on the density: at 0.045 m spacing the old
## values threw each point sideways by 40% of the step to the next one, and the
## strand read as a zigzag rather than as a line with some life in it. Halved
## with the spacing, so the ratio is what it was.
@export_range(0.0, 0.05, 0.001, "suffix:m") var lateral_position_jitter := 0.0045
@export_range(0.0, 0.08, 0.001, "suffix:rad") var yaw_angle_jitter := 0.003
## A fraction of the launch speed, so what it does depends on that speed: at
## 7 m/s a tenth was a spread of 0.7 m/s, and at 14 it was 1.4, which pulled
## neighbouring points apart faster than the strand could hold and tore it with
## the aim standing still. Halved with the speed, so the spread is what it was.
@export_range(0.0, 0.5, 0.01) var speed_magnitude_jitter := 0.02
@export_range(0.0, 1.0, 0.01) var inherited_player_velocity := 0.22
## What the nozzle may have in the air at once, and so how long an arc can be
## before the stream has to wait for some of it to land. Worth reading in
## seconds: at the current density it is 640 / (14 / 0.075) = 3.4 s of stream,
## which covers everything but a near-vertical shot.
@export_range(32, 1024, 1) var maximum_point_count := 640
## Adjacent points further apart than this are treated as separate strands: the
## ribbon breaks there and no spacing correction is applied. In metres, not in
## point spacings. These are reference distances at emission_speed; faster
## travel scales both thresholds to preserve the strand at the same delivery rate.
@export_range(0.05, 2.0, 0.01, "suffix:m") var strand_break_distance := 0.27
## The same, for points the pressure has left. A jet under pressure is taut and
## a sweep snaps it; sauce already falling is a thread of liquid that stretches
## instead. One threshold had to be both, and whichever way it was set one of
## them was wrong: tight enough to tear on a fast turn shattered every falling
## strand into single points.
@export_range(0.05, 4.0, 0.01, "suffix:m") var falling_break_distance := 1.2

@export_group("Collision Budget")
@export_range(1, 4, 1) var raycast_frame_stride := 1
@export_range(0.0, 0.03, 0.001, "suffix:m") var raycast_min_accumulated_motion := 0.004
## How far a point has to have travelled before it can hit the player who fired
## it. The muzzle sits inside its owner's own capsule, so a point leaving it
## would hit them immediately; past this it is clear of them and fair game, and
## sauce fired straight up, or walked into, comes back on you. Has to stay clear
## of the capsule's radius, which is 0.64.
@export_range(0.0, 4.0, 0.05, "suffix:m") var self_hit_distance := 1.2

@export_group("Release Pressure")
@export_range(0.0, 1.0, 0.01) var release_pressure_loss := 0.55
@export_range(0.2, 6.0, 0.1) var release_pressure_curve := 1.6

@export_group("Inertial Bend")
@export_range(0.0, 1.0, 0.01) var front_follow := 0.12
@export_range(0.2, 4.0, 0.1) var follow_curve_power := 1.8
@export_range(1, 8, 1) var spacing_constraint_passes := 3

@export_group("Landing and Grid")
@export_range(0.05, 0.5, 0.005, "suffix:m") var grid_cell_size := 0.05
## Splat radius in metres. Converted to cells internally, so changing the
## cell size does not change how big a splat is.
## Every surface that can take sauce uses this, so a splat is the same size on
## all of them. Its cost is the square of how many cells it spans.
@export_range(0.05, 1.5, 0.01, "suffix:m") var contamination_brush_radius := 0.2
## Bodies carry their own grid size, independently of the floor and walls. The
## brush is still shared, so a splat stays the same size in metres on every
## surface even when this cell size changes.
@export_range(0.005, 0.2, 0.001, "suffix:m") var body_cell_size := 0.025
@export_range(0.05, 0.5, 0.01, "suffix:s") var landing_transition_time := 0.16
## Kept at what the droplet pool can hold for two players firing at once. See
## the note on POOL_SIZE before raising it.
@export_range(0.1, 2.0, 0.01, "suffix:s") var droplet_lifetime := 0.34
## Droplets thrown by one landing. The pool they come from is one per world, not
## one per player, so this is multiplied by every strand landing at once: at
## seven, two players firing filled all 512 slots and began overwriting droplets
## that were still alive.
@export_range(1, 16, 1) var droplets_per_landing := 4
## How big a settled droplet is, drawn between these two. Exported because they
## were two literals in the spawn loop, which is the last place anyone tuning the
## look of the sauce would think to look.
@export_range(0.005, 0.2, 0.001, "suffix:m") var droplet_radius_min := 0.024
@export_range(0.005, 0.2, 0.001, "suffix:m") var droplet_radius_max := 0.052
## Droplets are static beads placed where a point settles, with no gravity and
## no fall: on a floor they read as spatter, on a wall or a player they would
## hang in the air. Now that walls and bodies land like the floor does, which
## surfaces throw them is a choice rather than a side effect of the phase.
@export var droplets_on_floor := true
@export var droplets_on_surfaces := false

@export_group("Aim")
@export_range(0.01, 1.0, 0.01, "suffix:°/px") var mouse_sensitivity := 0.12
@export_range(60.0, 89.0, 1.0, "suffix:°") var pitch_limit_degrees := 85.0

@export_group("Camera")
@export var start_in_first_person := true
@export_range(35.0, 90.0, 1.0, "suffix:°") var camera_fov := 74.0
@export_range(0.2, 3.0, 0.01, "suffix:m") var eye_height := 1.04
@export_range(-3.0, 3.0, 0.01, "suffix:m") var shoulder_offset_right := 1.10
@export_range(-2.0, 3.0, 0.01, "suffix:m") var shoulder_offset_up := 0.68
@export_range(0.5, 10.0, 0.05, "suffix:m") var shoulder_distance := 4.80
## Points nearer than this to the camera are dropped from the ribbon so the
## strand root does not fill the screen in first person. 0 disables it.
@export_range(0.0, 1.0, 0.01, "suffix:m") var strand_near_cull_distance := 0.34
## Going down is mostly a backwards pitch; the roll is a little asymmetry on top.
@export_range(0.0, 100.0, 1.0, "suffix:°") var fall_camera_roll_degrees := 14.0
@export_range(0.0, 90.0, 1.0, "suffix:°") var fall_camera_pitch_degrees := 80.0
@export_range(-60.0, 60.0, 1.0, "suffix:°") var fall_body_roll_degrees := 12.0
## How far the capsule and the view sway while catching their balance.
@export_range(0.0, 60.0, 1.0, "suffix:°") var stumble_body_roll_degrees := 17.0
@export_range(0.0, 30.0, 0.5, "suffix:°") var stumble_camera_roll_degrees := 7.0
@export_range(0.0, 20.0, 0.5, "suffix:°") var stumble_camera_pitch_degrees := 3.0
@export_range(0.05, 2.0, 0.01, "suffix:m") var fall_camera_height := 0.56

@export_group("Weapon Hold")
@export_range(-0.6, 0.6, 0.01, "suffix:m") var weapon_offset_right := 0.155
@export_range(-0.6, 0.3, 0.01, "suffix:m") var weapon_offset_up := -0.08
@export_range(0.1, 1.0, 0.01, "suffix:m") var weapon_offset_forward := 0.28
## Total length of the production tube viewmodel. The authored source is 1.2 m
## tall and is uniformly fitted to this length at runtime.
@export_range(0.08, 0.5, 0.01, "suffix:m") var bottle_length := 0.35
## The nozzle's opening. The tube is authored geometry now, so nothing is built
## from this; it sets how wide the strand's ribbon is where it leaves the tip,
## see `_nozzle_segments`.
@export_range(0.02, 0.14, 0.005, "suffix:m") var bottle_radius := 0.052
## Reference convergence distance in front of the physical muzzle. A strong
## stream also checks for surfaces on the way to its natural sight crossing.
@export_range(0.5, 12.0, 0.05, "suffix:m") var aim_convergence_distance := 4.4
@export var show_crosshair := true
## The key list in the corner of the screen. **`F4` toggles it.** On by default
## while this is a prototype: every switch here is a key and nothing else says
## which.
@export var show_key_legend := false:
	set(value):
		show_key_legend = value
		if is_instance_valid(_key_legend):
			_key_legend.visible = value

@export_group("Party Scaling")
## How much tougher a heavy gets per extra player. Solo health times
## `1 + heavy_health_per_player * (players - 1)`: at 0.6 a four-player heavy has
## 2.8 times a solo one's contamination to soak.
@export_range(0.0, 3.0, 0.05) var heavy_health_per_player := 0.6
## How many players hosing a heavy at once it takes to shove it at full
## strength. Fewer than that and it is pushed by only that share.
##
## **Four rather than the party size, on purpose.** Measured against the party
## size a solo player *is* the whole party and would get the full shove, which
## is the opposite of the point. At four: one bottle pushes a heavy at 1.2 m/s
## against its 3.6 m/s walk, so it comes on regardless; all four together push
## at 4.8 and it goes backwards. There are no roles in this fight -- everybody
## carries the same bottle -- so what a team does that one player cannot is
## arrive together, and this is where that pays.
@export_range(1, 8, 1) var shove_full_party := 4
## Legacy maps' minion curve. Tomatina uses its own gentler wave curve below.
@export_range(0.0, 3.0, 0.05) var minion_spawn_per_player := 0.75

@export_group("Enemy Feedback")
## How long after landing a hit a player still counts as "hitting" that enemy,
## and so still gets the camera shake when it flinches or goes down.
##
## It is a window rather than an instant because a flinch is decided by the hit
## that crossed the threshold, and at 187 landings a second the odds that *your*
## point was the exact one are poor -- everyone hosing it should feel it.
@export_range(0.02, 2.0, 0.01, "suffix:s") var hit_credit_seconds := 0.2
## How hard the view kicks when an enemy you are hitting flinches, and when one
## goes down. The kick is toward the enemy, so it reads as the hit connecting.
@export_range(0.0, 20.0, 0.1, "suffix:°") var flinch_shake_degrees := 0.0
@export_range(0.02, 1.0, 0.01, "suffix:s") var flinch_shake_seconds := 0.12
@export_range(0.0, 30.0, 0.1, "suffix:°") var kill_shake_degrees := 0.0
@export_range(0.02, 2.0, 0.01, "suffix:s") var kill_shake_seconds := 0.3
## What a hit from behind is worth, against the same hit from the front. The
## crosshair marks it the way it marks the boss's weak spot.
@export_range(1.0, 4.0, 0.05) var backstab_multiplier := 1.5
## How fast a tomato blast throws the bodies it hurts. It runs down over
## `MayoEnemy.BLAST_PUSH_SECONDS`, so 10 m/s is about 1.25 m for a minion and
## half that for a heavy. Short on purpose: a crowd thrown wide is a crowd the
## next ketchup burst no longer covers.
@export_range(0.0, 30.0, 0.5, "suffix:m/s") var blast_knockback_speed := 10.0
## How long a bursting tomato's juice takes to reach a body at the rim of its
## ring; one beside it is reached almost at once. This is the beat of a chain
## of bursts. Zero lands it all in the frame of the burst, as it used to.
@export_range(0.0, 0.5, 0.01, "suffix:s") var chain_burst_delay := 0.12
## How hard a tomato blast rocks the view of a player standing on it. The
## ketchup burst does not: that is sauce landing, not a blast.
@export_range(0.0, 10.0, 0.1, "suffix:°") var blast_shake_degrees := 1.6

@export_group("Sound")
## Everything this prototype makes a noise with goes through here: the squirt,
## the impact splats, the air puff. **`M` toggles it in game.**
##
## M also mutes the imported part and combat effects.
@export var muted := false:
	set(value):
		muted = value
		_apply_mute()

@export_group("Connection")
## How long a landing keeps the stream counted as "on a body".
##
## **This is the answer to a continuous weapon.** There is no hit event to
## punctuate -- 187 points land a second and no one of them means anything --
## but there is a hit *state*, and it is true or false on every frame. The
## reticle, the sound and the spray all read it, so the moment the stream comes
## onto a monster everything changes at once, and the moment it slides off,
## everything goes back.
@export_range(0.02, 1.0, 0.01, "suffix:s") var on_target_window := 0.12
## How fast that state fades in and out. Faded, because the stream lands in
## points: switched, the reticle strobes.
@export_range(0.01, 1.0, 0.01, "suffix:s") var connection_fade_seconds := 0.07
## The loop's pitch while the stream is on a body, against 1.0 in the air. Below
## one on purpose: sauce hitting meat should sound thicker, not brighter.
@export_range(0.5, 1.5, 0.01) var on_target_pitch := 0.82
## And how much louder it gets there.
@export_range(-12.0, 24.0, 0.5, "suffix:dB") var on_target_volume_db := 3.0
## Swapped in for `spray_loop_sound` while the stream is on a body, when there
## is one. Empty falls back to the pitch and volume above, which is enough to
## tell the two apart on its own.
@export var spray_loop_on_target_sound: AudioStream = preload("res://assets/audio/sauce/contact_loop.wav")
## The spray thrown off a body rather than off the street: more of it, thrown
## wider. The blob and speck sizes are shared with the world impact.
@export_range(1.0, 6.0, 0.1) var body_impact_multiplier := 2.0

@export_group("Impact Spray")
## The fat blob thrown back off a hit, and the fine stuff around it. Two sizes
## rather than one spread: a single random range gives a cloud of middling
## specks, and what an impact reads as is one big piece and a scatter.
## **Tuned as mayonnaise, not as water.** Sauce this thick does not atomise: it
## leaves a surface as a few fat lumps travelling slowly and dying quickly, not
## as a fine fast mist. Every default below is that one decision -- fewer, much
## bigger, much slower, and stopped by the air almost at once.
@export_range(0, 8, 1) var impact_blobs := 1
@export_range(0, 24, 1) var impact_specks := 1
@export_range(0.005, 0.25, 0.001, "suffix:m") var impact_blob_radius := 0.135
@export_range(0.002, 0.15, 0.001, "suffix:m") var impact_speck_radius := 0.085
## How fast they come off. Slow, and slower than a liquid would be: sauce this
## thick barely separates from what it hits. A lump goes an arm's length and
## lands; it does not carry across a room.
@export_range(0.1, 20.0, 0.1, "suffix:m/s") var impact_blob_speed := 1.3
@export_range(0.1, 20.0, 0.1, "suffix:m/s") var impact_speck_speed := 2.1
## How far the lumps stray from the bounce, 0 to 1.
##
## **0 throws them all straight along the bounce; 1 throws them anywhere at all
## off the surface.** This replaced a pair of offsets added either side of the
## bounce direction, which could not do what it says: adding even a very large
## offset across a unit vector still lands inside a cone about it, so the old
## knob approached 90 degrees and never passed it however far it was turned up.
## Sauce hitting a wall hard throws some of itself back along that wall, and
## that needs the whole hemisphere.
@export_range(0.0, 1.0, 0.01) var impact_scatter := 0.85
@export_range(0.05, 6.0, 0.01, "suffix:s") var impact_lifetime := 2.4
## What share of gravity the lumps feel. Under one so the fan has time to read
## before they drop -- but not so light that they hang. Together with
## `impact_lifetime` this has to actually land them: at 0.5 g a lump falling a
## metit and a half takes 0.78 s, and it used to be given 0.55 s, so most of
## them simply expired in mid-air and left nothing on the ground.
@export_range(0.0, 1.0, 0.01) var impact_gravity_scale := 0.62
## How long a lump spends popping up to full size. Cartoon squash and stretch:
## it arrives *growing* rather than at full size, which is what makes it read as
## drawn rather than simulated.
##
## In seconds rather than as a share of the lifetime, because the lifetime is
## now a long safety net -- as a share it stretched the pop to half a second and
## the snap went out of it.
@export_range(0.0, 0.5, 0.005, "suffix:s") var impact_pop_seconds := 0.08
## How far past full size the pop swells before settling back. **The bounce in
## squash and stretch.** The first version of this claimed to overshoot and did
## not -- the curve it used rose to exactly 1.0 and no further, so the lump grew
## and then only ever shrank. Zero here restores that behaviour.
@export_range(0.0, 1.5, 0.05) var impact_pop_overshoot := 0.45
## And what it shrinks to by the end.
##
## **`impact_lifetime` is now a safety net rather than the normal ending.** A
## lump is meant to land, mark what it hit and be taken out of the air there, so
## the size curve has to stay near full for the whole flight -- which is why
## this sits close to one. Only a lump that never reaches anything runs the
## clock out.
@export_range(0.0, 1.0, 0.01) var impact_end_scale := 0.2
## How long the shrink at the end takes. Only a lump that never reached anything
## gets this far -- one that lands is taken out of the air at full size.
@export_range(0.05, 2.0, 0.01, "suffix:s") var impact_fade_seconds := 0.3
## Whether the thrown lumps mark whatever they come down on.
##
## They are decoration everywhere else, but sauce this thick does not evaporate:
## what gets flicked off a monster lands on the street around it, and the ring
## of spatter is most of what says a fight happened here. Marks only -- see
## `_record_splat`'s `damaging`.
@export var impact_paints := true
## One in this many frames is when a given lump is tested for landing. The
## strand's own casts are budgeted the same way and for the same reason: with a
## few hundred lumps in the air, a cast each per frame is the whole budget.
@export_range(1, 4, 1) var impact_raycast_stride := 3
## How hard the air stops them, per second. Gentle: turned up, the lumps lost
## their throw in a few frames and simply fell, which read as dripping rather
## than splatting. Enough to take the edge off the launch and no more.
@export_range(0.0, 20.0, 0.1) var impact_drag := 1.1
## How far a lump is drawn out along its own travel, per metre a second. Small:
## turned up it stopped reading as a stretched blob and started reading as a
## splinter, which is worse than a bead.
@export_range(0.0, 2.0, 0.01) var impact_stretch := 0.22
## How irregular the lumps are: 0 is round beads, 1 is badly squashed. Drawn per
## lump, so no two are the same shape.
@export_range(0.0, 1.0, 0.01) var impact_lumpiness := 0.3
## How deeply the lump mesh itself is dented, before any per-instance scaling.
## This is what stops them reading as beads: `impact_lumpiness` only stretches a
## ball into an egg, whereas this puts hollows in the silhouette.
@export_range(0.0, 0.8, 0.01) var impact_lump_dents := 0.34
## The ceiling on how many can be in the air at once, and the size of the
## buffer uploaded to the renderer whenever any of them moves -- so it is a
## per-frame cost whether the slots are used or not, and worth keeping tight.
## At `impact_min_interval` 0.18 s and two pieces an impact, about eleven are
## thrown a second; even a long flight leaves this most of an order of magnitude
## of headroom. Reached, the oldest is replaced.
@export_range(16, 2048, 16) var impact_pool_size := 96
## And the ceiling on how often one may be thrown at all, per surface hit.
##
## **This is the number that decides how much is on screen**, more than the
## piece counts do, and it was far too generous: at 0.03 s a held stream threw
## 33 impacts a second, which at four pieces and three quarters of a second
## apiece is a hundred lumps in the air at once. That is a cloud, not a splat.
## At 0.09 s it is about a dozen.
@export_range(0.0, 1.0, 0.005, "suffix:s") var impact_min_interval := 0.18

@export_group("Impact Sound")
## Three liquid impact variations keep sustained hits from repeating one clip.
## Clearing the array silences regular splats; accents have their own streams.
@export var splat_sounds: Array[AudioStream] = [
	preload("res://assets/audio/sauce/splat_1.wav"),
	preload("res://assets/audio/sauce/splat_2.wav"),
	preload("res://assets/audio/sauce/splat_3.wav")]
@export var first_contact_sound: AudioStream = preload("res://assets/audio/sauce/contact.wav")
@export var defeat_sound: AudioStream = preload("res://assets/audio/sauce/defeat.wav")
@export_range(0.5, 1.0, 0.01) var splat_pitch_min := 0.9
@export_range(1.0, 2.0, 0.01) var splat_pitch_max := 1.1
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var splat_volume_db := -11.0
## How far a splat can be heard.
@export_range(1.0, 200.0, 1.0, "suffix:m") var splat_audible_distance := 40.0
## **One timer per enemy, not per stream.** Four players hosing the same monster
## is one monster being hit, and it should sound like one -- a timer per strand
## gives four overlapping trains of the same noise.
@export_range(0.01, 1.0, 0.005, "suffix:s") var splat_interval_min := 0.12
@export_range(0.01, 1.0, 0.005, "suffix:s") var splat_interval_max := 0.18
## How many splats may sound at once. Past this the hit is silent rather than
## cutting one already playing: a clipped splat is more obvious than a missing
## one.
@export_range(1, 32, 1) var splat_voices := 6

@export_group("Firing Sound")
## Empty means silent. Imported WAV loops are configured on per-world copies;
## other AudioStream types should have looping enabled in their resources.
@export var spray_start_sound: AudioStream = preload("res://assets/audio/sauce/start.wav")
@export var spray_loop_sound: AudioStream = preload("res://assets/audio/sauce/spray_loop.wav")
@export var spray_end_sound: AudioStream = preload("res://assets/audio/sauce/end.wav")
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var spray_volume_db := -18.0
## How far the loop is allowed to swing on either side of that with the
## pressure behind the squirt.
@export_range(0.0, 24.0, 0.5, "suffix:dB") var spray_pressure_volume_db := 6.0
## And how far its pitch is, as a fraction either side of 1.0.
@export_range(0.0, 0.8, 0.01) var spray_pressure_pitch := 0.15

var _local: Shooter
## peer id -> Shooter. Offline this holds the local player alone under id 1.
var _shooters: Dictionary = {}
var _net: MayoNet
## 캐릭터마다 고른 꾸미기(`Cosmetics`, 팀 진행의 `outfits`: 캐릭터 번호 -> {hat, bottle, hands, feet}).
## 축제는 `AppRoot`이, 사무실 연습장은 `OfficeLobby`가 넣는다.
var outfits: Dictionary = {}
## Assigned before this node enters the tree by AppRoot. Keeping it outside the
## replaceable world preserves ENet and the RPC path through truck/stage swaps.
var external_net: MayoNet
var _net_panel: Control
var _festival_prop_materials: Dictionary[BaseMaterial3D, ShaderMaterial] = {}
var _input_enabled := true
var _stage_input_enabled := true
var _menu_input_enabled := true
## Splat centre cells found this frame, flushed to the peers at the end of it.
## Four ints each: kind, target, cell x, cell y. See MayoNet.apply_splats.
## How long one layer of sauce takes to lay down, in seconds of the stream
## being on a spot.
##
## This is the rate limit that lets sauce pool without the head of a trail
## running away from its tail. A splat-per-layer count could not: the stream
## dumps a hundred splats on the cell it sits over against one on the far end of
## the same trail, so parking made a puddle in a fifth of a second while
## sweeping made one never.
##
## Per **layer** rather than per splat, both ends are on the same clock. Brush a
## cell in passing and it takes one layer; hold the stream on it and it takes
## one every `coat_seconds`, so at three passes to slip, about a second of
## standing on a spot puts a puddle there -- deliberately, and at a rate you can
## see coming through the stain's steps.
@export_range(0.05, 2.0, 0.05, "suffix:s") var coat_seconds := 0.35

var _pending_splats := PackedInt32Array()
## Coats are numbered by the server and ride along with the floor splats, so
## every peer groups the same splats into the same trigger pull.
var _next_coat := 0
## Peers whose lenses the authority is currently wiping, so the clear can be
## broadcast on the frame the timer runs out.
var _wiping: Dictionary = {}
var _crosshair: Control
var _visor_overlay: VisorOverlay
## The camera the host has agreed this peer is looking through: the vertical
## field of view in degrees and the aspect. The mask is painted against it, so
## what is rendered has to match it and not merely resemble it.
var _view_aspect := 16.0 / 9.0
## What the camera is actually given. The same as camera_fov whenever the window
## is a shape the session allows, which is almost always; when it is not, the
## frustum is widened and the extra is covered by bars, so the part that is left
## showing is exactly the frustum the mask was painted against.
var _rendered_fov := 74.0
## 저격 노즐로 얼마나 당겨 보고 있는가, 0(평소)~1(다 당김). 이 화면의 것일 뿐 보내지 않는다.
var _sniper_zoom := 0.0
var _letterbox: Array[ColorRect] = []
var _view_layout := Rect2()
var _hud_layer: CanvasLayer
var _shadow_material: Material
var _camera: Camera3D
var _floor: FloorContamination
var _walls: Array[ContaminableObject] = []
var _wall_indices: Dictionary[int, int] = {}
var _enemies: Array[MayoEnemy] = []
const DORMANT_GRUNT_CELL_SIZE := 24.0
var _active_tomatina_enemies: Dictionary[int, bool] = {}
var _active_tomatina_order: Array[int] = []
var _active_tomatina_order_dirty := false
var _dormant_grunt_cells: Dictionary[Vector2i, Array] = {}
var _dormant_cell_by_enemy: Dictionary[int, Vector2i] = {}
var _max_dormant_sight_range := 0.0
var _bowled_tomatoes: Array[MayoEnemy] = []
var _blast_grid_in_tick := false
var _blast_grid_built := false
var _largest_enemy_radius := 0.0
var _blast_cells: Dictionary[int, Vector2i] = {}
var _blast_buckets := {}
var _roofs: Array[StallRoof] = []
## Where the refill stations are and which way they face, so the reach test
## does not have to walk the scene tree every frame.
var _refill_stations: Array[Dictionary] = []
const ChargeProp := preload("res://scripts/tomatina_charge_prop.gd")
var _charge_props: Array[ChargeProp] = []
var _charge_prop_nav_counts: Dictionary[Vector2i, int] = {}
## The opening sequence, or null when it is switched off. It owns the order of
## events and nothing else -- every beat it runs is a system that was already
## here. See `scripts/tutorial.gd`.
var _tutorial_start_station := -1
var _tutorial_course: TutorialCourse
var _tutorial: MayoTutorial
var _tutorial_hud: MayoTutorialHud
## Every enemy the tutorial has asked for, in the order it asked, as
## `[kind, position]`. Replayed to a peer that joins late so that every peer's
## enemy list is the same list in the same order -- the state packet addresses a
## body by its index in it.
var _tutorial_spawned: Array = []
var _nav: StreetNav
var _health_hud: HealthHud
var _damage_edges: ColorRect
## Typed as the base Control, like the key legend: a `class_name` is only known
## once the editor has rebuilt its class cache, and the headless probes run
## off the checkout without one.
var _rescue_hud: Control
var _minimap: Minimap
var _key_legend: Control
var _stage_music: AudioStreamPlayer
## Half amplitude for weapon reports and local nozzle puffs.
const LOUD_COMBAT_SFX_GAIN_DB := -6.0206
var _sauce_audio: AudioStreamPlayer
var _part_equip_audio: AudioStreamPlayer
var _item_pickup_audio: AudioStreamPlayer
## The squirt's own voice, kept on two players rather than one: the loop has to
## go on sounding while the start and end one-shots play over it, and a single
## player would cut whichever was already running.
var _spray_loop_audio: AudioStreamPlayer
var _spray_edge_audio: AudioStreamPlayer
## The tutorial's heavy footsteps. Placeholder, on the same generated tones as
## the rest of the sound here.
var _footstep_voice: AudioStreamPlayer3D
var _completion_emitted := false
var _stage_roster_initialized := false
var _stage_clear_emitted := false
var _stage_objective: Control
var _objective_phase := ""
var _objective_pulse: Tween
var _objective_card: Control
var _refuge_status_label: Label

# --- La Tomatina (stage 2) ------------------------------------------------------
## Tomatoes burst by the square metre: how many floor splats a burst lays per
## m² of its disc, the most one burst may lay, and the most all bursts in one
## tick may lay between them. Six grunts going off together in a horde would
## otherwise be a thousand splats in a frame, and every one of them travels.
const TOMATO_SPLATS_PER_M2 := 6.0
const TOMATO_BURST_SPLAT_CAP := 240
const TOMATO_BURST_TICK_CAP := 300
const TOMATO_BURST_PAINT_PER_TICK := 64
const TOMATO_BURST_PAINT_PER_FRAME := 96
## Solo reinforcement budget across the three finale approaches (up from 48).
const TOMATINA_HORDE_BASE := 86
## How many of the placed grunts nearest the arch still stand there when the
## rest are summoned: the ones the opening narration shows.
const OPENING_GRUNTS := 3
## 팀이 모두 합쳐 이만큼 쓰러뜨리기 전에는 터지는 토마토(과숙)가 새로 나오지 않는다. 처음 선 셋도 늘
## 일반 토마토다. 트럭을 에워싼 토마토는 처음부터 서 있는 몸이라 그대로다.
const OVERRIPE_AFTER_KILLS := 15
## Where a body that was taken away, not killed, is put.
const RETIRED_ENEMY_DEPTH := -60.0
const FINALE_DURATION := 30.0
const FINALE_WAVES := [0.0, 9.0, 19.0]
const FINALE_SPAWN_INTERVAL := 0.28
## 2026-12-27 사용자 결정: 소화전 물은 광장 방어 30초를 버텨야 나온다. 호스는 남은 적과 압착왕에게
## 쓴다. 방어 중에는 호스가 없으므로 호스 반격(`_queue_hose_wave`)도 일어나지 않는다.
const WATER_READY_AT := FINALE_DURATION
const PLAZA_PENDING_TAG := -980
const GUARD_X_TAG := -979
const GUARD_Z_TAG := -978
const SEARCH_TAG := -977
const PLAZA_ENTRY_X := -973
const PLAZA_ENTRY_Z := -972
const PLAZA_ENTRY_LEFT := -971
const PLAZA_FLANK_X := -970
const PLAZA_FLANK_Z := -969
const PLAZA_FLANK_LEFT := -968
var _remote_searchers: Dictionary = {}
var _plaza_stalled := 0.0
var _sweep_wait := 0.0
var _last_guard := Vector3.INF
var _boss_wait := 0.0
var _plaza_previous := -1
var _flank := 2
var _flank_reserve := 0
var _flank_delay := 0.0
var _last_push := false
const FINAL_PUSH_AT := 24.0
const HOSE_PARRY_CUE := 81
const HOSE_CUT_CUE := 82
var _announced_edge := Vector3.INF
var _entry_wait := 0.0
var _approach_at := Vector3.INF
var _approach_left := 0.0
var _flank_at := Vector3.INF
var _flank_left := 0.0
const PressKing := preload("res://scripts/tomatina_press_king.gd")
const FINALE_COUNT_TAG := -999
const RESCUE_CHIME := 80
const ESCAPE_SHOVE_CUE := 2
const PRESS_KING_LOB_CUE := 7
const HOSE_COUNTERATTACK_CUE := 8
const PRESS_KING_RISE_CUE := 9
const PRESS_KING_RISE_WARNING := 6.2
const PRESS_KING_CHARGE_CUE := 24
const PRESS_KING_ROAR_CUE := 25
const PRESS_KING_LOB_EXTRA_CUE := 26
const PRESS_KING_ROAR_SOUND := preload("res://assets/audio/boss/roar.wav")
const PRESS_KING_ROAR_WAVE_COUNT := 6
const PRESS_KING_ROAR_WAVE_WINDOW := 5.0
const OVERRIPE_BURST_DELAY := 0.65
const FINALE_SPECIALS := [MayoTutorial.KIND_KETCHUP_SPITTER, MayoTutorial.KIND_CAPRESE_CRAWLER, MayoTutorial.KIND_TOMATO_BRUTE]
var _press_king_rise_left := 0.0
var _press_king_rise_at := Vector3.INF
var _overripe_bursts: Dictionary = {}
## Juice from an ordinary burst that has not reached its body yet. See
## `_splash_enemies` and `chain_burst_delay`.
const CHAIN_BURST_MIN_DELAY := 0.04
## On a grunt a brute's charge ran down: that brute's instance id.
const TRAMPLED_BY := &"trampled_by"
var _splash_ripples: Array = []
var _finale_specials_pending: Array[int] = []
const FINALE_CHECKPOINT_TAG := -998
const HOSE_PENDING_TAG := -997
const PRESS_KING_WASH_TAG := -996
const WASH_HIT_X := -976
const WASH_HIT_Y := -975
const WASH_HIT_Z := -974
var _press_king: PressKing
const TRUCK_ARRIVAL_CUE := 20
const TRUCK_ARRIVAL_TAG := -995
const TRUCK_ESCAPE_CUE := 21
const BREAKOUT_RATTLE_CUE := 22
const BREAKOUT_BREACH_CUE := 23
const BREAKOUT_TAG := -994
const REFUGE_DOOR_TAG := -993
const TOMATINA_SECTOR_TAG := -988
const REFUGE_HEAL_TAG := -987
const TomatinaSectors := preload("res://scripts/tomatina_sectors.gd")
@export var stream_tomatina_sectors := false
var _tomatina_sectors: TomatinaSectors
const REFUGE_GIFT_TAG := -992
## 잔해: 다가간 적이 있으면 10, 거기에 들이받힌 횟수를 더한 값.
const RUBBLE_GATE_TAG := -991
## 분실물: 이네스가 부탁했으면 1, 주운 것 비트 << 1, 돌려준 것 비트 << 4, 지갑이 든
## 시체 번호 + 1 << 7.
const LOST_ITEMS_TAG := -990
## 길에 떨어져 있는 이네스의 물건 하나(`TomatinaLostItems.pack_drop`).
const LOST_DROP_TAG := -989
const WorldSign := preload("res://scripts/world_sign.gd")
const TomatinaRefuge := preload("res://scripts/tomatina_refuge.gd")
const RefugeSurvivors := preload("res://scripts/tomatina_refuge_survivors.gd")
var _refuge_doors: Array[TomatinaRefuge.Door] = []
var _refuge_survivors: RefugeSurvivors
var _truck_arrival: Node3D
var _pump_generator: Node3D
## The festival-goers lying in the streets: searchable, and the sauce sticks.
var _victims: TomatinaVictims
var _boss_entrance: Node3D
var _truck_exit_requested := false
var _truck_results_ready := false
var _finale_remaining := 0
const ESCAPE_SHOVE_ACTION := 6
const CANCEL_TOMATO_CHARGE_ACTION := 8
## 고른 칸의 명품·이네스 물건을 발밑에 내려놓는다(좌클릭).
const PUT_DOWN_ITEM_ACTION := 9
const JAB_ACTION := 15
const ESCAPE_SHOVE_COOLDOWN_MS := 2000
const TOMATINA_RESCUE_WINDOW := 20.0
const TOMATINA_RESCUE_TIME := 1.0
# Two per plaza side, with the south approach left open.
const TOMATINA_HOSES := [
	Vector2(28.5, 24.0), Vector2(31.5, 24.0), # North
	Vector2(22.0, 26.25), Vector2(24.0, 31.5), # West
	Vector2(38.0, 26.25), Vector2(35.5, 31.5), # East
]
## The fire hose, once the truck is in. A toggle rather than a trigger: one
## press opens it and it runs until the player closes it, steps off the stand
## or goes down. The stream leaves under pressure and falls under gravity.
## At level aim the flight time stays the same, so speed sets the horizontal reach.
const HOSE_EXIT_SPEED := 39.0
const HOSE_AIR_DRAG := WaterSpray.DRAG
const HOSE_GRAVITY := WaterSpray.GRAVITY
const HOSE_TRACE_STEP := 1.0 / 15.0
const HOSE_MAX_FLIGHT_TIME := 6.0
const HOSE_RELEASE_SPLASH_TIME := 0.35
const MAX_RELEASED_HOSE_STREAMS := 24
const HOSE_SPRAY_RADIUS := 2.2
const HOSE_JET_RADIUS := 0.45
const HOSE_DAMAGE_PER_SECOND := 200.0
const HOSE_BRUTE_DAMAGE_PER_SECOND := 500.0
const HOSE_DEBRIS_SPLASH_RADIUS := 0.9
## How far the hose line pays out from its reel before the hose is dropped.
## Opening needs the player at the stand (`_hose_slot`); keeping it open only
## needs the hose to reach -- see `_advance_fire_hoses`.
const HOSE_TETHER := 5.0
## Backward drift from the main opening and from the steady jet, in m/s.
const HOSE_STEADY_RECOIL := 3.1
const HOSE_OPENING_SURGE := 5.5
## Floor wash samples stay close together and only wash near the surface.
const HOSE_STEP := 0.5
const HOSE_FLOOR_WASH_HEIGHT := 0.65
const HOSE_FLOOR_WASH_RADII := [0.36, 0.44, 0.52, 0.60, 0.68, 0.76, 0.86]
const HOSE_IMPACT_WASH_STEP := 0.03
const OFFICE_HOSE_IMPACT_CELL_SIZE := 0.1
const HOSE_FLOOR_WASH_OFFSETS := [-1.0, -0.5, 0.0, 0.5, 1.0]
const HOSE_WASH_CACHE_LIMIT := 512
enum HoseContact { NONE, MIST, CORE }
const HOSE_GROUND_Y := 0.1
## The patch of wall one tick of water strips clean, in metres.
const HOSE_WALL_WASH_RADIUS := 0.9
## The largest side of something the office's water washes on every face.
const OFFICE_WASH_ALL_ROUND := 1.6
const HOSE_BODY_WASH_RADIUS := 0.29
const HOSE_VISOR_WASH_RADIUS := 0.16
## How far from the nozzle the mist begins.
const HOSE_MIST_START := 4.0
static var _hose_mist_start_time := -log(1.0 - HOSE_MIST_START * HOSE_AIR_DRAG / HOSE_EXIT_SPEED) / HOSE_AIR_DRAG
## Where the nozzle is held in the aim's frame: low on the right, beside the
## view rather than under the crosshair.
const HOSE_HOLD := Vector3(0.32, -0.38, -0.32)
const HOSE_TIP := Vector3(0.0, 0.0, -0.57)
## The lurch when the main opens: the nozzle and the view are thrown up
## together over the attack, and settle while the hose runs. The rumble is
## what the view does for as long as it is open.
const HOSE_KICK_DEGREES := 5.0
const HOSE_KICK_ATTACK := 0.12
const HOSE_KICK_SETTLE := 0.36
const HOSE_RUMBLE_DEGREES := 0.35
const HOSE_LINE_UPDATE_DISTANCE := 0.012
const HOSE_TIP_CULL_MARGIN := 2.0
## The first use of water draws one counterattack before the boss arrives.
const HOSE_WAVE_COUNT := 14
const HOSE_WAVE_SOLO_COUNT := 7
## And how many of them are built in one physics tick. A body is a mesh, its
## colliders and a contamination grid; the whole horde in one frame was a
## fifth of a second with nothing drawn. Eight a tick has it all in within
## a second, which is still a wave coming in rather than a trickle.
const HOSE_REINFORCEMENT_INTERVAL := 0.11
## The coarse cell the crowd steering buckets bodies by, in metres. A body
## looks at the nine cells round its own, which reaches the two and a half
## spacings `_crowd_direction` cares about for anything up to a brute.
const CROWD_CELL := 6.0
## How many burst tomatoes' pieces stay on the road before the oldest are
## swept: a cap on scenery, not on anything the fight reads.
const TOMATO_DEBRIS_CAP := 120
const TOMATO_DEBRIS_PER_FRAME := 2
const TEXAS_FAIR_DEBRIS_CAP := 48
var _debris: Array[TomatoDebris] = []
var _pending_tomato_debris: Array[Dictionary] = []
## A player running through juice takes a drop on the glasses this often.
const JUICE_SPLASH_INTERVAL := 0.35
## How often a run or a landing in the juice puts a drop on the lens. Was one in
## two, which read as being splashed in the face on every other stride.
const JUICE_VISOR_CHANCE := 0.15
## How many coats of ketchup have to be on the street before running or landing
## in it flicks it back up onto the body. Counted the way the grid counts them:
## every pass that went over the spot adds one.
const JUICE_SPLASH_MIN_COATS := 3
## The roster's kind names, as `TomatinaMap.roster()` writes them.
const TOMATINA_KINDS := {
	"TOMATO_GRUNT": MayoTutorial.KIND_TOMATO_GRUNT,
	"TOMATO_BRUTE": MayoTutorial.KIND_TOMATO_BRUTE,
	"BOWLING_TOMATO": MayoTutorial.KIND_BOWLING_TOMATO,
	"KETCHUP_SPITTER": MayoTutorial.KIND_KETCHUP_SPITTER,
	"CAPRESE_CRAWLER": MayoTutorial.KIND_CAPRESE_CRAWLER,
}
var _fire_truck_zone := Rect2()
var _plaza_rect := Rect2()
var _horde_spawned := false
var _plaza_view_active := false
var _street_far := 0.0
var _street_shadows := false
var _plaza_auto_shadows := true
var _spawner: TomatinaSpawner
var _truck_rescue: TomatinaTruckRescue
## 1구간 끝의 잔해: 브루트를 유인해 세 번 들이받게 해야 열린다.
var _rubble_gate: TomatinaRubbleGate
## 2구간: 이네스가 흘린 지갑·가방·열쇠목걸이를 주워 시장 피난처에서 돌려준다.
var _lost_items: TomatinaLostItems
## 바닥에 놓인 명품과 이네스 물건(스테이지 2·3).
var _floor_items: FloorItems
## Bodies of the horde still to be built, and how many have been: the edge a
## body comes in from is decided by its number, so the stagger changes when
## each arrives and nothing about where.
var _horde_pending := 0
var _horde_spawned_count := 0
var _finale_elapsed := 0.0
var _finale_wave := -1
var _horde_spawn_wait := 0.0
var _press_king_wave_pending := 0
var _press_king_wave_left := 0.0
var _press_king_wave_wait := 0.0
var _press_king_wave_side := 0
var _siren_zone := Rect2()
var _escape_shove_times := {}
var _rescue_attempts := {}
var _loot_attempts := {}
var _local_loot_hold := {}
## Hose stand index -> peer id of whoever has it open. Authority state,
## carried to clients in the Tomatina status packet for the jet to draw.
var _hose_users := {}
## Hose stand index -> {"jet": [segment meshes], "splash": mesh, "line": [segment meshes]}.
var _hose_visuals := {}
class ReleasedHoseStream:
	var peer_id := -1
	var path: Dictionary
	var emitted_age := 0.0
	var elapsed := 0.0
	var previous_elapsed := 0.0
	var tip_offset := Vector3.ZERO
	var visual: Dictionary = {}

var _released_hose_streams: Array[ReleasedHoseStream] = []
var _released_hose_visual_pool: Array[Dictionary] = []
## Hose stand index -> {"anchor": where the line leaves the reel, "nozzle": the
## nozzle resting on the stand while nobody holds it}.
var _hose_stands := {}
## 물소리 두 고리(노즐, 떨어지는 곳). 이 월드가 쓸 반복 설정 사본이고 처음 쓸 때 만든다.
var _hose_water_loops: Array[AudioStream] = []
## Peer id -> the nozzle held under that player's aim pivot. Built on first use.
var _hose_nozzles := {}
var _hose_wave_pending := 0
var _hose_wave_wait := 0.0
var _hose_wave_called := false
var _flank_requested := false
var _plaza_reinforcement_frame := -1
var _hose_floor_paint_revision := -1
var _hose_washed_floor_cells: Dictionary[Vector2i, int] = {}
const CheeseThread := preload("res://scripts/tomatina_cheese_thread.gd")
const CHEESE_THROW_RANGE := 11.0
const CHEESE_ANCHOR_REACH := 10.0
const IDLE_EXITS_PER_MODEL := 4
var _idle_exits: Dictionary[PackedScene, Array] = {}
var _ketchup_mesh: SphereMesh
var _cheese_threads: Dictionary = {}
var _cheese_snag_sources: Dictionary[int, int] = {}
var _warning_sound: AudioStreamWAV
var _siren_label: Label3D
@export_range(12, 96, 1) var tomatina_active_grunt_cap := 32
var _burst_ground_budget := TOMATO_BURST_TICK_CAP
var _burst_floor_points := PackedVector3Array()
var _burst_floor_next := 0
var _burst_floor_frame := -1
# Physics catch-up shares these limits until the next draw.
const PLAZA_FUSES_PER_FRAME := 1
const PLAZA_FLOOR_SPLATS_PER_FRAME := 24
const PLAZA_RIPPLES_PER_FRAME := 16
## A big burst reaches forty bodies at once, and staining one costs a third of a millisecond.
const BODY_STAINS_PER_TICK := 8
## [enemy, blast centre, sauce] still to be painted on the bodies a blast reached.
var _burst_body_stains: Array[Array] = []
var _plaza_fuses_left := PLAZA_FUSES_PER_FRAME
var _plaza_ripples_left := PLAZA_RIPPLES_PER_FRAME
var _burst_floor_frame_left := TOMATO_BURST_PAINT_PER_FRAME
## peer id -> seconds until the next juice drop may land on their glasses.
var _juice_splash_clock: Dictionary = {}
## Peer -> whether that body was on the floor last tick, for the landing splash.
var _juice_grounded: Dictionary = {}
## Peer id -> the player's vertical speed last tick, so a jump is the edge
## between not rising and rising. Read off the velocity rather than the key:
## a client never sees the key, but the velocity is in every player packet.
var _juice_jump_rise: Dictionary = {}
## Peer id -> seconds until a running stride may kick juice up again. Every
## peer keeps its own: this paces decoration, not the authority's stains.
var _juice_kick_clock: Dictionary = {}

## A spit in flight. `spitter` is who fired it, and is null on a client, where
## the lump is drawn and lands on nothing -- see `_advance_spits`.
const SpitMotion := preload("res://scripts/tomatina_spit_motion.gd")
class Spit:
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var left := 0.0
	var spitter: MayoEnemy
	var lob := false
	var mesh: MeshInstance3D
	var jet: SpitMotion
var _spits: Array = []
var _spit_material: StandardMaterial3D
## The stage's own dice: the burst scatter and the juice drops. Seeded from the
## map so a headless check can replay a burst; only the cells it decides travel.
var _tomato_rng := RandomNumberGenerator.new()

# The single-player fields the checks and the rest of this file grew up with,
# now views onto the local player's Shooter. Nothing assigns through them.
var _points: Array[MayoPoint]:
	get: return _local.points
var _attack_direction: Vector3:
	get: return _local.attack_direction
var _rng: RandomNumberGenerator:
	get: return _local.rng
var _player: MayoPlayer:
	get: return _local.player
var _muzzle: Node3D:
	get: return _local.muzzle
var _aim_pivot: Node3D:
	get: return _local.aim_pivot
var _body_mesh: MeshInstance3D:
	get: return _local.body_mesh
var _air_visual: StreamVisual:
	get: return _local.air_visual
var _landing_visual: StreamVisual:
	get: return _local.landing_visual
var _shadow_visual: StreamVisual:
	get: return _local.shadow_visual
var _burst_index: int:
	get: return _local.burst_index
var _aim_yaw: float:
	get: return _local.aim_yaw
var _aim_pitch: float:
	get: return _local.aim_pitch
## **The landing droplets live in their own object now.** Decoration only -- see
## `LandingDropletPool` -- so nothing here reads it back except the checks.
var _landing_droplets := LandingDropletPool.new()
## A view onto it, kept because the checks reach for it by this name.
var _droplets: Array:
	get: return _landing_droplets.droplets
var _active_droplet_indices: PackedInt32Array:
	get: return _landing_droplets.active_indices
## The impact spray's own pool, built and stepped exactly like the landing
## droplets' -- see `_build_impact_pool` -- but its members move.
var _speck_multimesh: MultiMesh
var _speck_pool: MultiMeshInstance3D
var _specks: Array[MayoSpeck] = []
var _active_speck_indices := PackedInt32Array()
var _speck_buffer := PackedFloat32Array()
var _speck_buffer_dirty := false
var _speck_cursor := 0
## Counts down to when an impact may next be thrown, so a held stream does not
## ask for one on every one of its 187 landings a second.
var _impact_clock := 0.0
var _enemy_contact_clock: Dictionary = {}
var _enemy_impact_clock: Dictionary = {}
## enemy instance id -> seconds until it may next be heard being hit. Keyed by
## the enemy rather than by the strand: see `splat_interval_min`.
var _enemy_splat_clock: Dictionary = {}
var _surface_accent_at := 0
## enemy instance id -> { peer id: seconds left of that peer's credit }.
##
## **The authority's book of who is hitting what.** A flinch or a kill shakes
## the view of everyone whose credit has not run out, which is how "the player
## currently hitting it" is decided without asking each client to guess.
var _hit_credit: Dictionary = {}
var _splat_voices: Array[AudioStreamPlayer3D] = []
var _splat_voice_cursor := 0
## The world's own dice for effects. An
## impact belongs to the surface that was hit rather than to the player who hit
## it -- two players hosing one monster is one monster being hit -- so the
## scatter and the pitch are drawn here. **Never `_rng`**: that is the local
## shooter's fixed-seed strand jitter, which `probe_determinism` rests on.
var _feel_rng := RandomNumberGenerator.new()
var _first_person := true
var play_support: Node
var camera_motion_scale := 1.0
var viewmodel_scale := 0.88
var _viewmodel_inertia = preload("res://scripts/viewmodel_inertia.gd").new()
var _viewmodel_animation: Node3D
var _preview_fire_down := false
var _preview_fire_ms := -10000
var _confirmed_contact_until := 0
var _contact_feedback_clock := {}
var debug_input_override := false
var debug_input_move := Vector2.ZERO
var debug_input_run := false
var debug_input_firing := false
var debug_input_jump := false
var debug_input_shake := 0.0
## Pixels the mouse has moved with the shake button held, since the last tick.
var _shake_travel := 0.0
var debug_profile_enabled := false
var debug_profile_frames := 0
var debug_raycast_count := 0
var debug_max_points := 0
var staged_loading := false
var load_complete := false
var _enabled_stage_occlusion := false
var _enemy_visual_lod_cursor := 0
var _enemy_visual_lod_credit := 0.0
var _ribbons_dirty := false
var _reflected_air: StreamVisual
var _ribbon_point_pool: Array[RibbonPoint] = []
var _ribbon_points_used := 0
var _stream_ray := PhysicsRayQueryParameters3D.new()
var _tomatina_static_ray := PhysicsRayQueryParameters3D.new()
var _speck_landing_ray := PhysicsRayQueryParameters3D.new()
var _fall_camera_ground_ray := PhysicsRayQueryParameters3D.new()
const LOAD_WALL_BATCH := 36
const LOAD_ENEMY_BATCH := 24
var debug_timings_us := {
	"aim_and_hud": 0,
	"encounter_and_damage": 0,
	"enemy_ai": 0,
	"enemy_movement": 0,
	"enemy_crowd": 0,
	"enemy_navigation": 0,
	"enemy_visibility": 0,
	"spawn_and_hose": 0,
	"emit_follow": 0,
	"projectiles": 0,
	"point_physics": 0,
	"constraint": 0,
	"ribbon_update": 0,
	"render_script": 0,
	"floor_upload": 0,
	"net_send": 0,
	"total": 0,
}


func _ready() -> void:
	# World effects already have their own render paths; interpolate player bodies only.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_healing_rng.randomize()
	_feel_rng.randomize()
	_ensure_input_actions()
	if staged_loading:
		_stage_input_enabled = false
		_input_enabled = false
		set_process(false)
		set_physics_process(false)
	await _build_world()
	if map_kind == MapKind.TOMATINA and stage_mode and staged_loading and stream_tomatina_sectors:
		_tomatina_sectors = TomatinaSectors.new()
		_tomatina_sectors.name = "TomatinaSectors"
		_tomatina_sectors.world = self
		add_child(_tomatina_sectors)
		_tomatina_sectors.configure()
	if map_kind == MapKind.TOMATINA:
		# On Compatibility the culling pass saved draws but made camera turns
		# less consistent in the street. Leave the viewport default there.
		var renderer := RenderingServer.get_current_rendering_method()
		if staged_loading and renderer != "gl_compatibility" and not get_viewport().use_occlusion_culling:
			get_viewport().use_occlusion_culling = true
			_enabled_stage_occlusion = true
		play_support = preload("res://scripts/tomatina_play_support.gd").new()
		play_support.world = self
		add_child(play_support)
		for enemy in _enemies:
			enemy.attack_permission = play_support.request_special
			enemy.contact_permission = play_support.request_contact
			if String(enemy.get_meta(&"bowling_post", "")).begins_with("market_bowler"):
				enemy.bowling_lane_permission = play_support.request_market_bowling
		# Walks every floor cell. Left to the first squirt, it stopped the frame.
		_strand_cutoff()
		if practice_range:
			_begin_range()
	if is_instance_valid(_truck_arrival):
		_truck_arrival.sync_navigation()
	_apply_mute()
	if map_kind == MapKind.TOMATINA and not practice_range:
		_stage_music = load("res://scripts/tomatina_music.gd").new()
		_stage_music.world = self
		add_child(_stage_music)
	set_first_person(start_in_first_person)
	if not embedded:
		_capture_mouse()
	_floor.configure(grid_cell_size, contamination_brush_radius)
	if is_instance_valid(_texas_fair):
		await _texas_fair.seed_floor_stains(_floor)
	for index in _walls.size():
		var wall := _walls[index]
		if is_instance_valid(wall):
			wall.configure(grid_cell_size, contamination_brush_radius)
			if map_kind == MapKind.TEXAS_FAIR:
				_wall_indices[wall.get_instance_id()] = index
	_update_camera()
	if embedded:
		set_embedded_active(false)
		# The lobby hands movement over only after its room and sauce are ready.
		await warm_stage_materials()
	load_complete = true
	RenderingServer.frame_pre_draw.connect(_finish_sauce_draw)
	if staged_loading:
		set_process(true)


func _exit_tree() -> void:
	if _festival_layout != null and StreetMap.layout_override == _festival_layout:
		StreetMap.layout_override = null
	if _enabled_stage_occlusion:
		get_viewport().use_occlusion_culling = false
	if is_instance_valid(external_net) and external_net.world == self:
		external_net.bind(null)


func _physics_process(delta: float) -> void:
	_approach_left = maxf(0.0, _approach_left - delta)
	_flank_left = maxf(0.0, _flank_left - delta)
	if is_instance_valid(_truck_arrival) \
			and (_truck_arrival.active or _truck_arrival.escape_active):
		if is_instance_valid(_net):
			_net.end_of_frame(PackedInt32Array())
		return
	if is_instance_valid(_boss_entrance) and _boss_entrance.active:
		if _is_authority():
			_advance_press_king_spawn(delta)
		if is_instance_valid(_net):
			_net.end_of_frame(PackedInt32Array())
		return
	if _local == null:
		return
	var frame_started := Time.get_ticks_usec() if debug_profile_enabled else 0
	if is_instance_valid(_texas_fair):
		if _is_authority() and not _fair_door_votes.is_empty():
			_prune_fair_door_votes()
		if _texas_fair._refuge_interior.is_visible_dialogue() or _texas_fair._refuge_interior.is_visible_in_tree():
			_texas_fair._refuge_interior.update_listener(_texas_fair.to_local(_local.player.global_position),
				_fair_input_available(), player_eye_offset(_local))
	var step_started := frame_started
	_read_local_input()
	_advance_local_loot_hold(delta)
	# Every peer simulates every strand off the aim it has for that shooter, so
	# nothing about the strand itself goes over the wire. Only the server's copy
	# is allowed to paint, and it broadcasts the cells it painted.
	var authoritative_recoil := _is_authority()
	for shooter in _shooters.values():
		if authoritative_recoil:
			_advance_stream_aim_recoil(shooter, delta)
		if authoritative_recoil or shooter.is_local:
			_advance_aim_recoil(shooter, delta)
		_update_aim(shooter)
		_advance_jab(shooter, delta, authoritative_recoil)
	_sauce_aim_feedback.advance(delta)
	if is_instance_valid(play_support):
		play_support.advance(delta)
	if debug_profile_enabled:
		debug_timings_us.aim_and_hud += Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()
	if _tutorial != null:
		_tutorial.advance(delta)
		if _tutorial.is_complete() and not _completion_emitted:
			_completion_emitted = true
			tutorial_completed.emit()
			# The app may queue this world for replacement from the signal. Do not
			# finish the old world's combat tick after ownership has moved on.
			if is_queued_for_deletion() or not is_inside_tree():
				return
		for shooter in _shooters.values():
			if is_instance_valid(shooter.weapon):
				shooter.weapon.visible = (not shooter.is_local or _first_person) and _tutorial.has_bottle(shooter.peer_id)
			if not _tutorial.allows_firing(shooter.peer_id):
				shooter.firing = false
	if _is_authority():
		_blast_grid_in_tick = map_kind == MapKind.TOMATINA
		_blast_grid_built = false
		_burst_ground_budget = TOMATO_BURST_TICK_CAP
		if map_kind == MapKind.TOMATINA:
			var render_frame := Engine.get_process_frames()
			if render_frame != _burst_floor_frame:
				_burst_floor_frame = render_frame
				_plaza_fuses_left = PLAZA_FUSES_PER_FRAME
				_plaza_ripples_left = PLAZA_RIPPLES_PER_FRAME
				_burst_floor_frame_left = PLAZA_FLOOR_SPLATS_PER_FRAME if _horde_spawned else TOMATO_BURST_PAINT_PER_FRAME
			_burst_floor_frame_left -= _flush_burst_floor(_burst_floor_frame_left)
			_flush_burst_body_stains()
			_advance_tomatina_rescues(delta)
			_advance_overripe_bursts(delta)
			_advance_cheese_threads(delta)
		if not _loot_attempts.is_empty():
			_advance_body_loot(delta)
		_advance_splash_ripples(delta)
		_advance_player_respawns()
		_advance_healing_tomatoes(delta)
		for shooter in _shooters.values():
			if map_kind == MapKind.TEXAS_FAIR and shooter.player.is_on_wall() and not shooter.player.frozen:
				LooseProp.bump_from(shooter.player, _floor)
			_update_slip(shooter)
			if _stains_players_here(shooter):
				var juice_from := _pending_splats.size()
				_update_juice_splash(shooter, delta)
				_share_player_stains(juice_from, shooter)
		# Before the enemies step, so a body wading into mustard is slowed on the
		# frame it arrives rather than a frame after it.
		_update_mustard_field()
		if debug_profile_enabled:
			debug_timings_us.encounter_and_damage += Time.get_ticks_usec() - step_started
			step_started = Time.get_ticks_usec()
		# After the slip test and before the strand: an enemy that shoved a
		# player this frame should be where the strand is aimed from.
		_advance_enemies(delta)
		if debug_profile_enabled:
			debug_timings_us.enemy_ai += Time.get_ticks_usec() - step_started
			step_started = Time.get_ticks_usec()
		_advance_horde_spawn(delta)
		if is_instance_valid(_spawner) and _is_authority():
			_spawner.advance(delta)
		if is_instance_valid(_truck_rescue) and _is_authority():
			_truck_rescue.advance(delta)
		if is_instance_valid(_rubble_gate) and _is_authority():
			_rubble_gate.advance(delta)
		if is_instance_valid(_lost_items) and _is_authority():
			_lost_items.advance(delta)
		_advance_released_hoses(delta, true)
		_advance_fire_hoses(delta)
		_advance_hose_wave(delta)
		if practice_range:
			_advance_range(delta)
		if map_kind == MapKind.TOMATINA:
			_advance_press_king_spawn(delta)
			_advance_press_king_wave(delta)
		if debug_profile_enabled:
			debug_timings_us.spawn_and_hose += Time.get_ticks_usec() - step_started
			step_started = Time.get_ticks_usec()
	elif not _released_hose_streams.is_empty():
		_advance_released_hoses(delta, false)
	for shooter in _shooters.values():
		_advance_strand(shooter, delta)
		if _is_authority():
			_advance_bottle_charge(shooter, delta)
		else:
			if shooter.bottle_boosting:
				shooter.bottle_boost_time += delta
			# Only the gauge comes over the wire. The hold before it drains is
			# kept here off the shake input every peer already has, for the HUD.
			shooter.bottle_charge_hold = _charge_hold_seconds(shooter) if shooter.bottle_shake_input > 0.0 \
				else maxf(shooter.bottle_charge_hold - delta, 0.0)
		# The shake everyone sees, on the bottle and in the character's hands.
		# How hard the hand is going travels in the state packet, so it is the
		# same on every screen; eased out so it does not stop dead.
		shooter.bottle_shake_show = maxf(shooter.bottle_shake_input,
			shooter.bottle_shake_show - delta * 4.0)
		shooter.bottle_shake_pose = move_toward(shooter.bottle_shake_pose,
			1.0 if shooter.bottle_shake_show > 0.05 else 0.0, delta * 7.0)
	if _sauce_parts != null:
		if debug_profile_enabled:
			debug_timings_us.emit_follow += Time.get_ticks_usec() - step_started
			step_started = Time.get_ticks_usec()
		# Render the trails after this frame's recoil and character pose.
		_sauce_parts.advance_projectiles(delta, _is_authority(), false)
		_sauce_parts.advance_coins(delta, _is_authority())
	if debug_profile_enabled:
		debug_timings_us["projectiles" if _sauce_parts != null else "emit_follow"] += +			Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()

	for shooter in _shooters.values():
		_for_each_lane(shooter, _simulate_points.bind(delta, shooter))
		_for_each_lane(shooter, _update_connections.bind(shooter))
	_simulate_droplets(delta)
	_simulate_specks(delta)
	_update_juice_kickup(delta)
	_advance_spits(delta)
	_advance_impact_clocks(delta)
	if _is_authority():
		_advance_hit_credit(delta)
	for shooter in _shooters.values():
		_advance_shake(shooter, delta)
	if debug_profile_enabled:
		debug_timings_us.point_physics += Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()
	for shooter in _shooters.values():
		# was_firing is the held state _advance_strand settled on, not the raw
		# trigger: a tap's points want holding together too.
		if shooter.was_firing:
			_for_each_lane(shooter, _enforce_spacing_constraint.bind(shooter))
	if debug_profile_enabled:
		debug_timings_us.constraint += Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()
	for shooter in _shooters.values():
		_for_each_lane(shooter, _trim_safety_cap.bind(shooter))
	_ribbons_dirty = true
	if debug_profile_enabled:
		debug_timings_us.ribbon_update += Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()
	if _is_authority():
		_finish_wipes()
		_check_stage_clear()
		_blast_grid_in_tick = false
	if is_instance_valid(_net):
		_net.end_of_frame(_pending_splats)
	_pending_splats.clear()
	if not _embedded_body_splats.is_empty():
		embedded_body_splats.emit(_embedded_body_splats)
		_embedded_body_splats.clear()
	# Sending the frame's splats and player states is part of the frame, and was
	# being left out of it: the total used to be taken before this ran.
	if debug_profile_enabled:
		debug_timings_us.net_send += Time.get_ticks_usec() - step_started
		debug_timings_us.total += Time.get_ticks_usec() - frame_started
		debug_profile_frames += 1
		debug_max_points = maxi(debug_max_points, _points.size())


## The shake, on the authority: the gauge climbs while the bottle is shaken,
## holds for `bottle_charge_hold_seconds` once it stops, then drains; and the
## shot that spent it is boosted until it is over. The press that spends it is
## in `_advance_strand` and `_fire_part_volley`.
func _advance_bottle_charge(shooter: Shooter, delta: float) -> void:
	if shooter.bottle_shake_input > 0.0:
		shooter.bottle_charge += shooter.bottle_shake_input * delta / maxf(bottle_charge_seconds, 0.01)
		shooter.bottle_charge_hold = _charge_hold_seconds(shooter)
	elif shooter.bottle_charge_hold > 0.0:
		shooter.bottle_charge_hold = maxf(shooter.bottle_charge_hold - delta, 0.0)
	else:
		shooter.bottle_charge -= delta / maxf(bottle_charge_fade_seconds, 0.01)
	shooter.bottle_charge = clampf(shooter.bottle_charge, 0.0, 1.0)
	if not shooter.bottle_boosting:
		return
	shooter.bottle_boost_time += delta
	if SauceParts.PROJECTILES.has(shooter.sauce_part):
		# One press's worth: until the trigger is let go and any burst it
		# started has gone, and never longer than a full squirt would run.
		if (not shooter.firing and shooter.part_shots_left <= 0) \
				or shooter.bottle_boost_time > full_burst_seconds:
			shooter.bottle_boosting = false
	elif shooter.fire_hold <= 0.0 and not shooter.was_firing:
		shooter.bottle_boosting = false


## Spends the whole gauge on the shot now starting, if there is any in it. Every
## peer runs this off the same press, so the shot is boosted on every screen;
## what the authority decided then arrives in the state packet and stands.
func _spend_bottle_buff(shooter: Shooter) -> void:
	if shooter.bottle_charge <= 0.0:
		return
	shooter.bottle_boost_strength = shooter.bottle_charge
	shooter.bottle_charge = 0.0
	shooter.bottle_charge_hold = 0.0
	shooter.bottle_boosting = true
	shooter.bottle_boost_time = 0.0


## The shake as one float for the state packet: 0 to 1 the gauge, over 2 a
## boosted shot under way, 2 plus how full the gauge was when it was spent.
func bottle_state_code(shooter: Shooter) -> float:
	if shooter.bottle_boosting:
		return 2.0 + clampf(shooter.bottle_boost_strength, 0.001, 1.0)
	return clampf(shooter.bottle_charge, 0.0, 1.0)


## A client's side of the same float. A boost the client started on its own
## press a moment ago is left running while the host's packet still shows the
## gauge it spent: the host has not heard about the press yet.
const BOTTLE_BOOST_PREDICT_SECONDS := 0.3
## How full the gauge has to have been for the shot it buys to come out clean
## whatever the level -- see `_decide_nozzle`.
const BOTTLE_UNCLOG_SHARE := 0.3
func apply_bottle_state_code(shooter: Shooter, code: float) -> void:
	if code > 2.0:
		shooter.bottle_boosting = true
		shooter.bottle_boost_strength = clampf(code - 2.0, 0.0, 1.0)
		shooter.bottle_charge = 0.0
		return
	if shooter.bottle_boosting and shooter.bottle_boost_time < BOTTLE_BOOST_PREDICT_SECONDS:
		return
	shooter.bottle_charge = clampf(code, 0.0, 1.0)
	shooter.bottle_boosting = false


## How far the bottle is tipped up to be shaken, from pointing ahead.
const BOTTLE_SHAKE_UPRIGHT_DEGREES := 78.0
## 벽 앞에서 거둔 1인칭 소스통을 옮기는 거리(소스통의 공간, m). 조준점을 가리지 않게 낮춘다.
const FIRST_PERSON_TUCK_OFFSET := Vector3(0.05, -0.07, 0.05)


## Whether the local player is holding the shake button with the bottle out.
## The right button is the tomato's while one is in the hand.
func _bottle_shake_held() -> bool:
	return _local != null and selected_item_slot(_local.peer_id) == 0 \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


## Emission and the trigger edges, for one shooter. Split out of the frame loop
## so remote shooters go through exactly the same path as the local one.
func _advance_strand(shooter: Shooter, delta: float) -> void:
	if SauceParts.PROJECTILES.has(shooter.sauce_part):
		_advance_part_trigger(shooter, delta)
		return
	# A press buys a minimum of stream whether or not it is held, and the
	# trigger is then dead for a moment. Every peer runs this off the same
	# press, so nobody has to be told about it.
	if not shooter.firing:
		shooter.trigger_released = true
	var firing := false
	if shooter.fire_cooldown > 0.0:
		# Locked: the trigger does nothing at all.
		shooter.fire_cooldown = maxf(shooter.fire_cooldown - delta, 0.0)
		shooter.fire_hold = 0.0
	elif shooter.fire_hold > 0.0:
		# A squirt is under way. Still holding carries it on -- until it has had
		# its allowance, and then it runs out whether the trigger is held or
		# not. Let go and it runs out what is left of its minimum and then locks.
		var spent := _burst_spent(shooter)
		if shooter.firing and not shooter.trigger_released and not spent:
			shooter.fire_hold = minimum_fire_time
		else:
			shooter.fire_hold = maxf(shooter.fire_hold - delta, 0.0)
		firing = shooter.fire_hold > 0.0
		if not firing:
			# A squirt that ran its allowance out costs the longer pause; one
			# the player ended themselves costs the short one. Either way the
			# trigger comes back by itself when the pause is over, so holding
			# the button through it starts the next squirt.
			shooter.fire_cooldown = spent_burst_cooldown * sauce_pause_scale(shooter) \
				if spent else fire_cooldown_time
	elif shooter.firing and shooter.sauce > 0.0:
		# An empty bottle puts out nothing at all. The minimum squirt below is
		# what every press is *owed*, not what it is owed out of an empty
		# bottle -- without the tank check here a dry one still coughed out a
		# tenth of a second every time the trigger went down.
		shooter.fire_hold = minimum_fire_time
		shooter.trigger_released = false
		shooter.burst_time = 0.0
		# A primed bottle spends its priming on this squirt, and squirts it
		# like a full one whatever is left in it.
		_spend_bottle_buff(shooter)
		shooter.burst_allowance = burst_seconds_at(shooter.sauce) * sauce_burst_scale(shooter)
		if shooter.bottle_boosting:
			shooter.burst_allowance = lerpf(shooter.burst_allowance,
				maxf(full_burst_seconds, burst_seconds_at(shooter.sauce)) * sauce_burst_scale(shooter),
				shooter.bottle_boost_strength)
		firing = true

	# What the trigger is asking for is now separate from what the nozzle does
	# about it. The authority settles that and the answer travels; every peer,
	# the authority included, then emits off the answer rather than off its own
	# reading -- so a catch is a catch on every screen at the same moment.
	if _is_authority():
		_decide_nozzle(shooter, delta, firing)
	var delivering := shooter.nozzle == Nozzle.STREAM
	_report_air_shot(shooter, delta)

	# Track pressure for each shooter and play the local bottle's audio.
	_advance_spray_feel(shooter, delta, delivering)
	if delivering:
		if not shooter.was_firing:
			shooter.burst_index += 1
			# A new squeeze starts at full pressure.
			shooter.burst_elapsed = 0.0
		_follow_stream_recoil(shooter)
		_for_each_lane(shooter, _apply_inertial_follow.bind(shooter.player.frame_movement, shooter))
		# The nozzle feeds the strand at the speed it is actually delivering, so
		# a squeeze running out of pressure lays its points down more slowly
		# instead of packing them closer together.
		var feed_speed := emission_speed * squeeze_pressure(shooter) * sauce_speed_scale(shooter)
		shooter.emit_distance += feed_speed * delta
		shooter.burst_elapsed += delta
		while shooter.emit_distance >= point_spacing:
			shooter.emit_distance -= point_spacing
			# Full: the nozzle stops until some of what is already out lands.
			# The strand used to keep being made and the cap threw away the
			# oldest point to make room, which is the one furthest along -- so
			# sauce fired upward lost its leading end in mid-air rather than
			# coming down. Holding off reads as running out of pressure, and
			# nothing disappears.
			if shooter.points.size() >= maximum_point_count:
				break
			# Emit each sample at its own instant within the physics tick. Starting all
			# of them at the same instant stacked several rings at the muzzle.
			var travel_time := minf(delta, shooter.emit_distance / maxf(feed_speed, 0.001))
			_emit_lanes(shooter, travel_time)
	else:
		shooter.emit_distance = 0.0
		if shooter.was_firing:
			_for_each_lane(shooter, _apply_release_pressure_loss.bind(shooter))
	if _is_authority():
		_advance_sauce(shooter, delta, delivering or shooter.nozzle == Nozzle.AIR)
	shooter.was_firing = delivering


func _advance_part_trigger(shooter: Shooter, delta: float) -> void:
	shooter.was_firing = false
	# The bottle's own motion runs whatever is screwed onto it. Left to the
	# stream's path alone, a projectile part never ran its pickup down -- a
	# fresh bottle stayed below the screen for good -- and never drew the shake.
	_advance_spray_feel(shooter, delta, false)
	if not _is_authority():
		return
	_decide_nozzle(shooter, delta, false)
	shooter.part_cooldown = maxf(0.0, shooter.part_cooldown - delta)
	if shooter.firing and not shooter.part_trigger_down:
		shooter.part_press_left = PART_PRESS_BUFFER
	else:
		shooter.part_press_left = maxf(0.0, shooter.part_press_left - delta)
	shooter.part_trigger_down = shooter.firing
	if not has_sauce_bottle(shooter.peer_id) or shooter.player.state != MayoPlayer.State.NORMAL or shooter.player.is_wiping() \
			or selected_item_slot(shooter.peer_id) != 0 or _hose_slot_of(shooter.peer_id) >= 0 \
			or (shooter.is_local and _refuge_shop_room >= 0):
		shooter.part_shots_left = 0
		shooter.part_press_left = 0.0
		return
	if shooter.part_cooldown > 0.0:
		return
	var pressed := shooter.part_press_left > 0.0
	shooter.part_press_left = 0.0
	var profile: Dictionary = SauceParts.PROJECTILES[shooter.sauce_part]
	var cost: float = profile.cost
	var cooldown: float = profile.cooldown
	match shooter.sauce_part:
		SauceParts.Part.BURST:
			if pressed and shooter.part_shots_left == 0 and shooter.sauce >= cost:
				if not shooter.debug_infinite_sauce:
					shooter.sauce -= cost
				# 흔들어 쏘면 한 발 더 나간다.
				shooter.burst_range = 0.0
				shooter.part_shots_left = SauceParts.BURST_SHAKEN_SHOTS \
					if shooter.bottle_charge >= SauceParts.SHAKE_THRESHOLD else SauceParts.BURST_SHOTS
			if shooter.part_shots_left > 0:
				shooter.part_shots_left -= 1
				shooter.part_cooldown = 0.10 if shooter.part_shots_left > 0 else cooldown
				_fire_part_volley(shooter)
		SauceParts.Part.SNIPER, SauceParts.Part.ARC, SauceParts.Part.CANNON:
			if pressed and shooter.sauce >= cost:
				if not shooter.debug_infinite_sauce:
					shooter.sauce -= cost
				shooter.part_cooldown = cooldown
				_fire_part_volley(shooter)


const PART_PRESS_BUFFER := 0.3


## 흔들기를 멈춘 뒤 게이지가 빠지기 시작할 때까지. 박격포는 거리를 재는 데 쓰므로 더 길다.
func _charge_hold_seconds(shooter: Shooter) -> float:
	return SauceParts.MORTAR_CHARGE_HOLD if shooter.sauce_part == SauceParts.Part.ARC \
		else bottle_charge_hold_seconds


## 휠 클릭을 누르는 동안만 저격 노즐의 화면을 확대한다.
func has_sauce_bottle(peer: int) -> bool:
	return _tutorial == null or _tutorial.has_bottle(peer)


func _sniper_aiming() -> bool:
	if _local == null or not _input_enabled or not has_sauce_bottle(_local.peer_id) \
			or _local.sauce_part != SauceParts.Part.SNIPER:
		return false
	return Input.is_action_pressed("aim_sniper") and _local.sauce > 0.0 \
		and selected_item_slot(_local.peer_id) == 0 and _hose_slot_of(_local.peer_id) < 0 \
		and _refuge_shop_room < 0 and _local.player.state == MayoPlayer.State.NORMAL \
		and not _local.player.is_wiping()


func _is_three_way(shooter: Shooter) -> bool:
	return shooter.sauce_part == SauceParts.Part.FAN


## `action`을 이 사람의 줄기 가닥마다 한 번씩 부른다: 가운데 가닥, 그리고 3갈래 노즐이
## 만든 옆 가닥 둘. 옆 가닥 차례에는 `shooter.points`가 그 가닥으로 바뀌어 있다.
## 파츠를 바꾼 뒤에도 날아가던 옆 가닥은 다 떨어질 때까지 계속 다뤄진다.
func _for_each_lane(shooter: Shooter, action: Callable) -> void:
	action.call()
	if shooter.side_points.is_empty():
		return
	var centre := shooter.points
	for index in shooter.side_points.size():
		var lane: Array[MayoPoint] = shooter.side_points[index]
		if lane.is_empty():
			continue
		shooter.points = lane
		action.call()
	shooter.points = centre


## 새 점 하나를 내보낸다. 3갈래 노즐이면 옆 가닥 둘에도 하나씩, 좌우로 벌려서.
func _emit_lanes(shooter: Shooter, first_step := -1.0) -> void:
	_emit_point(shooter, first_step)
	if not _is_three_way(shooter):
		return
	while shooter.side_points.size() < 2:
		var lane: Array[MayoPoint] = []
		shooter.side_points.push_back(lane)
	# 흔들어 쏜 분사는 가닥 사이가 좁아져 한곳으로 모인다.
	var spread := SauceParts.THREE_WAY_ANGLE
	if shooter.bottle_boosting:
		spread = lerpf(SauceParts.THREE_WAY_ANGLE, SauceParts.THREE_WAY_SHAKEN_ANGLE,
			clampf(shooter.bottle_boost_strength, 0.0, 1.0))
	var centre := shooter.points
	for index in 2:
		var lane: Array[MayoPoint] = shooter.side_points[index]
		if lane.size() >= maximum_point_count:
			continue
		shooter.points = lane
		shooter.lane_angle = spread * (-1.0 if index == 0 else 1.0)
		_emit_point(shooter, first_step)
	shooter.points = centre
	shooter.lane_angle = 0.0


## Simulation uses the same authored muzzle in both camera modes and on every peer.
func part_launch_origin(shooter: Shooter, part: int) -> Vector3:
	var reach := SauceParts.tip_reach(part)
	if is_instance_valid(shooter.character_muzzle):
		var mouth := shooter.character_muzzle.global_position
		return mouth if reach == 0.0 else mouth + _world_nozzle_forward(shooter) * reach
	if is_instance_valid(shooter.viewmodel_muzzle):
		return shooter.viewmodel_muzzle.to_global(Vector3.FORWARD * reach)
	return shooter.aim_pivot.global_position


func _world_nozzle_forward(shooter: Shooter) -> Vector3:
	if is_instance_valid(shooter.character_bottle_origin) and is_instance_valid(shooter.character_muzzle):
		var forward := shooter.character_muzzle.global_position - shooter.character_bottle_origin.global_position
		if not forward.is_zero_approx():
			return forward.normalized()
	return shooter.attack_direction


func _bottle_sweep_origin(shooter: Shooter, launch: Vector3) -> Vector3:
	if is_instance_valid(shooter.character_bottle_origin):
		return shooter.character_bottle_origin.global_position
	return launch - shooter.attack_direction * bottle_length


func _first_person_tip(shooter: Shooter, part: int) -> Vector3:
	return shooter.weapon_sway.to_global(shooter.viewmodel_muzzle.position + Vector3.FORWARD * SauceParts.tip_reach(part))


## The pose that actually appears in a camera can advance after the physics
## tick that launched a shot. This offset must never affect the hit sweep.
func visible_nozzle_tip(shooter: Shooter, part: int, first_person: bool) -> Vector3:
	if first_person:
		return _first_person_tip(shooter, part)
	var tip := part_launch_origin(shooter, part)
	if is_instance_valid(shooter.character_part_tip) and shooter.character_part_shown == part:
		tip = shooter.character_part_tip.to_global(Vector3.FORWARD * SauceParts.tip_reach(part))
	return _display_shift(shooter) * tip


## The straight parts leave from the bottle, off to the side of the eyes, so
## they are turned onto what the crosshair is on instead of flying parallel to
## the view and passing beside it.
func _part_aim_direction(shooter: Shooter, origin: Vector3) -> Vector3:
	var forward := shooter.attack_direction
	var profile: Dictionary = SauceParts.PROJECTILES[shooter.sauce_part]
	var reach := float(profile.reach)
	var target := _target_along_aim(shooter, reach)
	if shooter.sauce_part == SauceParts.Part.BURST and map_kind == MapKind.TOMATINA:
		# Keep the last measured distance within a burst when recoil lifts the
		# reticle into sky. The pitch still follows the player's current view.
		var eye := shooter.aim_pivot.global_position
		var distance := eye.distance_to(target)
		if distance < reach - 0.001:
			shooter.burst_range = distance
		elif shooter.burst_range > 0.0:
			target = eye + forward * shooter.burst_range
	shooter.stream_target = target
	var to_target := target - origin
	if to_target.dot(forward) <= 0.05:
		return _world_nozzle_forward(shooter)
	if shooter.sauce_part == SauceParts.Part.BURST:
		var gravity := float(profile.gravity)
		var flight_time := _reticle_flight_time(to_target, float(profile.speed), gravity)
		if flight_time > 0.0:
			return (to_target + Vector3.UP * (0.5 * gravity * flight_time * flight_time)).normalized()
	return to_target.normalized()


## Which way a mortar shell leaves. The cap's mouth is well below and ahead of
## the eyes, so a shell sent parallel to the view flew under whatever the
## crosshair was on for its whole flight. It leaves towards the point the
## crosshair is on instead, like the straight parts, and gravity takes it from
## there. The aiming line (`TomatinaPlaySupport`) draws the same launch.
func mortar_aim_direction(shooter: Shooter) -> Vector3:
	return _part_aim_direction(shooter, part_launch_origin(shooter, SauceParts.Part.ARC))


func _fire_part_volley(shooter: Shooter) -> void:
	var origin := part_launch_origin(shooter, shooter.sauce_part)
	var forward: Vector3
	if shooter.sauce_part == SauceParts.Part.ARC:
		forward = SauceParts.mortar_launch_velocity(mortar_aim_direction(shooter), shooter.bottle_charge) \
			/ float(SauceParts.PROJECTILES[SauceParts.Part.ARC].speed)
	else:
		forward = _part_aim_direction(shooter, origin)
	shooter.burst_index += 1
	# The primed shot, for a part: thrown harder, so it carries further. The
	# speed rides on the length of `forward`, which every peer is sent. The mortar
	# already includes its own charge in its launch velocity.
	var shaken := shooter.bottle_charge
	_spend_bottle_buff(shooter)
	# 덩어리 파츠는 흔들어 쏴도 빨라지지 않는다. 대신 파츠마다 다른 것이 달라지고(대포는 폭발,
	# 저격은 관통 -- `SauceParts`의 설명), 얼마나 흔들었는지는 `forward`의 길이에 아주 조금
	# 얹혀 모든 화면에 간다. 점사는 발 수가 이미 정해졌고, 박격포는 위에서 세기로 썼다.
	if shooter.sauce_part == SauceParts.Part.SNIPER or shooter.sauce_part == SauceParts.Part.CANNON:
		forward *= 1.0 + SauceParts.SHAKE_MARK * clampf(shaken, 0.0, 1.0)
	show_part_volley(shooter.peer_id, shooter.sauce_part, shooter.sauce_kind, origin, forward)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_part_volley(shooter.peer_id, shooter.sauce_part, shooter.sauce_kind, origin, forward)


func show_part_volley(peer: int, part: int, sauce: int, origin: Vector3, forward: Vector3) -> void:
	if _sauce_parts == null or not SauceParts.PROJECTILES.has(part):
		return
	var draw_from := Vector3.INF
	var sweep_from := Vector3.INF
	var shooter: Shooter = _shooters.get(peer)
	if shooter != null:
		sweep_from = _bottle_sweep_origin(shooter, origin)
		if shooter == _local and _first_person and is_instance_valid(shooter.weapon_sway):
			draw_from = _first_person_tip(shooter, part)
		elif not _is_authority():
			# The received origin is authoritative. Join the short ribbon root
			# to the interpolated bottle pose visible on this client.
			draw_from = part_launch_origin(shooter, part)
	_sauce_parts.show_volley(peer, part, sauce, origin, forward, draw_from, sweep_from)
	if shooter != null and (shooter.is_local or _is_authority()):
		var pitch_scale := 1.0
		if part == SauceParts.Part.ARC:
			var velocity := forward * float(SauceParts.PROJECTILES[part].speed)
			pitch_scale += 0.5 * SauceParts.mortar_charge(velocity)
		var recoil: Dictionary = SauceParts.SHOT_AIM_RECOIL[part]
		var lift := deg_to_rad(float(recoil.lift)) * pitch_scale
		var room := deg_to_rad(float(recoil.limit)) - shooter.aim_recoil_pitch - shooter.aim_recoil_pending
		shooter.aim_recoil_pending += minf(lift, maxf(0.0, room))
		shooter.aim_recoil_rise_speed = deg_to_rad(float(recoil.rise_speed))
		shooter.aim_recoil_hold = float(recoil.hold)
		shooter.aim_recoil_return_speed = deg_to_rad(float(recoil.return_speed))
		shooter.aim_recoil_takeover = part in SauceParts.RECOIL_TAKEOVER_PARTS
		shooter.aim_recoil_free = false
		shooter.aim_recoil_look = 0.0
		shooter.aim_recoil_from = Vector2(shooter.aim_yaw, shooter.aim_pitch)
		if shooter.is_local:
			_start_part_recoil(shooter, part, pitch_scale)
	if part == SauceParts.Part.CANNON:
		_play_combat_warning(origin, 220.0, 0.0, CANNON_SOUND, LOUD_COMBAT_SFX_GAIN_DB)
	elif part == SauceParts.Part.ARC:
		_play_combat_warning(origin, 220.0, 0.0, MORTAR_SOUND, LOUD_COMBAT_SFX_GAIN_DB)
	elif part == SauceParts.Part.BURST or part == SauceParts.Part.SNIPER:
		# Each real projectile gets one short report, including the later shots in a burst.
		var report: AudioStream = SHOT_BURST_SOUND if part == SauceParts.Part.BURST else SHOT_SNIPER_SOUND
		var report_at := draw_from if shooter == _local and draw_from.is_finite() else origin
		_play_combat_warning(report_at, 220.0 * _feel_rng.randf_range(0.96, 1.04), 0.0, report,
			LOUD_COMBAT_SFX_GAIN_DB)


## Keep the tap and the soft stop of the original lift. Between them, climb
## at a steady rate so the sight doesn't race ahead of the airborne sauce.
static func _stream_lift_fraction(time: float, available: float) -> float:
	const START := 0.06
	const ORIGINAL_PEAK := 0.64
	const RAMP := 0.11
	if time <= START + RAMP:
		return smoothstep(START, ORIGINAL_PEAK, time)
	# A partly empty bottle can finish a squeeze earlier. Don't lose the
	# final angle on a squeeze that previously had time to reach it.
	var peak_at := clampf(available, ORIGINAL_PEAK, 0.79)
	if time >= peak_at - RAMP:
		return 1.0 - smoothstep(0.0, ORIGINAL_PEAK - START, peak_at - time)
	var edge := smoothstep(0.0, ORIGINAL_PEAK - START, RAMP)
	return remap(time, START + RAMP, peak_at - RAMP, edge, 1.0 - edge)


## The host advances the recoil shared by the player's view and firing direction.
func _advance_stream_aim_recoil(shooter: Shooter, delta: float) -> void:
	var profile = SauceParts.STREAM_AIM_RECOIL.get(shooter.sauce_part) \
		if shooter.was_firing and shooter.nozzle == Nozzle.STREAM else null
	var pitch_target := 0.0
	var yaw_target := 0.0
	if profile == null:
		shooter.stream_recoil_time = 0.0
	else:
		shooter.stream_recoil_time += delta
		var time := shooter.stream_recoil_time
		pitch_target = float(profile.lift) * _stream_lift_fraction(time, shooter.burst_allowance + minimum_fire_time)
		var sway := sin(TAU * 1.25 * time) * smoothstep(0.06, 0.28, time)
		yaw_target = float(profile.side_drift) * sway
	# Returning at full speed after even a tap snaps the view down under the
	# airborne stream. Ease the recovery, keeping the old 36 deg/s speed cap.
	if pitch_target >= shooter.stream_recoil_pitch:
		shooter.stream_return_pitch = pitch_target
		shooter.stream_return_elapsed = 0.0
	else:
		shooter.stream_return_elapsed += delta
		var duration := maxf(0.38, 1.5 * shooter.stream_return_pitch / deg_to_rad(36.0))
		var remaining := 1.0 - smoothstep(0.0, duration, shooter.stream_return_elapsed)
		# A new squeeze may already be lifting the bottle.
		pitch_target = maxf(pitch_target, shooter.stream_return_pitch * remaining)
	shooter.stream_recoil_pitch = pitch_target
	shooter.stream_recoil_yaw = move_toward(shooter.stream_recoil_yaw, yaw_target, deg_to_rad(12.0) * delta)


## The sight moves while the jet is in flight. Carry the connected strand
## through just the automatic part of that turn, before emitting this tick's
## points. Peers use the same recoil offsets as the host.
func _follow_stream_recoil(shooter: Shooter) -> void:
	var recoil := Vector2(shooter.stream_recoil_pitch, shooter.stream_recoil_yaw)
	var aim := Vector2(effective_aim_pitch(shooter), shooter.aim_yaw + recoil.y)
	var kick := recoil - shooter.last_stream_recoil
	var lift := aim.x - shooter.last_stream_aim.x
	var drift := angle_difference(shooter.last_stream_aim.y, aim.y)
	shooter.last_stream_recoil = recoil
	shooter.last_stream_aim = aim
	if not shooter.was_firing or (not shooter.firing and shooter.burst_elapsed <= minimum_fire_time):
		return
	# A pitch limit or a player pulling against recoil can cancel the kick.
	# A new squeeze can also start while the last kick is settling downward.
	lift = clampf(lift, minf(0.0, kick.x), maxf(0.0, kick.x))
	drift = clampf(drift, minf(0.0, kick.y), maxf(0.0, kick.y))
	if is_zero_approx(lift) and is_zero_approx(drift):
		return
	var turn := Basis(shooter.attack_basis.x, lift) * Basis(Vector3.UP, drift)
	_for_each_lane(shooter, _turn_stream_lane.bind(shooter, turn))


func _turn_stream_lane(shooter: Shooter, turn: Basis) -> void:
	# Stop at the first break, not the arc's apex. A slower stream can
	# already be descending but still connected. Turning the whole strand
	# preserves its drop relative to the sight without adding launch speed.
	for i in range(shooter.points.size() - 1, -1, -1):
		var point := shooter.points[i]
		if point.burst_index != shooter.burst_index or point.phase != PointPhase.AIR or point.sight_time <= 0.0:
			break
		# Use the eye at launch so walking doesn't drag the jet. Leave
		# last_collision_position intact to sweep the whole turn for hits.
		point.position = point.sight_origin + turn * (point.position - point.sight_origin)
		point.velocity = turn * point.velocity
		point.launch_direction = turn * point.launch_direction
		point.draw_offset = turn * point.draw_offset
		point.draw_lateral = turn * point.draw_lateral
		if point.severed:
			break


## The host and the player holding the bottle advance confirmed one-shot kicks.
##
## A kick that can be taken over (the sniper's) stops coming back down once the
## player moves the view: from then on it is theirs to bring down. The player
## holding the bottle folds whatever the kick has lifted into their own aim, so
## the view stays exactly where it is. The host, simulating somebody else's
## bottle, just drops its copy of the kick -- that player's aim arrives already
## folded -- and learns that it happened from the aim itself having moved.
func _advance_aim_recoil(shooter: Shooter, delta: float) -> void:
	if shooter.aim_recoil_takeover and not shooter.aim_recoil_free and not shooter.is_local \
			and (shooter.aim_recoil_pitch > 0.0 or shooter.aim_recoil_pending > 0.0) \
			and _is_remote_player(shooter):
		var turned := absf(wrapf(shooter.aim_yaw - shooter.aim_recoil_from.x, -PI, PI))
		shooter.aim_recoil_free = maxf(turned, absf(shooter.aim_pitch - shooter.aim_recoil_from.y)) \
			> SauceParts.RECOIL_TAKEOVER_ANGLE
	if shooter.aim_recoil_pending > 0.0:
		var lift := minf(shooter.aim_recoil_pending, shooter.aim_recoil_rise_speed * delta)
		shooter.aim_recoil_pending -= lift
		shooter.aim_recoil_pitch += lift
		if shooter.aim_recoil_free:
			_hand_over_aim_recoil(shooter)
		return
	if shooter.aim_recoil_free:
		_hand_over_aim_recoil(shooter)
		return
	if shooter.aim_recoil_hold > 0.0:
		shooter.aim_recoil_hold = maxf(0.0, shooter.aim_recoil_hold - delta)
	elif shooter.aim_recoil_pitch > 0.0:
		shooter.aim_recoil_pitch = move_toward(shooter.aim_recoil_pitch, 0.0, shooter.aim_recoil_return_speed * delta)


func _hand_over_aim_recoil(shooter: Shooter) -> void:
	if shooter.is_local:
		shooter.aim_pitch = _clamp_aim_pitch(shooter.aim_pitch + shooter.aim_recoil_pitch)
	shooter.aim_recoil_pitch = 0.0
	shooter.aim_recoil_hold = 0.0


## A shooter whose aim arrives from another machine (not this screen's player, not a bot).
func _is_remote_player(shooter: Shooter) -> bool:
	return is_instance_valid(_net) and _net.is_online() \
		and _net.multiplayer.get_peers().has(shooter.peer_id)


## Raises `air_shot_fired` while the nozzle is blowing air, on every peer --
## the nozzle state it reads is the authority's, so the event lands on every
## screen at the same moment without being sent itself.
##
## Paced rather than raised every frame: it is what a sound and a puff hang off,
## and sixty of those a second is not a thing anyone wants. Knockback is meant
## to hang off it later, which is why it carries where the shot came from and
## which way it went.
func _report_air_shot(shooter: Shooter, delta: float) -> void:
	# A catch puffs too, not only an empty bottle. What comes out of a nearly
	# empty squeeze bottle between squirts is air, and hearing that mixed in
	# with the sauce is the whole feel of one -- a beep at the threshold told
	# you the same thing once and then never again.
	if shooter.nozzle != Nozzle.AIR and shooter.nozzle != Nozzle.CAUGHT:
		shooter.air_puff = 0.0
		return
	shooter.air_puff -= delta
	if shooter.air_puff > 0.0:
		return
	shooter.air_puff = air_puff_interval
	var from := part_launch_origin(shooter, shooter.sauce_part)
	air_shot_fired.emit(shooter.peer_id, from, shooter.attack_direction)


## How hard the squirt is coming out, 0 to 1. What is left of the allowance this
## press was given, which is the thing the player can already see: the stream
## shortens as it runs down. Deliberately *not* the tank level -- a full tank
## fired in short taps should sound the same every tap, and it does.
##
## The authority owns `burst_allowance` and it does not travel, so on a client
## a remote shooter's reads 1.0 throughout. That is fine while nothing but the
## local player is heard; a remote bottle would need it sent.
func _spray_pressure(shooter: Shooter) -> float:
	if shooter.burst_allowance <= 0.0:
		return 1.0
	return clampf(1.0 - shooter.burst_time / shooter.burst_allowance, 0.0, 1.0)


## One squirt starting: the view noses up, and the bottle is heard.
func _begin_spray_feel(shooter: Shooter) -> void:
	if not shooter.is_local:
		return
	var previewed := not _is_authority() and Time.get_ticks_msec() - _preview_fire_ms < 250
	_start_part_recoil(shooter, shooter.sauce_part)
	# Clearing the exported clips leaves this layer silent.
	if spray_start_sound != null and not previewed:
		_spray_edge_audio.stream = spray_start_sound
		_spray_edge_audio.volume_db = spray_volume_db
		_spray_edge_audio.play()
	if spray_loop_sound != null:
		_spray_loop_audio.stream = spray_loop_sound
		_spray_loop_audio.play()


## And one ending. The recoil is not zeroed -- whatever is left of it settles on
## the longer constant, which is what makes letting go read as relaxing rather
## than as a cut.
func _end_spray_feel(shooter: Shooter) -> void:
	if not shooter.is_local:
		return
	if _spray_loop_audio.playing:
		_spray_loop_audio.stop()
	if spray_end_sound != null:
		_spray_edge_audio.stream = spray_end_sound
		_spray_edge_audio.volume_db = spray_volume_db
		_spray_edge_audio.play()


## Advances bottle pressure, contact feedback and the local spray loop.
##
## `delivering` is the nozzle's answer, not the trigger's: a squirt held back by
## a catch is not a squirt, and shaking the bottle and hissing through a moment
## when nothing is coming out is exactly the tell that would give the catch away
## before the player saw it.
func _advance_spray_feel(shooter: Shooter, delta: float, delivering: bool) -> void:
	shooter.bottle_pickup_left = maxf(shooter.bottle_pickup_left - delta, 0.0)
	if delivering and not shooter.was_firing:
		_begin_spray_feel(shooter)
	elif not delivering and shooter.was_firing:
		_end_spray_feel(shooter)

	if delivering or shooter.bottle_pressure > 0.001:
		var pressure_target := lerpf(0.45, 1.0, _spray_pressure(shooter)) if delivering else 0.0
		var pressure_settle := 0.08 if delivering else 0.16
		shooter.bottle_pressure = lerpf(shooter.bottle_pressure, pressure_target,
			1.0 - exp(-delta / maxf(pressure_settle, 0.001)))
	else:
		shooter.bottle_pressure = 0.0

	shooter.on_target_left = maxf(shooter.on_target_left - delta, 0.0)
	var wanted := 1.0 if (shooter.on_target_left > 0.0 and delivering) else 0.0
	if shooter.connection != wanted:
		var fade := 1.0 - exp(-delta / maxf(connection_fade_seconds, 0.001))
		shooter.connection = lerpf(shooter.connection, wanted, fade)
		if absf(shooter.connection - wanted) < 0.001:
			shooter.connection = wanted
	if shooter.is_local and _crosshair is Crosshair:
		(_crosshair as Crosshair).connection = shooter.connection if _is_authority() \
			else (1.0 if Time.get_ticks_msec() < _confirmed_contact_until else 0.0)
	if delivering and shooter.is_local:
		_update_spray_loop(shooter)


func _start_part_recoil(shooter: Shooter, part: int, pitch_scale := 1.0) -> void:
	shooter.part_recoil = part
	shooter.part_recoil_time = 0.0
	shooter.part_recoil_pitch_scale = pitch_scale


## Turns the bottle's meshes, and **only** its meshes.
##
## The sway hangs on a node between the weapon and its parts, with `muzzle` left
## a child of the weapon itself, so a shaking bottle moves nothing the strand is
## emitted from. Turning the weapon node instead would work the sway into the
## muzzle's world position, and `_emit_point` starts every point there -- a
## 4-degree wander over a 20 cm bottle is about a centimetre of launch offset,
## small, but it is the aim, and the aim is not allowed to be decided by an
## effect. The direction is safe either way: `_emit_point` aims at the
## convergence point off `aim_pivot`, above the sway.
func _apply_nozzle_sway(shooter: Shooter) -> void:
	if not is_instance_valid(shooter.weapon_sway):
		return
	var displacement := Vector3.ZERO
	var angles := Vector3.ZERO
	if shooter.is_local:
		if shooter.bottle_pressure > 0.0:
			var equipped: Dictionary = SauceParts.RECOIL[shooter.sauce_part]
			displacement.z = float(equipped.get("pressure", 0.0)) * shooter.bottle_pressure
			var stream = SauceParts.STREAM_AIM_RECOIL.get(shooter.sauce_part)
			if stream != null:
				var cycle := shooter.burst_elapsed * TAU * float(stream.frequency)
				var yaw := 0.9 * sin(cycle) + 0.1 * sin(cycle * 1.77 + 0.8)
				var pitch := 0.1 + 0.9 * cos(cycle * 1.29) + 0.1 * sin(cycle * 2.13)
				var amplitude: Vector2 = stream.amplitude
				var vibration := amplitude * Vector2(yaw, pitch) * shooter.bottle_pressure
				displacement += Vector3(-vibration.x, vibration.y, 0.0) * 0.68
				angles = Vector3(vibration.y * 1.5, vibration.x * 1.5, -vibration.x * 2.1)
		if shooter.part_recoil >= 0:
			var profile: Dictionary = SauceParts.RECOIL[shooter.part_recoil]
			var elapsed := shooter.part_recoil_time
			var attack := float(profile.attack)
			var finish := attack + float(profile.recovery)
			if elapsed >= finish:
				shooter.part_recoil = -1
			else:
				var amount := smoothstep(0.0, attack, elapsed) * (1.0 - smoothstep(attack, finish, elapsed))
				displacement.z += float(profile.distance) * amount
				angles.x += deg_to_rad(float(profile.pitch)) * amount * shooter.part_recoil_pitch_scale
				angles.z += deg_to_rad(float(profile.get("roll", 0.0))) * amount
	# A fresh bottle comes up into the hand, including when picking the same
	# sauce again. Only the meshes move; aiming and the physical muzzle do not.
	if shooter.bottle_pickup_left > 0.0:
		var pickup := (shooter.bottle_pickup_left / BOTTLE_PICKUP_SECONDS) ** 2
		displacement += Vector3(0.0, -0.42, 0.12) * pickup
		angles.x += deg_to_rad(-25.0) * pickup
	# Being shaken: stood on end, nozzle up, and pumped up and down -- the way
	# a bottle is shaken, rather than waggled where it was pointing.
	if shooter.bottle_shake_pose > 0.001:
		var upright := smoothstep(0.0, 1.0, shooter.bottle_shake_pose)
		var wave := sin(Time.get_ticks_msec() * 0.001 * 42.0) * shooter.bottle_shake_show
		angles.x += deg_to_rad(BOTTLE_SHAKE_UPRIGHT_DEGREES) * upright
		displacement += Vector3(0.0, -0.10, -0.06) * upright
		displacement.y += wave * 0.09
	# 벽 앞에서는 몸이 소스통을 거두는 만큼 여기서도 당기고 세운다(`player_procedural_motion.gd`의 `tuck`).
	# 1인칭 소스통은 짧아서 벽에 안 닿지만, 소스가 나가는 쪽(`_update_aim`)을 보고 있어야 한다.
	var motion = shooter.procedural_motion
	if is_instance_valid(motion) and motion.tuck > 0.001:
		var settled := 1.0 - smoothstep(0.0, 1.0, shooter.bottle_shake_pose)
		var pitch := effective_aim_pitch(shooter)
		var raise: float = (motion.raised_pitch(pitch) - pitch) * settled
		angles.x += raise
		displacement += FIRST_PERSON_TUCK_OFFSET * motion.tuck_pull(motion.tuck) * settled
		# 밑동이 아니라 한가운데를 잡고 세운다: 노즐이 화면 안에 남아야 소스가 거기서 나가는 것이 보인다.
		var middle := Vector3.FORWARD * bottle_length * 0.5
		displacement += middle - Basis(Vector3.RIGHT, raise) * middle
	var pose := Transform3D(Basis.from_euler(angles) if angles != Vector3.ZERO else Basis.IDENTITY, displacement)
	if shooter.weapon_sway.transform != pose:
		shooter.weapon_sway.transform = pose


## Volume and pitch follow the pressure behind the squirt, and both are a small
## swing about the tuned value rather than a range starting at silence: the
## bottle at the end of its allowance is weaker, not inaudible.
func _update_spray_loop(shooter: Shooter) -> void:
	var pressure := _spray_pressure(shooter)
	var connected := shooter.connection
	# A second clip for "on a body" when there is one; otherwise the same loop
	# dropped in pitch and pushed in level, which is enough on its own to tell
	# the air from the meat.
	if spray_loop_on_target_sound != null and spray_loop_sound != null:
		var wanted: AudioStream = spray_loop_on_target_sound if connected > 0.5 else spray_loop_sound
		if _spray_loop_audio.stream != wanted:
			var at := _spray_loop_audio.get_playback_position()
			_spray_loop_audio.stream = wanted
			_spray_loop_audio.play(fmod(at, maxf(wanted.get_length(), 0.001)))
	_spray_loop_audio.volume_db = spray_volume_db \
		+ spray_pressure_volume_db * (pressure - 0.5) * 2.0 \
		+ on_target_volume_db * connected
	if is_instance_valid(play_support):
		_spray_loop_audio.volume_db += play_support.sound_duck_db()
	_spray_loop_audio.pitch_scale = (1.0 + spray_pressure_pitch * (pressure - 0.5) * 2.0) \
		* lerpf(1.0, on_target_pitch, connected)


## The authority's decision about what the nozzle does with the trigger it has
## been given, and the only place in firing that rolls a die.
##
## Three bands, by how much is left. Above `steady_level` the bottle is
## dependable. Between there and `spluttering_level` it catches: rolls at a
## fixed cadence, and a roll that fails holds the sauce back for a moment --
## which at the first roll of a press reads as the stream starting late, and
## mid-press as it breaking up. Below `spluttering_level` nothing but air comes
## out. **Damage is not touched anywhere in here**: what a low bottle costs is
## delivery, not power.
func _decide_nozzle(shooter: Shooter, delta: float, firing: bool) -> void:
	var stage := sauce_stage_of(shooter.sauce)
	if stage != shooter.sauce_stage:
		shooter.sauce_stage = stage
		sauce_stage_changed.emit(shooter.peer_id, stage)

	if not firing:
		shooter.nozzle = Nozzle.IDLE
		shooter.catch_hold = 0.0
		# A fresh press is tested straight away rather than after a wait, so a
		# low bottle is late off the mark.
		shooter.catch_roll = 0.0
		return

	# Shaken: what is left has been knocked down to the nozzle, so the primed
	# shot comes out clean whichever band the level is in.
	# Only a real shake earns it: `BOTTLE_UNCLOG_SHARE` of the gauge is about the
	# 0.9 s of hard shaking that used to prime the bottle, so a flick of the
	# mouse does not switch the clogging off for a whole squirt.
	if shooter.bottle_boosting and shooter.bottle_boost_strength >= BOTTLE_UNCLOG_SHARE \
			and shooter.sauce > 0.0:
		shooter.nozzle = Nozzle.STREAM
		shooter.catches_in_a_row = 0
		return

	# 튜토리얼의 흔들기 수업: 흔들 때까지 막혀 있다.
	if _tutorial != null and _tutorial.clogs():
		shooter.nozzle = Nozzle.CAUGHT
		return

	if stage == SauceStage.EMPTY:
		shooter.nozzle = Nozzle.AIR
		return

	if stage == SauceStage.STEADY:
		shooter.nozzle = Nozzle.STREAM
		shooter.catches_in_a_row = 0
		return

	# Unreliable: hold whatever is left of the last catch, then roll again.
	if shooter.catch_hold > 0.0:
		shooter.catch_hold = maxf(shooter.catch_hold - delta, 0.0)
		shooter.nozzle = Nozzle.CAUGHT
		return
	shooter.catch_roll = maxf(shooter.catch_roll - delta, 0.0)
	if shooter.catch_roll > 0.0:
		shooter.nozzle = Nozzle.STREAM
		return
	shooter.catch_roll = catch_roll_interval
	# The cap is checked before the die, not after: a roll that is not allowed
	# to fail is not rolled, so the run is broken by the rule rather than by
	# luck and cannot come out longer than it says.
	if shooter.catches_in_a_row >= max_consecutive_catches \
			or shooter.catch_rng.randf() >= catch_chance:
		shooter.catches_in_a_row = 0
		shooter.nozzle = Nozzle.STREAM
		return
	shooter.catches_in_a_row += 1
	shooter.catch_hold = shooter.catch_rng.randf_range(
		minf(catch_delay_min, catch_delay_max), maxf(catch_delay_min, catch_delay_max))
	shooter.nozzle = Nozzle.CAUGHT


## What is left of the squeeze, 1 at the start of a burst and
## `1 - burst_pressure_falloff` once it has run `burst_pressure_seconds`.
##
## Worked out from `burst_elapsed`, which every peer advances for itself off the
## replicated nozzle state -- see that field for why it cannot read `burst_time`.
func squeeze_pressure(shooter: Shooter) -> float:
	return SauceTank.squeeze_pressure(shooter.burst_elapsed, burst_pressure_falloff,
		burst_pressure_seconds, burst_pressure_curve)
func sauce_stage_of(level: float) -> int:
	if level <= spluttering_level:
		return SauceStage.EMPTY
	if level <= steady_level:
		return SauceStage.SPLUTTERING
	return SauceStage.STEADY


## Seconds of delivery left in a bottle at this level, which is the whole point
## of expressing the drain as a flow.
func sauce_seconds_left(level: float) -> float:
	return SauceTank.seconds_left(level, sauce_flow_per_second)
## Drains the tank while sauce is leaving it -- air counts, since the last of a
## bottle still coughs its way out -- and trickles it back while not. Authority
## only: the level travels in the state packet, so nobody else has to guess.
func _advance_sauce(shooter: Shooter, delta: float, spending: bool) -> void:
	if spending:
		shooter.burst_time += delta
		if not shooter.debug_infinite_sauce:
			shooter.sauce = SauceTank.after_spending(shooter.sauce, delta,
				sauce_flow_per_second * (SauceParts.THREE_WAY_FLOW if _is_three_way(shooter) else 1.0))
		return
	if sauce_refill_per_second > 0.0:
		shooter.sauce = SauceTank.after_idle(shooter.sauce, delta,
			sauce_refill_per_second)
func burst_seconds_at(sauce_fraction: float) -> float:
	return SauceTank.burst_seconds_at(sauce_fraction, full_burst_seconds,
		half_burst_seconds, empty_burst_seconds, burst_midpoint)
func sauce_speed_scale(shooter: Shooter) -> float:
	return mustard_speed_scale if shooter.sauce_kind == ContaminationGrid.KIND_MUSTARD else 1.0


func sauce_burst_scale(shooter: Shooter) -> float:
	return mustard_burst_scale if shooter.sauce_kind == ContaminationGrid.KIND_MUSTARD else 1.0


func sauce_pause_scale(shooter: Shooter) -> float:
	return mustard_pause_scale if shooter.sauce_kind == ContaminationGrid.KIND_MUSTARD else 1.0


## True once this squirt has had everything it is getting: its allowance is up,
## or the tank is dry.
func _burst_spent(shooter: Shooter) -> bool:
	return SauceTank.burst_spent(shooter.sauce, shooter.burst_time,
		shooter.burst_allowance)
func _read_local_input() -> void:
	if _local == null:
		return
	if _fair_board != null and _fair_board.visible and (_local.player.state != MayoPlayer.State.NORMAL \
			or not _texas_fair.board_in_reach(_local.player.global_position)):
		_close_fair_board()
	# If a UI control consumed the mouse-up, discard the charge.
	if _tomato_charge_started.has(_local.peer_id) and DisplayServer.get_name() != "headless" \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_cancel_local_tomato_charge()
	if _refuge_shop_room >= 0 and (_local.player.state != MayoPlayer.State.NORMAL \
			or _refuge_shop_in_reach(_local.player.global_position) != _refuge_shop_room):
		_close_refuge_shop()
	var menu_open := _refuge_shop_room >= 0 or (_fair_board != null and _fair_board.visible)
	# The bottle is acquired at the starting stall. Dialogue never locks input.
	var allowed := _tutorial == null or _tutorial.allows_firing()
	var live := _input_enabled and not menu_open and allowed and not _local.player.is_incapacitated() \
		and not _local.player.is_wiping()
	# The shake: how fast the mouse went this tick, against the speed that
	# counts as full. Held up for a moment between mouse events, which arrive
	# with the rendered frames rather than with these ticks. A hand that is
	# shaking the bottle is not squeezing it.
	var tick := get_physics_process_delta_time()
	var shaking := live and _bottle_shake_held()
	var shake := 0.0
	if shaking:
		shake = clampf(_shake_travel / maxf(tick, 0.001) / maxf(bottle_shake_full_speed, 1.0), 0.0, 1.0)
		shake = maxf(shake, _local.bottle_shake_input - tick * 5.0)
	_shake_travel = 0.0
	if debug_input_override and not menu_open:
		shake = clampf(debug_input_shake, 0.0, 1.0)
	_local.bottle_shake_input = shake
	# The bottle stays upright after release until the shake eases out.
	# Gate the trigger before both the local spray preview and network input.
	_local.firing = live and _fire_held() and not shaking and shake == 0.0 \
		and _local.bottle_shake_pose == 0.0
	if not _is_authority():
		if _local.firing and not _preview_fire_down and _local.sauce > 0.0 and selected_item_slot(_local.peer_id) == 0 \
				and not SauceParts.PROJECTILES.has(_local.sauce_part):
			_preview_fire_ms = Time.get_ticks_msec()
			if spray_start_sound != null:
				_spray_edge_audio.stream = spray_start_sound
				_spray_edge_audio.volume_db = spray_volume_db
				_spray_edge_audio.play()
		_preview_fire_down = _local.firing
	if debug_input_override and not menu_open:
		# The checks have no keyboard, so the same keys reach the body and the
		# packet through here rather than through Input.
		_local.player.use_injected_input = true
		_local.player.input_move = debug_input_move
		_local.player.input_run = debug_input_run
		_local.player.input_jump = debug_input_jump
	if not is_instance_valid(_net) or not _net.is_online():
		return
	if _net.is_server():
		return
	var move := Vector2.ZERO
	var run := false
	var jump := false
	if not menu_open and debug_input_override:
		move = debug_input_move
		run = debug_input_run
		jump = debug_input_jump
	elif not menu_open and _input_enabled:
		move = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		run = _local.player.run_held()
		jump = _local.player.jump_wanted()
	_net.send_input(move, run, jump, _local.firing, _local.aim_yaw, _local.aim_pitch,
		_local.requested_character_index, _local.bottle_shake_input)


func _fire_held() -> bool:
	if _tomato_fire_block:
		if not Input.is_action_pressed("fire_mayo"):
			_tomato_fire_block = false
		return false
	if _local != null and selected_item_slot(_local.peer_id) != 0:
		return false
	if debug_input_override:
		return debug_input_firing
	return Input.is_action_pressed("fire_mayo")


## Stands in for the keyboard in the headless checks, the way debug_set_aim
## stands in for the mouse. The two-player harness uses it to hold whichever
## player is not being driven still.
func debug_set_input(move: Vector2, run: bool, firing: bool, jump := false) -> void:
	debug_input_override = true
	debug_input_move = move
	debug_input_run = run
	debug_input_firing = firing
	debug_input_jump = jump


## Hands the body back to the real keyboard.
func debug_clear_input_override() -> void:
	debug_input_override = false
	debug_input_move = Vector2.ZERO
	debug_input_run = false
	debug_input_firing = false
	debug_input_jump = false


## True when this peer decides slips and grid paint: the server, or offline,
## where a session of one is its own authority.
func _is_authority() -> bool:
	return not is_instance_valid(_net) or _net.is_server()


func _process(_delta: float) -> void:
	var render_started := Time.get_ticks_usec() if debug_profile_enabled else 0
	if _speck_buffer_dirty:
		_upload_specks()
	if is_instance_valid(_boss_entrance) and not _boss_entrance.played and is_instance_valid(_press_king):
		_boss_entrance.restore_breached()
	if map_kind == MapKind.TOMATINA:
		for index in mini(TOMATO_DEBRIS_PER_FRAME, _pending_tomato_debris.size()):
			var debris: Dictionary = _pending_tomato_debris.pop_front()
			_spawn_debris(debris.centre, debris.radius, debris.skin, debris.floor_y)
		for thread: CheeseThread in _cheese_threads.values():
			thread.update_visual()
		_advance_hose_presentation(_delta)
	if _local == null:
		return
	# The bottle is put where the camera is *before* the camera is placed, and
	# both at the rendered frame rate.
	#
	# It used to be written only in `_physics_process`, while the camera was
	# placed here -- so on any machine drawing faster than 60 Hz the view turned
	# smoothly with the mouse and the bottle hanging in it stepped along at 60,
	# which reads as the bottle juddering against a steady world. It is a
	# viewmodel: it has to be exactly where the camera says, on the same frame
	# the camera says it.
	#
	# Visual only. `attack_direction` is still settled in the physics tick, so
	# what the strand does and where the server thinks the body is are untouched.
	_place_viewmodel()
	if _local.part_recoil >= 0:
		_local.part_recoil_time += _delta
	_apply_nozzle_sway(_local)
	_update_camera()
	if map_kind == MapKind.TOMATINA:
		_update_hose_visuals(_delta)
	if map_kind == MapKind.TOMATINA or map_kind == MapKind.TEXAS_FAIR:
		_refresh_enemy_visual_distances(_delta)
	if not is_instance_valid(_viewmodel_animation):
		_viewmodel_animation = preload("res://scripts/viewmodel_animation.gd").new()
		_viewmodel_animation.name = "FirstPersonAnimation"
		add_child(_viewmodel_animation)
	_viewmodel_animation.advance(_delta, _local,
		_first_person and _input_enabled
		and _local.player.state == MayoPlayer.State.NORMAL, camera_motion_scale)
	_viewmodel_inertia.advance(_delta, _local,
		_first_person and _input_enabled
		and _local.player.state == MayoPlayer.State.NORMAL, camera_motion_scale)
	if map_kind == MapKind.TEXAS_FAIR:
		_advance_board_pose(_delta)
	_report_view(_delta)
	for shooter in _shooters.values():
		_update_fallen_body(shooter)
		_update_player_animation(shooter)
		if shooter.spray:
			var spraying: bool = shooter.was_firing and shooter.nozzle == Nozzle.STREAM
			var equipped: bool = shooter.player.state == MayoPlayer.State.NORMAL and selected_item_slot(shooter.peer_id) == 0 \
				and has_sauce_bottle(shooter.peer_id) and _hose_slot_of(shooter.peer_id) < 0
			shooter.spray.advance(_delta, equipped, spraying)
		_update_visor(shooter)
		_update_sauce_look(shooter)
		if is_instance_valid(shooter.procedural_motion):
			shooter.procedural_motion.advance_pickup(_delta)
	_update_item_views()
	_sync_camera_viewmodel()
	# Multiple catch-up ticks can lead to one draw. Only build its latest ribbons.
	if _ribbons_dirty:
		var ribbon_started := Time.get_ticks_usec() if debug_profile_enabled else 0
		for shooter in _shooters.values():
			_update_visuals(shooter)
		_ribbons_dirty = false
		if debug_profile_enabled:
			var ribbon_us := Time.get_ticks_usec() - ribbon_started
			debug_timings_us.ribbon_update += ribbon_us
			render_started += ribbon_us
	elif _first_person and _local.was_firing and _local.nozzle == Nozzle.STREAM:
		# The camera bottle can move between simulation ticks. Its bridge is
		# part of the air mesh, whereas the landing and shadow stay put.
		_update_visuals(_local, true)
	if debug_profile_enabled:
		debug_timings_us.render_script += Time.get_ticks_usec() - render_started
		debug_timings_us.floor_upload = _floor.grid.upload_time_us
	_floor.grid.measure_uploads = debug_profile_enabled


# The square is enclosed. Keep the whole arena and its skyline, but avoid
# rendering the distant street and repeating its shadow passes during waves.
func _update_plaza_view(light: DirectionalLight3D) -> void:
	var active := _horde_spawned and not is_cinematic_active() and _local != null and is_instance_valid(_local.player) \
		and TomatinaMap.in_rect(_plaza_rect.grow(6.0), _local.player.global_position) and not is_instance_valid(_press_king)
	if active == _plaza_view_active:
		return
	_plaza_view_active = active
	if active:
		_street_far = _camera.far
		_camera.far = minf(_street_far, maxf(135.0, _plaza_rect.size.length() + 20.0))
		if light != null:
			apply_plaza_shadows(light, _plaza_auto_shadows)
	else:
		_camera.far = _street_far
		if light != null and _plaza_auto_shadows:
			light.shadow_enabled = _street_shadows


# Explicit shadow settings take precedence over automatic crowd quality.
func apply_plaza_shadows(light: DirectionalLight3D, automatic: bool) -> void:
	_plaza_auto_shadows = automatic
	if _plaza_view_active and automatic:
		_street_shadows = light.shadow_enabled
		light.shadow_enabled = false


func _refresh_enemy_visual_distances(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var fair := is_instance_valid(_texas_encounters)
	var light := get_node_or_null("KeyLight") as DirectionalLight3D
	if map_kind == MapKind.TOMATINA and not practice_range:
		_update_plaza_view(light)
	var roster_size := _texas_encounters.active_enemies.size() if fair else _enemies.size()
	if camera == null or roster_size == 0:
		return
	# Refresh over several draws instead of changing every shadow on one draw.
	var max_batch := ceili(float(roster_size) / 6.0)
	_enemy_visual_lod_credit = minf(float(max_batch), _enemy_visual_lod_credit + delta * roster_size / 0.2)
	var count := int(_enemy_visual_lod_credit)
	_enemy_visual_lod_credit -= count
	var at := camera.global_position
	# An embedded world (the office firing range) is lit by the room it stands in
	# and has no sun of its own.
	var shadow_distance := 42.0 if light == null \
		else minf(light.directional_shadow_max_distance * 0.6, 42.0)
	# Distance also controls remote motion updates, even with shadows off.
	if fair and light != null and not light.shadow_enabled:
		shadow_distance = 0.
	for update in count:
		_enemy_visual_lod_cursor %= roster_size
		var index := _texas_encounters.active_enemies[_enemy_visual_lod_cursor] if fair else _enemy_visual_lod_cursor
		var enemy := _enemies[index]
		if not enemy.vanished or enemy._fuse_progress >= 0.0:
			enemy.update_visual_distance(enemy.global_position.distance_squared_to(at), shadow_distance)
		_enemy_visual_lod_cursor += 1


## The capsule lies on its side while the player is down. A capsule is all the
## character model this step needs, so this is a single rotation.
## The lenses tipping up and back down, which is the part of a wipe that
## everyone else can see. Driven off the replicated timer, so it plays at the
## same moment on every screen.
## Sound for the two things the bottle does that are worth hearing: crossing
## into a new band, and coughing air. Both hang off the signals rather than off
## the state, so they land on every peer at the moment the authority said they
## did -- and so a designer can move them somewhere else without touching the
## firing code.
##
## PLACEHOLDER: generated tones, so the three bands are *audible* now and can be
## told apart while tuning. Replace `_sauce_stage_stream` and `_air_puff_stream`
## with real clips; nothing else here has to change.
func _looping_sauce_clip(clip: AudioStream) -> AudioStream:
	if clip is AudioStreamWAV:
		var loop := clip.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		return loop
	return clip


func _build_sauce_audio() -> void:
	# Duplicate imported WAVs before setting loop points; other worlds own their copies.
	spray_loop_sound = _looping_sauce_clip(spray_loop_sound)
	spray_loop_on_target_sound = _looping_sauce_clip(spray_loop_on_target_sound)
	_sauce_audio = AudioStreamPlayer.new()
	_sauce_audio.name = "SauceAudio"
	_sauce_audio.bus = "SFX"
	_sauce_audio.volume_db = LOUD_COMBAT_SFX_GAIN_DB
	add_child(_sauce_audio)
	# The latch can overlap the end of a spray or an empty bottle puff.
	_part_equip_audio = AudioStreamPlayer.new()
	_part_equip_audio.name = "PartEquipAudio"
	_part_equip_audio.bus = "SFX"
	_part_equip_audio.stream = preload("res://assets/audio/sauce/part_equip.wav")
	add_child(_part_equip_audio)
	# The sleeve rustle starts 0.25 s into the reach. Keep that lead-in on rapid pickups.
	_item_pickup_audio = AudioStreamPlayer.new()
	_item_pickup_audio.name = "ItemPickupAudio"
	_item_pickup_audio.bus = "SFX"
	_item_pickup_audio.stream = preload("res://assets/audio/item_pickup.wav")
	_item_pickup_audio.max_polyphony = 4
	add_child(_item_pickup_audio)
	_spray_loop_audio = AudioStreamPlayer.new()
	_spray_loop_audio.name = "SprayLoopAudio"
	_spray_loop_audio.bus = "SFX"
	add_child(_spray_loop_audio)
	_footstep_voice = AudioStreamPlayer3D.new()
	_footstep_voice.name = "TutorialFootsteps"
	_footstep_voice.bus = "SFX"
	_footstep_voice.unit_size = 16.0
	_footstep_voice.max_distance = 100.0
	add_child(_footstep_voice)
	_spray_edge_audio = AudioStreamPlayer.new()
	_spray_edge_audio.name = "SprayEdgeAudio"
	_spray_edge_audio.bus = "SFX"
	add_child(_spray_edge_audio)
	# The splat voices are positional -- a monster being hit across the street
	# should sound like it is across the street -- which is why they are
	# `AudioStreamPlayer3D` where everything else here is not.
	for index in splat_voices:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "SplatVoice%02d" % index
		voice.bus = "SFX"
		voice.max_distance = splat_audible_distance
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(voice)
		_splat_voices.push_back(voice)
	sauce_stage_changed.connect(_on_sauce_stage_changed)
	air_shot_fired.connect(_on_air_shot_fired)


## Crossing a threshold is deliberately **silent**. A tone here announced the
## band once and then left the player with nothing, and it announced it at the
## moment the bottle was still working fine -- so it read as an alarm about
## something that had not happened yet. The bottle sputtering is the signal
## instead: it starts the moment the band does, it keeps saying so, and it gets
## worse in step with the thing it is reporting.
##
## The signal stays, because the bottle's own gauge and the HUD ride on it.
func _on_sauce_stage_changed(_peer_id: int, _stage: int) -> void:
	pass


## 사건마다 따로 만든 소리(`tools/sfx/`가 만든다). 예전에는 220 Hz 삐 소리 하나나
## 흰 잡음 한 토막을 높낮이만 바꿔 여러 사건이 나눠 썼다.
const AIR_PUFF_SOUNDS: Array[AudioStream] = [
	preload("res://assets/audio/sauce/air_puff_1.wav"),
	preload("res://assets/audio/sauce/air_puff_2.wav"),
	preload("res://assets/audio/sauce/air_puff_3.wav")]
const SHOT_BURST_SOUND := preload("res://assets/audio/sauce/shot_burst.wav")
const SHOT_SNIPER_SOUND := preload("res://assets/audio/sauce/shot_sniper.wav")
const CANNON_SOUND := preload("res://assets/audio/sauce/cannon.wav")
const MORTAR_SOUND := preload("res://assets/audio/sauce/mortar.wav")
const TOMATO_BLAST_SOUND := preload("res://assets/audio/combat/tomato_blast.wav")
const OVERRIPE_FUSE_SOUND := preload("res://assets/audio/combat/overripe_fuse.wav")
const SHOVE_SOUND := preload("res://assets/audio/combat/shove.wav")
const REVIVE_GRAB_SOUND := preload("res://assets/audio/combat/revive_grab.wav")
const BRUTE_WINDUP_SOUND := preload("res://assets/audio/combat/brute_windup.wav")
const BOWLER_WINDUP_SOUND := preload("res://assets/audio/combat/bowler_windup.wav")
const SPITTER_PRESSURE_SOUND := preload("res://assets/audio/sauce/start.wav")
const CREATURE_WINDUP_SOUND := preload("res://assets/audio/combat/creature_windup.wav")
const HOSE_OPEN_SOUND := preload("res://assets/audio/combat/hose_open.wav")
const HOSE_CLOSE_SOUND := preload("res://assets/audio/combat/hose_close.wav")
## 호스를 트는 동안 계속 나는 물소리 두 가지: 노즐에서 뿜는 소리와 물이 떨어지는 곳의 소리.
const HOSE_JET_SOUND := preload("res://assets/audio/combat/hose_jet_loop.wav")
const HOSE_SPLASH_SOUND := preload("res://assets/audio/combat/hose_splash_loop.wav")
## 크기와 퍼짐. 노즐 소리는 든 사람 귀에 너무 크지 않게 가까운 곳 상한(`max_db`)을 낮췄고,
## 떨어지는 소리는 멀리서도 들리게 기준 거리(`unit_size`)를 넓혔다.
const HOSE_JET_VOLUME_DB := -12.0
const HOSE_JET_NEAR_DB := -8.0
const HOSE_JET_UNIT_SIZE := 3.0
const HOSE_SPLASH_VOLUME_DB := -8.0
const HOSE_SPLASH_NEAR_DB := -3.0
const HOSE_SPLASH_UNIT_SIZE := 6.0
## 켜고 끌 때의 짧은 페이드(초). 밸브를 잠그면 노즐 소리는 바로 끊기고, 날아가던 물이
## 마저 떨어지는 동안 떨어지는 소리는 조금 더 남는다.
const HOSE_WATER_FADE_IN := 0.15
const HOSE_JET_FADE_OUT := 0.12
const HOSE_SPLASH_FADE_OUT := 0.4
const CHEESE_CAST_SOUND := preload("res://assets/audio/combat/cheese_cast.wav")
const CHEESE_SNAG_SOUND := preload("res://assets/audio/combat/cheese_snag.wav")
const BREAKOUT_BREACH_SOUND := preload("res://assets/audio/combat/breakout_breach.wav")
const BOSS_SLAM_WINDUP_SOUND := preload("res://assets/audio/boss/slam_windup.wav")
const BOSS_CHARGE_SOUND := preload("res://assets/audio/boss/charge.wav")
const BOSS_LOB_SOUND := preload("res://assets/audio/boss/lob.wav")
const BOSS_RISE_SOUND := preload("res://assets/audio/boss/rise.wav")
const GENERATOR_START_SOUND := preload("res://assets/audio/tomatina/generator_start.wav")
const HORDE_WAVE_SOUND := preload("res://assets/audio/tomatina/horde_wave.wav")
const TUTORIAL_STOMP_SOUND := preload("res://assets/audio/tutorial/stomp.wav")
const TUTORIAL_WEDGE_SOUND := preload("res://assets/audio/tutorial/wedge_slam.wav")


func _on_air_shot_fired(peer_id: int, _from: Vector3, _direction: Vector3) -> void:
	if _local == null or peer_id != _local.peer_id or _sauce_audio == null:
		return
	# 바닥난 병이 노즐로 공기를 뱉는다. 0.12초마다 같은 재생기로 다시 울리므로
	# 각 소리는 0.11초 안에 스스로 잦아든다.
	_sauce_audio.stream = AIR_PUFF_SOUNDS[_feel_rng.randi_range(0, AIR_PUFF_SOUNDS.size() - 1)]
	_sauce_audio.pitch_scale = _feel_rng.randf_range(0.93, 1.07)
	_sauce_audio.play()


## The generator on its own, because `AudioStreamPlayer` and
## `AudioStreamPlayer3D` share no base but `Node` -- the splat voices are
## positional and could not be handed to the typed helper above.
var _tone_cache: Dictionary = {}

func _placeholder_tone(hertz: float, seconds: float, noisy := false) -> AudioStreamWAV:
	var key := Vector3(hertz, seconds, 1.0 if noisy else 0.0)
	if _tone_cache.has(key):
		return _tone_cache[key]
	var rate := 22050.0
	var frames := int(rate * seconds)
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_8_BITS
	wave.mix_rate = int(rate)
	var data := PackedByteArray()
	data.resize(frames)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for i in frames:
		var fade := 1.0 - float(i) / float(maxi(frames, 1))
		var sample := sin(TAU * hertz * float(i) / rate)
		if noisy:
			sample = noise.randf_range(-1.0, 1.0)
		data[i] = int(clampf(sample * fade * 90.0, -127.0, 127.0)) + 128
	wave.data = data
	_tone_cache[key] = wave
	return wave


## Puts the local player's aim nodes where the mouse has already said they are.
## The aim itself is updated the instant the mouse moves -- see `apply_look` --
## so this is only the transforms catching up, at render rate rather than at the
## physics rate they were written at.
func _place_viewmodel() -> void:
	if _local == null or not is_instance_valid(_local.player):
		return
	# The first-person camera and bottle can follow the mouse without rotating
	# the character's physics body and its children between simulation steps.
	if not _first_person:
		_local.player.rotation.y = _local.aim_yaw
	if _local.aim_pivot != null:
		var eye := _local.player.render_position() + Vector3.UP * player_eye_offset(_local)
		_local.aim_pivot.global_transform = Transform3D(_aim_basis(_local), eye)


## Everything on a body that follows the sauce level rather than the physics
## tick. Run for every shooter, not just the local one: the point of putting the
## level on the bottle is that other people can read it.
func _update_sauce_look(shooter: Shooter) -> void:
	_update_bottle_gauge(shooter)
	_update_character_gauge(shooter)


func _update_visor(shooter: Shooter) -> void:
	if shooter.player.visor == null:
		return
	shooter.player.visor.set_wipe_progress(shooter.player.wipe_progress())
	# On the face of whoever is wearing them -- see `_fit_glasses_to_face`.
	if is_instance_valid(shooter.face_anchor) and shooter.face_width > 0.0 \
			and shooter.player.visor.visible:
		shooter.player.visor.place_lens(
			shooter.face_anchor.global_transform * shooter.face_frame, shooter.face_width)


func _update_fallen_body(shooter: Shooter) -> void:
	if not is_instance_valid(shooter.body_mesh):
		return
	# Going over backwards, the feet skid forward and the capsule tips about its
	# local X: +90 degrees takes its top to +Z, behind the player. Pitching
	# forward is the same rotation mirrored, which puts the top out in front.
	var tilt := shooter.player.fall_tilt()
	shooter.body_mesh.rotation.x = deg_to_rad(90.0) * tilt * shooter.player.fall_direction
	# The stumble sways the capsule side to side before it goes over; the two
	# never overlap, since fall_tilt is 0 while stumbling.
	shooter.body_mesh.rotation.z = deg_to_rad(fall_body_roll_degrees) * tilt * shooter.player.fall_direction \
		+ deg_to_rad(stumble_body_roll_degrees) * shooter.player.stumble_wobble()
	if shooter.player_visual == null or not is_instance_valid(shooter.player_visual):
		return
	# The authored Death action supplies its own collapse. Slip-and-recovery still
	# uses the existing replicated node tilt because it is gameplay state, not a
	# lethal animation.
	if shooter.player.state == MayoPlayer.State.DEAD:
		shooter.player_visual.rotation = Vector3(0.0, PI, 0.0)
	else:
		# The model is authored facing +Z, so it carries a half turn about Y
		# that the capsule does not. Euler order is YXZ -- the yaw is applied
		# last, in the parent's frame -- and a half turn about Y flips the
		# model's X and Z, so the same tilt written here comes out mirrored:
		# the capsule and camera pitch back, the model falls on its face.
		# Negated, the two tip together.
		shooter.player_visual.rotation = Vector3(
			-shooter.body_mesh.rotation.x, PI, -shooter.body_mesh.rotation.z)


func _input(event: InputEvent) -> void:
	if not _local_loot_hold.is_empty() and event.is_action_released("interact") \
			and not Input.is_action_pressed("interact"):
		_end_local_loot_hold("loot_cancel")


func _unhandled_input(event: InputEvent) -> void:
	if tomatina_intro_active() or tomatina_supply_intro_active():
		if event.is_action_pressed("mute_sound"):
			set_muted(not muted)
		get_viewport().set_input_as_handled()
		return
	if _local == null:
		return
	var interact: bool = event.is_action_pressed("interact") and not event.is_echo()
	if _fair_board != null and _fair_board.visible:
		if interact or event.is_action_pressed("ui_cancel"):
			_close_fair_board()
		else:
			_fair_board.handle_key(event)
		get_viewport().set_input_as_handled()
		return
	if _refuge_shop_room >= 0:
		if interact or event.is_action_pressed("ui_cancel"):
			_close_refuge_shop()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		# 품은 공간(사무실)이 메뉴를 연다: 여기서 삼키지 않는다.
		if embedded:
			return
		menu_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_camera_mode"):
		set_first_person(not _first_person)
		return
	if network_ui_enabled and event.is_action_pressed("toggle_network_panel"):
		set_network_panel_open(not _net_panel.visible)
		return
	if event.is_action_pressed("mute_sound"):
		set_muted(not muted)
		return
	if event.is_action_pressed("toggle_enemy_sight"):
		show_enemy_sight = not show_enemy_sight
		return
	if event.is_action_pressed("toggle_key_legend"):
		show_key_legend = not show_key_legend
		return
	if event.is_action_pressed("switch_character") and not event.is_echo() and not embedded:
		if is_instance_valid(_net) and _net.lobby_flow:
			if _input_enabled:
				for offset in range(1, PLAYER_CHARACTERS.size()):
					var index := (_local.requested_character_index + offset) % PLAYER_CHARACTERS.size()
					if _net.choose_character(index):
						break
		else:
			set_local_character((_local.requested_character_index + 1) % PLAYER_CHARACTERS.size())
		return
	if not _input_enabled:
		return
	# A bar uses the number keys only while facing its service side.
	# Shift and the wheel retain their normal inventory behaviour.
	if event is InputEventKey and event.pressed and not event.echo and not event.shift_pressed:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key >= KEY_1 and key <= KEY_3 and is_instance_valid(_texas_fair) \
				and texas_fair_context().get("counter", {}).get("choice", false):
			_request_refill(key - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if interact and is_instance_valid(_texas_fair):
		_use_fair_context(texas_fair_context())
		get_viewport().set_input_as_handled()
		return
	if interact and map_kind == MapKind.TOMATINA and _local.player.state == MayoPlayer.State.DEAD:
		_request_tomato_action(7)
		return
	if interact and is_instance_valid(play_support):
		var target: Dictionary = play_support.context_target(_local)
		if not target.is_empty():
			if target.kind == "shop":
				_try_open_refuge_shop()
			elif target.kind == "loot":
				_start_local_loot_hold(int(target.id))
			elif target.kind == "survivor" and is_instance_valid(_lost_items) \
					and _lost_items.wants_return(int(target.id), _local.peer_id):
				var owner_id := int(target.id)
				_refuge_survivors.say(owner_id, _lost_items.return_line(_lost_items.carried_by(_local.peer_id)),
					TomatinaLostItems.DoctorDialogue.VoiceCue.AFFIRM)
				if _is_authority():
					perform_context_action(_local.peer_id, "lost_return", owner_id)
				else:
					_net.request_context_action("lost_return", owner_id)
			elif target.kind == "survivor":
				var survivor_id := int(target.id)
				if _refuge_survivors.talk(survivor_id) and _refuge_survivors.offers_gift(survivor_id):
					if _is_authority():
						perform_context_action(_local.peer_id, target.kind, survivor_id)
					else:
						_net.request_context_action(target.kind, survivor_id)
			elif _is_authority():
				perform_context_action(_local.peer_id, target.kind, target.id)
			else:
				_net.request_context_action(target.kind, target.id)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var number: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if number >= KEY_1 and number <= KEY_5 and not event.shift_pressed:
			_request_tomato_action(10 + number - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("shove") and stage_mode and map_kind == MapKind.TOMATINA:
			_request_tomato_action(ESCAPE_SHOVE_ACTION)
			get_viewport().set_input_as_handled()
			return
		if interact:
			if _try_open_refuge_shop():
				get_viewport().set_input_as_handled()
				return
			# **E at a supply point takes its bottle.** Each one hands out a
			# single sauce, so there is nothing to choose and no second key:
			# this replaced Shift+1..3. An unneeded refill leaves the key
			# to whatever else is in reach.
			if _wants_station_refill():
				_request_refill(STATION_SAUCE_HERE)
				get_viewport().set_input_as_handled()
				return
			var pick := _local_sauce_part_pick()
			if not pick.is_empty():
				request_range_part(int(pick[1]))
				get_viewport().set_input_as_handled()
				return
			_request_tomato_action(0)
			return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var step := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			_request_tomato_action(4 if step < 0 else 5)
			get_viewport().set_input_as_handled()
			return
	if embedded and event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var drink := local_drink()
		if drink != 0:
			var toss: bool = event.button_index == MOUSE_BUTTON_LEFT
			if toss:
				_tomato_fire_block = true
			if event.pressed and _local.player.state == MayoPlayer.State.NORMAL and not _local.player.is_wiping():
				drink_used.emit(selected_item_slot(_local.peer_id), drink,
					Drink.Action.THROW if toss else Drink.Action.SIP)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and local_holds_tomato():
		if event.button_index == MOUSE_BUTTON_LEFT:
			_tomato_fire_block = true
			_request_tomato_action(3 if event.pressed else 1)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_request_tomato_action(2)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and local_holds_item() and event.button_index == MOUSE_BUTTON_LEFT:
		_tomato_fire_block = true
		if event.pressed:
			_request_tomato_action(PUT_DOWN_ITEM_ACTION)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed and _empty_handed(_local.peer_id):
		_tomato_fire_block = true
		_request_tomato_action(JAB_ACTION)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("wipe_screen"):
		_request_wipe()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# With the shake button down the mouse moves the bottle, not the view:
		# a shake that also threw the camera about would be unusable in first
		# person.
		if _bottle_shake_held():
			_shake_travel += (event as InputEventMouseMotion).relative.length()
		else:
			apply_look((event as InputEventMouseMotion).relative)


## Mouse-look. Both camera modes feed the same yaw/pitch, so aiming is
## identical in first and third person; only the camera placement differs.
func apply_look(relative: Vector2) -> void:
	# Asked to wait, not turned: the sequence never moves the camera itself, it
	# only declines to move it for the beat it is talking over.
	if _tutorial != null and not _tutorial.allows_looking():
		return
	# 저격 노즐로 당겨 보는 동안에는 그만큼 천천히 돈다.
	var radians_per_pixel := deg_to_rad(mouse_sensitivity) \
		* lerpf(1.0, SauceParts.SNIPER_ZOOM, smoothstep(0.0, 1.0, _sniper_zoom))
	# Moving the view after a sniper shot takes the kick over: see `_advance_aim_recoil`.
	if _local.aim_recoil_takeover and not _local.aim_recoil_free \
			and (_local.aim_recoil_pitch > 0.0 or _local.aim_recoil_pending > 0.0):
		_local.aim_recoil_look += relative.length()
		if _local.aim_recoil_look >= SauceParts.RECOIL_TAKEOVER_PIXELS:
			_local.aim_recoil_free = true
			_hand_over_aim_recoil(_local)
	_local.aim_yaw = wrapf(_local.aim_yaw - relative.x * radians_per_pixel, -PI, PI)
	if relative.y != 0.0:
		var limit := deg_to_rad(pitch_limit_degrees)
		var pitch := clampf(effective_aim_pitch(_local) - relative.y * radians_per_pixel, -limit, limit)
		_local.aim_pitch = clampf(pitch - aim_pitch_offset(_local), -limit, limit)


## Only the local player's own capsule is hidden in first person. Everyone
## else's stays visible in both modes -- that is the whole point of them.
func set_first_person(enabled: bool) -> void:
	if enabled != _first_person:
		_ribbons_dirty = true
		if is_instance_valid(_reflected_air):
			_reflected_air.hide()
	_first_person = enabled
	for shooter in _shooters.values():
		# The capsule remains a hidden paint/collision proxy. The authored mesh is
		# the body that changes visibility with camera mode.
		if is_instance_valid(shooter.body_mesh):
			shooter.body_mesh.visible = false
		if is_instance_valid(shooter.player_visual):
			shooter.player_visual.visible = shooter != _local or not enabled or embedded
			_set_embedded_mirror_layer(shooter)
		if is_instance_valid(shooter.weapon):
			shooter.weapon.visible = shooter == _local and enabled \
				and (_tutorial == null or _tutorial.has_bottle(shooter.peer_id))
		if not enabled and is_instance_valid(shooter.first_person_arms):
			shooter.first_person_arms.hide()
		var has_character_muzzle := is_instance_valid(shooter.character_muzzle)
		if shooter == _local:
			if embedded and is_instance_valid(shooter.air_visual):
				shooter.air_visual.layers = OfficeMirror.VIEWMODEL_MASK if enabled else 1
			shooter.muzzle = shooter.viewmodel_muzzle if enabled \
				or not has_character_muzzle else shooter.character_muzzle
		else:
			# Most imported characters have no authored bottle socket. Switching
			# away from one that does queues its visual (and socket) for deletion,
			# so retaining that reference leaves the next shot reading a freed node.
			shooter.muzzle = shooter.character_muzzle if has_character_muzzle \
				else shooter.viewmodel_muzzle
	# You look through your own lenses, not at them: the mask reaches you as the
	# screen overlay instead. Everyone else's stay visible in both modes.
	if _local != null and _local.player.visor != null:
		_local.player.visor.visible = not enabled
	# Only *your own* bottle is a viewmodel held at eye height, and in third
	# person it would sit inside your own capsule, so it is hidden rather than
	# mispositioned. Everyone else's stays visible in both modes: their bottle
	# now carries how much sauce they have left, and a team that can read each
	# other's bottles across the street can cover a reload without being told.
	_update_camera()


func _ensure_input_actions() -> void:
	for entry in [["interact", KEY_E], ["shove", KEY_V]]:
		if not InputMap.has_action(entry[0]):
			InputMap.add_action(entry[0])
			var event := InputEventKey.new()
			event.physical_keycode = entry[1]
			InputMap.action_add_event(entry[0], event)
	# Registered in code so the toggle works without editing the input map.
	if InputMap.has_action("toggle_camera_mode"):
		return
	InputMap.add_action("toggle_camera_mode")
	var toggle := InputEventKey.new()
	toggle.physical_keycode = KEY_F1
	InputMap.action_add_event("toggle_camera_mode", toggle)
	if not InputMap.has_action("switch_character"):
		InputMap.add_action("switch_character")
		var character := InputEventKey.new()
		character.physical_keycode = KEY_C
		InputMap.action_add_event("switch_character", character)
	if not InputMap.has_action("run"):
		InputMap.add_action("run")
		var run := InputEventKey.new()
		run.physical_keycode = KEY_SHIFT
		InputMap.action_add_event("run", run)
	if not InputMap.has_action("jump"):
		InputMap.add_action("jump")
		var jump := InputEventKey.new()
		jump.physical_keycode = KEY_SPACE
		InputMap.action_add_event("jump", jump)
	if not InputMap.has_action("wipe_screen"):
		InputMap.add_action("wipe_screen")
		var wipe := InputEventKey.new()
		wipe.physical_keycode = KEY_R
		InputMap.action_add_event("wipe_screen", wipe)
	if not InputMap.has_action("toggle_key_legend"):
		InputMap.add_action("toggle_key_legend")
		var legend := InputEventKey.new()
		legend.physical_keycode = KEY_F4
		InputMap.action_add_event("toggle_key_legend", legend)
	if not InputMap.has_action("toggle_enemy_sight"):
		InputMap.add_action("toggle_enemy_sight")
		var sight := InputEventKey.new()
		sight.physical_keycode = KEY_F3
		InputMap.action_add_event("toggle_enemy_sight", sight)
	if not InputMap.has_action("mute_sound"):
		InputMap.add_action("mute_sound")
		var mute := InputEventKey.new()
		mute.physical_keycode = KEY_M
		InputMap.action_add_event("mute_sound", mute)
	if not InputMap.has_action("toggle_network_panel"):
		InputMap.add_action("toggle_network_panel")
		var network := InputEventKey.new()
		network.physical_keycode = KEY_F2
		InputMap.action_add_event("toggle_network_panel", network)
	if not InputMap.has_action("switch_character"):
		InputMap.add_action("switch_character")
		var character := InputEventKey.new()
		character.physical_keycode = KEY_C
		InputMap.action_add_event("switch_character", character)


## Turns the sound off at the bus, which is the only place that catches all of
## it: the players are built at different times, some are positional and some
## are not, and one of them is restarted from inside the frame loop.
func set_muted(value: bool) -> void:
	muted = value


func _apply_mute() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	AudioServer.set_bus_mute(bus, muted)


func _capture_mouse() -> void:
	UI.set_mouse_captured(true)


func _build_world() -> void:
	_sauce_parts = SauceParts.new()
	_sauce_parts.name = "SauceParts"
	_sauce_parts.world = self
	add_child(_sauce_parts)
	_sauce_aim_feedback = SauceAimFeedback.new()
	_sauce_aim_feedback.name = "SauceAimFeedback"
	_sauce_aim_feedback.world = self
	add_child(_sauce_aim_feedback)
	# Which design the lattice carries, before anything reads it: the floor
	# plane, the walls and the router all ask `StreetMap`, and `StreetMap`
	# answers for whichever map this is.
	if map_kind == MapKind.TOMATINA:
		if is_instance_valid(_tomatina_map_nodes):
			_tomatina_map_nodes.free()
		_tomatina_map_nodes = tomatina_map_scene.instantiate() if tomatina_map_scene != null else null
		TomatinaMap.use_authored(TomatinaAuthoredMap.from_root(_tomatina_map_nodes)
			if _tomatina_map_nodes != null else null)
		if practice_range:
			TomatinaMap.use_authored(PracticeRange.map_data())
	StreetMap.layout_override = TomatinaMap.new() if map_kind == MapKind.TOMATINA else null
	if map_kind == MapKind.FESTIVAL_STREET and festival_street_map_scene != null:
		_festival_street_map = festival_street_map_scene.instantiate() as Node3D
		_festival_layout = FestivalLayout.new(_festival_street_map)
		StreetMap.layout_override = _festival_layout
	if map_kind == MapKind.TOMATINA:
		_tomato_rng.seed = TomatinaMap.SEED
	if not embedded:
		_build_environment()

	# One grid under the whole street. It has to be one: the slip test, the
	# network snapshot and the determinism hash all read `_floor` and nothing
	# else, so a street stitched out of per-segment floors would be a rewrite of
	# the sync rather than a map. The plane is sized to the map's bounding box
	# and offset onto it instead of sitting at the origin.
	var plane: Dictionary = TutorialCourseScript.floor_plane() \
		if map_kind == MapKind.TUTORIAL_RECTANGLE else StreetMap.floor_plane()
	if practice_range:
		plane = PracticeRange.floor_plane()
	elif map_kind == MapKind.TEXAS_FAIR:
		plane = {"size": TexasFair.WORLD_SIZE, "centre": TexasFair.WORLD_CENTER}
		_texas_fair = TexasFair.new()
		_texas_fair.name = "TexasFair"
		_texas_fair.paint_cell_size = grid_cell_size
		_texas_fair.paint_brush_radius = contamination_brush_radius
		_texas_fair.staged_loading = staged_loading
		_texas_fair.stream_sectors = stream_texas_fair_sectors
	_floor = FloorScript.new()
	_floor.name = "FloorContamination"
	# 연습장의 바닥은 사무실 바닥 위에 소스 자국만 얹는다.
	_floor.paint_only = practice_range or map_kind == MapKind.TEXAS_FAIR
	_floor.build_collision = map_kind != MapKind.TEXAS_FAIR
	_floor.floor_size = plane["size"]
	_floor.position = plane["centre"]
	_floor.cell_size = grid_cell_size
	_floor.brush_radius = contamination_brush_radius
	# Keep paint uploads local to the affected tiles on every map.
	_floor.tile_cells = 224
	_floor.batch_clean_tiles = true
	_floor.upload_tiles_per_frame = 1
	if map_kind == MapKind.TEXAS_FAIR:
		_floor.grid.sparse = true
		_floor.tile_cells = 200
		_floor.sparse_tile_draw_distance = 50.0
		_floor.raised_layer_width = TexasFair.WORLD_SIZE.x
		_floor.floor_size.x *= 2.0
		_floor.raised_layer_mesh = _texas_fair.raised_paint_tile
		_floor.ground_layer_mesh = _texas_fair.ground_paint_tile
	if practice_range:
		# Follow the recessed baths with the same paint UVs and collision grid.
		_floor.terrain_height = PracticeRange.paint_height
		_floor.ground_layer_mesh = PracticeRange.paint_tile
	elif map_kind == MapKind.TOMATINA:
		_floor.clean_color = Color("5c5c5c")
		_floor.clean_batch_side = 4
		var ground_regions := TomatinaMap.ground_relief_bounds()
		if not ground_regions.is_empty():
			_floor.terrain_height = TomatinaMap.ground_height
			_floor.terrain_regions = ground_regions
			_floor.terrain_mesh_spacing = TomatinaMap.ground_mesh_spacing()
		TomatinaVillageArt.configure_pavement(_floor)
	elif map_kind == MapKind.TUTORIAL_RECTANGLE:
		_floor.clean_color = TutorialCourseScript.FLOOR_COLOR
	add_child(_floor)
	if staged_loading:
		await get_tree().process_frame

	# The three sandbox slabs that used to stand here are gone: the start plaza
	# is a place to stand, and the street has walls and stalls to spray. The
	# probes that fired at them build their own slab now, where they want it,
	# which also stops a level change from moving a test's target.
	if map_kind == MapKind.TUTORIAL_RECTANGLE:
		_build_tutorial_space()
	elif map_kind == MapKind.TOMATINA:
		await _build_tomatina()
	elif map_kind == MapKind.TEXAS_FAIR:
		add_child(_texas_fair)
		if staged_loading:
			await _texas_fair.prepare_art()
			await _texas_fair.build()
		_walls.append_array(_texas_fair.paint_targets)
		_refresh_fair_stations()
		_victims = TomatinaVictims.new()
		_victims.name = "FairVictimSearches"
		_victims.world = self
		_victims.empty_chance = TomatinaVictims.TEXAS_FAIR_EMPTY_CHANCE
		_victims.texas_fair = true
		_victims.luxury_chance = LuxuryItems.CHANCE_TEXAS_FAIR
		add_child(_victims)
		_ensure_floor_items()
		if stream_texas_fair_sectors:
			_fair_guest_wall_start = _walls.size()
			_walls.resize(_fair_guest_wall_start + _texas_fair.guest_slots)
			_victims.reserve_fair_bodies(_texas_fair.guest_slots)
			_attach_fair_guests()
		var guests := [] if stream_texas_fair_sectors else _texas_fair.art.find_children("FairGuest_*", "MeshInstance3D", true, false)
		# Exported names have zero-padded IDs. Use them for the same ordering on every peer.
		guests.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
		var shapes: Dictionary[Mesh, ConcavePolygonShape3D] = {}
		for index in guests.size():
			if staged_loading and index > 0 and index % TexasFair.LOAD_BATCH_SIZE == 0:
				await get_tree().process_frame
			_victims.add_fair_guest(guests[index] as MeshInstance3D, shapes)
	else:
		_build_street()
		if stage_mode:
			_build_sauce_part_rack(Vector3(0.0, 1.12, -0.65), false)

	if is_instance_valid(external_net):
		_net = external_net
		_net.bind(self)
	else:
		_net = MayoNet.new()
		_net.name = "Net"
		add_child(_net)
		_net.bind(self)

	_net.debug_mode_changed.connect(_clear_disabled_debug_player_options)

	_local = _create_shooter(1, true)
	if staged_loading:
		_local.player.frozen = true

	_camera = Camera3D.new()
	_camera.name = "ThirdPersonCamera"
	_camera.current = not embedded
	if embedded:
		_camera.set_cull_mask_value(OfficeMirror.AVATAR_LAYER, false)
	_camera.fov = camera_fov
	_rendered_fov = camera_fov
	_camera.near = 0.05
	if map_kind == MapKind.TEXAS_FAIR:
		_camera.near = 0.12
		_camera.far = 2400.0
	add_child(_camera)

	# The landing droplet pool gets its color per instance.
	var shadow_material := StandardMaterial3D.new()
	shadow_material.albedo_color = Color(0.08, 0.07, 0.055, 0.18)
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_material.no_depth_test = false
	shadow_material.render_priority = -1

	var pool_material := StandardMaterial3D.new()
	pool_material.roughness = 0.28
	pool_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	pool_material.vertex_color_use_as_albedo = true
	_shadow_material = shadow_material
	_build_shooter_visuals(_local)
	_build_droplet_pool(pool_material)
	_build_impact_pool(pool_material)
	_build_crosshair()
	if network_ui_enabled:
		_build_network_panel()
	# Before the enemies: whether the tutorial is running decides whether the
	# street's standing roster is placed at all.
	_build_tutorial()
	await _build_enemies()
	_stage_roster_initialized = stage_mode and not _enemies.is_empty()
	_update_stage_objective()
	_build_sauce_audio()
	_prepare_tomatina_blast_effects()
	# After the street, because it bakes the street's own cells into a texture.
	# The tomato stage gets one too, in the same top-right corner.
	if map_kind == MapKind.FESTIVAL_STREET or map_kind == MapKind.TOMATINA:
		_minimap.build()
	else:
		_minimap.visible = false


## The other player is a different colour, so it is obvious which capsule on
## screen is being watched fall over -- and, now, which one is covered in mayo.
func _body_color(is_local: bool) -> Color:
	return Color("33495b") if is_local else Color("7a4b3a")


## Spawn point for the nth player to join. Fixed by join order so both peers
## place everyone the same way.
func spawn_position_for(slot: int) -> Vector3:
	# y is half the capsule's height, so it stands on the floor rather than in it.
	# One per player the session holds. Far enough apart that nobody starts
	# inside anyone else -- the capsules are 1.28 m across -- and clear of the
	# three walls, which a spawn inside leaves the player stuck.
	if map_kind == MapKind.TUTORIAL_RECTANGLE:
		# 쓰러진 사람은 지금 수업의 마당 어귀에서 다시 선다.
		return TutorialCourseScript.spawn_position(slot) if _tutorial == null \
			else _tutorial.respawn_position(slot)
	if map_kind == MapKind.TOMATINA:
		return TomatinaMap.spawn_position(slot)
	if map_kind == MapKind.TEXAS_FAIR:
		return _texas_fair.spawn_position(slot)
	const SPAWNS := [
		Vector3(0.0, 1.28, 1.55),
		Vector3(-2.2, 1.28, 4.2),
		Vector3(2.6, 1.28, 4.6),
		Vector3(0.0, 1.28, 6.4),
	]
	return SPAWNS[slot % SPAWNS.size()]


## Builds one player: capsule, aim pivot, bottle, and their own strand. Called
## for the local player at startup and for each peer as they join.
func create_avatar(peer_id: int, slot: int, is_local: bool) -> Shooter:
	if _shooters.has(peer_id):
		return _shooters[peer_id]
	var shooter := _create_shooter(peer_id, is_local, slot)
	if _shadow_material != null:
		_build_shooter_visuals(shooter)
	# Anyone but the player at this keyboard is driven by the packets they send.
	shooter.player.use_injected_input = not is_local
	# Guests predict only the body they control. Hits, knockdowns and the
	# other players' positions still come from the host.
	shooter.player.authority = _is_authority()
	shooter.player.predict_local = is_local and not shooter.player.authority \
		and (map_kind == MapKind.TOMATINA or (map_kind == MapKind.TEXAS_FAIR and _stage_input_enabled))
	shooter.player.recovery_protection = map_kind == MapKind.TOMATINA
	if is_local:
		_adopt_local(shooter)
	# Somebody arrived: the heavies get tougher, keeping how ruined they already
	# are. A body half gone stays half gone -- see `rescale_enemies`.
	rescale_enemies()
	# And they are caught up on the sequence. The stage itself travels in the
	# tutorial's own state message, sent from `net_game` as the peer joins; this
	# is the part that needs a body to exist first.
	if _tutorial != null and not is_local:
		_tutorial.peer_joined(peer_id)
	return shooter


func remove_avatar(peer_id: int) -> void:
	if not _shooters.has(peer_id) or (_local != null and peer_id == _local.peer_id):
		return
	_free_shooter(_shooters[peer_id])
	_shooters.erase(peer_id)
	_loot_attempts.erase(peer_id)
	if is_instance_valid(_tomatina_intro):
		_tomatina_intro.remove_passenger(peer_id)
	# And somebody left, which walks it back the same way.
	rescale_enemies()
	# Somebody who has gone is not waited for: a stage that needs everybody to
	# top up would otherwise never end.
	if _tutorial != null:
		_tutorial.peer_left(peer_id)


## Joining a session throws away the offline body: the server decides who is in
## the world, this peer included, and says so in the messages that follow.
func reset_for_join() -> void:
	if _fair_board != null:
		_close_fair_board()
		_texas_fair.track_sector(0)
	if is_instance_valid(_refuge_survivors):
		_refuge_survivors.dismiss()
		_refuge_survivors.claimed_rooms = 0
		_refuge_survivors.reset_reactions()
	if _refuge_shop_room >= 0:
		_close_refuge_shop()
	for peer_id in _shooters.keys():
		_free_shooter(_shooters[peer_id])
	_shooters.clear()
	_local = null
	_escape_shove_times.clear()
	_rescue_attempts.clear()
	_loot_attempts.clear()
	_local_loot_hold.clear()
	_hose_users.clear()
	if is_instance_valid(_floor_items):
		_floor_items.clear()
	if map_kind == MapKind.TOMATINA:
		if is_instance_valid(_tomatina_sectors):
			_tomatina_sectors.reset_for_join()
		_reset_tomatina_finale()
		_reset_tomatina_charge_props()
		for breakout in _street_breakouts:
			breakout.reset()
	_sauce_parts.reset()
	# A tutorial roster is appended by the host. Discard offline spawns before
	# receiving that roster, otherwise late joining duplicates enemy indices.
	if _tutorial != null or is_instance_valid(_texas_encounters):
		for enemy in _enemies:
			enemy.free()
		_enemies.clear()
		_bowled_tomatoes.clear()
		_pending_healing_deaths.clear()
		_healing_deaths.clear()
		_largest_enemy_radius = 0.0
		_tutorial_spawned.clear()
	if is_instance_valid(_texas_encounters):
		_texas_encounters.reset()
		_texas_encounters.build_standing()
		_texas_encounters.refresh_sector()
	if _tutorial != null:
		_tutorial.reset_session()
	_refresh_enemy_authority()


## Back to a session of one after the host goes away, so the game is still
## playable rather than left with an empty world.
func reset_to_offline() -> void:
	reset_for_join()
	var shooter := _create_shooter(1, true)
	_build_shooter_visuals(shooter)
	_adopt_local(shooter)
	if _tutorial != null:
		shooter.sauce = 0.0
	_refresh_enemy_authority()


## Marks which of the spawned bodies this peer is looking out of.
func claim_avatar(peer_id: int, slot := 0) -> void:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null:
		shooter = create_avatar(peer_id, slot, true)
	shooter.is_local = true
	shooter.player.use_injected_input = false
	var material := shooter.body_mesh.material_override as ShaderMaterial
	if material != null:
		material.set_shader_parameter("clean_color", _body_color(true))
	_adopt_local(shooter)


## The one place the local player changes hands. Everything bound to the body
## the player is looking out of is rebound here.
func _adopt_local(shooter: Shooter) -> void:
	_local = shooter
	_rebind_visor_overlay()
	set_first_person(_first_person)


## Tells the network what this peer is looking through, every frame. The network
## decides what to do with it: the host clamps its own and paints with it, a
## client sends it and waits to be told what it may render.
func _report_view(delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	_net.report_view(camera_fov, size.x / maxf(size.y, 1.0), delta)
	_layout_view()


## The host, marking which camera a peer's lenses are to be painted against.
func set_view_for(peer_id: int, fov_degrees: float, aspect: float) -> void:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter != null and shooter.player.visor != null:
		shooter.player.visor.set_view(fov_degrees, aspect)


## The host's answer to this peer's report. It is not a suggestion: the camera is
## set from it, and if the window is a shape the session does not allow, the part
## of it outside the allowed frustum is covered rather than rendered into. A peer
## that drew a wider view than it declared would see its own blindness in the
## wrong places while everyone else saw it in the right ones.
func apply_view(fov_degrees: float, aspect: float) -> void:
	camera_fov = fov_degrees
	_view_aspect = aspect
	if _local != null and _local.player.visor != null:
		_local.player.visor.set_view(fov_degrees, aspect)
	_view_layout = Rect2()
	_layout_view()


func set_fps_display_visible(showing: bool) -> void:
	if _minimap != null:
		_minimap.top_inset = 24.0 if showing else 0.0
		_minimap.queue_redraw()


## The largest rect of the approved aspect that fits the window, and the frustum
## that fills exactly that rect. When the window already is that shape -- 16:9,
## 16:10, 21:9, anything inside the band -- the rect is the whole window, the
## frustum is the declared one and the bars have no size.
func _layout_view() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var real := size.x / size.y
	var inner := size
	if real > _view_aspect:
		inner.x = size.y * _view_aspect
	elif real < _view_aspect:
		inner.y = size.x / _view_aspect
	var frame := Rect2((size - inner) * 0.5, inner)
	if frame.is_equal_approx(_view_layout):
		return
	_view_layout = frame
	# Widening the frustum by however much is being covered leaves what is still
	# showing equal to the declared one.
	var tan_up := tan(deg_to_rad(camera_fov) * 0.5) * maxf(1.0, _view_aspect / real)
	_rendered_fov = rad_to_deg(atan(tan_up) * 2.0)
	if _visor_overlay != null:
		_visor_overlay.set_frame(frame)
	if _damage_edges != null:
		_damage_edges.position = frame.position
		_damage_edges.size = frame.size
	if _health_hud != null:
		_health_hud.set_frame(frame)
	if _rescue_hud != null:
		_rescue_hud.set_frame(frame)
	if _minimap != null:
		_minimap.set_frame(frame)
	if _key_legend != null:
		_key_legend.set_frame(frame)
	if _tutorial_hud != null:
		_tutorial_hud.set_frame(frame)
	if _objective_card != null:
		_objective_card.position = frame.position + Vector2(20.0, 18.0)
	_layout_letterbox(size, frame)


func _layout_letterbox(size: Vector2, frame: Rect2) -> void:
	if _letterbox.is_empty():
		return
	var sides := [
		Rect2(0.0, 0.0, size.x, frame.position.y),
		Rect2(0.0, frame.end.y, size.x, size.y - frame.end.y),
		Rect2(0.0, 0.0, frame.position.x, size.y),
		Rect2(frame.end.x, 0.0, size.x - frame.end.x, size.y),
	]
	for i in _letterbox.size():
		var bar := _letterbox[i]
		var side: Rect2 = sides[i]
		bar.position = side.position
		bar.size = side.size.max(Vector2.ZERO)
		bar.visible = bar.size.x > 0.5 and bar.size.y > 0.5


## Joining or leaving a session changes who simulates the enemies, the same way
## it changes who simulates the bodies.
## Pushes the debug rings out to every enemy. One switch rather than a flag per
## body: they are a development aid, and hunting nine inspectors for it is not.
func _apply_enemy_sight_rings() -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.show_sight_rings = show_enemy_sight


func _refresh_enemy_authority() -> void:
	set_enemy_authority(_is_authority())


func _free_shooter(shooter: Shooter) -> void:
	if _is_authority():
		var hose_slot := _hose_slot_of(shooter.peer_id)
		if hose_slot >= 0:
			_close_fire_hose(hose_slot, shooter)
	var held_nozzle: Node3D = _hose_nozzles.get(shooter.peer_id)
	if is_instance_valid(held_nozzle):
		held_nozzle.queue_free()
	_hose_nozzles.erase(shooter.peer_id)
	if is_instance_valid(shooter.camera_viewmodel):
		shooter.camera_viewmodel.queue_free()
	if is_instance_valid(shooter.first_person_arms) and shooter.first_person_arms.get_parent() == _camera:
		shooter.first_person_arms.queue_free()
	var peer := shooter.peer_id
	for book in [_held_tomatoes, _held_item_views, _mirror_items]:
		if book.has(peer):
			if is_instance_valid(book[peer]):
				book[peer].queue_free()
			book.erase(peer)
	# Clients keep replicated held items in the active tomato set.
	if _healing_tomatoes.has(-peer):
		_healing_tomatoes[-peer].node.queue_free()
		_healing_tomatoes.erase(-peer)
	for book in [_item_slots, _item_selected, _item_throw_time, _tomato_charge_started, _embedded_charge, _drink_sips]:
		book.erase(peer)
	for node in [shooter.player, shooter.air_visual,
			shooter.landing_visual, shooter.shadow_visual, shooter.nozzle_visual]:
		if is_instance_valid(node):
			# Detached before freeing so the node name is free again this frame:
			# the same peer id has to be able to respawn under the same name.
			remove_child(node)
			node.queue_free()


func shooter_for(peer_id: int) -> Shooter:
	return _shooters.get(peer_id)


func shooter_ids() -> Array:
	return _shooters.keys()


func _create_shooter(peer_id: int, is_local: bool, slot := 0) -> Shooter:
	var shooter := Shooter.new()
	if map_kind == MapKind.TOMATINA:
		shooter.sauce_kind = ContaminationGrid.KIND_KETCHUP
	shooter.peer_id = peer_id
	shooter.is_local = is_local
	shooter.spawn_slot = slot
	# Seeded per peer so two players firing at once do not share a jitter
	# sequence. Peer 1 keeps the original seed, so the single-player game and
	# the checks built on it emit exactly the strand they always did.
	shooter.rng.seed = 0x4d41594f + peer_id - 1
	# Not seeded to match: see `catch_rng`. It is the host's alone.
	shooter.catch_rng.randomize()
	shooter.player = PlayerScript.new()
	if (map_kind == MapKind.TOMATINA and not practice_range) or map_kind == MapKind.TEXAS_FAIR:
		shooter.player.collision_mask |= StageBoundary.GUARD_MASK
	if map_kind == MapKind.TEXAS_FAIR:
		shooter.player.collision_mask |= LooseProp.MOTION_LAYER
	shooter.player.peer_id = peer_id
	# The name is the address the network state is applied through, so it must
	# be derived from the peer id and nothing else.
	shooter.player.name = "Player_%d" % peer_id
	shooter.player.position = spawn_position_for(slot)
	if stage_mode and not practice_range and has_stage_intro():
		shooter.sauce = 0.0
		var offset := shooter.player.position - TomatinaMap.entrance_position()
		shooter.aim_yaw = atan2(offset.x, offset.z)
		shooter.aim_pitch = TomatinaMap.ENTRANCE_LOOK_PITCH
		shooter.player.rotation.y = shooter.aim_yaw
	add_child(shooter.player)
	_build_player_body(shooter)
	_shooters[peer_id] = shooter
	return shooter


func _build_shooter_visuals(shooter: Shooter) -> void:
	var suffix := str(shooter.peer_id)
	var material := SAUCE_STREAM_MATERIALS[shooter.sauce_kind]
	shooter.air_visual = _make_stream_visual("AirRibbon" + suffix, material)
	shooter.air_visual.smooth_centres = true
	if embedded and shooter.is_local and _first_person:
		shooter.air_visual.layers = OfficeMirror.VIEWMODEL_MASK
	shooter.nozzle_visual = _make_stream_visual("NozzleRibbon" + suffix, material, 4)
	shooter.nozzle_visual.draw_caps = false
	shooter.landing_visual = _make_stream_visual("LandingRibbon" + suffix, material)
	shooter.shadow_visual = _make_stream_visual("ProjectedShadow" + suffix, _shadow_material)
	_apply_sauce_look(shooter)


func _build_crosshair() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	# Behind the lenses: the window outside the frustum the mask was painted
	# against is covered, not drawn on.
	for i in 4:
		var bar := ColorRect.new()
		bar.name = "Letterbox%d" % i
		bar.color = Color(0.0, 0.0, 0.0, 1.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = false
		layer.add_child(bar)
		_letterbox.push_back(bar)
	_visor_overlay = VisorOverlayScript.new() as VisorOverlay
	_visor_overlay.name = "VisorOverlay"
	layer.add_child(_visor_overlay)
	_rebind_visor_overlay()
	_damage_edges = preload("res://scripts/damage_edges.gd").new()
	_damage_edges.world = self
	_damage_edges.position = _view_layout.position
	_damage_edges.size = _view_layout.size
	layer.add_child(_damage_edges)
	# Over the sauce with the bars, for the same reason: a map you cannot read
	# through the mayo on your glasses is not telling you anything.
	_minimap = MinimapScript.new() as Minimap
	_minimap.world = self
	_minimap.set_frame(_view_layout)
	layer.add_child(_minimap)

	# Under the crosshair and over the sauce: a bar you cannot read through the
	# mayo on your glasses is not telling you anything.
	_health_hud = HealthHudScript.new() as HealthHud
	_health_hud.world = self
	_health_hud.set_frame(_view_layout)
	if is_instance_valid(_texas_fair):
		var facilities := preload("res://scripts/texas_refuge_labels.gd").new()
		facilities.world = self
		layer.add_child(facilities)
	layer.add_child(_health_hud)
	# Under the crosshair, in the corner the bars and the map leave free.
	_key_legend = KeyLegendScript.new()
	_key_legend.world = self
	_key_legend.visible = show_key_legend
	_key_legend.set_frame(_view_layout)
	if _tutorial_hud != null and is_instance_valid(_tutorial_hud):
		_tutorial_hud.set_frame(_view_layout)
	layer.add_child(_key_legend)
	# Above the sauce, so there is always something to aim with.
	_crosshair = CrosshairScript.new()
	_crosshair.visible = show_crosshair
	(_crosshair as Crosshair).outline_color = Color("151823")
	layer.add_child(_crosshair)
	_hud_layer = layer
	if is_instance_valid(_refuge_survivors):
		_refuge_survivors.build_dialogue(layer)
	elif is_instance_valid(_texas_fair):
		_texas_fair._refuge_interior.build_dialogue(layer)
		_texas_fair.objectives.build_dialogue(layer)
	if map_kind == MapKind.TOMATINA:
		var briefing = load("res://scripts/boss_doctor_message.gd").new()
		briefing.world = self
		layer.add_child(briefing)
	if stage_mode:
		# Over the health bar: going down is the one thing that has to be read
		# through everything else on the screen.
		_rescue_hud = RescueHudScript.new()
		_rescue_hud.world = self
		_rescue_hud.set_frame(_view_layout)
		layer.add_child(_rescue_hud)
		if map_kind == MapKind.TOMATINA and not practice_range:
			_objective_card = PanelContainer.new()
			_objective_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var objective_content := VBoxContainer.new()
			objective_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
			objective_content.custom_minimum_size.x = 318.0
			_objective_card.add_child(objective_content)
			var blank := StyleBoxEmpty.new()
			blank.content_margin_top = 30
			blank.content_margin_bottom = 8
			blank.content_margin_left = 16
			blank.content_margin_right = 16
			_objective_card.add_theme_stylebox_override("panel",blank)
			_objective_card.draw.connect(preload("res://scripts/hud_art.gd").mission.bind(_objective_card))
			_objective_card.resized.connect(_objective_card.queue_redraw)
			_stage_objective = Label.new()
			_stage_objective.name = "StageObjective"
			_stage_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_stage_objective.add_theme_font_size_override("font_size", 19)
			_stage_objective.add_theme_color_override("font_color",Color("291b24"))
			objective_content.add_child(_stage_objective)
			_refuge_status_label = UI.eyebrow("", Color("a22918"))
			_refuge_status_label.hide()
			objective_content.add_child(_refuge_status_label)
		else:
			_stage_objective = MissionHud.new()
			_objective_card = _stage_objective
		_objective_card.theme = UI.theme()
		_objective_card.position = _view_layout.position + Vector2(20.0, 18.0)
		_hud_layer.add_child(_objective_card)
		if map_kind in [MapKind.TOMATINA, MapKind.TEXAS_FAIR]:
			_build_refuge_shop_panel()


## Host / join panel, opened with F2 and closed again once a session is up.
## Hidden by default, so the offline game starts exactly as it always has.
func _build_network_panel() -> void:
	_net_panel = NetPanelScript.new()
	_net_panel.bind(_net)
	_net_panel.visible = false
	_hud_layer.add_child(_net_panel)


var _refuge_shop_room := -1
var _refuge_shop: ColorRect
var _refuge_shop_title: Label
var _refuge_shop_wallet: Label
var _shop_close: Button
var _shop_list: ScrollContainer
var _refuge_shop_buttons: Array[Button] = []
var _refuge_shop_equipped := UI.box(Color("253f3e"), UI.MINT, 8, 14.0)
var _sauce_parts: SauceParts
var _sauce_aim_feedback: SauceAimFeedback
var _sauce_part_racks: Array[Node3D] = []


func _build_refuge_shop_panel() -> void:
	_refuge_shop = ColorRect.new()
	_refuge_shop.name = "RefugeShop"
	_refuge_shop.theme = UI.theme()
	_refuge_shop.color = UI.SHADE
	_refuge_shop.hide()
	_hud_layer.add_child(_refuge_shop)
	_refuge_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_refuge_shop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 440.0
	content.add_theme_constant_override("separation", 7)
	margin.add_child(content)

	content.add_child(UI.eyebrow("장비 개조", UI.MINT))
	_refuge_shop_title = Label.new()
	_refuge_shop_title.add_theme_font_size_override("font_size", 24)
	content.add_child(_refuge_shop_title)
	_refuge_shop_wallet = UI.eyebrow("", UI.GOLD)
	content.add_child(_refuge_shop_wallet)
	_shop_list = ScrollContainer.new()
	_shop_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shop_list.follow_focus = true
	_refuge_shop.resized.connect(_fit_shop_list)
	content.add_child(_shop_list)
	var options := VBoxContainer.new()
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_list.add_child(options)
	for part in SauceParts.CATALOG.size():
		var choice := Button.new()
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choice.pressed.connect(_request_sauce_part.bind(part))
		options.add_child(choice)
		_refuge_shop_buttons.append(choice)
	var close := Button.new()
	_shop_close = close
	close.pressed.connect(_close_refuge_shop)
	content.add_child(close)


func _refuge_shop_in_reach(at: Vector3) -> int:
	if is_instance_valid(_texas_fair):
		# One permanent workbench carries the full catalog, with the same
		# unlock, purchase and equip rules as Tomatina.
		return 1 if _texas_fair.refuge_shop_in_reach(at) else -1
	if map_kind != MapKind.TOMATINA or practice_range:
		return -1
	var room := TomatinaMap.safe_room_at(StreetMap.cell_at(at))
	if room < 0 or at.y < 0.0 or at.y > 2.5:
		return -1
	var offset := at - TomatinaMap.refuge_shop_at(room)
	return room if Vector2(offset.x, offset.z).length_squared() <= 2.0 ** 2 else -1


func _try_open_refuge_shop() -> bool:
	if _refuge_shop == null or _local.player.state != MayoPlayer.State.NORMAL:
		return false
	var room := _refuge_shop_in_reach(_local.player.global_position)
	if room < 0:
		return false
	if map_kind == MapKind.TOMATINA:
		for teammate: Shooter in _shooters.values():
			if _can_rescue_teammate(_local.player, teammate.player):
				return false
	_cancel_local_tomato_charge()
	if is_instance_valid(_texas_fair):
		_texas_fair._refuge_interior.dismiss()
	_refuge_shop_room = room
	_refresh_refuge_shop()
	_refuge_shop.show()
	_local.player.frozen = true
	_local.firing = false
	_local.fire_hold = 0.0
	UI.set_mouse_captured(false)
	return true


func _close_refuge_shop() -> void:
	_refuge_shop_room = -1
	_refuge_shop.hide()
	_local.player.frozen = not _input_enabled
	_tomato_fire_block = Input.is_action_pressed("fire_mayo")
	if _input_enabled:
		_capture_mouse()


# -- 사격 연습장 (`practice_range`) ---------------------------------------------
# 사무실 안의 방 하나다. 맵과 표적·진열대·선택대의 자리는 `PracticeRange`가 정하고, 사무실
# (`OfficeLobby`)이 이 월드를 품고서 방에 들어선 사람에게 넘겨준다(`embedded`). 여기 있는
# 것은 그 넘겨받기와 표적을 다시 세우는 일, 그리고 집을 것들을 보여 주는 일뿐이다 -- 쏘는
# 것은 전부 스테이지 2의 코드 그대로다.

## 표적 자리마다 하나: {enemy, kind, at, wait}.
var _range_posts: Array[Dictionary] = []
var _embedded_active := false


## 품고 있는 공간이 지금 이 월드에 조작을 넘겨주었는가.
func is_embedded_active() -> bool:
	return _embedded_active


## 품고 있는 공간이 조작을 넘겨주거나 거둔다. 거둔 동안에는 월드 전체가 멈춰 있다: 몸과
## 벽과 표적의 충돌도 물리 공간에서 빠지므로(`PROCESS_MODE_DISABLED`), 사무실의 몸들은
## 방 안의 것에 걸리지 않는다. 바닥과 벽에 묻은 소스는 그대로 보인다.
func set_embedded_active(active: bool) -> void:
	_embedded_active = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	_input_enabled = active
	if is_instance_valid(_hud_layer):
		_hud_layer.visible = active
	if _local != null:
		_local.firing = false
		_local.fire_hold = 0.0
		_local.player.frozen = not active
		_local.player.visible = active
		_local.player.input_move = Vector2.ZERO
		_local.player.input_run = false
		_local.player.input_jump = false
		if is_instance_valid(_local.weapon):
			_local.weapon.visible = active and _first_person
	if is_instance_valid(_camera):
		_camera.current = active


## 방에 들어섰다: 발이 `feet`에 있고 `yaw`/`pitch`를 보는 몸으로 이어받는다.
func embedded_enter(feet: Vector3, yaw: float, pitch: float) -> void:
	if _local == null:
		return
	set_embedded_active(true)
	_local.player.finish_respawn(feet + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * 0.5)
	_local.aim_yaw = yaw
	_local.aim_pitch = _clamp_aim_pitch(pitch)
	_tomato_fire_block = Input.is_action_pressed("fire_mayo")
	_update_aim()
	_update_camera()


## 지금 몸이 선 곳과 보는 곳: [발 자리, yaw, pitch]. 방을 나설 때 사무실이 이어받는다.
func embedded_pose() -> Array:
	if _local == null:
		return [PracticeRange.SPAWN, 0.0, 0.0]
	return [_local.player.global_position - Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * 0.5,
		_local.aim_yaw, _local.aim_pitch]


# -- 사무실의 팀원들 --------------------------------------------------------------
# 품긴 월드는 화면마다 하나씩 따로 돈다(저마다 자기 것의 주인이다). 팀원이 보이게 하는 길은
# 그 팀원의 몸을 내 월드에 하나 세우고, 그 팀원이 보내 주는 상태 -- 선 자리, 겨눈 곳, 쏘는 중인지,
# 무엇을 들었는지 -- 대로 움직이게 하는 것이다. 줄기와 물은 내 월드가 계산하고,
# 사람의 몸과 안경에 묻는 자국은 그 일을 일으킨 쪽(쏜 사람, 던진 사람)의 결과를 공유한다
# (`_stains_players_here`, `_share_player_stains`).
# 연습 봇(`PlayerBotTeam`)이 서는 방식과 같고, 머리 대신 팀원의 패킷이 움직인다는 점만 다르다.

## 팀원의 몸에 붙이는 번호의 시작. 이 월드의 내 몸은 언제나 1번이라, 세션의 번호(방장이 1번)를
## 그대로 쓰면 겹친다.
const EMBEDDED_PEER_BASE := 100000
const EMBEDDED_STATE_SIZE := 25
## 팀원이 사무실에서 토마토를 당긴 정도(받은 것). 사무실은 화면마다 제 월드의 주인이라
## `tomato_charge_fraction`이 팀원의 몸에는 이것을 쓴다.
var _embedded_charge: Dictionary = {}


## 이 화면의 플레이어가 지금 어떤 상태인가. 사무실이 매 틱 팀원들에게 보낸다.
func embedded_state() -> PackedFloat32Array:
	if _local == null or not is_instance_valid(_local.player):
		return PackedFloat32Array()
	var body: Array = _local.player.network_state()
	var at: Vector3 = body[0]
	var velocity: Vector3 = body[2]
	return PackedFloat32Array([
		at.x, at.y, at.z, _local.aim_yaw,
		velocity.x, velocity.y, velocity.z,
		float(body[3]), body[4], body[5], body[6],
		effective_aim_pitch(_local), 1.0 if _local.firing else 0.0,
		_local.sauce, float(_local.sauce_kind), float(_local.sauce_part),
		_local.bottle_shake_input, float(_local.character_index),
		1.0 if _hose_slot_of(_local.peer_id) >= 0 else 0.0, _local.stream_recoil_yaw,
		float(_held_item_code(_local.peer_id)), tomato_charge_fraction(_local.peer_id),
		float(_item_throw_time.get(_local.peer_id, 0.0)), _local.jab.serial, _local.jab.age])


## -1은 빈손, 0은 소스통이나 호스, 1은 토마토, 그 밖에는 물건의 번호.
func _held_item_code(peer: int) -> int:
	var slot := selected_item_slot(peer)
	return -1 if _empty_handed(peer) else (int(item_slots(peer)[slot]) if slot > 0 else 0)


## 팀원 `peer`(세션 번호)가 보낸 상태. 처음 받으면 그 팀원의 몸을 세운다.
func apply_embedded_peer(peer: int, slot: int, data: PackedFloat32Array) -> void:
	if not load_complete or data.size() < EMBEDDED_STATE_SIZE:
		return
	var id := EMBEDDED_PEER_BASE + peer
	var shooter: Shooter = _shooters.get(id)
	if shooter == null:
		shooter = create_avatar(id, slot, false)
		# 그 몸은 그 팀원의 화면이 걷게 한다: 여기서는 받은 자리에 놓을 뿐이다.
		shooter.player.authority = false
		set_first_person(_first_person)
	var character := clampi(int(round(data[17])), 0, PLAYER_CHARACTERS.size() - 1)
	if shooter.character_index != character:
		set_character_variant(id, character)
	shooter.player.apply_network_state(Vector3(data[0], data[1], data[2]), data[3],
		Vector3(data[4], data[5], data[6]), clampi(int(round(data[7])), 0, MayoPlayer.State.size() - 1),
		data[8], data[9], data[10], shooter.player.max_health)
	var kind := clampi(int(round(data[14])), 0, ContaminationGrid.KIND_KETCHUP)
	if shooter.sauce_kind != kind and STATION_SAUCES.has(kind):
		apply_refill(id, STATION_SAUCES.find(kind))
	var part := clampi(int(round(data[15])), 0, SauceParts.CATALOG.size() - 1)
	if shooter.sauce_part != part:
		shooter.owned_parts |= 1 << part
		_equip_sauce_part(shooter, part)
	shooter.sauce = clampf(data[13], 0.0, 1.0)
	shooter.firing = data[12] > 0.5
	shooter.bottle_shake_input = clampf(data[16], 0.0, 1.0)
	shooter.stream_recoil_yaw = data[19]
	shooter.aim_yaw = data[3]
	# 받은 것은 반동까지 든 조준이다(스테이지의 상태 패킷과 같다).
	shooter.aim_pitch = data[11] - aim_pitch_offset(shooter)
	# 물 호스: 그 팀원이 들고 있으면 여기서도 그 팀원의 것이다.
	var holds_hose := data[18] > 0.5
	var held := _hose_slot_of(id)
	if holds_hose and held < 0 and hose_count() > 0 and not _hose_users.has(0):
		_hose_users[0] = id
		shooter.hose_path_frame = -1
		shooter.hose_path = {}
	elif not holds_hose and held >= 0:
		_close_fire_hose(held, shooter)
	_apply_embedded_held(id, shooter, int(round(data[20])), clampf(data[21], 0.0, 1.0), clampf(data[22], 0.0, 0.3))
	# Each office owns its own body. Replay each incoming swing once.
	if int(data[23]) != shooter.jab.serial:
		shooter.jab.start(int(data[23]), clampf(data[24], 0.0, Jab.DURATION))


## 팀원이 손에 든 것(2026-12-13): 토마토나 명품, 토마토를 당긴 정도, 던지는 팔. 전에는 보내지 않아서
## 팀원의 몸은 토마토를 들어도 늘 소스통을 든 채였다. 그리는 데만 쓴다: 던진 토마토는 그 팀원의 화면에서
## 날아가고, 여기서는 손에서 사라지며 팔이 던지는 시늉을 한다. 그 토마토가 사람에게 남긴 자국은 그 팀원의
## 화면이 보내 준다(`_share_player_stains`).
func _apply_embedded_held(id: int, shooter: Shooter, code: int, charge: float, throw_left: float) -> void:
	var slots := item_slots(id)
	var holds := code == 1 or LuxuryItems.is_item(code) or Drink.is_drink(code)
	if slots[1] != (code if holds else 0):
		slots[1] = code if holds else 0
	_item_selected[id] = 1 if holds or code == -1 else 0
	if code == 1 and (not _held_tomatoes.has(id) or not is_instance_valid(_held_tomatoes[id])):
		_held_tomatoes[id] = _make_healing_tomato(shooter.player.global_position)
	elif code != 1 and _held_tomatoes.has(id):
		if is_instance_valid(_held_tomatoes[id]):
			_held_tomatoes[id].queue_free()
		_held_tomatoes.erase(id)
	_embedded_charge[id] = charge if code == 1 else 0.0
	_item_throw_time[id] = throw_left


## 움직이는 물건에 얹힌 면들: [면, 따라갈 노드의 경로(품은 쪽의 방 씬 기준), 그 노드에서 면까지].
var _embedded_followers: Array = []


func embedded_followers() -> Array:
	return _embedded_followers


## 사무실 위치 갱신이 늦어져도 마지막 입력으로 계속 쏘지 않게 한다.
func idle_embedded_peer(peer: int) -> void:
	var id := EMBEDDED_PEER_BASE + peer
	var shooter: Shooter = _shooters.get(id)
	if shooter == null:
		return
	shooter.firing = false
	shooter.bottle_shake_input = 0.0
	shooter.player.velocity = Vector3.ZERO
	var hose := _hose_slot_of(id)
	if hose >= 0:
		_close_fire_hose(hose, shooter)


## 팀원 `peer`가 사무실을 떠났다.
func remove_embedded_peer(peer: int) -> void:
	remove_avatar(EMBEDDED_PEER_BASE + peer)


func has_embedded_peer(peer: int) -> bool:
	return _shooters.has(EMBEDDED_PEER_BASE + peer)


## 진열대의 병과 선택대의 파츠 가운데 손이 닿는 것들. `TomatinaPlaySupport`가 E 안내로
## 올린다: [kind, id, 자리, 글자].
func range_picks(shooter: Shooter) -> Array:
	var out: Array = []
	if not practice_range:
		return out
	var at := shooter.player.global_position
	for sauce in PracticeRange.SAUCE_SPOTS.size():
		var spot: Vector3 = PracticeRange.SAUCE_SPOTS[sauce]
		if Vector2(spot.x - at.x, spot.z - at.z).length() > PracticeRange.PICK_REACH:
			continue
		var held := shooter.sauce_kind == STATION_SAUCES[sauce]
		out.append(["range_sauce", sauce, spot,
			L10n.t("%s 다시 채우기") % L10n.t(SAUCE_NAMES[sauce]) if held else L10n.t("%s 받기") % L10n.t(SAUCE_NAMES[sauce])])
	out.append_array(sauce_part_picks(shooter))
	# 토마토 상자: 지닌물건에 빈 칸이 있는 동안 얼마든지 집는다.
	var crate := PracticeRange.TOMATO_SPOT
	if Vector2(crate.x - at.x, crate.z - at.z).length() <= PracticeRange.PICK_REACH \
			and item_slots(shooter.peer_id).find(0, 1) >= 0:
		out.append(["range_tomato", 0, crate, L10n.t("토마토 집기")])
	return out


## Part selection uses the same physical display in the range and on the street.
func sauce_part_picks(shooter: Shooter) -> Array:
	var out: Array = []
	if not has_sauce_bottle(shooter.peer_id) or shooter.player.state != MayoPlayer.State.NORMAL:
		return out
	var player_at := shooter.player.global_position
	for rack in _sauce_part_racks:
		for part in rack.get_child_count():
			if part == shooter.sauce_part:
				continue
			var spot: Vector3 = rack.get_child(part).global_position
			if Vector2(spot.x - player_at.x, spot.z - player_at.z).length_squared() <= PracticeRange.PICK_REACH ** 2 \
					and absf(spot.y - player_at.y) < 1.5:
				out.append(["range_part", part, spot, L10n.t("%s 끼우기") % L10n.t(SauceParts.CATALOG[part][0])])
	return out


func _local_sauce_part_pick() -> Array:
	if _local == null:
		return []
	var eye := player_eye_position(_local)
	var forward := -_aim_basis(_local).z
	var best := []
	var best_score := INF
	for pick in sauce_part_picks(_local):
		var offset: Vector3 = pick[2] - eye
		var score := offset.length() * 0.15 + 1.0 - forward.dot(offset.normalized())
		if score < best_score:
			best_score = score
			best = pick
	return best


func local_sauce_part_hint() -> String:
	if not _input_enabled or _refuge_shop_room >= 0 or _wants_station_refill():
		return ""
	var pick := _local_sauce_part_pick()
	if pick.is_empty():
		return ""
	return "[%s] %s" % [preload("res://scripts/game_options.gd").key_label("interact", "E"), pick[3]]


## 병을 `sauce`(`STATION_SAUCES`의 번호)로 가득 채운다. 이미 든 소스를 고르면 다시 채우기다.
func request_range_sauce(sauce: int) -> void:
	if not practice_range or _local == null or not can_select_refill_sauce(sauce):
		return
	if _is_authority():
		refill_for(_local.peer_id, sauce)
	else:
		_net.request_refill(sauce)


## `part`를 병에 낀다.
func request_range_part(part: int) -> void:
	if _local == null:
		return
	if _is_authority():
		buy_or_equip_sauce_part(_local.peer_id, part)
	else:
		_net.request_sauce_part(part)


## 표적은 누구도 보지 않고, 걷지 않고, 때리지 않는다.
func _range_denied(_enemy: MayoEnemy, _target: MayoPlayer) -> bool:
	return false


func _make_range_dummy(enemy: MayoEnemy) -> void:
	enemy.move_speed = 0.0
	enemy.sight_range = 0.0
	enemy.give_up_range = 0.0
	enemy.horde_alert = false
	enemy.attack_permission = _range_denied
	enemy.contact_permission = _range_denied
	# 쏘는 쪽(-x)을 보고 선다.
	enemy.facing_yaw = PI * 0.5
	# 표적은 허수아비다: 쓰러지지 않고 밀리지도 않는다.
	enemy.become_scarecrow()


## 처음 서 있는 표적들을 자리에 묶는다. 표적은 `PracticeRange.targets()` 순서대로 만들어졌다.
func _begin_range() -> void:
	_range_posts.clear()
	var targets := PracticeRange.targets()
	for index in mini(targets.size(), _enemies.size()):
		var entry: Array = targets[index]
		_make_range_dummy(_enemies[index])
		_range_posts.append({"enemy": _enemies[index], "kind": int(TOMATINA_KINDS[entry[0]]),
			"at": entry[1], "wait": 0.0, "seen": _enemies[index].health})
	_update_stage_objective()


## 쓰러진 표적을 같은 자리에 다시 세운다. 몸은 끝에 덧붙는다 -- 적 목록은 덧붙이기만 하고,
## 새 몸은 스테이지의 증원과 같은 길(`tutorial_spawn_enemy`)로 들어온다.
func _advance_range(delta: float) -> void:
	for post in _range_posts:
		var enemy: MayoEnemy = post["enemy"]
		if is_instance_valid(enemy) and enemy.is_alive():
			# 허수아비의 체력: 맞는 동안에는 깎인 채로 보이고, 한동안 맞지 않으면 다시 가득 찬다.
			if enemy.health < float(post.get("seen", enemy.health)) or enemy.health >= enemy.max_health:
				post["wait"] = 0.0
			else:
				post["wait"] = float(post["wait"]) + delta
				if float(post["wait"]) >= PracticeRange.RESPAWN_SECONDS:
					post["wait"] = 0.0
					enemy.health = enemy.max_health
			post["seen"] = enemy.health
			continue
		post["wait"] = float(post["wait"]) + delta
		if float(post["wait"]) < PracticeRange.RESPAWN_SECONDS:
			continue
		post["wait"] = 0.0
		var index := tutorial_spawn_enemy(int(post["kind"]), post["at"])
		if index >= 0:
			post["enemy"] = _enemies[index]
			post["seen"] = _enemies[index].health
			_make_range_dummy(_enemies[index])


## 방 안에 세우는 것: 거리 표지(양쪽 벽), 선택대 위의 파츠 모형과 이름표, 진열대의 이름표.
## 진열대와 선택대의 가구 자체는 사무실 씬에 있다.
func _build_range_props() -> void:
	var room := PracticeRange.ROOM
	for metres: int in PracticeRange.DISTANCE_MARKS:
		var at := PracticeRange.line_at(float(metres))
		for side in 2:
			var mark := Label3D.new()
			mark.text = "%d m" % metres
			mark.font_size = 72
			mark.pixel_size = 0.008
			mark.modulate = Color("ffe9a8")
			mark.outline_size = 16
			# 벽에 붙여 방 안쪽을 보게 한다.
			var z := room.position.y + PracticeRange.LINER + 0.02 if side == 0 \
				else room.end.y - PracticeRange.LINER - 0.02
			mark.position = Vector3(at.x, 3.2, z)
			mark.rotation.y = 0.0 if side == 0 else PI
			add_child(mark)
	for sauce in PracticeRange.SAUCE_SPOTS.size():
		var tag := Label3D.new()
		tag.text = SAUCE_NAMES[sauce]
		tag.font_size = 44
		tag.pixel_size = 0.006
		tag.outline_size = 12
		tag.position = PracticeRange.SAUCE_SPOTS[sauce] + Vector3(0.0, 0.62, -0.3)
		add_child(tag)
	# 토마토 상자: 나무 상자 위에 토마토 한 무더기.
	var crate := MeshInstance3D.new()
	crate.name = "RangeTomatoCrate"
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = PracticeRange.TOMATO_CRATE_SIZE
	crate.mesh = crate_mesh
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("8a5a34")
	wood.roughness = 0.9
	crate.material_override = wood
	crate.position = PracticeRange.TOMATO_CRATE + Vector3.UP * PracticeRange.TOMATO_CRATE_SIZE.y * 0.5
	add_child(crate)
	for heap: Vector3 in [Vector3(-0.2, 0.0, 0.0), Vector3(0.2, 0.0, 0.05), Vector3(0.0, 0.18, -0.02)]:
		var tomato := _make_healing_tomato(PracticeRange.TOMATO_CRATE
			+ Vector3.UP * (PracticeRange.TOMATO_CRATE_SIZE.y + 0.12) + heap)
		tomato.scale = Vector3.ONE * 0.6
	var crate_tag := Label3D.new()
	crate_tag.text = "토마토"
	crate_tag.font_size = 44
	crate_tag.pixel_size = 0.006
	crate_tag.outline_size = 12
	crate_tag.position = PracticeRange.TOMATO_SPOT + Vector3(0.0, 0.55, -0.2)
	add_child(crate_tag)
	_build_sauce_part_rack(PracticeRange.PART_FIRST + Vector3.RIGHT
		* PracticeRange.PART_SPACING * (SauceParts.CATALOG.size() - 1) * 0.5, true)


func _build_sauce_part_rack(at: Vector3, faces_back_wall: bool,
		spacing := PracticeRange.PART_SPACING) -> void:
	var rack := Node3D.new()
	rack.name = "SaucePartRack%d" % _sauce_part_racks.size()
	rack.position = at
	_sauce_part_racks.append(rack)
	add_child(rack)
	for part in SauceParts.CATALOG.size():
		var stand := Node3D.new()
		stand.name = "RangePart%d" % part
		stand.position.x = (float(part) - float(SauceParts.CATALOG.size() - 1) * 0.5) * spacing
		stand.rotation.y = PI if faces_back_wall else 0.0
		rack.add_child(stand)
		var tip := SauceParts.build_tip(part, stand, Vector3.ZERO)
		if tip != null:
			tip.scale = Vector3.ONE * 2.2
		var tag := Label3D.new()
		tag.text = str(SauceParts.CATALOG[part][0])
		tag.font_size = 40
		tag.pixel_size = 0.005
		tag.outline_size = 12
		tag.position = Vector3(0.0, 0.55, -0.3)
		stand.add_child(tag)


## 피난처 상점이 팔 수 있는 파츠(비트마다 하나). 사무실 작업대에서 해금한 것으로, 세션이
## 스테이지를 띄울 때 넣는다. -1은 전부(사무실 없이 띄운 월드).
var unlocked_parts := -1
## 사무실 진열장의 빈칸 수. 스테이지에서 HUD에 보여 준다(`AppRoot`가 넣는다). -1이면 모름.
var case_free_slots := -1


func _fit_shop_list() -> void:
	var bounds := get_viewport().get_visible_rect().size
	_shop_list.custom_minimum_size = Vector2(minf(760.0, bounds.x - 120.0), clampf(bounds.y - 284.0, 130.0, 565.0))


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready():
		return
	if is_instance_valid(_texas_fair):
		_update_stage_objective()
	if _refuge_shop_room >= 0:
		_refresh_refuge_shop()


func _refresh_refuge_shop() -> void:
	if _refuge_shop_room < 0 or _local == null:
		return
	_refuge_shop_title.text = "중앙 대피소 작업대" if is_instance_valid(_texas_fair) \
		else L10n.t("%s 상점") % L10n.t(TomatinaMap.safe_room_names()[_refuge_shop_room])
	_shop_close.text = L10n.t("닫기  [%s / Esc]") % preload("res://scripts/game_options.gd").key_label("interact", "E")
	_fit_shop_list()
	_refuge_shop_wallet.text = L10n.t("보유 현금  %s   ·   현재 장착  %s") % [LuxuryItems.money_text(_local.coins), L10n.t(SauceParts.CATALOG[_local.sauce_part][0])]
	for part in SauceParts.CATALOG.size():
		var entry: Array = SauceParts.CATALOG[part]
		var choice := _refuge_shop_buttons[part]
		var owned := (_local.owned_parts & (1 << part)) != 0
		var equipped := _local.sauce_part == part
		var locked := not owned and not SauceParts.is_unlocked(unlocked_parts, part)
		choice.visible = owned or _refuge_shop_room >= int(entry[2])
		choice.disabled = equipped or locked or (not owned and _local.coins < int(entry[3]))
		if equipped:
			choice.add_theme_stylebox_override("disabled", _refuge_shop_equipped)
			choice.add_theme_color_override("font_disabled_color", UI.MINT)
		else:
			choice.remove_theme_stylebox_override("disabled")
			choice.remove_theme_color_override("font_disabled_color")
		var action := L10n.t("장착 중") if equipped else (L10n.t("장착") if owned else LuxuryItems.money_text(int(entry[3])))
		if locked:
			action = L10n.t("잠김 · 사무실 작업대에서 해금")
		var compare := ""
		if SauceParts.PROJECTILES.has(part):
			var stats: Dictionary = SauceParts.PROJECTILES[part]
			compare = L10n.t("  ·  1발 %d%% 소모  ·  재사용 %.2f초") % [roundi(stats.cost * 100), stats.cooldown]
		choice.text = "%s  ·  %s%s\n%s" % [L10n.t(entry[0]), action, compare, L10n.t(entry[1])]


func _request_sauce_part(part: int) -> void:
	if _refuge_shop_room < 0:
		return
	if _is_authority():
		buy_or_equip_sauce_part(_local.peer_id, part)
	else:
		_net.request_sauce_part(part)


func buy_or_equip_sauce_part(peer: int, part: int) -> bool:
	if _sauce_parts == null or not _is_authority() or part < 0 or part >= SauceParts.CATALOG.size():
		return false
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null or shooter.player.state != MayoPlayer.State.NORMAL:
		return false
	if not _sauce_part_racks.is_empty():
		if not practice_range and not sauce_part_picks(shooter).any(func(pick): return int(pick[1]) == part):
			return false
		# 선택대에서는 비용 없이 파츠를 장착한다.
		shooter.owned_parts |= 1 << part
		_equip_sauce_part(shooter, part)
		return true
	var room := _refuge_shop_in_reach(shooter.player.global_position)
	if room < 0:
		return false
	if is_instance_valid(_texas_fair) and not _fair_unobstructed(shooter, _texas_fair.shop_point(shooter.player.global_position)):
		return false
	var entry: Array = SauceParts.CATALOG[part]
	var bit := 1 << part
	if (shooter.owned_parts & bit) == 0:
		if room < int(entry[2]) or shooter.coins < int(entry[3]) \
				or not SauceParts.is_unlocked(unlocked_parts, part):
			return false
		# The purse is the team's: one spends, every balance drops.
		var left := shooter.coins - int(entry[3])
		for teammate: Shooter in _shooters.values():
			teammate.coins = left
		shooter.owned_parts |= bit
	_equip_sauce_part(shooter, part)
	return true


## `part`를 병에 낀다. 값을 치르는 일은 부른 쪽이 이미 끝냈다.
func _equip_sauce_part(shooter: Shooter, part: int) -> void:
	if shooter.sauce_part != part:
		if shooter.was_firing:
			_end_spray_feel(shooter)
		shooter.sauce_part = part
		if shooter == _local and not muted:
			_part_equip_audio.play()
		shooter.part_shots_left = 0
		shooter.part_press_left = 0.0
		shooter.part_cooldown = 0.0
		shooter.part_trigger_down = shooter.firing
		shooter.fire_hold = 0.0
		shooter.emit_distance = 0.0
		shooter.was_firing = false
	if _is_authority():
		_sauce_parts.dirty = true
	_refresh_refuge_shop()


## 디버그 모드(`SauceDebug`): 코인도 피난처도 없이 `part`를 바로 낀다. 방장만 부른다.
func debug_equip_part(peer: int, part: int) -> bool:
	if _sauce_parts == null or not _is_authority() or part < 0 or part >= SauceParts.CATALOG.size():
		return false
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null:
		return false
	shooter.owned_parts |= 1 << part
	_equip_sauce_part(shooter, part)
	return true


func debug_refuge_names() -> Array:
	return TomatinaMap.safe_room_names() if map_kind == MapKind.TOMATINA and stage_mode and not practice_range else []


func debug_skip_to_refuge(peer: int, room: int) -> bool:
	if not _is_authority() or not is_instance_valid(_net) or not _net.debug_active() \
			or not _stage_input_enabled or is_cinematic_active() \
			or room < 0 or room >= debug_refuge_names().size():
		return false
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null or shooter.player.state == MayoPlayer.State.DEAD:
		return false
	if is_instance_valid(_tomatina_sectors) and not _tomatina_sectors.room_accessible(room):
		return _tomatina_sectors.debug_jump(room)
	var hose_slot := _hose_slot_of(peer)
	if hose_slot >= 0:
		_close_fire_hose(hose_slot, shooter)
	_tomato_charge_started.erase(peer)
	_loot_attempts.erase(peer)
	_rescue_attempts.erase(peer)
	shooter.player.teleport_to(_tomatina_refuge_spawn(room, shooter.spawn_slot))
	if shooter == _local:
		_update_camera()
	return true


func debug_texas_mission_names() -> Array:
	if not is_instance_valid(_texas_fair):
		return []
	return FairSectors.NAMES.slice(1, TexasFair.MISSION_COUNT + 1)


func can_debug_texas_missions() -> bool:
	return is_instance_valid(_texas_fair) and _stage_input_enabled and not _stage_clear_emitted \
		and _fair_pending_sector < 0 and not is_cinematic_active()


func debug_set_texas_mission(peer: int, mission: int, complete: bool) -> bool:
	if not _is_authority() or not is_instance_valid(_net) or not _net.debug_active() \
			or not _shooters.has(peer) or not can_debug_texas_missions() \
			or mission < 0 or mission >= TexasFair.MISSION_COUNT:
		return false
	# Repeated requests from different peers must never flip a report twice.
	if ((_texas_fair.missions & (1 << mission)) != 0) == complete:
		return true
	if stream_texas_fair_sectors and _texas_fair.active_sector == 4 and not complete:
		# Keep the stadium accessible if anyone fails to load the shelter.
		_fair_debug_reset_on_return = mission
		_begin_fair_sector(0)
		return true
	_commit_fair_state(_texas_fair.debug_mission_state(mission, complete))
	if stream_texas_fair_sectors and _texas_fair.missions == TexasFair.ALL_MISSIONS:
		_begin_fair_sector(4)
	elif not complete:
		_prune_fair_door_votes()
	return true


func debug_player_options(peer: int) -> int:
	var shooter: Shooter = _shooters.get(peer)
	return shooter.debug_player_options if shooter != null else 0


func apply_debug_player_options(peer: int, options: int) -> bool:
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null or (options != 0 and not _net.debug_active()):
		return false
	var had_infinite := shooter.debug_infinite_sauce
	shooter.debug_player_options = options
	shooter.player.debug_invincible = (options & (1 << SauceDebug.PlayerOption.INVINCIBLE)) != 0
	shooter.player.debug_speed_multiplier = 2.0 if (options & (1 << SauceDebug.PlayerOption.DOUBLE_SPEED)) != 0 else 1.0
	if _is_authority() and not had_infinite and shooter.debug_infinite_sauce and has_sauce_bottle(peer):
		shooter.sauce = 1.0
	return true


func _clear_disabled_debug_player_options() -> void:
	if _net.debug_active():
		return
	for peer in _shooters:
		if debug_player_options(peer) != 0:
			apply_debug_player_options(peer, 0)


func sauce_shop_state() -> PackedInt32Array:
	var data := PackedInt32Array()
	for shooter: Shooter in _shooters.values():
		data.append_array(PackedInt32Array([shooter.peer_id, shooter.coins,
			shooter.owned_parts, shooter.sauce_part]))
	return data


func apply_sauce_shop_state(data: PackedInt32Array, coins: PackedFloat32Array) -> void:
	if _sauce_parts == null or _is_authority() or data.size() % 4 != 0 or coins.size() % 4 != 0:
		return
	for index in range(0, data.size(), 4):
		var shooter: Shooter = _shooters.get(data[index])
		if shooter == null:
			continue
		shooter.coins = data[index + 1]
		shooter.owned_parts = data[index + 2]
		_equip_sauce_part(shooter, data[index + 3])
	_sauce_parts.apply_coin_state(coins)
	_refresh_refuge_shop()


## The overlay draws whichever lenses the local player is currently wearing.
## Joining a session replaces their body, and with it the visor and the texture
## the overlay samples, so this has to be redone every time the local player
## changes -- otherwise the screen keeps showing the mask of a body that no
## longer exists, which is to say nothing at all.
func _rebind_visor_overlay() -> void:
	if _visor_overlay == null or _local == null or _local.player.visor == null:
		return
	_visor_overlay.bind(_local.player.visor)


func set_network_panel_open(open: bool) -> void:
	if not is_instance_valid(_net_panel):
		return
	_net_panel.visible = open
	_input_enabled = not open and _stage_input_enabled and _menu_input_enabled \
		and not tomatina_supply_intro_active()
	if open:
		_cancel_local_tomato_charge()
	UI.set_mouse_captured(_input_enabled)


func set_menu_input_enabled(enabled: bool) -> void:
	_menu_input_enabled = enabled
	_input_enabled = enabled and _stage_input_enabled and not tomatina_supply_intro_active()
	if not _input_enabled and not _local_loot_hold.is_empty():
		_end_local_loot_hold("loot_cancel")
	if _local != null:
		_local.player.frozen = not _input_enabled
		if not _input_enabled:
			_cancel_local_tomato_charge()
			_local.firing = false
			_local.fire_hold = 0.0
			_local.player.input_move = Vector2.ZERO
			_local.player.input_run = false
			_local.player.input_jump = false
			_local.bottle_shake_input = 0.0
	UI.set_mouse_captured(_input_enabled)


func set_gameplay_input_enabled(enabled: bool) -> void:
	if not enabled and is_instance_valid(_texas_fair) and is_instance_valid(_texas_fair._refuge_interior):
		_texas_fair._refuge_interior.dismiss()
	if not enabled and _refuge_shop_room >= 0:
		_close_refuge_shop()
	if not enabled:
		if not _local_loot_hold.is_empty():
			_end_local_loot_hold("loot_cancel")
		_loot_attempts.clear()
		_tomato_charge_started.clear()
	_stage_input_enabled = enabled
	if not enabled:
		_close_fair_board()
	_input_enabled = enabled and _menu_input_enabled and not tomatina_supply_intro_active()
	set_physics_process(enabled)
	if _local != null:
		if map_kind == MapKind.TEXAS_FAIR and not _local.player.authority:
			# The world stops submitting input behind a district loading screen.
			# Don't replay unsubmitted movement when the guest regains control.
			_local.player.predict_local = enabled
			if not enabled:
				_local.player.discard_prediction()
		_local.player.frozen = not _input_enabled
		if not _input_enabled:
			_local.firing = false
	UI.set_mouse_captured(_input_enabled)


func gameplay_input_enabled() -> bool:
	return _input_enabled


func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	var environment: Environment = FESTIVAL_ENVIRONMENT
	if map_kind != MapKind.FESTIVAL_STREET:
		environment = Environment.new()
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = Color("18212a")
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color("b5c5d4")
		environment.ambient_light_energy = 0.72
		environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if map_kind == MapKind.TOMATINA or map_kind == MapKind.TEXAS_FAIR:
		environment = TOMATINA_ENVIRONMENT
	elif map_kind == MapKind.TUTORIAL_RECTANGLE:
		environment = TUTORIAL_ENVIRONMENT
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "KeyLight"
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_color = Color("fff1d1")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	if map_kind == MapKind.FESTIVAL_STREET:
		sun.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
		sun.light_color = Color("fff5e0")
		sun.light_energy = 0.95
	elif map_kind == MapKind.TOMATINA or map_kind == MapKind.TEXAS_FAIR:
		sun.light_color = Color("fff5e6")
		sun.light_energy = 0.98
		sun.directional_shadow_max_distance = 75.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	elif map_kind == MapKind.TUTORIAL_RECTANGLE:
		sun.rotation_degrees = Vector3(-46.0, 34.0, 0.0)
		sun.light_color = Color("ffe6c0")
		sun.light_energy = 0.98
	if map_kind == MapKind.TEXAS_FAIR:
		sun.shadow_enabled = false
		sun.directional_shadow_max_distance = 48.0
	add_child(sun)


func _build_player_body(shooter: Shooter) -> void:
	var collision := CollisionShape3D.new()
	var capsule_shape := CapsuleShape3D.new()
	# Everything measured against the body scales with these: the eye height and
	# the spawn height below it, the lens quad, the self-hit distance, and the
	# shoulder camera's framing. The contamination grid takes them directly.
	capsule_shape.radius = MayoPlayer.CAPSULE_RADIUS
	capsule_shape.height = MayoPlayer.CAPSULE_HEIGHT
	collision.shape = capsule_shape
	shooter.player.add_child(collision)
	shooter.player_collision = collision
	shooter.player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	shooter.player.get_global_transform_interpolated()
	shooter.player.reset_physics_interpolation()

	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "CapsuleBody"
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = MayoPlayer.CAPSULE_RADIUS
	capsule_mesh.height = MayoPlayer.CAPSULE_HEIGHT
	body_mesh.mesh = capsule_mesh
	shooter.player.add_child(body_mesh)
	shooter.body_mesh = body_mesh

	# The capsule carries a contamination grid of its own, wrapped around it,
	# and the shader that draws it is also what colours the body -- so the
	# player's colour is the grid's clean colour.
	var contamination := BodyContaminationScript.new() as BodyContamination
	contamination.name = "BodyContamination"
	contamination.cell_size = body_cell_size
	contamination.office_avatar = embedded and practice_range
	contamination.brush_radius = contamination_brush_radius
	shooter.player.add_child(contamination)
	shooter.player.contamination = contamination
	contamination.configure(shooter.player, body_mesh, capsule_shape.radius,
		capsule_shape.height, _body_color(shooter.is_local))
	# Collision and paint projection remain on the stable capsule. The imported
	# character is presentation only, so animation cannot move gameplay geometry.
	body_mesh.visible = false
	_build_player_visual(shooter)
	if shooter.player_visual != null:
		contamination.add_visual_overlay(shooter.player_visual)

	# The pivot carries the pitch so the nozzle and muzzle follow vertical aim.
	# The player body itself only yaws.
	var aim_pivot := Node3D.new()
	aim_pivot.name = "AimPivot"
	aim_pivot.position = Vector3.UP * player_eye_offset(shooter)
	shooter.player.add_child(aim_pivot)
	shooter.aim_pivot = aim_pivot
	aim_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	# The glasses hang off the aim pivot, which already carries the aim pitch,
	# so they move with the camera rather than with the body.
	var visor := VisorScript.new() as VisorContamination
	visor.name = "Visor"
	# The lenses use the same metre-sized cells and brush as the body.
	visor.configure(body_cell_size, contamination_brush_radius)
	aim_pivot.add_child(visor)
	shooter.player.visor = visor
	visor.set_face_mesh_visible(shooter.face_anchor == null)

	_build_weapon(shooter)


## Imports the selected character as an animated presentation layer over the
## stable gameplay capsule. The GLBs face +Z after Blender's axis conversion;
## the half-turn aligns their authored front with the game's -Z forward.
func _build_player_visual(shooter: Shooter) -> void:
	var index := clampi(shooter.character_index, 0, PLAYER_CHARACTERS.size() - 1)
	var character_name: String = PLAYER_CHARACTER_NAMES[index]
	var visual := PLAYER_CHARACTERS[index].instantiate() as Node3D
	if visual == null:
		push_error("%s GLB did not instantiate as Node3D" % character_name)
		return
	visual.name = "%sVisual" % character_name
	visual.scale = Vector3.ONE * (MayoPlayer.CAPSULE_HEIGHT \
		/ float(PLAYER_CHARACTER_SOURCE_HEIGHTS[index]) \
		* float(PLAYER_CHARACTER_SIZE_MULTIPLIERS[index]))
	visual.position = Vector3(0.0, -MayoPlayer.CAPSULE_HEIGHT * 0.5, 0.0)
	visual.rotation.y = PI
	shooter.player.add_child(visual)
	shooter.player_visual = visual
	shooter.spray = visual.spray
	if is_instance_valid(shooter.weapon_sway):
		shooter.spray.fit_tube(shooter.weapon_sway.get_node("ProductionSauceTube"))
	visual.visible = not shooter.is_local or not _first_person or embedded

	var players := visual.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("%s has no AnimationPlayer" % character_name)
	else:
		shooter.player_animation = players[0] as AnimationPlayer
		shooter.walk_animation = &"Walk"
		shooter.run_animation = &"Run"
		shooter.death_animation = &"Death"

	var skeletons := visual.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		var skeleton := skeletons[0] as Skeleton3D
		var motion = load("res://scripts/player_procedural_motion.gd").new()
		motion.name = "ProceduralPlayerMotion"
		skeleton.add_child(motion)
		motion.configure(shooter, self)
		shooter.procedural_motion = motion
		_fit_glasses_to_face(shooter, visual, skeleton, index)
		if skeleton.find_bone("SauceTubeMuzzle") >= 0:
			var attachment := BoneAttachment3D.new()
			attachment.name = "SauceTubeMuzzle"
			attachment.bone_name = "SauceTubeMuzzle"
			skeleton.add_child(attachment)
			shooter.character_muzzle = attachment
		if skeleton.find_bone(SAUCE_TUBE_SOCKET) >= 0:
			var grip := BoneAttachment3D.new()
			grip.name = "BottleGrip"
			grip.bone_name = SAUCE_TUBE_SOCKET
			skeleton.add_child(grip)
			shooter.character_bottle_origin = grip
			var tube := SAUCE_TUBE_SCENE.instantiate() as Node3D
			tube.name = "EquippedTube"
			tube.scale = Vector3.ONE * (1.05 / 1.2)
			tube.rotation.x = PI * .5
			grip.add_child(tube)
			shooter.spray.fit_tube(tube)
			grip.hide()
			shooter.character_muzzle.hide()
	Cosmetics.dress(visual, outfit_for(index))
	if shooter.character_muzzle == null:
		push_error("%s is missing its SauceTubeMuzzle socket" % character_name)

	var gauge_node := visual.find_child("*SauceFill*", true, false)
	if gauge_node is MeshInstance3D:
		shooter.character_gauge = gauge_node as MeshInstance3D
		shooter.character_gauge_scale = shooter.character_gauge.scale
		var source_material := (gauge_node as MeshInstance3D).get_active_material(0)
		if source_material is StandardMaterial3D:
			shooter.character_gauge_material = source_material.duplicate() as StandardMaterial3D
			shooter.character_gauge.material_override = shooter.character_gauge_material
	_set_embedded_mirror_layer(shooter)
	_paint_viewmodel_bottle(shooter)


## 캐릭터 `index`의 꾸미기.
func outfit_for(index: int) -> Dictionary:
	var outfit = outfits.get(index, {})
	return outfit if outfit is Dictionary else {}


## 꾸미기가 바뀌었다(사무실 연습장): 모든 캐릭터와 1인칭 소스통을 다시 입힌다.
func refresh_outfits() -> void:
	for shooter: Shooter in _shooters.values():
		if is_instance_valid(shooter.player_visual):
			Cosmetics.dress(shooter.player_visual, outfit_for(shooter.character_index))
		_paint_viewmodel_bottle(shooter)


## 1인칭 소스통. 화면 가까이에서 너무 밝아 보이지 않게 어둡게 칠하고, 꾸미기 색이 있으면 그 색으로.
func _paint_viewmodel_bottle(shooter: Shooter) -> void:
	if shooter.weapon_sway == null or not is_instance_valid(shooter.weapon_sway):
		return
	var shell := shooter.weapon_sway.find_child("*SauceTube_Bottle*", true, false) as MeshInstance3D
	if shell != null:
		Cosmetics.paint_bottle(shell, str(outfit_for(shooter.character_index).get(Cosmetics.SLOT_BOTTLE, "")), 0.42)


func _set_embedded_mirror_layer(shooter: Shooter, visual: Node3D = null) -> void:
	if not embedded or not shooter.is_local:
		return
	if visual == null:
		visual = shooter.player_visual
	for mesh: GeometryInstance3D in visual.find_children("*", "GeometryInstance3D", true, false):
		mesh.layers = OfficeMirror.AVATAR_MASK if _first_person else 1
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


const SAUCE_TUBE_SOCKET := "SauceTubeSocket"
const VISOR_HIT_LAYER := 1 << 15
## character index -> [frame in head-bone space, width], measured once.
var _face_cache := {}


## Hangs the glasses on the character's own face.
##
## They used to float at a fixed spot in front of the aim pivot, sized for the
## capsule, and so sat wherever each model's face happened not to be. Now they
## are placed from the model: the part of the mesh skinned to the head says how
## wide the head is and how far forward the face comes at eye level, and the
## glasses ride the head bone from there -- nodding and turning with it.
func _fit_glasses_to_face(shooter: Shooter, visual: Node3D, skeleton: Skeleton3D, index: int) -> void:
	var head := skeleton.find_bone("mixamorig_Head")
	if head < 0:
		return
	if not _face_cache.has(index):
		_face_cache[index] = _measure_face(visual, skeleton, head, index)
	var measured: Array = _face_cache[index]
	if measured.is_empty():
		return
	var anchor := BoneAttachment3D.new()
	anchor.name = "FaceAnchor"
	anchor.bone_name = "mixamorig_Head"
	skeleton.add_child(anchor)
	shooter.face_anchor = anchor
	shooter.face_frame = measured[0]
	shooter.face_width = measured[1]
	# The visible lens extends past the movement capsule on some models.
	# Only sauce raycasts query this separate, non-solid surface.
	var visor_hitbox := Area3D.new()
	visor_hitbox.name = "VisorHitbox"
	visor_hitbox.collision_layer = VISOR_HIT_LAYER
	visor_hitbox.collision_mask = 0
	visor_hitbox.monitoring = false
	visor_hitbox.monitorable = false
	visor_hitbox.set_meta("visor_player", shooter.player)
	var height := shooter.face_width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x
	visor_hitbox.transform = shooter.face_frame.translated_local(Vector3.DOWN * height * 0.5)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(shooter.face_width, height, 0.015 / visual.scale.x)
	collision.shape = shape
	visor_hitbox.add_child(collision)
	anchor.add_child(visor_hitbox)
	shooter.visor_hitbox = visor_hitbox


## Use the authored eye centres so ponytails and drool never affect visor bounds.
func _measure_face(_visual: Node3D, skeleton: Skeleton3D, head: int, index: int) -> Array:
	var left := skeleton.get_bone_global_rest(skeleton.find_bone("Eye1")).origin
	var right := skeleton.get_bone_global_rest(skeleton.find_bone("Eye-1")).origin
	var radius := float([.184,.103,.201,.246][index])
	var width := left.distance_to(right) + radius * 2.5
	var height := width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x
	var centre := (left + right) * .5 + Vector3(0,height*.5,radius+.035)
	var frame := Transform3D(Basis(Vector3.UP,PI),centre)
	return [skeleton.get_bone_global_rest(head).affine_inverse()*frame,width]


func set_character_variant(peer_id: int, requested_index: int) -> void:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null:
		return
	var index := posmod(requested_index, PLAYER_CHARACTERS.size())
	if shooter.character_index == index and is_instance_valid(shooter.player_visual):
		return
	shooter.character_index = index
	if is_instance_valid(shooter.player_visual):
		shooter.player.remove_child(shooter.player_visual)
		shooter.player_visual.queue_free()
	shooter.player_visual = null
	shooter.spray = null
	shooter.procedural_motion = null
	shooter.face_anchor = null
	shooter.visor_hitbox = null
	shooter.face_width = 0.0
	shooter.player_animation = null
	shooter.player_animation_name = StringName()
	shooter.walk_animation = StringName()
	shooter.run_animation = StringName()
	shooter.death_animation = StringName()
	shooter.character_muzzle = null
	shooter.character_bottle_origin = null
	shooter.character_gauge = null
	shooter.character_gauge_material = null
	_apply_player_character_size(shooter, index)
	_build_player_visual(shooter)
	if shooter.player.visor != null:
		shooter.player.visor.set_face_mesh_visible(shooter.face_anchor == null)
	if shooter.player_visual != null and shooter.player.contamination != null:
		shooter.player.contamination.add_visual_overlay(shooter.player_visual)
	_update_aim(shooter)
	set_first_person(_first_person)


## Keep the local selection index and its model in sync.
func set_local_character(index: int) -> void:
	if _local == null:
		return
	_local.requested_character_index = posmod(index, PLAYER_CHARACTERS.size())
	set_character_variant(_local.peer_id, _local.requested_character_index)


func _apply_player_character_size(shooter: Shooter, index: int) -> void:
	var multiplier := float(PLAYER_CHARACTER_SIZE_MULTIPLIERS[index])
	var radius := MayoPlayer.CAPSULE_RADIUS * multiplier
	var height := MayoPlayer.CAPSULE_HEIGHT * multiplier
	# Keep the bottom of every capsule at the same local point so shrinking a
	# character never leaves its collider hovering above the floor.
	var center_y := (height - MayoPlayer.CAPSULE_HEIGHT) * 0.5
	if is_instance_valid(shooter.player_collision):
		var shape := shooter.player_collision.shape as CapsuleShape3D
		if shape != null:
			shape.radius = radius
			shape.height = height
		shooter.player_collision.position.y = center_y
	if is_instance_valid(shooter.body_mesh):
		var mesh := shooter.body_mesh.mesh as CapsuleMesh
		if mesh != null:
			mesh.radius = radius
			mesh.height = height
		shooter.body_mesh.position.y = center_y
	if shooter.player.contamination != null:
		shooter.player.contamination.axis_offset.y = center_y
		shooter.player.contamination.configure(shooter.player, shooter.body_mesh,
			radius, height, _body_color(shooter.is_local))


func character_name_for(shooter: Shooter) -> String:
	if shooter == null:
		return ""
	return PLAYER_CHARACTER_NAMES[clampi(
		shooter.character_index, 0, PLAYER_CHARACTER_NAMES.size() - 1)]


## Godot blends in-place body tracks before the hand and foot solver runs.
func _update_player_animation(shooter: Shooter) -> void:
	var player := shooter.player_animation
	if player == null:
		return
	var desired := &"Idle"
	if shooter.player.state == MayoPlayer.State.DEAD:
		desired = shooter.death_animation
	elif shooter.player.state == MayoPlayer.State.NORMAL and not shooter.player.is_on_floor() and absf(shooter.player.velocity.y) > .25:
		desired = &"Jump"
	elif shooter.player.state == MayoPlayer.State.NORMAL \
			and Vector2(shooter.player.velocity.x, shooter.player.velocity.z).length_squared() > 0.01:
		desired = shooter.run_animation if shooter.player.is_running() else shooter.walk_animation
	var moving := desired == shooter.walk_animation or desired == shooter.run_animation
	var backing := moving and shooter.player.velocity.dot(shooter.player.global_basis.z) > 0.25
	var speed := Vector2(shooter.player.velocity.x,shooter.player.velocity.z).length()
	var reference := 10.4 if desired == shooter.run_animation else 5.2
	player.speed_scale = (speed / reference) * (-1. if backing else 1.) if moving else 1.
	if desired == shooter.player_animation_name:
		return
	shooter.player_animation_name = desired
	if shooter == _local and is_instance_valid(shooter.weapon):
		shooter.weapon.visible = _first_person and shooter.player.state != MayoPlayer.State.DEAD \
			and (_tutorial == null or _tutorial.has_bottle(shooter.peer_id))
	var same_step := moving and player.current_animation in [shooter.walk_animation,shooter.run_animation]
	var phase := player.current_animation_position / player.current_animation_length if same_step else 0.
	player.play(desired, .1, 1.0, backing)
	if same_step:
		player.seek(phase * player.current_animation_length)


func _update_character_gauge(shooter: Shooter) -> void:
	if shooter.character_gauge == null or not is_instance_valid(shooter.character_gauge):
		return
	var level := clampf(shooter.sauce, 0.0, 1.0)
	var fill_scale := shooter.character_gauge_scale
	fill_scale.y *= maxf(level, .001)
	shooter.character_gauge.scale = fill_scale
	shooter.character_gauge.visible = level > 0.004
	var tint := SAUCE_TINTS[clampi(shooter.sauce_kind, 0, SAUCE_TINTS.size() - 1)]
	var stage := sauce_stage_of(level)
	if stage == SauceStage.SPLUTTERING:
		tint = tint.darkened(0.2)
	elif stage == SauceStage.EMPTY:
		tint = Color("c0392b")
	if shooter.character_gauge_material != null:
		shooter.character_gauge_material.albedo_color = tint


## Production sauce-tube viewmodel, held to the lower right and angled so its
## nozzle points at the crosshair rather than straight down the view axis.
func _build_weapon(shooter: Shooter) -> void:
	var hold := Vector3(weapon_offset_right, weapon_offset_up, -weapon_offset_forward)
	var weapon := Node3D.new()
	weapon.name = "SauceBottle"
	# The convergence point sits on the view axis, so pointing the bottle at it
	# in pivot space is what visually lines the nozzle up with the crosshair.
	var to_crosshair := Vector3(0.0, 0.0, -aim_convergence_distance) - hold
	weapon.transform = Transform3D(Basis.looking_at(to_crosshair, Vector3.UP), hold)
	shooter.aim_pivot.add_child(weapon)
	shooter.weapon = weapon
	# Everything you can see about the bottle hangs off here; `muzzle` below
	# does not. See `_apply_nozzle_sway`: this is the node the wander turns, and
	# the split is what keeps the wander out of the strand.
	var sway := Node3D.new()
	sway.name = "Sway"
	weapon.add_child(sway)
	shooter.weapon_sway = sway
	var arms = load("res://scripts/player_viewmodel_arms.gd").new()
	arms.name = "FirstPersonArms"
	shooter.aim_pivot.add_child(arms)
	arms.configure(shooter, self)
	shooter.first_person_arms = arms

	var tube := SAUCE_TUBE_SCENE.instantiate() as Node3D
	if tube == null:
		push_error("Production_SauceTube_S1 did not instantiate as Node3D")
		return
	tube.name = "ProductionSauceTube"
	# Blender +Z imports as Godot +Y. Rotate that axis onto camera-forward -Z;
	# the source is exactly 1.2 m from base to nozzle.
	tube.scale = Vector3.ONE * (bottle_length / 1.2)
	tube.rotation_degrees.x = -90.0
	# A small visual-only cant exposes the translucent side wall and the moving
	# sauce surface to the first-person camera. The logical muzzle remains on the
	# weapon axis; at this length the visible tip offset stays inside the strand.
	tube.rotate_object_local(Vector3.UP, deg_to_rad(7.0))
	sway.add_child(tube)
	if shooter.spray:
		shooter.spray.fit_tube(tube)
	if embedded:
		_set_item_layers(tube, OfficeMirror.VIEWMODEL_MASK)
	_paint_viewmodel_bottle(shooter)
	var contents_node := tube.find_child("*SauceFill*", true, false)
	if contents_node is MeshInstance3D:
		shooter.bottle_contents = contents_node as MeshInstance3D
		shooter.bottle_contents_scale = shooter.bottle_contents.scale
		var source_material := shooter.bottle_contents.get_active_material(0)
		if source_material is StandardMaterial3D:
			shooter.bottle_material = source_material.duplicate() as StandardMaterial3D
			shooter.bottle_contents.material_override = shooter.bottle_material
	else:
		push_error("Production_SauceTube_S1 is missing SauceFill")

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0.0, 0.0, -bottle_length)
	weapon.add_child(muzzle)
	shooter.muzzle = muzzle
	shooter.viewmodel_muzzle = muzzle
	if shooter.character_muzzle != null and not shooter.is_local:
		shooter.muzzle = shooter.character_muzzle
	weapon.visible = shooter.is_local and _first_person \
		and (_tutorial == null or _tutorial.has_bottle(shooter.peer_id))
	_update_bottle_gauge(shooter)


## The sauce inside the bottle, which is the gauge.
##
## A column standing in the translucent body, shrinking from the nozzle end down
## toward the base as it empties -- which is where sauce sits in a bottle held
## nozzle-forward. This replaced a little strip stuck on the outside: that read
## as an instrument bolted to a prop, and the prop is a see-through bottle, so
## it already had somewhere obvious to put the answer.
##
## It is on every player's bottle, not just the viewmodel, because the people
## who most need to know how you are doing are the other three and they cannot
## see your HUD.
##
## Runs the column down as the bottle empties and recolours it by band. Called
## every frame for every shooter, off the level the authority sent, so the
## bottle in someone else's hand reads the same as the one in yours.
func _update_bottle_gauge(shooter: Shooter) -> void:
	if shooter.bottle_contents == null or not is_instance_valid(shooter.bottle_contents):
		return
	var level := clampf(shooter.sauce, 0.0, 1.0)
	# The authored SauceFill mesh starts at the tube base. Blender +Z becomes
	# Godot +Y inside the imported model, so this shortens it without moving the
	# base or allowing the liquid to poke through the translucent shell.
	var fill_scale := shooter.bottle_contents_scale
	fill_scale.y *= maxf(level, 0.001)
	shooter.bottle_contents.scale = fill_scale
	shooter.bottle_contents.visible = level > 0.004

	# **Always the sauce's own colour.** The two low bands used to repaint the
	# contents amber and then red to report the nozzle, and a ketchup bottle
	# running low turned yellow -- which reads as a different sauce, not as a
	# warning. How much is left is the height of the fill and the bar on the
	# HUD; what is in it is the one thing the colour is for.
	var tint: Color = SAUCE_TINTS[shooter.sauce_kind]
	if shooter.bottle_material != null:
		shooter.bottle_material.albedo_color = tint.darkened(0.21)
## `lazy`: a face's grid and quad are made only when sauce first lands on it
## (`ContaminableObject.lazy_paint`), for the many small paint boxes nobody may hit.
func _create_wall(wall_name: String, wall_position: Vector3, wall_size: Vector3, color: Color,
		visible_surface := true, paint_only := false, corner_cut := 0.0, lazy := false,
		collision_faces := PackedVector3Array()) -> void:
	var wall := WallScript.new()
	wall.name = wall_name
	wall.position = wall_position
	wall.size = wall_size
	wall.body_color = color
	wall.metal_finish = color == TomatinaMap.STEEL
	wall.visible_surface = visible_surface
	wall.paint_only = paint_only
	wall.lazy_paint = lazy
	wall.collision_corner_cut = corner_cut
	wall.collision_faces = collision_faces
	wall.cell_size = grid_cell_size
	wall.brush_radius = contamination_brush_radius
	add_child(wall)
	_walls.push_back(wall)


## Closes the slots a player cannot stand in but can fall into.
##
## The props are set down beside the walls by eye, and a crate a metre off a
## wall leaves a slot narrower than the player's 1.28 m. Nobody walks into one
## -- but stepping off the top of the crate towards the wall drops the capsule
## onto the crate's edge with its side against the wall: resting on a corner is
## not standing on a floor, so there is no jump, and a body thrown into the slot
## itself overlaps both sides and cannot move at all.
##
## So every such slot gets a timber block as tall as the lower of its two
## sides, flush with both: the top of the crate simply runs on to the wall.
## Between a prop and a wall, and between two props. Slots a player fits through
## are left alone, as is anything low enough to be stepped over.
const SLOT_WIDEST := 1.45
const SLOT_LOWEST_SIDE := 0.5
func _fill_narrow_slots(props: Array, charge_props := {}) -> void:
	var solids: Array = []
	for box in TomatinaMap.boundary_boxes():
		var wall_size: Vector3 = box["size"]
		var wall_at: Vector3 = box["position"]
		solids.push_back([wall_at - wall_size * 0.5, wall_at + wall_size * 0.5])
	var first_prop := solids.size()
	var breakables := {}
	for box in props:
		var size: Vector3 = box["size"]
		var at: Vector3 = box["position"]
		if charge_props.has(box):
			breakables[solids.size()] = charge_props[box]
		solids.push_back([at - size * 0.5, at + size * 0.5])
	var filled := 0
	for index in range(first_prop, solids.size()):
		var low: Vector3 = solids[index][0]
		var high: Vector3 = solids[index][1]
		if high.y < SLOT_LOWEST_SIDE:
			continue
		for other in solids.size():
			# Walls against every prop; props against the props after them, so a
			# pair is looked at once.
			if other >= first_prop and other <= index:
				continue
			var other_low: Vector3 = solids[other][0]
			var other_high: Vector3 = solids[other][1]
			if other_high.y < SLOT_LOWEST_SIDE:
				continue
			for axis in [Vector3.AXIS_X, Vector3.AXIS_Z]:
				var across: int = Vector3.AXIS_Z if axis == Vector3.AXIS_X else Vector3.AXIS_X
				var from := maxf(low[across], other_low[across])
				var to := minf(high[across], other_high[across])
				if to - from < 0.05:
					continue
				var near := 0.0
				var far := 0.0
				if other_low[axis] >= high[axis]:
					near = high[axis]
					far = other_low[axis]
				elif other_high[axis] <= low[axis]:
					near = other_high[axis]
					far = low[axis]
				else:
					continue
				if far - near < 0.02 or far - near > SLOT_WIDEST:
					continue
				# A gap between raised props must not become a wall under their feet.
				var bottom := maxf(0.0, maxf(low.y, other_low.y))
				var top := minf(high.y, other_high.y)
				if top - bottom < SLOT_LOWEST_SIDE:
					continue
				var block_size := Vector3.ZERO
				block_size[axis] = far - near
				block_size[across] = to - from
				block_size.y = top - bottom
				var block_at := Vector3.ZERO
				block_at[axis] = (near + far) * 0.5
				block_at[across] = (from + to) * 0.5
				block_at.y = (bottom + top) * 0.5
				# Keep the anti-trap footprint visible and paintable. Its lifetime
				# follows the breakable(s) on either side.
				_create_wall("SlotFill%03d" % filled, block_at, block_size, Color("946346"))
				var body := _walls[-1] as StaticBody3D
				for endpoint in [index, other]:
					if breakables.has(endpoint):
						var prop: ChargeProp = breakables[endpoint]
						prop.slot_fills.append(body)
						if not body.has_meta("charge_breakable"):
							body.set_meta("charge_breakable", prop)
				filled += 1


## 튜토리얼 무대: 소세지 박사의 야시장 훈련장(`scripts/tutorial_course.gd`). 벽과 매대는 다른
## 스테이지와 같은 함수로 만들고, 파츠는 마지막 졸업 마당 한 곳에만 놓는다.
func _build_tutorial_space() -> void:
	_tutorial_start_station = _refill_stations.size()
	_tutorial_course = TutorialCourseScript.new()
	add_child(_tutorial_course)
	_tutorial_course.build(self)
	_build_sauce_part_rack(TutorialCourseScript.PART_RACK, false, TutorialCourseScript.PART_RACK_SPACING)


## Builds the street from `StreetMap`: the walls that bound it, the stalls
## lining it, and the vending machines. The boss arena is walled and empty --
## the boss itself is deliberately not here yet.
func _build_street() -> void:
	if _festival_street_map != null:
		_attach_festival_street()
		return
	var wall_color := Color("6f7a84")
	var index := 0
	for box in StreetMap.wall_boxes():
		_create_wall("StreetWall%02d" % index, box["position"], box["size"], wall_color)
		index += 1

	# Give every pitch one of the four authored food-booth designs.  The seed is
	# fixed so multiplayer peers build the same scene, while rejecting the last
	# draw keeps neighbouring entries from becoming a run of identical booths.
	index = 0
	var stall_boxes := StreetMap.stall_boxes()
	# A truck is wider than one gazebo, so only replace pitches that already own
	# two bays. Pick a deterministic 1-3 of them so multiplayer peers agree.
	var truck_rng := RandomNumberGenerator.new()
	truck_rng.seed = 0x7F00D7AC
	var truck_candidates: Array[int] = []
	for stall_index in stall_boxes.size():
		if int(stall_boxes[stall_index].get("bays", 1)) >= 2:
			truck_candidates.push_back(stall_index)
	for truck_shuffle_index in range(truck_candidates.size() - 1, 0, -1):
		var truck_swap_index := truck_rng.randi_range(0, truck_shuffle_index)
		var truck_swap_value := truck_candidates[truck_shuffle_index]
		truck_candidates[truck_shuffle_index] = truck_candidates[truck_swap_index]
		truck_candidates[truck_swap_index] = truck_swap_value
	var truck_count := truck_rng.randi_range(1, mini(3, truck_candidates.size()))
	var truck_stalls := {}
	for truck_index in truck_count:
		truck_stalls[truck_candidates[truck_index]] = true

	var booth_rng := RandomNumberGenerator.new()
	booth_rng.seed = 0x5A17B007
	var booth_variants: Array[int] = []
	while booth_variants.size() < stall_boxes.size():
		var cycle: Array[int] = [0, 1, 2, 3]
		for shuffle_index in range(cycle.size() - 1, 0, -1):
			var swap_index := booth_rng.randi_range(0, shuffle_index)
			var swap_value := cycle[shuffle_index]
			cycle[shuffle_index] = cycle[swap_index]
			cycle[swap_index] = swap_value
		if not booth_variants.is_empty() and cycle[0] == booth_variants.back():
			var boundary_value := cycle[0]
			cycle[0] = cycle[1]
			cycle[1] = boundary_value
		for cycle_variant in cycle:
			if booth_variants.size() >= stall_boxes.size():
				break
			booth_variants.push_back(cycle_variant)
	for box in stall_boxes:
		var variant := booth_variants[index]
		_create_stall("Stall%02d" % index, box, variant, truck_stalls.has(index))
		_add_refill_station(box)
		index += 1

	index = 0
	for box in StreetMap.vending_boxes():
		_create_vending_machine("VendingMachine%02d" % index, box)
		index += 1

	_build_stage()
	_build_tower()
	_build_start_marker()


func _attach_festival_street() -> void:
	var ground := _festival_street_map.get_node("Ground") as GridMap
	ground.hide()
	var walls := _festival_street_map.find_children("*", "StaticBody3D", true, false)
	for target in walls:
		if target is ContaminableObject:
			target.cell_size = grid_cell_size
			target.brush_radius = contamination_brush_radius
			target.collision_corner_cut = target.get_meta(&"street_corner_cut", 0.0)
	add_child(_festival_street_map)
	for target in walls:
		if target is ContaminableObject:
			_walls.append(target)
		elif target is StallRoof:
			target.visible_surface = false
			target.build(target.get_meta(&"street_roof_radius"), target.get_meta(&"street_roof_height"),
				body_cell_size, contamination_brush_radius, Color("3fc3d4"))
			_roofs.append(target)
	for model in _festival_street_map.find_children("Food*", "Node3D", true, false):
		if model.is_in_group("food_booth_visual") or model.is_in_group("food_truck_visual"):
			_apply_festival_prop_materials(model)
	for marker in _festival_street_map.find_children("*", "Marker3D", true, false):
		if marker.has_meta(&"street_sauce"):
			_refill_stations.append({"position": marker.global_position,
				"facing": marker.global_basis.z.normalized(), "sauce": marker.get_meta(&"street_sauce")})


## Stage 2: Buñol as a greybox, off `TomatinaMap`. The walls fall out of the
## lattice exactly as the festival street's do; the rubble, the sauce trucks
## and the fire truck are plain contaminable boxes; the juice is painted onto
## the floor before anyone arrives.
var _tomatina_checkpoint := -1
## The last refuge that healed the party. Behind the checkpoint while everybody is in the next one but
## its doors are not shut yet.
var _tomatina_healed_room := -1
var tomatina_shortcut_open := false
var _tomatina_art: TomatinaVillageArt
const TomatinaBreakout := preload("res://scripts/tomatina_breakout.gd")
const BREAKOUT_RANGE := 16.0
const BREAKOUT_RATTLE_SECONDS := 0.30
## How near a brute truck's cargo a player has to stand to try its door.
const AMBUSH_TRUCK_REACH := 4.8
const BREAKOUT_RATTLE_SOUND := preload("res://assets/audio/combat/shutter_rattle.wav")
var _street_breakouts: Array[TomatinaBreakout] = []
var _tomatina_entrance: Node3D
var _tomatina_intro: Node3D
var _tomatina_supply_intro: CanvasLayer
var _pending_tomatina_supply_intro: Array = []


func prepare_stage_intro() -> void:
	if not has_stage_intro() or is_instance_valid(_tomatina_intro):
		return
	_tomatina_intro = preload("res://scripts/tomatina_intro.gd").new()
	_tomatina_intro.name = "TomatinaIntro"
	add_child(_tomatina_intro)
	await _tomatina_intro.prepare(self, staged_loading)


## The loading overlay stays up while GL first draws these combat materials.
func warm_stage_materials() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# The office sets its options, the render scale among them, right after it
	# adds this world.
	await get_tree().process_frame
	if map_kind == MapKind.TOMATINA:
		if is_instance_valid(_tomatina_sectors):
			_tomatina_sectors.draw_everything(true)
		await _warm_opening_views()
		if is_instance_valid(_tomatina_sectors):
			_tomatina_sectors.draw_everything(false)
	for ribbon: StreamVisual in [_local.air_visual, _local.landing_visual, _local.shadow_visual]:
		ribbon.prepare_buffers(768)
	var warmup := SubViewport.new()
	warmup.size = Vector2i(128, 128)
	warmup.own_world_3d = true
	_match_main_view(warmup)
	warmup.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(warmup)
	var camera := Camera3D.new()
	camera.position.z = 2.4
	camera.current = true
	camera.environment = get_world_3d().environment
	warmup.add_child(camera)
	# An embedded world (the office firing range) has no sun of its own: it is
	# lit by the room it stands in, which is a sun without shadows and lamps.
	# A stage lends its own: the sky is lit by it, and another sun here would
	# have the sky's light worked out again for the stage.
	var stage_light := get_node_or_null("KeyLight") as DirectionalLight3D
	var light: DirectionalLight3D
	if stage_light != null:
		light = stage_light.duplicate() as DirectionalLight3D
	else:
		light = DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-35.0, -35.0, 0.0)
	warmup.add_child(light)
	if embedded:
		# The shader is specialised by the kinds of light on it, so the office's
		# lamps have to be on the samples too -- or the first squirt in the
		# office still stops the frame to compile the lamp-lit version.
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, 0.9, 1.2)
		lamp.omni_range = 6.0
		warmup.add_child(lamp)
	# A sparse fair floor usually has no material at the world corner.
	# Use a real painted tile to prepare the first impact shader.
	var materials: Array[Material] = []
	for tile in _floor.grid.tile_count():
		var finish := _floor.grid.tile_material(tile)
		if finish != null:
			materials.append(finish)
			break
	if _blast_material != null:
		materials.append(_blast_material)
	# A wall's face is the same shader set up differently (`wall_face`, and
	# paint only in the office): its first splat should not be the first draw.
	for wall in _walls:
		if not is_instance_valid(wall):
			continue
		var face := wall.grids.find_custom(func(grid): return grid != null and grid.material != null)
		if face >= 0:
			materials.append(wall.grids[face].material)
			break
	var sample_mesh := SphereMesh.new()
	sample_mesh.radius = 0.18
	sample_mesh.height = 0.36
	var paint_quad := QuadMesh.new()
	paint_quad.size = Vector2.ONE * 0.36
	for index in materials.size():
		var sample := MeshInstance3D.new()
		var material := materials[index]
		sample.mesh = paint_quad if practice_range and material is ShaderMaterial else sample_mesh
		sample.material_override = material
		sample.position = Vector3(float(index % 3 - 1) * 0.5, 0.48 - (index / 3) * 0.48, 0.0)
		sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warmup.add_child(sample)
	# Draw the actual dynamic ribbon vertex layout and the instanced, colored
	# droplet layout. A sphere alone prepares different shader variants.
	for index in STATION_SAUCES.size():
		var material: Material = SAUCE_STREAM_MATERIALS[STATION_SAUCES[index]]
		_warm_ribbon(warmup, camera, material, 0.84 - index * 0.16)
	_warm_ribbon(warmup, camera, _shadow_material, 0.26)
	_warm_instances(warmup, _speck_multimesh.mesh, Vector3(0.0, -0.51, 0.0), true)
	_warm_instances(warmup, _landing_droplets.multimesh.mesh, Vector3(0.25, -0.51, 0.0), true)
	_warm_instances(warmup, TomatoDebris.piece_mesh(), Vector3(0.82, -0.51, 0.0),
		false, TomatoDebris.piece_material(TomatoVisuals.TOMATO))
	if not _enemies.is_empty() and _enemies[0].contamination._visual_overlay != null:
		var sample := MeshInstance3D.new()
		sample.mesh = sample_mesh
		sample.material_overlay = _enemies[0].contamination._visual_overlay
		sample.position = Vector3(0.5, -0.51, 0.0)
		warmup.add_child(sample)
	if is_instance_valid(_texas_encounters):
		_texas_encounters.add_spawn_warmup(warmup)
	elif not practice_range:
		var boss := PressKing.make_visual()
		if boss != null:
			boss.scale *= 0.12
			boss.position = Vector3(-0.88, -0.92, 0.0)
			warmup.add_child(boss)
	_warm_first_kill(warmup)
	if map_kind == MapKind.TOMATINA:
		if not practice_range:
			# Warm the same unshadowed skin/overlay and fragment passes as the plaza.
			light.shadow_enabled = false
			for enemy: MayoEnemy in _enemies:
				if enemy.kind != MayoEnemy.EnemyKind.TOMATO_GRUNT or enemy.burst_tier >= 2:
					continue
				var rig := MayoEnemy.TomatinaEnemyRig.new()
				rig.build(enemy._tomatina_rig.source_model, 0.28, 0.16)
				warmup.add_child(rig)
				MayoEnemy.EnemyInk.apply(rig, true)
				rig._skin.material_overlay = enemy.contamination._visual_overlay
				var exit := MayoEnemy.TomatinaEnemyRig.new()
				exit.build_exit(rig, 0.25, 0.16)
				exit.position.x = 0.72
				warmup.add_child(exit)
				break
			warmup.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			light.shadow_enabled = stage_light != null and stage_light.shadow_enabled
		var hose_visual := _warm_hose_materials(warmup)
		if is_instance_valid(_spawner):
			_spawner.warm_poofs(warmup)
		warmup.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		# Keep the warmed resources for gameplay, including the first nozzle.
		if not _hose_visuals.has(0):
			for key in ["jet", "mist", "droplets", "foam", "splash"]:
				hose_visual[key].hide()
				hose_visual[key].reparent(self, false)
			hose_visual.splash.restart()
			hose_visual.splash.emitting = false
			hose_visual.foam_strength = 0.0
			hose_visual.erase("impact_normal")
			_hose_visuals[0] = hose_visual
		for slot in range(1, hose_count()):
			if not _hose_visuals.has(slot):
				_hose_visuals[slot] = _make_hose_slot_visual()
		_hose_nozzle_for(_local, _first_person)
	elif is_instance_valid(_texas_encounters):
		warmup.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		# The emitter needs one update before its first visible particles.
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	else:
		warmup.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	warmup.queue_free()


## A shader is built once for each way it is drawn. Below full render scale the
## main view leaves tone mapping to a later pass, so samples drawn at full scale
## would prepare versions the game never uses.
func _match_main_view(viewport: SubViewport) -> void:
	var view := get_viewport()
	viewport.msaa_3d = view.msaa_3d
	viewport.scaling_3d_mode = view.scaling_3d_mode
	viewport.scaling_3d_scale = view.scaling_3d_scale


## What the first fight draws for the first time: the red edges of the first
## hurt, a tomato close enough to pick up, a coin, and sauce on a fallen
## festival-goer. A second set lies under a lamp, as it would beside a refuge's
## fire. The warning ring of an overripe one shares the blast's material, which is
## among the samples above.
func _warm_first_kill(viewport: SubViewport) -> void:
	if _damage_edges != null:
		var edges := ColorRect.new()
		edges.material = _damage_edges.material
		edges.size = Vector2.ONE * 8.0
		viewport.add_child(edges)
	if map_kind != MapKind.TOMATINA or practice_range:
		return
	_ensure_tomatina_tomato_materials()
	var tomato_mesh := SphereMesh.new()
	tomato_mesh.radius = 0.12
	tomato_mesh.height = 0.24
	var stain := ShaderMaterial.new()
	stain.shader = TomatinaVictimCorpse.OVERLAY_SHADER
	for side: float in [-1.0, 1.0]:
		var tomato := MeshInstance3D.new()
		tomato.mesh = tomato_mesh
		tomato.material_override = _tomatina_tomato_materials[2]
		tomato.position = Vector3(side * 0.9, 1.35, 0.0)
		viewport.add_child(tomato)
		var coin := MeshInstance3D.new()
		coin.mesh = _sauce_parts._coin_mesh
		coin.rotation.x = PI * 0.5
		coin.position = Vector3(side * 0.45, 1.35, 0.0)
		coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		viewport.add_child(coin)
		var stained := MeshInstance3D.new()
		stained.mesh = tomato_mesh
		stained.material_overlay = stain
		stained.position = Vector3(side * 0.68, 1.1, 0.0)
		viewport.add_child(stained)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.68, 1.5, 0.2)
	lamp.omni_range = 0.4
	viewport.add_child(lamp)


func _warm_opening_views() -> void:
	# Draw the actual level from the starting directions under the loading
	# overlay. The separate material samples do not cover the world's mesh,
	# lighting and shadow variants that are first seen when turning around.
	var viewport := get_viewport()
	var size := viewport.get_visible_rect().size
	var warmup := SubViewport.new()
	warmup.size = Vector2i(320, maxi(2, roundi(320.0 * size.y / maxf(size.x, 1.0))))
	warmup.world_3d = get_world_3d()
	_match_main_view(warmup)
	warmup.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(warmup)
	var camera := Camera3D.new()
	camera.fov = _camera.fov
	camera.near = _camera.near
	camera.far = _camera.far
	camera.cull_mask = _camera.cull_mask
	camera.current = true
	warmup.add_child(camera)
	var start := Vector3(0.0, 2.1, 5.5) if practice_range else _camera.global_position
	var direction := -_camera.global_basis.z
	for quarter_turn in range(1, 5):
		var forward := direction.rotated(Vector3.UP, float(quarter_turn) * TAU / 4.0)
		camera.look_at_from_position(start, start + forward)
		warmup.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
	if practice_range:
		# The hall and the range see different lamps and room geometry.
		for view: Array in [
				[Vector3(0.0, 2.1, 13.5), Vector3.RIGHT],
				[Vector3(0.0, 2.1, 13.5), Vector3.BACK],
				[Vector3(9.2, 2.1, 15.0), Vector3.FORWARD],
				[Vector3(12.0, 2.1, 15.0), Vector3.RIGHT]]:
			var at: Vector3 = view[0]
			var forward: Vector3 = view[1]
			camera.look_at_from_position(at, at + forward)
			warmup.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
		await _warm_office_range_effects(warmup, camera)
	else:
		var plaza := _plaza_rect.get_center()
		for slot in hose_count():
			var eye := hose_reel(slot) + Vector3.UP * 2.1
			camera.look_at_from_position(eye, Vector3(plaza.x, eye.y, plaza.y))
			warmup.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
		for enemy in _enemies:
			if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
				var at := enemy.global_position + Vector3(0.0, 2.0, 5.0)
				camera.look_at_from_position(at, enemy.global_position)
				warmup.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				break
	warmup.queue_free()


func _warm_office_range_effects(viewport: SubViewport, camera: Camera3D) -> void:
	# Use the room's actual lights and world for the first visible stream pass.
	# A separate visibility layer keeps the samples out of the player's view.
	const WARMUP_MASK := 1 << 19
	var viewer := get_viewport().get_camera_3d()
	var viewer_mask := viewer.cull_mask if viewer != null else 0
	if viewer != null:
		viewer.cull_mask &= ~WARMUP_MASK
	camera.cull_mask = WARMUP_MASK
	var at := Vector3(9.2, 2.1, 15.0)
	camera.look_at_from_position(at, at + Vector3.FORWARD)
	for index in STATION_SAUCES.size():
		var material := SAUCE_STREAM_MATERIALS[STATION_SAUCES[index]]
		var ribbon := _warm_ribbon(viewport, camera, material, 0.66 - index * 0.25)
		ribbon.layers = WARMUP_MASK
	_warm_ribbon(viewport, camera, _shadow_material, -0.15).layers = WARMUP_MASK
	_warm_instances(viewport, _speck_multimesh.mesh, at + Vector3(-0.28, -0.32, -2.0),
		true).layers = WARMUP_MASK
	_warm_instances(viewport, _landing_droplets.multimesh.mesh, at + Vector3(0.28, -0.32, -2.0),
		true).layers = WARMUP_MASK
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if is_instance_valid(viewer):
		viewer.cull_mask = viewer_mask


func _warm_ribbon(viewport: SubViewport, camera: Camera3D, material: Material, y: float) -> StreamVisual:
	var ribbon := StreamVisualScript.new()
	ribbon.setup(material, 4)
	viewport.add_child(ribbon)
	var centre := camera.global_transform * Vector3(0.0, y, -2.2)
	var side := camera.global_basis.x * 0.34
	var first := RibbonPoint.new()
	var last := RibbonPoint.new()
	first.position = centre - side
	last.position = centre + side
	ribbon.update_ribbon([[first, last]], camera.global_position, -camera.global_basis.z, 0.07)
	return ribbon


func _warm_instances(viewport: SubViewport, sample_mesh: Mesh, at: Vector3, colored: bool,
		material: Material = null) -> MultiMeshInstance3D:
	var sample := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = colored
	batch.mesh = sample_mesh
	batch.instance_count = 1
	batch.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.24), at))
	if colored:
		batch.set_instance_color(0, Color.WHITE)
	sample.multimesh = batch
	sample.material_override = material
	sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(sample)
	return sample


func _warm_hose_materials(viewport: SubViewport) -> Dictionary:
	var visual := _make_hose_slot_visual()
	for key in ["jet", "mist", "droplets", "foam", "splash"]:
		visual[key].reparent(viewport, false)
	var origin := Vector3(-0.80, -0.22, 0.32)
	var velocity := Vector3(4.0, 1.2, -0.3)
	var duration := 0.48
	var finish := _hose_water_position(origin, velocity, duration)
	var path := {"origin": origin, "velocity": velocity, "duration": duration,
		"points": PackedVector3Array([origin, finish]), "hit": {"position": finish, "normal": Vector3.UP}}
	_place_hose_flow(visual.jet, path, 0.0, Vector3.ZERO)
	_place_hose_flow(visual.mist, path, _hose_mist_start_time, Vector3.ZERO)
	_place_hose_flow(visual.droplets, path, _hose_mist_start_time, Vector3.ZERO)
	_update_hose_impact(visual, path, 0.1)
	return visual


func play_stage_intro() -> void:
	if map_kind != MapKind.TOMATINA or not is_instance_valid(_tomatina_entrance):
		set_gameplay_input_enabled(true)
		return
	if tomatina_intro_active():
		return
	await prepare_stage_intro()
	_tomatina_intro.begin(self)
	_capture_mouse()


func tomatina_intro_active() -> bool:
	return is_instance_valid(_tomatina_intro) and _tomatina_intro.active


## Whether this stage has a cold open of its own to play before play begins.
func has_stage_intro() -> bool:
	return map_kind == MapKind.TOMATINA and is_instance_valid(_tomatina_entrance)


func skip_stage_intro() -> void:
	if tomatina_intro_active():
		_tomatina_intro.skip()


func start_tomatina_supply_intro() -> void:
	if is_instance_valid(_tomatina_supply_intro):
		return
	_tomatina_supply_intro = preload("res://scripts/tomatina_supply_intro.gd").new()
	_tomatina_supply_intro.world = self
	add_child(_tomatina_supply_intro)
	if not _pending_tomatina_supply_intro.is_empty():
		_tomatina_supply_intro.begin(_pending_tomatina_supply_intro[0], _pending_tomatina_supply_intro[1])
		_pending_tomatina_supply_intro.clear()


func receive_tomatina_supply_intro(enemy_index: int, focus: Vector3) -> void:
	if not has_stage_intro():
		return
	if is_instance_valid(_tomatina_supply_intro):
		_tomatina_supply_intro.begin(enemy_index, focus)
	else:
		# A guest may still be watching the cold open when the first player crosses.
		_pending_tomatina_supply_intro = [enemy_index, focus]


## The narration at the arch is still to come: it exists and has not begun.
func tomatina_supply_intro_pending() -> bool:
	return is_instance_valid(_tomatina_supply_intro) and not _tomatina_supply_intro._played


func tomatina_supply_intro_active() -> bool:
	return is_instance_valid(_tomatina_supply_intro) and _tomatina_supply_intro.active


func plaza_briefing_active() -> bool:
	return is_instance_valid(_tomatina_sectors) and is_instance_valid(_tomatina_sectors.briefing)


func vote_tomatina_text_advance(peer_id: int, page: int) -> void:
	if plaza_briefing_active():
		_tomatina_sectors.briefing.vote(peer_id, page)
		return
	if tomatina_supply_intro_active():
		_tomatina_supply_intro.vote_to_advance(peer_id, page)


func confirm_tomatina_text_advance(page: int) -> void:
	if plaza_briefing_active():
		_tomatina_sectors.briefing.confirm(page)
		return
	if tomatina_supply_intro_active():
		_tomatina_supply_intro.confirm_page_advance(page)


func finish_tomatina_supply_intro() -> void:
	if tomatina_supply_intro_active():
		_tomatina_supply_intro.finish()


## 노드 맵 씬의 인스턴스(설계를 읽은 뒤 그림 노드만 월드에 붙인다). 원래 맵이면 null.
var _tomatina_map_nodes: Node3D


## 노드 맵의 그림을 월드에 붙인다. 아트 조각은 모델별 MultiMesh로 다시 묶어(원래와 같은
## "TomatinaVillageArt" 묶음) 그리고, 장식 줄·모닥불·안내판 같은 나머지 노드는 그대로 둔다.
## 설계용 노드(바닥 칸, 적, 쓰러진 사람, 경로)는 이미 읽었으므로 버린다.
func _attach_tomatina_map_art(art: TomatinaVillageArt, charge_props: Dictionary,
		prop_walls := {}) -> void:
	var map := _tomatina_map_nodes
	var prop_art := {}
	for box in charge_props:
		var path: NodePath = box.get("node_path", NodePath())
		if not path.is_empty():
			prop_art[map.get_node(path)] = charge_props[box]
	# Each prop's art, as the code map's `prop_placements` gives it.
	var placements := {}
	for box in prop_walls:
		var path: NodePath = box.get("node_path", NodePath())
		var prop := map.get_node_or_null(path) if not path.is_empty() else null
		if prop == null:
			continue
		var drawn := []
		for piece in prop.find_children("*", "", true, false):
			if piece is TomatinaArtPiece:
				drawn.append([piece.model, AuthoredMap.relative_transform(piece, map)])
		placements[box] = drawn
	for pruned in ["Floor", "Enemies", "Victims", "Routes", "Spawns"]:
		var node := map.get_node_or_null(pruned)
		if node != null:
			map.remove_child(node)
			node.free()
	var pieces := map.find_children("*", "", true, false).filter(func(node: Node) -> bool:
		return node is TomatinaArtPiece)
	for piece in pieces:
		var placement := AuthoredMap.relative_transform(piece, map)
		var ancestor: Node = piece.get_parent()
		while ancestor != map and not prop_art.has(ancestor):
			ancestor = ancestor.get_parent()
		if prop_art.has(ancestor):
			art.add_prop_placement(prop_art[ancestor], piece.model, placement)
		else:
			art.add_placement(piece.model, placement)
	for piece in pieces:
		piece.get_parent().remove_child(piece)
		piece.free()
	if not TomatinaMap.is_production_map():
		art.add_arcades()
	set_meta("festival_verges", art.dress_festival_route())
	art.emit_batches(self)
	map.name = "TomatinaMapNodes"
	if TomatinaMap.is_production_map():
		_prepare_tomatina_signs(map.get_node_or_null("Art/Signs"))
	add_child(map)
	# 장식 줄은 원래처럼 월드 바로 아래에서 찾을 수 있게 옮긴다.
	var bunting := map.get_node_or_null("Art/FestivalBunting")
	if bunting != null:
		bunting.reparent(self)
	# 모닥불도 원래처럼 월드 바로 아래로(편집할 때는 화로 소품의 자식이라 같이 움직인다).
	for fire in map.find_children("Fire", "Node3D", true, false):
		if fire.is_in_group("tomatina_fire"):
			fire.reparent(self)
	_paint_tomatina_village(art, charge_props, prop_walls, placements)


## A prop's box is only its footprint for walking: with the village art drawn
## over it, the box shows no stain (a barrel or a stall is not a box, and quads
## on the box would float). The stain goes on the art's own triangles instead,
## and the sauce passes through the box to reach them -- or whatever is behind,
## where the art leaves a gap. A breakable prop carries its surface with it.
##
## The merged house fronts and the bunting had no collider of their own either:
## balconies, cornices, upper storeys and flags took no sauce.
## `placements`: per prop box, [model, world transform] of each art piece.
func _paint_tomatina_village(art: TomatinaVillageArt, charge_props: Dictionary,
		prop_walls: Dictionary, placements: Dictionary) -> void:
	var village := get_node_or_null("TomatinaVillageArt")
	if village != null:
		for frontage in village.get_children():
			if frontage is MeshInstance3D and String(frontage.name).begins_with("StreetFrontage_"):
				_add_mesh_paint(frontage)
		# Individual poses at the plaza can disappear in the boss entrance.
		# Elsewhere use a single paint collider per spatial batch.
		var breach := TomatinaMap.plaza_rect().grow(2.0 * StreetMap.CELL)
		for batch: MultiMeshInstance3D in art.paint_batches:
			var faces := batch.multimesh.mesh.get_faces()
			var joined := PackedVector3Array()
			var poses: Array = art.paint_batches[batch]
			for i in poses.size():
				var xf: Transform3D = poses[i]
				if breach.has_point(Vector2(xf.origin.x, xf.origin.z)):
					var target := _mesh_paint_from(xf * faces, batch)
					if target != null:
						target.name = "InstanceSauce%d" % i
				else:
					joined.append_array(xf * faces)
			_mesh_paint_from(joined, batch)
		art.paint_batches.clear()
	var bunting := get_node_or_null("FestivalBunting") as Node3D
	if bunting != null:
		_add_mesh_paint(bunting)
	for box in prop_walls:
		if not placements.has(box):
			continue
		var prop_holder := charge_props.get(box) as Node3D
		var into := Transform3D.IDENTITY
		if prop_holder != null:
			into = prop_holder.global_transform.affine_inverse()
		var points := PackedVector3Array()
		for drawn in placements[box]:
			var mesh := art.kit_mesh(drawn[0])
			if mesh == null:
				continue
			var placement: Transform3D = into * (drawn[1] as Transform3D)
			points.append_array(placement * mesh.get_faces())
		var paint := _mesh_paint_from(points, prop_holder if prop_holder != null else self)
		if paint == null:
			continue
		(prop_walls[box] as Node).set_meta(&"sauce_pass_through", true)
		if prop_holder != null:
			prop_holder.paint = paint


func _build_tomatina_arcade_solids(has_art: bool) -> void:
	var clearance := TomatinaMap.ARCADE_CLEARANCE
	var top := TomatinaMap.ARCADE_DECK_TOP
	var depth := TomatinaMap.ARCADE_DEPTH
	var stone := Color("baa086")
	var fronts := TomatinaMap.arcade_fronts()
	for index in fronts.size():
		var front := fronts[index]
		var deck := front * Vector3(0.0, (clearance + top) * 0.5, depth * 0.5)
		var deck_size := (front.basis * Vector3(StreetMap.CELL + 0.035, top - clearance, depth + 0.08)).abs()
		_create_wall("ArcadeDeck%02d" % index, deck, deck_size, stone, true, has_art)
		var pier := front * Vector3(TomatinaMap.ARCADE_PIER_X, TomatinaMap.ARCADE_PIER_CENTRE_Y,
			TomatinaMap.ARCADE_PIER_Z)
		_create_wall("ArcadePier%02d" % index, pier, Vector3(0.68, TomatinaMap.ARCADE_PIER_HEIGHT, 0.68), stone, true, has_art)
	var corner := TomatinaMap.market_corner_box()
	_create_wall(corner.name, corner.position, corner.size, corner.color)


func _build_tomatina_boundary_guard() -> void:
	var shell := ConcavePolygonShape3D.new()
	shell.set_faces(TomatinaMap.boundary_guard_faces())
	shell.backface_collision = true
	var collider := CollisionShape3D.new()
	collider.shape = shell
	var boundary := StaticBody3D.new()
	boundary.name = "TomatinaBoundaryGuard"
	boundary.collision_layer = StageBoundary.GUARD_MASK
	boundary.collision_mask = 0
	boundary.add_child(collider)
	add_child(boundary)


func _build_tomatina() -> void:
	_tomatina_art = TomatinaVillageArt.new()
	# 연습장은 축제 마을이 아니다: 벽은 맨 상자로 두고 마을 그림은 세우지 않는다.
	var has_art := not practice_range and _tomatina_art.load_kit()
	var debris := TomatinaMap.debris_boxes()
	var parked_trucks := TomatinaMap.parked_trucks()
	var truck := TomatinaMap.fire_truck_box()
	var charge_props := {}
	var prop_walls := {}
	if not practice_range:
		_build_tomatina_boundary_guard()
	for box in TomatinaMap.boundary_boxes():
		# 연습장의 벽은 사무실의 벽과 물건들이다: 그 위에 자국만 얹는다.
		if box.has("paint_triangles"):
			var surface := MeshPaintScript.new()
			surface.name = "OfficeProp%02d" % _walls.size()
			surface.position = box.position
			surface.size = box["size"]
			# Expand the whole convex part by 2 mm per side. Shared vertices stay
			# joined and the sauce ray reaches it just before the solid body.
			var extent := surface.size - Vector3.ONE * PracticeRange.WALL_SKIN * 2.0
			var skin := Vector3.ONE + Vector3.ONE * 0.004 / extent.max(Vector3.ONE * 0.01)
			surface.triangles = Transform3D(Basis.IDENTITY.scaled(skin), Vector3.ZERO) * box.paint_triangles
			surface.face_lift = 0.0
			surface.paint_only = true
			surface.lazy_paint = true
			surface.cell_size = grid_cell_size
			surface.brush_radius = contamination_brush_radius
			add_child(surface)
			_walls.push_back(surface)
		else:
			_create_wall("TomatinaWall%02d" % _walls.size(), box["position"], box["size"],
				Color("c9ad90"), true, has_art or practice_range, 0.0, bool(box.get("lazy", false)))
		if box.has("basis"):
			_walls[-1].basis = box["basis"]
		# 움직이는 물건: 품은 쪽이 이 이름의 노드를 따라가게 한다(`embedded_followers`).
		if box.get("follow", "") != "":
			_embedded_followers.push_back([_walls[-1], str(box["follow"]),
				box.get("offset", Transform3D.IDENTITY)])
		# 사무실의 몸은 방 씬의 실물 충돌을 사용한다. 더 넓은 자국 면에는 소스와 물만 닿는다.
		if practice_range or not box.get("solid", true):
			_walls[-1].collision_layer = CORPSE_LAYER
			_walls[-1].collision_mask = 0
		if staged_loading and _walls.size() % LOAD_WALL_BATCH == 0:
			await get_tree().process_frame
	var props := debris + parked_trucks
	for prop_index in props.size():
		var box: Dictionary = props[prop_index]
		# Flat food smears are scenery; navigation already treats them as open.
		if box.get("jumpable", false) and float(box["size"].y) <= 0.12:
			continue
		# Register the authored interaction point before the roof fit adjusts
		# the collision box's height and centre for parked vehicles.
		var supply := TomatinaMap.is_supply_prop(box)
		if supply:
			_add_tomatina_supply(box)
		var faces := PackedVector3Array()
		if has_art and prop_index >= debris.size():
			faces = _parked_truck_faces(box)
		_create_wall("Prop%02d_%s" % [_walls.size(), box["name"]], box["position"],
			box["size"], box["color"], not has_art, false, 0.14, false, faces)
		prop_walls[box] = _walls[-1]
		if not practice_range and TomatinaMap.is_charge_prop(box):
			var station := _refill_stations.size() - 1 if supply else -1
			charge_props[box] = _add_tomatina_charge_prop(box, _walls[-1], station)
		if staged_loading and _walls.size() % LOAD_WALL_BATCH == 0:
			await get_tree().process_frame
	if staged_loading:
		await get_tree().process_frame
	_fill_narrow_slots(debris + parked_trucks, charge_props)
	if TomatinaMap.street_profile_enabled():
		_build_tomatina_arcade_solids(has_art)
	if has_art and _tomatina_map_nodes != null:
		_attach_tomatina_map_art(_tomatina_art, charge_props, prop_walls)
	elif has_art:
		_tomatina_art.build(self, debris, parked_trucks, truck, charge_props)
		_paint_tomatina_village(_tomatina_art, charge_props, prop_walls, _tomatina_art.prop_placements)
	if _tomatina_map_nodes != null and not _tomatina_map_nodes.is_inside_tree():
		_tomatina_map_nodes.free()
		_tomatina_map_nodes = null
	# The production layout retains the entrance and arrival sequence.
	if TomatinaMap.uses_festival_entrance():
		_tomatina_entrance = preload("res://scripts/tomatina_entrance.gd").new()
		_tomatina_entrance.name = "FestivalEntrance"
		add_child(_tomatina_entrance)
		_tomatina_entrance.build(self)
	# Their boxes join `_walls` here, at the same point on every peer.
	_victims = TomatinaVictims.new()
	_victims.name = "FestivalVictims"
	_victims.world = self
	add_child(_victims)
	_victims.wake_chance = _victims.luxury_chance
	_victims.build(_tomatina_art if has_art else null)
	_tomatina_art.aftermath_nodes.append(_victims)
	_ensure_floor_items()
	if not TomatinaMap.safe_rooms().is_empty():
		_refuge_survivors = RefugeSurvivors.new()
		_refuge_survivors.name = "RefugeSurvivors"
		_refuge_survivors.world = self
		add_child(_refuge_survivors)
	for room in TomatinaMap.safe_rooms().size():
		var refuge := TomatinaRefuge.new()
		refuge.name = "Refuge%d" % room
		add_child(refuge)
		refuge.build(TomatinaMap.safe_rooms()[room], room)
		_register_paint_surfaces(refuge)
		_refuge_doors.append_array(refuge.doors)
		_build_refuge_shower(room)
		_refuge_survivors.build_room(TomatinaMap.safe_rooms()[room], room)
	_build_tomatina_route_signs()
	_fire_truck_zone = TomatinaMap.fire_truck_zone()
	_plaza_rect = TomatinaMap.plaza_rect()
	_boss_entrance = load("res://scripts/press_king_entrance.gd").new()
	add_child(_boss_entrance)
	_boss_entrance.configure(self)
	_register_paint_surfaces(_boss_entrance)
	var siren := TomatinaMap.at_cell(TomatinaMap.siren_cell())
	# Siren is the walkable activation marker. The actual pump stands on
	# SirenColumn, one grid cell behind it in the authored plaza.
	var pump_at := siren
	_siren_zone = Rect2(Vector2(siren.x, siren.z) - Vector2.ONE * 1.7, Vector2.ONE * 3.4)
	for box in prop_walls:
		if box.name == "SirenColumn":
			pump_at = TomatinaMapProp.generator_at(box)
			(prop_walls[box] as Node).set_meta(&"sauce_pass_through", true)
			var apron := Vector2(pump_at.x, pump_at.z).move_toward(Vector2(siren.x, siren.z), 1.2)
			_siren_zone = _siren_zone.expand(apron)
			break
	if practice_range:
		_build_zone_marker("Siren", _siren_zone, Color(1.0, 0.74, 0.18, 0.55))
	_truck_arrival = load("res://scripts/fire_truck_arrival.gd").new()
	add_child(_truck_arrival)
	_truck_arrival.configure(self)
	_pump_generator = TomatinaMapProp.GENERATOR.instantiate()
	_pump_generator.name = "PumpGenerator"
	_pump_generator.position = pump_at
	add_child(_pump_generator)
	TomatinaVillageArt.shade_kit(_pump_generator)
	if practice_range:
		_siren_label = Label3D.new()
		_siren_label.position = pump_at + Vector3.UP * 2.4
		_siren_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_siren_label.pixel_size = 0.013
		add_child(_siren_label)
	else:
		# The tank front is at z = 0.66, just above the gauges. The skid
		# starts 35 mm off the ground, leaving room for its rubber feet.
		_siren_label = WorldSign.equipment(_pump_generator, Vector3(0, 1.59, 0.676), 1.29, "발전기 · 가동 중")
		var pads := BoxMesh.new()
		pads.size = Vector3(0.22, 0.05, 1.94)
		for x in [-1.32, 1.32]:
			_hose_part(_pump_generator, pads, _hose_material(Color("292626")), Vector3(x, 0.022, 0))
	_siren_label.text = "발전기"
	_add_mesh_paint(_pump_generator)
	for slot in hose_count():
		_build_hose_stand(slot, hose_reel(slot))
	TomatinaMap.seed_floor(_floor)
	if practice_range:
		_build_range_props()
	else:
		_build_start_marker(TomatinaMap.start_arrow())


## 주차된 차(승합차, 픽업, 토마토 트럭)의 충돌: 상자가 아니라 그 위에 그려진 차 모형의 삼각형
## 그대로다(2026-12-14). 지도의 상자는 모두 3×3.2×6.4 m인데 모형은 높이 2.8~3.0 m에 앞뒤로
## 0.4~0.5 m 짧고, 보닛과 짐칸은 지붕보다 1 m 넘게 낮아서, 그 위에 서면 허공에 떠 있었다.
## 처음에는 차를 길이로 잘라 토막마다 볼록 덩어리로 감쌌는데, 토막 안의 가장 높은 곳이 차 폭
## 전체로 퍼져 모서리와 짐칸 위에서 여전히 최대 2 m 남짓 떠 있었다. 짐을 실은 토마토 트럭 하나가
## 삼각형 3,600개 남짓이라 차 26대면 4만 개쯤이다(움직이지 않는 몸이라 물리 서버가 나무 구조로 찾는다).
## 상자 사전의 높이도 모형의 지붕에 맞춰 줄인다: 차와 벽 사이의 좁은 틈을 메우는 보이지 않는
## 블록(`_fill_narrow_slots`)이 그 높이를 쓴다. 바닥 칸과 길찾기는 상자의 넓이를 그대로 쓴다.
## 돌려주는 점은 (줄인) 상자 가운데 기준 좌표다. 그림 조각이 없으면 빈 배열(상자 그대로).
func _parked_truck_faces(box: Dictionary) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var path: NodePath = box.get("node_path", NodePath())
	if _tomatina_map_nodes == null or path.is_empty():
		return faces
	var prop := _tomatina_map_nodes.get_node_or_null(path)
	if prop == null:
		return faces
	for piece in prop.find_children("*", "", true, false):
		if not piece is TomatinaArtPiece:
			continue
		var mesh := _tomatina_art.kit_mesh(piece.model)
		if mesh == null:
			continue
		if not _van_faces.has(piece.model):
			_van_faces[piece.model] = mesh.get_faces()
		var placement := AuthoredMap.relative_transform(piece, _tomatina_map_nodes)
		faces.append_array(placement * (_van_faces[piece.model] as PackedVector3Array))
	if faces.is_empty():
		return faces
	var top := -INF
	for point in faces:
		top = maxf(top, point.y)
	var size: Vector3 = box["size"]
	var centre: Vector3 = box["position"]
	var bottom := centre.y - size.y * 0.5
	if top > bottom + 0.5 and top < bottom + size.y:
		size.y = top - bottom
		centre.y = bottom + size.y * 0.5
		box["size"] = size
		box["position"] = centre
	# 상자의 바닥 넓이와 밑면 안으로 묶는다: 길찾기와 바닥 칸은 그 넓이를 쓴다. 모형이 상자 옆으로
	# 조금 나가거나(비탈에 기운 차) 땅속으로 들어간 만큼은 눌러 넣는다.
	faces = Transform3D(Basis.IDENTITY, -centre) * faces
	var half := size * 0.5
	for k in faces.size():
		var point := faces[k]
		faces[k] = Vector3(clampf(point.x, -half.x, half.x), maxf(point.y, -half.y),
			clampf(point.z, -half.z, half.z))
	return faces


## 차 모형 이름 -> 그 삼각형들(모형 기준 좌표). 모형마다 한 번만 꺼낸다.
static var _van_faces := {}


var _refuge_shower_sprays: Array[GPUParticles3D] = []


func _build_refuge_shower(room: int) -> void:
	var at := TomatinaMap.refuge_shower_at(room)
	# The model carries a white cross. The wash action appears within reach.
	var spray := WaterSpray.make(100, 0.85, 0.14, Vector2(1.5, 2.1), Vector2(0.72, 1.22))
	spray.name = "RefugeShowerSpray%d" % room
	spray.position = at + Vector3.UP * 2.69
	spray.one_shot = true
	spray.material_override = SHOWER_WATER
	var motion := spray.process_material as ParticleProcessMaterial
	motion.spread = 12.0
	motion.gravity = Vector3.DOWN * 2.4
	add_child(spray)
	_refuge_shower_sprays.append(spray)


func _refuge_shower_in_reach(at: Vector3) -> int:
	for room in _refuge_shower_sprays.size():
		var offset := at - TomatinaMap.refuge_shower_at(room)
		if offset.y >= 0.0 and offset.y <= 2.5 and Vector2(offset.x, offset.z).length_squared() <= 0.9 * 0.9:
			return room
	return -1


func _apply_refuge_shower(peer: int, room: int) -> void:
	if room < 0 or room >= _refuge_shower_sprays.size():
		return
	var shooter: Shooter = _shooters.get(peer)
	if shooter != null and shooter.player.contamination != null:
		# 케첩만이 아니라 묻은 소스 전부(2026-11-28).
		shooter.player.contamination.clear()
	# And the glasses: standing under running water with sauce still on your
	# lenses made no sense. This runs on every peer, so the mask stays in step.
	if shooter != null and shooter.player.visor != null:
		shooter.player.visor.clear()
	if shooter == _local and is_instance_valid(_health_hud):
		_health_hud.notify_action("세척 완료 · 고글과 몸이 깨끗해졌어요", UI.MINT)
	_refuge_shower_sprays[room].restart()
	_refuge_shower_sprays[room].emitting = true


func _prepare_tomatina_signs(signs: Node) -> void:
	if signs != null:
		for stain in signs.find_children("WaymarkSauce", "StaticBody3D", true, false):
			stain.paint_only = true
			stain.lazy_paint = true


func _build_tomatina_route_signs() -> void:
	var signs: Node
	if _tomatina_map_nodes == null:
		signs = TomatinaVillageArt.route_signs()
		_prepare_tomatina_signs(signs)
		add_child(signs)
	elif TomatinaMap.is_production_map():
		signs = _tomatina_map_nodes.get_node_or_null("Art/Signs")
	if signs == null:
		return
	var waymarks := signs.get_node_or_null("PlazaWaymarks")
	if waymarks != null:
		waymarks.reparent(self)
		_register_paint_surfaces(waymarks)
	var landmarks := signs.get_node_or_null("TomatinaRouteLandmarks")
	if landmarks != null:
		landmarks.reparent(self)
		for panel in landmarks.get_children():
			if panel is MeshInstance3D:
				_add_mesh_paint(panel)


func _add_tomatina_supply(box: Dictionary) -> void:
	var size: Vector3 = box["size"]
	_refill_stations.push_back({
		"position": box["position"],
		"facing": Vector3.ZERO,
		"half_footprint": Vector2(size.x, size.z) * 0.5,
		# Tomatoes, so ketchup.
		"sauce": STATION_SAUCES.find(ContaminationGrid.KIND_KETCHUP),
	})


func _add_tomatina_charge_prop(box: Dictionary, wall: StaticBody3D, station: int) -> ChargeProp:
	var prop := ChargeProp.new()
	prop.name = "ChargeProp%d" % _charge_props.size()
	prop.world = self
	prop.index = _charge_props.size()
	prop.wall = wall
	prop.box = box
	prop.truck = TomatinaMap.is_charge_truck(box)
	prop.station = station
	add_child(prop)
	prop.global_position = wall.global_position
	wall.set_meta("charge_breakable", prop)
	_charge_props.append(prop)
	if station >= 0:
		for drop in (8 if prop.truck else 4):
			prop.drop_stations.append(_refill_stations.size())
			_refill_stations.append({
				"active": false, "position": Vector3.ZERO, "prop": prop.index, "drop": drop,
				"sauce": _refill_stations[station].sauce,
			})
	return prop


func _build_charge_prop_navigation() -> void:
	var floor_cells := TomatinaMap.floor_cells()
	var permanent := TomatinaMap.blocked_cells(true, false)
	permanent.merge(TomatinaMap.market_gate_cells())
	for prop in _charge_props:
		if prop.box.get("jumpable", false):
			continue
		for cell: Vector2i in TomatinaMap._box_cells([prop.box] as Array[Dictionary]):
			if floor_cells.has(cell) and not permanent.has(cell):
				prop.nav_cells.append(cell)
				_charge_prop_nav_counts[cell] = _charge_prop_nav_counts.get(cell, 0) + 1


func break_tomatina_prop(prop: ChargeProp, direction: Vector3) -> void:
	if not _is_authority() or prop.broken:
		return
	var drops := _charge_prop_drop_points(prop, direction)
	apply_tomatina_prop_break(prop.index, direction, drops, 0, true)
	if is_instance_valid(_rubble_gate) and _rubble_gate.prop == prop:
		_rubble_gate.finish_break()
	if is_instance_valid(_net) and _net.is_server():
		_net.broadcast_tomatina_prop_break(prop.index, direction, drops)


func _charge_prop_drop_points(prop: ChargeProp, direction: Vector3) -> PackedVector3Array:
	var drops := PackedVector3Array()
	if prop.drop_stations.is_empty():
		return drops
	var centre := prop.global_position
	var half: Vector3 = prop.box.size * 0.5
	var floor_cells := TomatinaMap.floor_cells()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5179 + prop.index
	var ignored: Array[RID] = [prop.wall.get_rid()]
	for slot in prop.slot_fills:
		ignored.append(slot.get_rid())
	for attempt in prop.drop_stations.size() * 10:
		var spread := PI * (0.56 if attempt < prop.drop_stations.size() else 1.0)
		var outward := direction.rotated(Vector3.UP, rng.randf_range(-spread, spread))
		var edge := minf(half.x / maxf(absf(outward.x), 0.001), half.z / maxf(absf(outward.z), 0.001))
		var at := centre + outward * (edge + rng.randf_range(0.55, 1.7))
		if not floor_cells.has(StreetMap.cell_at(at)):
			continue
		at.y = TomatinaMap.ground_height(at) + 0.23
		var from := Vector3(centre.x, TomatinaMap.ground_height(centre) + 0.35, centre.z)
		if not _tomatina_supply_line_clear(from, at + Vector3.UP * 0.12, ignored):
			continue
		var separated := true
		for other in drops:
			if at.distance_squared_to(other) < 0.50 ** 2:
				separated = false
				break
		if separated:
			drops.append(at)
			if drops.size() == prop.drop_stations.size():
				break
	return drops


func _tomatina_supply_line_clear(from: Vector3, to: Vector3, ignored: Array[RID]) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1, ignored)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	while not hit.is_empty() and (hit.collider is MayoPlayer or hit.collider is MayoEnemy):
		var excluded := ray.exclude
		excluded.append(hit.rid)
		ray.exclude = excluded
		hit = space.intersect_ray(ray)
	return hit.is_empty()


func apply_tomatina_prop_break(index: int, direction: Vector3, drops: PackedVector3Array,
		spent: int, animated: bool) -> void:
	if index < 0 or index >= _charge_props.size():
		return
	var prop := _charge_props[index]
	if prop.broken:
		return
	prop.set_intact(false)
	if prop.station >= 0:
		_refill_stations[prop.station].active = false
	for cell in prop.nav_cells:
		_charge_prop_nav_counts[cell] -= 1
		if _charge_prop_nav_counts[cell] == 0:
			_nav.grid.set_point_solid(cell, false)
	prop.set_meta("impact_direction", direction)
	prop.drop_points = drops
	prop.spent = spent
	for drop in drops.size():
		_refill_stations[prop.drop_stations[drop]].position = drops[drop]
	prop.animate_break(direction, animated)


func tomatina_prop_break_state() -> Array:
	var state: Array = []
	for prop in _charge_props:
		if prop.broken:
			state.append([prop.index, prop.get_meta("impact_direction"), prop.drop_points, prop.spent])
	return state


func apply_tomatina_prop_pickup(index: int, drop: int) -> void:
	if index >= 0 and index < _charge_props.size():
		_charge_props[index].consume(drop)


func _consume_tomatina_supply_drop(source: Dictionary) -> void:
	apply_tomatina_prop_pickup(source.prop, source.drop)
	if is_instance_valid(_net) and _net.is_server():
		_net.broadcast_tomatina_prop_pickup(source.prop, source.drop)


## 잔해처럼 여러 번 들이받아야 하는 소품이 한 번 맞고 아직 서 있다. 권한에서만:
## 남은 횟수는 잔해 퀘스트의 큐로 모든 피어에 같은 순서로 간다.
func crack_tomatina_prop(prop: ChargeProp, direction: Vector3) -> void:
	if not _is_authority() or prop.broken or prop.hits_left <= 1:
		return
	var left: int = prop.hits_left - 1
	if is_instance_valid(_rubble_gate) and _rubble_gate.prop == prop:
		_rubble_gate.cracked(left)
	else:
		prop.show_crack(left, direction, true)


func _reset_tomatina_charge_props() -> void:
	for prop in _charge_props:
		if not prop.broken:
			if prop.hits_left < int(prop.box.get("hits", 1)):
				prop.reset()
			continue
		prop.reset()
		if prop.station >= 0:
			_refill_stations[prop.station].active = true
		for cell in prop.nav_cells:
			_charge_prop_nav_counts[cell] += 1
			_nav.grid.set_point_solid(cell, true)


## A flat tinted patch over a rectangle of ground: a sign, not a surface.
## Meshes only -- a strand that crosses it has to reach the floor grid under it.
func _build_zone_marker(marker_name: String, zone: Rect2, color: Color) -> void:
	var marker := MeshInstance3D.new()
	marker.name = marker_name
	var mesh := BoxMesh.new()
	mesh.size = Vector3(zone.size.x, 0.004, zone.size.y)
	marker.mesh = mesh
	marker.position = Vector3(zone.position.x + zone.size.x * 0.5, 0.002,
		zone.position.y + zone.size.y * 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)


## LAVA on the festival map: the stage in the square. A low platform you can
## walk up onto and spray off, built as a contaminable box like everything else,
## so it takes sauce and joins the splat protocol without a special case.
func _build_stage() -> void:
	var size: Vector3 = StreetMap.STAGE_SIZE
	var at: Vector3 = StreetMap.stage_position() + Vector3(0.0, size.y * 0.5, 0.0)
	_create_wall("Stage", at, size, Color("241f2b"))

	# A lip along the front edge so the platform reads as a stage rather than as
	# a block dropped in the square.
	var lip := MeshInstance3D.new()
	lip.name = "StageLip"
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x, size.y * 0.5)
	lip.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("c0392b")
	material.emission_enabled = true
	material.emission = Color("c0392b")
	material.emission_energy_multiplier = 0.8
	lip.material_override = material
	var front := at + Vector3(0.0, 0.0, size.z * 0.5 + 0.02)
	front.y = size.y * 0.75
	lip.look_at_from_position(front, front - Vector3.BACK, Vector3.UP)
	add_child(lip)


## Kodanike torn -- the Citizens' Tower. The one thing on the map tall enough to
## steer by: the promenade is long and every junction looks like the last one,
## so there has to be something visible over the rooftops that says which way
## the square is. It is a landmark, not cover, which is why it is round and thin.
func _build_tower() -> void:
	var radius: float = StreetMap.TOWER_RADIUS
	var height: float = StreetMap.TOWER_HEIGHT
	var at: Vector3 = StreetMap.tower_position()

	var tower := StaticBody3D.new()
	tower.name = "KodanikeTorn"
	tower.position = at + Vector3(0.0, height * 0.5, 0.0)
	add_child(tower)

	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.name = "TowerCollision"
	collision.shape = shape
	tower.add_child(collision)

	var shaft := MeshInstance3D.new()
	shaft.name = "Shaft"
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius * 0.86
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 16
	shaft.mesh = cylinder
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("8d8577")
	stone.roughness = 0.85
	shaft.material_override = stone
	tower.add_child(shaft)

	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = radius * 1.15
	cone.height = radius * 2.2
	cone.radial_segments = 16
	roof.mesh = cone
	roof.position = Vector3(0.0, height * 0.5 + radius * 1.1, 0.0)
	var tiles := StandardMaterial3D.new()
	tiles.albedo_color = Color("7b3b34")
	tiles.roughness = 0.7
	roof.material_override = tiles
	tower.add_child(roof)


func _apply_festival_prop_materials(prop: Node3D) -> void:
	var meshes := prop.find_children("*", "MeshInstance3D", true, false)
	if prop is MeshInstance3D:
		meshes.push_front(prop)
	for node in meshes:
		var instance := node as MeshInstance3D
		if instance.mesh == null:
			continue
		for surface in instance.mesh.get_surface_count():
			var source := instance.get_active_material(surface) as BaseMaterial3D
			if source == null or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var toon: ShaderMaterial = _festival_prop_materials.get(source)
			if toon == null and source.metallic > 0.0:
				toon = PropMetal.from_surface(source)
				_festival_prop_materials[source] = toon
			elif toon == null:
				toon = ShaderMaterial.new()
				toon.resource_name = source.resource_name + " (Cel)"
				toon.shader = FESTIVAL_PROP_SHADER
				toon.set_shader_parameter("BaseColor", source.albedo_color)
				toon.set_shader_parameter("BaseTexture", source.albedo_texture)
				toon.set_shader_parameter("VertexColorWeight", 1.0 if source.vertex_color_use_as_albedo else 0.0)
				_festival_prop_materials[source] = toon
			instance.set_surface_override_material(surface, toon)


## One market stall: a 3 m x 3 m pop-up gazebo, which is what a festival pitch
## actually is. Four legs, a pointed canopy over them, and a serving counter
## across the front -- rather than the solid block that stood here while the
## street was being laid out.
##
## Two parts take sauce and are registered as walls: the **counter**, which is
## the part at the height anything gets sprayed at and the part you can duck
## behind, and the **roof**, which is what catches a shot fired over it. The
## legs are thin and get collision but no grid: a grid per leg would be four
## more masks each a few cells across, for a stain nobody can see.
##
## The counter is waist-high on purpose. A solid box was cover you could hide
## behind completely; a counter is cover you shoot *over*, which is the more
## interesting half of what a market stall is for.
func _create_stall(stall_name: String, box: Dictionary, variant: int,
		use_food_truck: bool) -> void:
	var holder := Node3D.new()
	holder.name = stall_name
	holder.set_meta("food_booth_variant", variant + 1)
	holder.set_meta("is_food_truck", use_food_truck)
	add_child(holder)

	var ground: Vector3 = box["position"]
	ground.y = 0.0
	var facing: Vector3 = box["facing"]
	var across := Vector3(facing.z, 0.0, -facing.x)

	var bays: int = box.get("bays", 1)
	holder.set_meta("stall_bays", bays)
	# A two-bay vendor is two gazebos side by side over one run of counter: the
	# standard catering pitch is one tent over the cooking and a second over the
	# serving, which is why 3 x 6 m is a stock size next to 3 x 3 m.
	var bay: float = StreetMap.stall_metre(StreetMap.STALL_FOOTPRINT_M)
	var eaves: float = StreetMap.stall_metre(StreetMap.STALL_EAVES_M)
	var peak: float = StreetMap.stall_metre(StreetMap.STALL_PEAK_M)
	var counter_high: float = StreetMap.stall_metre(StreetMap.STALL_COUNTER_HEIGHT_M)
	var leg: float = StreetMap.stall_metre(StreetMap.STALL_LEG_M)

	# The counter, along the front edge where the queue stands. Its box comes
	# from `StreetMap` rather than being worked out here, because the router
	# needs the same box -- and two copies of this sum did disagree: this one
	# pushed the counter out by half the stall's *frontage* where it wanted half
	# its *depth*, which is the same number on a single bay and three metres out
	# on a double. The router then routed enemies into counters that were not
	# where it thought they were, and they leaned on them.
	var counter_box: Dictionary = StreetMap.counter_box(box)
	var counter_size: Vector3 = counter_box["size"]
	var counter_at: Vector3 = counter_box["position"]
	counter_at.y = counter_high * 0.5
	var counter := _make_contaminable(holder, "Counter", counter_at, counter_size,
		Color("d8d2c4"), false)
	_walls.push_back(counter)

	# One roof per bay rather than one long one, so a double reads as two tents
	# pushed together, which is what it is.
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color("2f3438")
	frame.roughness = 0.6
	if use_food_truck:
		var truck := FOOD_TRUCK_SCENE.instantiate() as Node3D
		truck.name = "FoodTruck_s1"
		truck.position = ground
		truck.rotation.y = atan2(facing.x, facing.z)
		truck.scale = Vector3.ONE * StreetMap.PROP_SCALE
		truck.add_to_group("food_truck_visual")
		_apply_festival_prop_materials(truck)
		holder.add_child(truck)
	for index in bays:
		var offset := (float(index) - (float(bays) - 1.0) * 0.5) * bay
		var bay_centre := ground + across * offset

		# The supplied Blender assets already include the human-height conversion;
		# apply only the world's extra architecture scale so they match the existing
		# 5.33 m pitch and 5.81 m peak. Blender's -Y frontage imports as local +Z.
		if not use_food_truck:
			var booth := FOOD_BOOTH_SCENES[variant].instantiate() as Node3D
			booth.name = "FoodBooth%d_s%d" % [index, variant + 1]
			booth.position = bay_centre
			booth.rotation.y = atan2(facing.x, facing.z)
			booth.scale = Vector3.ONE * StreetMap.PROP_SCALE
			booth.add_to_group("food_booth_visual")
			_apply_festival_prop_materials(booth)
			holder.add_child(booth)

		# The roof, and the only thing up there: the pointed shape both blocks
		# and stains. It used to be a flat slab at eaves height with a
		# decorative pyramid on top, so a shot arcing over the stall stopped on
		# an invisible ceiling rather than running down the slope you can see.
		var roof := StallRoofScript.new() as StallRoof
		roof.name = "Roof%d" % index
		roof.visible_surface = false
		roof.position = bay_centre + Vector3(0.0, eaves + (peak - eaves) * 0.5, 0.0)
		roof.rotation.y = atan2(facing.x, facing.z) + PI * 0.25
		holder.add_child(roof)
		roof.build(bay * 0.72, peak - eaves, body_cell_size,
			contamination_brush_radius, Color("3fc3d4"))
		_roofs.push_back(roof)

	# Legs down each bay division, so a double gets six rather than four and the
	# span between them stays one tent wide.
	var depth_inset := (bay - leg) * 0.5
	var corner := 0
	for index in bays + 1:
		var offset := (float(index) - float(bays) * 0.5) * bay
		for depth_sign in [-1.0, 1.0]:
			var post := StaticBody3D.new()
			post.name = "Leg%d" % corner
			post.position = ground + across * offset \
				+ facing * (depth_inset * depth_sign) + Vector3(0.0, eaves * 0.5, 0.0)
			holder.add_child(post)

			var post_shape := BoxShape3D.new()
			post_shape.size = Vector3(leg, eaves, leg)
			var post_collision := CollisionShape3D.new()
			post_collision.name = "LegCollision"
			post_collision.shape = post_shape
			post.add_child(post_collision)

			var post_mesh := MeshInstance3D.new()
			post_mesh.name = "LegMesh"
			var post_box := BoxMesh.new()
			post_box.size = post_shape.size
			post_mesh.mesh = post_box
			post_mesh.material_override = frame
			post_mesh.visible = false
			post.add_child(post_mesh)
			corner += 1


## Gives every `ContaminableObject` under `holder` the world's cell and brush and
## adds it to `_walls`, in tree order -- the same on every peer, so the index is
## what a splat on it is sent as.
func _register_paint_surfaces(holder: Node) -> void:
	var stack: Array[Node] = [holder]
	while not stack.is_empty():
		var node: Node = stack.pop_front()
		if node is ContaminableObject:
			(node as ContaminableObject).configure(grid_cell_size, contamination_brush_radius)
			_walls.push_back(node)
			continue
		stack.append_array(node.get_children())


## A sauce-only surface cut from the drawn triangles of every mesh under
## `holder`, for a prop that has no collider of its own: the stain follows the
## model instead of a box around it, and bodies still walk through it.
func _add_mesh_paint(holder: Node3D) -> ContaminableObject:
	var into_holder := holder.global_transform.affine_inverse()
	var points := PackedVector3Array()
	var views: Array[Node] = holder.find_children("*", "MeshInstance3D", true, false)
	if holder is MeshInstance3D:
		views.push_front(holder)
	for view: MeshInstance3D in views:
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		var placement := into_holder * view.global_transform
		points.append_array(placement * view.mesh.get_faces())
	return _mesh_paint_from(points, holder)


## `_add_mesh_paint` on each drawn piece under `root` separately, for art whose
## pieces move on their own (doors that swing, panels that burst off): every
## stain rides on its piece.
func _add_mesh_paint_each(root: Node3D) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if view.get_parent() is MeshInstance3D or view.get_parent() is ContaminableObject:
			continue
		_add_mesh_paint(view)


## The sauce-only surface for `points` (triangles in `parent`'s space), added
## under `parent` and to `_walls` for sync. Null when there are no triangles.
func _mesh_paint_from(points: PackedVector3Array, parent: Node3D) -> ContaminableObject:
	if points.is_empty():
		return null
	var low := Vector3.INF
	var high := -Vector3.INF
	for point in points:
		low = low.min(point)
		high = high.max(point)
	var target = MeshPaintScript.new()
	target.name = "MeshSauce"
	target.position = (low + high) * 0.5
	target.size = (high - low).max(Vector3.ONE * 0.05) + Vector3.ONE * 0.002
	target.triangles = Transform3D(Basis(), -target.position) * points
	target.paint_only = true
	target.lazy_paint = true
	target.collision_layer = CORPSE_LAYER
	target.collision_mask = 0
	target.cell_size = grid_cell_size
	target.brush_radius = contamination_brush_radius
	parent.add_child(target)
	_walls.push_back(target)
	return target


## A `ContaminableObject` under `holder`, sharing the world's cell and brush.
func _make_contaminable(holder: Node3D, part_name: String, at: Vector3,
		size: Vector3, color: Color, visible_surface := true) -> ContaminableObject:
	var part := WallScript.new() as ContaminableObject
	part.name = part_name
	part.position = at
	part.size = size
	part.body_color = color
	part.cell_size = grid_cell_size
	part.brush_radius = contamination_brush_radius
	part.visible_surface = visible_surface
	part.collision_corner_cut = 0.10
	holder.add_child(part)
	return part


## Records a box as somewhere the sauce can be topped up, keyed on the middle
## of its *front face* rather than its centre. A stall is 2.56 m deep, so a
## reach measured from the centre would spend half of itself inside the stall
## and leave a band barely wider than the player to stand in; from the face,
## `refill_reach` means what it says -- how far back from the counter you can
## be served.
##
## Kept as plain data rather than as nodes with Area3Ds: the test is one dot
## product each, and an overlap body would also have to be kept out of the
## strand's way.
##
## **One sauce each.** `sauce` is an index into `STATION_SAUCES`; left out, the
## stalls along a street take them in turn -- mayo, mustard, ketchup -- so all
## three are on every street and which one you carry is where you chose to
## walk. The tutorial's are mayo, the one the lesson is written around.
func _add_refill_station(box: Dictionary, sauce := -1) -> void:
	var size: Vector3 = box["size"]
	var facing: Vector3 = box["facing"]
	var depth: float = size.x if absf(facing.x) > 0.5 else size.z
	if sauce < 0:
		sauce = _refill_stations.size() % STATION_SAUCES.size()
	_refill_stations.push_back({
		"position": box["position"] + facing * (depth * 0.5),
		"facing": facing,
		"sauce": sauce,
	})


## The sketch's red blocks. A chassis that takes sauce like any other surface,
## with a lit display front and a delivery slot under it so it reads as a
## vending machine rather than as a red box -- and so which way it faces is
## obvious from across the street. It dispenses nothing: the sauce is topped up
## at the stalls, and these are scenery until there is something else worth
## handing out.
func _create_vending_machine(machine_name: String, box: Dictionary, visible_surface := true,
		display_color := Color("e2483c")) -> Node3D:
	var holder := Node3D.new()
	holder.name = machine_name
	add_child(holder)

	var size: Vector3 = box["size"]
	var facing: Vector3 = box["facing"]

	var chassis := WallScript.new() as ContaminableObject
	chassis.name = "Chassis"
	chassis.position = box["position"]
	chassis.size = size
	chassis.body_color = Color("23282e")
	chassis.visible_surface = visible_surface
	chassis.cell_size = grid_cell_size
	chassis.brush_radius = contamination_brush_radius
	chassis.collision_corner_cut = 0.10
	holder.add_child(chassis)
	# Registered like any other wall: the splat protocol addresses it by its
	# index here, and nesting it under the holder changes nothing, because
	# `paint_mayo` works in the object's own local space.
	_walls.push_back(chassis)
	if not visible_surface:
		return holder

	# Depth along the facing axis, so the panel can be laid just proud of the
	# front face whichever way the machine is turned.
	var depth: float = size.x if absf(facing.x) > 0.5 else size.z
	var across: float = size.z if absf(facing.x) > 0.5 else size.x

	_add_machine_panel(holder, "Display", box["position"], facing,
		depth, Vector2(across * 0.78, size.y * 0.58), size.y * 0.62,
		display_color, 1.6)
	_add_machine_panel(holder, "Slot", box["position"], facing,
		depth, Vector2(across * 0.6, size.y * 0.1), size.y * 0.2,
		Color("0c0e10"), 0.0)
	return holder


## One flat quad standing 1 cm off the machine's front face. Separate meshes
## rather than children of the chassis: `ContaminableObject` clears its own
## children whenever it rebuilds its grids, which would take these with it.
func _add_machine_panel(holder: Node3D, panel_name: String, machine_position: Vector3,
		facing: Vector3, depth: float, panel_size: Vector2, height: float,
		color: Color, emission: float) -> void:
	var panel := MeshInstance3D.new()
	panel.name = panel_name
	var quad := QuadMesh.new()
	quad.size = panel_size
	panel.mesh = quad

	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	panel.material_override = material

	var at := machine_position + facing * (depth * 0.5 + 0.01)
	at.y = height
	# A QuadMesh's face is its +z, and `look_at` aims -z, so the target is
	# behind the panel: that leaves the printed side turned out to the street.
	panel.look_at_from_position(at, at - facing, Vector3.UP)
	holder.add_child(panel)


## Where the enemies stand at the start, as map pixels -- the same coordinates
## the stalls use, so they can be read off the drawing. Spread up the route so
## the walk north from the start zone runs into them one at a time rather than
## all at once. Adding another is a line.
const ENEMY_SPAWNS := [
	[290, 780],   # the run up from Kalda: the first one you meet
	[270, 420],   # halfway along Karja tänav
	[370, 550],   # waiting in the festival square
]
## On the same opening road, about halfway between the player start and the
## first hamburger/toast group, so it is always the first monster encountered.
const FRY_STALKER_SPAWN := [290, 850]
## A pair flanks each bruiser, this far to either side of it.
##
## **In metres, off the bruiser's own position -- not in map pixels.** The pair
## was originally offset by 18 pixels, which was a few metres when it was
## written and is about ten now: `f4f4061` doubled the promenade and every
## pixel with it. Measuring from the body they flank cannot drift that way.
const TOAST_RUSHER_PAIR_OFFSETS := [-3.0, 3.0]


## Drops the enemies in. They are built after the local player so their speed
## can be set from that player's walk speed rather than from a number here that
## would quietly stop being half of it.
func _build_enemies() -> void:
	if map_kind == MapKind.TEXAS_FAIR:
		_texas_encounters = TexasFairEncounters.new()
		_texas_encounters.name = "FairEncounters"
		_texas_encounters.world = self
		_texas_encounters.fair = _texas_fair
		add_child(_texas_encounters)
		_texas_encounters.build()
		return
	# Built here rather than with the street, because it has to read the props
	# standing on the street as well as the street itself.
	if map_kind == MapKind.FESTIVAL_STREET or map_kind == MapKind.TOMATINA:
		_nav = StreetNav.new()
		_nav.build()
		if not _refuge_doors.is_empty():
			_nav.configure_refuges(_refuge_doors)
		if not _charge_props.is_empty():
			_build_charge_prop_navigation()
	else:
		_nav = null
	var toast_scene := load(MOLDY_TOAST_RUSHER_SCENE_PATH) as PackedScene
	assert(toast_scene != null, "Moldy toast rusher scene was not imported")
	# The tutorial places its own bodies and needs the street to itself: a
	# standing roster would wander into the opening fight, and an enemy list that
	# is partly standing and partly spawned makes the index a splat is addressed
	# by depend on when a peer joined. So it starts empty and the tutorial
	# appends -- which is also why nothing here is ever removed.
	if _tutorial != null and _tutorial.is_enabled():
		_apply_enemy_sight_rings()
		return
	if map_kind == MapKind.TOMATINA:
		if not tomatina_shortcut_open:
			for cell: Vector2i in TomatinaMap.market_gate_cells():
				if _nav.is_walkable(cell):
					_nav.grid.set_point_solid(cell, true)
		var prepared := 0
		var summoned := dynamic_spawns_enabled()
		var roster := TomatinaMap.roster()
		# The grunts the doctor points out as the party walks in stay where
		# they always stood: the opening narration holds them and films them.
		var opening_grunts := {}
		if summoned:
			var gate := TomatinaMap.entrance_position()
			var by_gap: Array = []
			for slot in roster.size():
				if roster[slot][0] != "TOMATO_GRUNT" or roster[slot].size() > 3:
					continue
				var stood := TomatinaMap.at_cell(roster[slot][1])
				if stood.z < gate.z:
					by_gap.push_back([stood.distance_squared_to(gate), slot])
			by_gap.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			for pick in mini(OPENING_GRUNTS, by_gap.size()):
				opening_grunts[int(by_gap[pick][1])] = true
		for slot in roster.size():
			var entry: Array = roster[slot]
			# Summoned as the party goes instead -- see `TomatinaSpawner`.
			if summoned and entry[0] == "TOMATO_GRUNT" and not opening_grunts.has(slot) \
					and entry.size() < 4:
				continue
			var site := TomatinaMap.at_cell(entry[1])
			var tag: Variant = entry[2] if entry.size() > 2 else null
			var deck := TomatinaMap.balcony_deck_height(site) if tag == &"terrace_spitter" else INF
			if deck != INF:
				site.y = deck
			var kind: int = MayoTutorial.KIND_FRESH_GRUNT if opening_grunts.has(slot) \
				else int(TOMATINA_KINDS[entry[0]])
			var index := _add_tomatina_enemy(kind, site)
			var enemy := _enemies[index]
			var leg := TomatinaMap.encounter_at(StreetMap.cell_at(enemy.position))
			enemy.set_meta("encounter", leg)
			if deck != INF:
				enemy.move_speed = 0.0
				enemy.set_meta("balcony_guard", true)
			elif TomatinaMap.BOWLER_TARGETS.has(tag):
				var approach := TomatinaMap.at_cell(TomatinaMap.BOWLER_TARGETS[tag])
				enemy.bowling_lane = Vector3(approach.x - site.x, 0.0, approach.z - site.z).normalized()
				if leg > 0:
					enemy.bowling_windup = 0.85
				enemy.set_meta("bowling_post", tag)
			elif (tag == &"market_ambush" or TomatinaMap.is_truck_ambush(tag)) and TomatinaMap.street_profile_enabled():
				_build_street_breakout(enemy, tag, leg)
			if entry.size() > 2:
				if entry[2] is int:
					enemy.set_meta("alley_ambush", entry[2])
				elif entry[2] == TomatinaMap.ALLEY_REINFORCEMENT:
					enemy.set_meta(TomatinaMap.ALLEY_REINFORCEMENT, true)
			if TomatinaMap.in_rect(_plaza_rect, enemy.position):
				enemy.set_meta("finale_guard", true)
			for ball in enemy.ball_pool:
				ball.set_meta("encounter", leg)
			prepared += 1
			if staged_loading and prepared % LOAD_ENEMY_BATCH == 0:
				await get_tree().process_frame
		if summoned:
			# The stranded vans and the rings around them, before anything
			# that is appended at runtime: their grunts are placed bodies.
			if is_instance_valid(_truck_rescue):
				_truck_rescue.free()
			_truck_rescue = TomatinaTruckRescue.new()
			_truck_rescue.name = "TomatinaTruckRescue"
			_truck_rescue.world = self
			add_child(_truck_rescue)
			_truck_rescue.build()
			if is_instance_valid(_rubble_gate):
				_rubble_gate.free()
			_rubble_gate = TomatinaRubbleGate.new()
			_rubble_gate.name = "TomatinaRubbleGate"
			_rubble_gate.world = self
			add_child(_rubble_gate)
			_rubble_gate.build()
			if is_instance_valid(_lost_items):
				_lost_items.free()
			_lost_items = TomatinaLostItems.new()
			_lost_items.name = "TomatinaLostItems"
			_lost_items.world = self
			add_child(_lost_items)
			_lost_items.build()
			if is_instance_valid(_spawner):
				_spawner.free()
			_spawner = TomatinaSpawner.new()
			_spawner.name = "TomatinaSpawner"
			_spawner.world = self
			add_child(_spawner)
			_spawner.build()
		_apply_enemy_sight_rings()
		rescale_enemies()
		return
	var spawn_points: Array[Vector3] = []
	var fry_spawns: Array[Vector3] = []
	if _festival_street_map != null:
		for marker in _festival_street_map.get_node("EnemySpawns").get_children():
			if marker is Marker3D:
				if marker.name.begins_with("FryStalker"):
					fry_spawns.append(marker.global_position)
				else:
					spawn_points.append(marker.global_position)
	else:
		for spawn in ENEMY_SPAWNS:
			spawn_points.append(StreetMap.from_pixels(spawn[0], spawn[1]))
		fry_spawns.append(StreetMap.from_pixels(FRY_STALKER_SPAWN[0], FRY_STALKER_SPAWN[1]))
	for index in spawn_points.size():
		var enemy := MayoEnemy.new()
		enemy.name = "Enemy%02d_Bruiser" % index
		enemy.authority = _is_authority()
		add_child(enemy)
		enemy.build(body_cell_size, contamination_brush_radius, Color("4d3f6b"))
		enemy.nav = _nav
		if _local != null:
			enemy.match_player_speed(_local.player.walk_speed, enemy_speed_fraction)
		enemy.position = spawn_points[index] + Vector3.UP * enemy.stand_height()
		_register_enemy(enemy)
		for pair_index in TOAST_RUSHER_PAIR_OFFSETS.size():
			var rusher := MayoEnemy.new()
			rusher.name = "Enemy%02d_ToastRusher%d" % [index, pair_index + 1]
			rusher.authority = _is_authority()
			add_child(rusher)
			rusher.build_moldy_toast_rusher(body_cell_size,
				contamination_brush_radius, toast_scene)
			rusher.nav = _nav
			if _local != null:
				rusher.match_player_speed(_local.player.walk_speed,
					toast_rusher_speed_fraction)
			rusher.position = enemy.position \
				+ Vector3(TOAST_RUSHER_PAIR_OFFSETS[pair_index], 0.0, 0.0)
			rusher.position.y = rusher.stand_height()
			_register_enemy(rusher)
	for spawn in fry_spawns:
		var fry_stalker := MayoEnemy.new()
		fry_stalker.name = "Enemy_FryStalker"
		fry_stalker.authority = _is_authority()
		add_child(fry_stalker)
		fry_stalker.build_fry_stalker(body_cell_size, contamination_brush_radius)
		fry_stalker.nav = _nav
		if _local != null:
			fry_stalker.match_player_speed(_local.player.walk_speed,
				fry_stalker_speed_fraction)
		fry_stalker.position = spawn + Vector3.UP * fry_stalker.stand_height()
		_register_enemy(fry_stalker)
	_apply_enemy_sight_rings()
	# Scale them to the party that exists now. Offline that is one player and
	# the multiplier is 1, so a solo game is untouched.
	rescale_enemies()


## One step of the fight, on the authority: every enemy walks, and whatever it
## reached gets hurt. Clients run none of this -- their enemies are placed by
## the state packet, like their players.
# ---------------------------------------------------------------------------
# The tutorial's connection points
#
# The sequence itself lives in `scripts/tutorial.gd`. Everything here is a thin
# way in to something the world already did -- spawning a body, painting the
# floor, sending a message -- so that the opening stretch is ordering rather than
# a second set of systems.
# ---------------------------------------------------------------------------

## Built before the enemies, because whether it is running decides whether the
## street's standing roster is placed.
##
## Two ways to switch it off, and either is enough: `tutorial_enabled` on this
## world, which a scene embedding `main.tscn` sets in its own scene file, and
## `MayoTutorial.disabled`, which is process-wide and is what the headless probes
## use because they have no scene file to override anything in.
func _build_tutorial() -> void:
	if map_kind != MapKind.TUTORIAL_RECTANGLE:
		return
	_tutorial_course.seed_floor(_floor)
	if not tutorial_enabled or MayoTutorial.disabled:
		_tutorial_course.open_everything()
		return
	show_key_legend = false
	_tutorial = TutorialScript.new() as MayoTutorial
	_tutorial.world = self
	_tutorial.course = _tutorial_course
	add_child(_tutorial)
	_tutorial.choose_station(_refill_stations)
	_local.sauce = 0.0
	_tutorial_hud = TutorialHudScript.new() as MayoTutorialHud
	_tutorial_hud.world = self
	_tutorial_hud.tutorial = _tutorial
	_tutorial_hud.set_frame(_view_layout)
	_hud_layer.add_child(_tutorial_hud)


## The sequence, for the HUD and for the probes. Null when it is switched off.
func tutorial() -> MayoTutorial:
	return _tutorial


## Whether this world summons its grunts as the party goes. The node-edited map
## keeps the bodies somebody placed on it by hand.
func dynamic_spawns_enabled() -> bool:
	return tomatina_dynamic_spawns and map_kind == MapKind.TOMATINA and not practice_range \
		and TomatinaMap.uses_festival_entrance()


## Takes a summoned body out of the fight without killing it: no burst, no
## drop, no credit. It goes under the floor first, which is how every peer
## tells this from a death -- see `apply_enemy_state`.
func retire_tomatina_enemy(index: int) -> void:
	var enemy := _enemies[index]
	_healing_deaths[index] = true
	enemy.set_meta("kill_finished", true)
	enemy.hurt_by = 0
	enemy.global_position = Vector3(enemy.global_position.x, RETIRED_ENEMY_DEPTH, enemy.global_position.z)
	enemy.health = 0.0
	if is_instance_valid(_texas_encounters):
		_texas_encounters.hide_enemy(enemy, index, false)
		if _is_authority() and is_instance_valid(_net):
			_net.retire_fair_enemy(index)
	else:
		enemy.vanish()


## Adds one body the tutorial asked for and returns its index in the enemy list,
## or -1. **Append only**: the index is how the state packet and the splat batch
## address a body, so nothing is ever taken out of the middle of the list.
##
## On the authority this also tells every peer to append the same body, and
## remembers it so a peer joining later can be caught up in the same order.
func tutorial_spawn_enemy(kind: int, at: Vector3) -> int:
	if kind == MayoTutorial.KIND_TOMATO_GRUNT and dynamic_spawns_enabled() \
			and _tomatina_kills < OVERRIPE_AFTER_KILLS:
		kind = MayoTutorial.KIND_FRESH_GRUNT
	var index := tutorial_add_enemy(kind, at)
	if index < 0 or not _is_authority():
		return index
	_tutorial_spawned.push_back([kind, at])
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tutorial_enemy(kind, at)
	return index


## Everyone's side of that: build the body and append it. The same call on every
## peer in the same order, so index 3 is the same monster everywhere.
func tutorial_add_enemy(kind: int, at: Vector3) -> int:
	if map_kind == MapKind.TEXAS_FAIR:
		if not is_instance_valid(_texas_encounters) or not TexasFairEncounters.is_fair_kind(kind):
			return -1
		var fair_enemy := _texas_encounters.add_enemy(kind, at)
		if fair_enemy == null:
			return -1
		_register_enemy(fair_enemy)
		fair_enemy.show_sight_rings = show_enemy_sight
		if _is_authority() and fair_enemy.grade == MayoEnemy.Grade.HEAVY:
			fair_enemy.max_health = heavy_health_for(fair_enemy.solo_health, party_size())
			fair_enemy.health = fair_enemy.max_health
		return _enemies.size() - 1
	if TexasFairEncounters.is_fair_kind(kind):
		return -1
	if kind >= MayoTutorial.KIND_TOMATO_GRUNT:
		var tomato_index := _add_tomatina_enemy(kind, at)
		if tomato_index >= 0:
			# A body spawned at runtime was spawned *at* somebody: the horde
			# comes in from the plaza's far edges, and a plaza is wider than a
			# grunt's ordinary sight. Same figures the tutorial gives its spawns.
			var spawned := _enemies[tomato_index]
			spawned.sight_range = 90.0
			spawned.give_up_range = 120.0
			spawned.horde_alert = true
			spawned.set_meta("horde", true)
			# This body only: walking every body for each one spawned was a
			# square's worth of work across a horde, for a flag and a rescale
			# that only ever touch heavies.
			spawned.show_sight_rings = show_enemy_sight
			if spawned.grade == MayoEnemy.Grade.HEAVY:
				rescale_enemies()
			# The festival's tomatoes turn where they lie: every body that
			# arrives mid-fight does it in a puff of smoke.
			if is_instance_valid(_spawner) and _stage_input_enabled and kind != MayoTutorial.KIND_PRESS_KING:
				_spawner.show_poof(spawned.global_position)
		return tomato_index
	var enemy := MayoEnemy.new()
	enemy.authority = _is_authority()
	add_child(enemy)
	if kind == MayoTutorial.KIND_SCARECROW:
		enemy.name = "Tutorial%02d_Scarecrow" % _enemies.size()
		enemy.build_tomato_grunt(body_cell_size, contamination_brush_radius)
		_make_range_dummy(enemy)
	elif kind == MayoTutorial.KIND_BRUISER or kind == MayoTutorial.KIND_STALE_BURGER:
		enemy.name = "Tutorial%02d_Bruiser" % _enemies.size()
		enemy.build(body_cell_size, contamination_brush_radius, Color("4d3f6b"))
		if _local != null:
			enemy.match_player_speed(_local.player.walk_speed, enemy_speed_fraction)
		enemy.sight_range = 90.0
		enemy.give_up_range = 120.0
	else:
		var toast_scene := load(MOLDY_TOAST_RUSHER_SCENE_PATH) as PackedScene
		if toast_scene == null:
			enemy.queue_free()
			return -1
		enemy.name = "Tutorial%02d_ToastRusher" % _enemies.size()
		enemy.build_moldy_toast_rusher(body_cell_size, contamination_brush_radius,
			toast_scene)
		if _local != null:
			enemy.match_player_speed(_local.player.walk_speed, 0.65)
		enemy.sight_range = 90.0
		enemy.give_up_range = 120.0
	enemy.nav = _nav
	# 높이는 토스터 위나 공중에서 나오는 몸에만 쓰인다.
	enemy.position = at + Vector3.UP * enemy.stand_height()
	if kind < 0 and _local != null:
		MayoTutorial.prepare_body(enemy, kind, at, _local.player.walk_speed)
	_register_enemy(enemy)
	if _tutorial != null:
		_tutorial.body_added(_enemies.size() - 1, kind, at)
	_apply_enemy_sight_rings()
	# A heavy arriving is scaled to the party that is here to meet it, by the same
	# pass a joining player triggers.
	rescale_enemies()
	return _enemies.size() - 1


## Everything the tutorial has spawned, for a peer that joined late.
func tutorial_spawned() -> Array:
	return _tutorial_spawned


# ---------------------------------------------------------------------------
# La Tomatina
# ---------------------------------------------------------------------------

## Which burst a grunt is dealt: mostly small, some medium, a few large -- the
## large one is the overripe tomato, and it looks it. **A pure function of the
## body's index and the map's seed**, so every peer deals the same card to
## body N and a client can throw body N's fragments without being told how far.
## `fresh` leaves the overripe card out and keeps the other two in proportion.
func _deal_grunt_burst(index: int, fresh := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = TomatinaMap.SEED ^ (index * 0x9E3779B1)
	var roll := rng.randf() * (0.78 if fresh else 1.0)
	if roll < 0.50:
		return {"tier": 0, "radius": rng.randf_range(1.2, 2.0)}
	if roll < 0.78:
		return {"tier": 1, "radius": rng.randf_range(2.5, 3.5)}
	return {"tier": 2, "radius": rng.randf_range(5.0, 6.5)}


## One stage 2 body, built and appended: the roster at build and the horde at
## runtime come through here, so a body's index decides the same things on
## every peer. A bowler brings its balls with it, appended straight after it.
## Returns the body's index, or -1 for a kind this stage does not have.
## Every body joins `_enemies` through here, so what has to hold across all
## of them is kept in one place. Today that is one thing: a bowled tomato
## rolls *through* the other bodies, not into them. The ball and every other
## enemy are collision exceptions to each other, both ways, so a grunt in the
## lane neither stops the ball nor is shoved by it, and the ball is not a
## wall a grunt walks into. Both ways, because an exception is one-sided: a
## ball that ignores the grunt is still a thing the grunt's own step hits.
func _register_enemy(enemy: MayoEnemy) -> void:
	var is_ball := enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL
	for other in _enemies if is_ball else _bowled_tomatoes:
		if not is_instance_valid(other):
			continue
		enemy.add_collision_exception_with(other)
		other.add_collision_exception_with(enemy)
	if is_ball:
		_bowled_tomatoes.append(enemy)
	var index := _enemies.size()
	enemy.roster_index = index
	_enemies.push_back(enemy)
	if is_instance_valid(_tomatina_sectors):
		_tomatina_sectors.register_enemy(enemy)
	_largest_enemy_radius = maxf(_largest_enemy_radius, enemy.radius)
	if map_kind == MapKind.TOMATINA:
		_active_tomatina_enemies[index] = true
		_active_tomatina_order_dirty = true
		if not is_ball:
			enemy.defeated.connect(_queue_healing_drop.bind(index))
			enemy.defeated.connect(_count_tomatina_kill.bind(index))
			enemy.defeated.connect(_note_lost_item_kill.bind(index))
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
			enemy.simulation_wake_requested.connect(_wake_tomatina_enemy.bind(index))
	elif is_instance_valid(_texas_encounters):
		_texas_encounters.active_enemies.append(index)
		enemy.defeated.connect(_texas_encounters.enemy_defeated.bind(enemy, index), CONNECT_DEFERRED)
	if _blast_grid_built and _blast_grid_in_tick:
		_update_blast_cell(index, enemy.global_position)


# Roster slots stay stable for network snapshots, including after a kill.
func _enemy_index(enemy: MayoEnemy) -> int:
	var index := enemy.roster_index
	if index >= 0 and index < _enemies.size() and _enemies[index] == enemy:
		return index
	return _enemies.find(enemy)


func _add_tomatina_enemy(kind: int, at: Vector3) -> int:
	var index := _enemies.size()
	var enemy: MayoEnemy = PressKing.new() if kind == MayoTutorial.KIND_PRESS_KING else MayoEnemy.new()
	enemy.authority = _is_authority()
	add_child(enemy)
	var speed_fraction := 1.0
	match kind:
		MayoTutorial.KIND_TOMATO_GRUNT, MayoTutorial.KIND_FRESH_GRUNT:
			var deal := _deal_grunt_burst(index, kind == MayoTutorial.KIND_FRESH_GRUNT)
			enemy.name = "Tomatina%02d_Grunt" % index
			# Keep cosmetics deterministic across peers and independent of burst rolls.
			var appearance := hash(Vector2i(TomatinaMap.SEED, index)) % MayoEnemy.TomatinaEnemyRig.GRUNTS.size()
			enemy.build_tomato_grunt(body_cell_size, contamination_brush_radius, int(deal["tier"]), appearance)
			enemy.burst_radius = float(deal["radius"])
			speed_fraction = 1.15
		MayoTutorial.KIND_TOMATO_BRUTE:
			enemy.name = "Tomatina%02d_Brute" % index
			enemy.build_tomato_brute(body_cell_size, contamination_brush_radius)
			enemy.burst_radius = 6.0
			enemy.trampled.connect(_on_grunt_trampled.bind(enemy))
			speed_fraction = 0.75
		MayoTutorial.KIND_BOWLING_TOMATO:
			enemy.name = "Tomatina%02d_Bowler" % index
			enemy.build_bowling_tomato(body_cell_size, contamination_brush_radius)
			speed_fraction = 0.0
		MayoTutorial.KIND_KETCHUP_SPITTER:
			enemy.name = "Tomatina%02d_Spitter" % index
			enemy.build_ketchup_spitter(body_cell_size, contamination_brush_radius)
			enemy.burst_radius = 3.0
			speed_fraction = 0.6
		MayoTutorial.KIND_CAPRESE_CRAWLER:
			enemy.name = "Tomatina%02d_Crawler" % index
			enemy.build_caprese_crawler(body_cell_size, contamination_brush_radius)
			enemy.burst_radius = 3.0
			speed_fraction = 0.85
		MayoTutorial.KIND_PRESS_KING:
			_press_king = enemy as PressKing
			enemy.name = "PressKing"
			_press_king.arena = _plaza_rect
			_press_king.exposure_seconds = 10.0 if party_size() == 1 else PressKing.OPEN_SECONDS
			_press_king.build_press_king(body_cell_size, contamination_brush_radius)
			if _local != null:
				_press_king.configure_combat_speed(_local.player.walk_speed, toast_rusher_speed_fraction)
			_press_king.slam_hit.connect(_damage_player)
			_press_king.lob_warning.connect(_warn_press_king_lob)
			_press_king.lob_release.connect(_launch_press_king_lob)
			_press_king.roared.connect(_queue_press_king_wave)
			enemy.burst_radius = 4.6
		_:
			enemy.queue_free()
			return -1
	if _local != null and kind != MayoTutorial.KIND_PRESS_KING:
		enemy.match_player_speed(_local.player.walk_speed, speed_fraction)
	enemy.nav = _nav
	enemy.staged_senses = true
	enemy.sense_left = float(index % 6) / 60.0
	enemy.repath_interval += float(index % 7) * 0.022
	enemy.special_warning.connect(_on_special_warning)
	if is_instance_valid(play_support):
		enemy.attack_permission = play_support.request_special
		enemy.contact_permission = play_support.request_contact
	enemy.position = at + Vector3.UP * enemy.stand_height()
	if kind == MayoTutorial.KIND_PRESS_KING:
		enemy.facing_yaw = TomatinaMap.PRESS_KING_YAW
		enemy.rotation.y = enemy.facing_yaw
		if is_instance_valid(_boss_entrance) and _boss_entrance.played:
			_press_king._set_act(PressKing.Act.IDLE)
			enemy.facing_yaw = PressKing.ENTRANCE_YAW
			enemy.rotation.y = enemy.facing_yaw
			if _boss_entrance.active:
				enemy.hide()
	else:
		# 가만히 선 몸은 알아채기 전까지 돌지 않는다. 방향을 주지 않으면 전부
		# 북쪽(플레이어가 걸어가는 쪽)을 봐서 다가오는 일행에게 등만 보인다.
		# 번호와 맵 시드로 정하므로 모든 피어가 같은 방향을 낸다. 증원과 트럭
		# 무리는 이 뒤에 자기 방향을 다시 넣는다.
		var facing_rng := RandomNumberGenerator.new()
		facing_rng.seed = TomatinaMap.SEED ^ (index * 0x85EBCA6B) ^ 0x5FAC1E
		enemy.facing_yaw = facing_rng.randf_range(-PI, PI)
		enemy.rotation.y = enemy.facing_yaw
	_register_enemy(enemy)
	if kind == MayoTutorial.KIND_BOWLING_TOMATO:
		for ball_index in MayoEnemy.BALLS_PER_BOWLER:
			var ball := MayoEnemy.new()
			ball.name = "Tomatina%02d_Ball%d" % [index, ball_index]
			ball.authority = _is_authority()
			add_child(ball)
			ball.build_tomato_ball(body_cell_size, contamination_brush_radius, enemy)
			if _floor.terrain_height.is_valid():
				ball.terrain_height = _floor.terrain_height
				ball.floor_snap_length = 0.3
			ball.burst_radius = 1.5
			ball.position = MayoEnemy.BALL_PARK
			enemy.ball_pool.push_back(ball)
			_register_enemy(ball)
	return index


## A tomato going off. Authority only, and like the ketchup burst it rides
## roads that exist: the floor splats and the body splats go down the splat
## batch, and the fragments are thrown locally by whoever sees the death.
##
## **Splash.** Juice on the floor, on the bodies near it, and on the glasses of
## anyone close enough -- which is what makes killing one at arm's length a
## mistake you can see yourself making. The tomatoes it lands on are hurt by
## it too, `tomato_burst_damage` each, flat out to the rim: a body it kills
## bursts in turn, so a tight pack goes off like a string of them. Players
## only get the sauce. Thin on the floor, because ketchup is never slippery;
## a burst in a crowd is a stain you run through, not a trap you laid.
##
## **The overripe one is a blast, not a splash.** It deals
## `overripe_burst_damage` to the tomatoes in its radius in one hit, and it
## hurts and throws the players in there as well -- it has warned everybody
## for `OVERRIPE_BURST_DELAY`, and a wall is cover from it for either side.
## `shooter` is whoever earned the kill that set it off, credited for what
## the splash kills as well; null for a burst nobody owns, like a bowled
## tomato meeting its wall.
func _burst_tomato(enemy: MayoEnemy, centre := Vector3.INF, shooter: Shooter = null) -> void:
	var radius := enemy.burst_radius
	if radius <= 0.0:
		return
	if centre == Vector3.INF:
		centre = enemy.global_position
	_cut_cheese_by_blast(centre, radius)
	var wanted := mini(int(round(TOMATO_SPLATS_PER_M2 * PI * radius * radius)),
		TOMATO_BURST_SPLAT_CAP)
	var count := mini(wanted, _burst_ground_budget)
	_burst_ground_budget -= count
	for _index in count:
		var angle := _tomato_rng.randf_range(0.0, TAU)
		var reach := sqrt(_tomato_rng.randf()) * radius
		var at := centre + Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
		if _blast_grid_in_tick:
			_burst_floor_points.append(at)
		else:
			_paint_burst_floor_splat(at)
	var overripe := _is_overripe(enemy)
	_splash_enemies(centre, radius,
		overripe_burst_damage if overripe else tomato_burst_damage, shooter, enemy, overripe)
	if overripe:
		_blast_players(centre, radius, 0.0, overripe_burst_player_health_share)
	var stains_from := _pending_splats.size()
	if _stains_players_here(shooter):
		for other_shooter in _shooters.values():
			var player: MayoPlayer = other_shooter.player
			if not is_instance_valid(player):
				continue
			if player.global_position.distance_to(centre) > radius or not _tomato_blast_reaches(centre, player):
				continue
			_coat_player_splash(player, centre)
	_share_player_stains(stains_from, shooter)
	_blast_fragments(centre, radius)


## An explosion resolves damage and effects immediately. Spread its floor
## stamps across physics ticks and cap their total across catch-up ticks
## before a single draw. Send each stamp when the floor applies it.
func _flush_burst_floor(frame_left := TOMATO_BURST_PAINT_PER_TICK) -> int:
	if _burst_floor_points.is_empty() or frame_left <= 0:
		return 0
	var count := mini(mini(frame_left, TOMATO_BURST_PAINT_PER_TICK), _burst_floor_points.size() - _burst_floor_next)
	var end := _burst_floor_next + count
	for index in range(_burst_floor_next, end):
		_paint_burst_floor_splat(_burst_floor_points[index])
	if end == _burst_floor_points.size():
		_burst_floor_points.clear()
		_burst_floor_next = 0
	elif end >= TOMATO_BURST_TICK_CAP * 4:
		_burst_floor_points = _burst_floor_points.slice(end)
		_burst_floor_next = 0
	else:
		_burst_floor_next = end
	return count


## Damage lands at once; the sauce on the bodies follows over the next ticks.
## One that has burst since has nothing left to paint. A lit fuse still shows.
func _flush_burst_body_stains() -> void:
	var painted := 0
	var next := 0
	while next < _burst_body_stains.size() and painted < BODY_STAINS_PER_TICK:
		var stain := _burst_body_stains[next]
		next += 1
		if not is_instance_valid(stain[0]):
			continue
		var enemy: MayoEnemy = stain[0]
		if enemy.vanished and not _overripe_bursts.has(enemy):
			continue
		_stain_body_with_sauce(enemy, stain[1], stain[2])
		painted += 1
	if next > 0:
		_burst_body_stains = _burst_body_stains.slice(next)


func _paint_burst_floor_splat(at: Vector3) -> void:
	var cell := _floor.paint_mayo(at, -1, ContaminationGrid.KIND_KETCHUP)
	if cell.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_FLOOR, ContaminationGrid.KIND_KETCHUP), -1, cell.x, cell.y]))


## Juice landing on bodies: every tomato inside `radius` of `centre`, `source`
## excepted, is stained and takes `damage`, flat to the rim. Dealt the way the
## ketchup blast deals it: through the strand's door, one notional hit at a
## time, so a body the splash kills flinches, turns and topples like one the
## stream killed, and then bursts in turn. A bowled tomato shrugs it off in
## there, as it shrugs off the stream. `shooter` is credited for the kills;
## null for a splash nobody owns. A negative sauce uses the tomato effects.
func _splash_enemies(centre: Vector3, radius: float, damage: float, shooter: Shooter,
		source: MayoEnemy = null, single_blast := false, sauce := -1) -> void:
	for other in _blast_candidates(centre, radius):
		if other == source or not is_instance_valid(other) or other.vanished \
				or other.get_meta(&"tomatina_suspended", false):
			continue
		if other.hidden_in_breakout:
			continue
		var distance_sq := other.global_position.distance_squared_to(centre)
		if distance_sq > radius * radius:
			continue
		if single_blast and map_kind == MapKind.TOMATINA and not _tomato_blast_reaches(centre, other):
			continue
		var stain := sauce if sauce >= 0 else ContaminationGrid.KIND_KETCHUP
		if _blast_grid_in_tick:
			_burst_body_stains.append([other, centre, stain])
		else:
			_stain_body_with_sauce(other, centre, stain)
		if damage <= 0.0 or not other.is_alive():
			continue
		# A blast knocks a brute out of its charge, so what it tramples must not.
		if source != null and source.get_meta(TRAMPLED_BY, 0) == other.get_instance_id():
			continue
		# **A burst's juice takes a moment to arrive**, longer the further out
		# the body stands. It is what makes a chain read as one going off after
		# another rather than as a crowd deleted in a frame: every tomato this
		# kills bursts when it is reached, and its own juice then travels too.
		# A blast -- thrown, or overripe -- lands at once; it has had its fuse.
		if not single_blast and source != null and chain_burst_delay > 0.0:
			var along := sqrt(distance_sq) / maxf(radius, 0.01)
			_splash_ripples.push_back({"enemy": other, "centre": centre, "damage": damage,
				"peer": shooter.peer_id if shooter != null else -1,
				"sauce": sauce,
				"left": lerpf(CHAIN_BURST_MIN_DELAY, maxf(chain_burst_delay, CHAIN_BURST_MIN_DELAY), along)})
			continue
		_splash_enemy(other, centre, damage, shooter, single_blast, sauce)


## The splash landing on one body: the damage, the throw, the hit everyone sees,
## and the burst in turn if that was what killed it.
func _splash_enemy(other: MayoEnemy, centre: Vector3, damage: float, shooter: Shooter,
		single_blast: bool, sauce: int) -> void:
	var crossed_before := other._flinch_crossed
	if shooter != null:
		_credit_hit(other, shooter)
	else:
		other.hurt_by = 0
	if single_blast:
		other.take_sauce_hit(centre, damage)
	else:
		var hits := maxi(1, int(round(damage / maxf(other.sauce_damage_per_hit, 0.001))))
		if map_kind == MapKind.TOMATINA and not other is PressKing:
			other.take_sauce_hit(centre, hits * other.sauce_damage_per_hit)
		else:
			for _hit in hits:
				if not other.is_alive():
					break
				other.take_sauce_hit(centre)
	# Whatever the blast hurt is thrown back from it and shows the hit.
	other.take_blast(centre, blast_knockback_speed)
	_broadcast_blast_hit(other, sauce)
	if not other.is_alive():
		if is_instance_valid(play_support) and shooter != null:
			play_support.note_chain(shooter.peer_id)
		_broadcast_enemy_shake(other, kill_shake_degrees, kill_shake_seconds, 2, sauce)
		_finish_tomato_kill(other, shooter)
	elif other._flinch_crossed > crossed_before:
		_broadcast_enemy_shake(other, flinch_shake_degrees, flinch_shake_seconds, 1, sauce)


## Runs the travelling juice down and lands what has arrived. Authority only.
## Bodies a landing kills burst here and queue their own, which is the chain.
func _advance_splash_ripples(delta: float) -> void:
	if _splash_ripples.is_empty():
		return
	var due: Array = []
	var waiting: Array = []
	for ripple: Dictionary in _splash_ripples:
		var other: MayoEnemy = ripple.enemy
		if not is_instance_valid(other) or not other.is_alive():
			continue
		ripple.left -= delta
		if ripple.left > 0.0:
			waiting.push_back(ripple)
		else:
			due.push_back(ripple)
	_splash_ripples = waiting
	var processed := 0
	for ripple: Dictionary in due:
		var other: MayoEnemy = ripple.enemy
		if not is_instance_valid(other) or not other.is_alive():
			continue
		var plaza := _blast_grid_in_tick and _horde_spawned
		if map_kind == MapKind.TOMATINA and (processed >= 48 or (plaza and _plaza_ripples_left <= 0)):
			_splash_ripples.push_back(ripple)
			continue
		if plaza:
			_plaza_ripples_left -= 1
		processed += 1
		_splash_enemy(other, ripple.centre, ripple.damage, _shooters.get(ripple.peer), false, ripple.sauce)


## A blast reaching the party. Every standing player inside `radius` of `at`
## is hurt and thrown back from it, whoever set it off: `damage` at the
## centre, falling to about a quarter of it at the rim. On the Tomatina
## streets a wall between the blast and the player is cover, as it is for the
## tomatoes -- see `_tomato_blast_reaches`.
## `health_share`, when given, replaces `damage`: that fraction of each victim's
## maximum health, flat across the radius.
func _blast_players(at: Vector3, radius: float, damage: float, health_share := 0.0,
		sauce := -1) -> void:
	var damaging := damage > 0.0 or health_share > 0.0
	if (not damaging and sauce < 0) or radius <= 0.0:
		return
	for shooter: Shooter in _shooters.values():
		var player := shooter.player
		if not is_instance_valid(player) or player.state == MayoPlayer.State.DEAD:
			continue
		var gap := player.global_position - at
		var distance := gap.length()
		if distance > radius:
			continue
		if map_kind == MapKind.TOMATINA and not _tomato_blast_reaches(at, player):
			continue
		if sauce >= 0:
			_stain_player_torso(player, at, sauce)
		if not damaging:
			continue
		var strength := 1.0 - distance / radius
		player.apply_enemy_impact(gap, 5.0 * strength, 1.8 * strength)
		if health_share > 0.0:
			_damage_player(player, player.max_health * health_share)
		else:
			_damage_player(player, damage * lerpf(0.27, 1.0, strength))


func _is_overripe(enemy: MayoEnemy) -> bool:
	return enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT and enemy.burst_tier >= 2


func _prime_nearby_overripe(enemy: MayoEnemy, targets: Array) -> bool:
	if not enemy.authority or not enemy.is_alive() or enemy._player_detection_blocked or enemy.tutorial_trapped:
		return false
	var at := enemy.global_position
	for player: MayoPlayer in targets:
		if not is_instance_valid(player) or player.state == MayoPlayer.State.DEAD:
			continue
		if at.distance_squared_to(player.global_position) > enemy.burst_radius * enemy.burst_radius:
			continue
		if not _tomato_blast_reaches(at, player):
			continue
		enemy.hurt_by = 0
		if enemy.take_sauce_hit(Vector3.INF, enemy.health):
			_finish_tomato_kill(enemy, null)
			return true
	return false


func _paint_crawl_trail(enemy: MayoEnemy, previous: Vector3) -> void:
	if not enemy.has_walk_support() or not enemy.is_alive() or enemy.undying:
		return
	var travel := enemy.global_position - previous
	travel.y = 0.0
	var distance := travel.length()
	if distance < 0.001 or distance > enemy.radius:
		return
	var spacing := _floor.brush_radius * 1.8
	enemy.crawl_trail_distance += distance
	if enemy.crawl_trail_distance < spacing:
		return
	enemy.crawl_trail_distance = fmod(enemy.crawl_trail_distance, spacing)
	# Stamp inside the trailing edge, using the same directional brush on peers.
	var at := enemy.global_position - travel / distance * enemy.radius * 0.88
	if _floor.thickness_at(at) > 0:
		return
	var local := _floor.global_basis.inverse() * travel
	var brush := ContaminationGrid.stroke_brush(Vector2(local.x, local.z))
	var impact := _floor.paint_impact(at, -1, ContaminationGrid.KIND_KETCHUP, brush)
	if impact.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_FLOOR, ContaminationGrid.KIND_KETCHUP, impact.z), -1, impact.x, impact.y]))


func _finish_tomato_kill(enemy: MayoEnemy, shooter: Shooter) -> void:
	if enemy.has_meta("kill_finished"):
		return
	enemy.set_meta("kill_finished", true)
	if map_kind == MapKind.TOMATINA:
		_sauce_parts.drop_for(enemy)
	if _is_overripe(enemy):
		var at := enemy.global_position
		_overripe_bursts[enemy] = {"at": at, "left": OVERRIPE_BURST_DELAY, "peer": shooter.peer_id if shooter != null else -1}
		enemy.vanish()
		enemy.show_tomatina_fuse(0.0)
		show_overripe_burst(at, enemy.burst_radius, true)
		if is_instance_valid(_net) and _net.is_online():
			_net.broadcast_overripe_burst(at, enemy.burst_radius, true)
		return
	_burst_tomato(enemy, Vector3.INF, shooter)
	_tomato_down(enemy)


## Authority: a brute's charge ran this grunt down. It goes like one a splash
## killed, burst and drops included, to nobody's credit.
func _sweep_bowled_grunts(ball: MayoEnemy, start: Vector3) -> void:
	var finish := ball.global_position
	if start.distance_squared_to(finish) > 16.0:
		return
	for grunt in _blast_candidates(finish, 4.5):
		if not is_instance_valid(grunt) or grunt.kind != MayoEnemy.EnemyKind.TOMATO_GRUNT \
				or not grunt.is_alive() or grunt.get_meta(&"tomatina_suspended", false):
			continue
		var contact := Geometry3D.get_closest_point_to_segment(grunt.global_position, start, finish)
		if grunt.global_position.distance_squared_to(contact) <= (ball.radius + grunt.radius) ** 2:
			var side := grunt.global_position - contact
			grunt.skid(ball.velocity * 0.72 + side * 3.0, 0.86)


func _on_grunt_trampled(victim: MayoEnemy, brute: MayoEnemy) -> void:
	victim.hurt_by = 0
	if not victim.take_sauce_hit(brute.global_position, victim.health):
		return
	victim.set_meta(TRAMPLED_BY, brute.get_instance_id())
	_broadcast_blast_hit(victim)
	_finish_tomato_kill(victim, null)


func _advance_overripe_bursts(delta: float) -> void:
	var processed := 0
	for enemy: MayoEnemy in _overripe_bursts.keys():
		if not is_instance_valid(enemy):
			_overripe_bursts.erase(enemy)
			continue
		if enemy.get_meta(&"tomatina_suspended", false):
			continue
		var fuse: Dictionary = _overripe_bursts[enemy]
		fuse.left -= delta
		enemy.show_tomatina_fuse(clampf(1.0 - float(fuse.left) / OVERRIPE_BURST_DELAY, 0.0, 1.0))
		if fuse.left > 0.0:
			continue
		var plaza := _blast_grid_in_tick and _horde_spawned
		if processed >= 6 or (plaza and _plaza_fuses_left <= 0):
			continue
		if plaza:
			_plaza_fuses_left -= 1
		processed += 1
		_overripe_bursts.erase(enemy)
		enemy.show_tomatina_fuse(-1.0)
		_burst_tomato(enemy, fuse.at, _shooters.get(fuse.peer))
		_shake_from_blast(fuse.at, enemy.burst_radius)
		_leave_debris(fuse.at, enemy.radius, TomatoVisuals.OVERRIPE)
		if is_instance_valid(_net) and _net.is_online():
			_net.broadcast_overripe_burst(fuse.at, enemy.burst_radius, false)


func show_overripe_burst(at: Vector3, radius: float, priming: bool) -> void:
	if not priming:
		_shake_from_blast(at, radius)
		_blast_fragments(at, radius)
		_leave_debris(at, 0.91, TomatoVisuals.OVERRIPE)
		return
	# 부풀어 오르는 소리가 퓨즈 끝에서 바로 터진다(터지는 순간은 따로 소리가 없다).
	_play_combat_warning(at, 220.0, OVERRIPE_BURST_DELAY, OVERRIPE_FUSE_SOUND)
	var ground: float = _floor.terrain_height.call(at) if _floor.terrain_height.is_valid() else 0.0
	_pulse_blast_radius(Vector3(at.x, ground, at.z), radius, OVERRIPE_BURST_DELAY, Color("ffe0a3"))


## Burst bodies leave debris. Other bodies leave the path clear for movement.
func _show_tomato_exit(enemy: MayoEnemy) -> void:
	var source := enemy._tomatina_rig
	if source == null or source.source_model == null or not enemy.is_visible_in_tree():
		return
	if is_instance_valid(_camera) and _camera.global_position.distance_squared_to(enemy.global_position) > 36.0 ** 2:
		return
	var model := source.source_model
	var soles := enemy.stand_height()
	var dimensions := Vector2(enemy.radius, soles)
	var pool: Array = _idle_exits.get_or_add(model, [])
	var pivot: Node3D = null if pool.is_empty() else pool.pop_back()
	var rig: MayoEnemy.TomatinaEnemyRig
	if is_instance_valid(pivot):
		if pivot.get_meta(&"dimensions") != dimensions:
			pivot.queue_free()
			pivot = null
	if not is_instance_valid(pivot):
		rig = MayoEnemy.TomatinaEnemyRig.new()
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
			rig.build_exit(source, enemy.radius, soles)
		else:
			rig.build(model, enemy.radius, soles)
			MayoEnemy.EnemyInk.apply(rig, true)
		pivot = Node3D.new()
		pivot.name = "TomatoExit"
		pivot.set_meta(&"dimensions", dimensions)
		add_child(pivot)
		pivot.add_child(rig)
		rig.set_shadow(false)
	else:
		rig = pivot.get_child(0) as MayoEnemy.TomatinaEnemyRig
		pivot.process_mode = Node.PROCESS_MODE_INHERIT
	pivot.global_transform = Transform3D(Basis(Vector3.UP, enemy.facing_yaw), enemy.global_position)
	var seed_id := _enemy_index(enemy)
	var heavy := enemy.kind == MayoEnemy.EnemyKind.TOMATO_BRUTE
	var style := 2 if heavy else posmod(seed_id, 2)
	var side := 1.0 if (seed_id & 2) == 0 else -1.0
	var size := enemy.radius
	var sample_exit := func(t: float): rig.finish_motion(style, side, size, soles, t)
	sample_exit.call(0.0)
	pivot.show()
	pivot.reset_physics_interpolation()
	var motion := pivot.create_tween()
	motion.tween_method(sample_exit, 0.0, 1.0, 0.61 if heavy else enemy.fall_duration)
	motion.tween_callback(_retire_tomato_exit.bind(model, pivot))


func _retire_tomato_exit(model: PackedScene, pivot: Node3D) -> void:
	# Reuse simultaneous exits on the next wave, with bounded idle memory.
	var pool: Array = _idle_exits.get_or_add(model, [])
	pivot.hide()
	if pool.size() >= IDLE_EXITS_PER_MODEL:
		pivot.queue_free()
		return
	pivot.process_mode = Node.PROCESS_MODE_DISABLED
	pool.append(pivot)


func _tomato_down(enemy: MayoEnemy) -> void:
	if map_kind != MapKind.TOMATINA or enemy.vanished:
		return
	match enemy.kind:
		MayoEnemy.EnemyKind.TOMATO_GRUNT, MayoEnemy.EnemyKind.TOMATO_BRUTE:
			_show_tomato_exit(enemy)
			var skin := TomatoVisuals.OVERRIPE if enemy.burst_tier >= 2 else TomatoVisuals.TOMATO
			_leave_debris(enemy.global_position, enemy.radius, skin)
			enemy.vanish()
		MayoEnemy.EnemyKind.CAPRESE_CRAWLER:
			# The skewer comes apart too. It used to be left to topple like the
			# others, but it already lies flat: a four-metre chain turned ninety
			# degrees about its middle is a post, and it stood up on dying like
			# a cactus. Its pieces are the mozzarella, spread the chain's length.
			_leave_debris(enemy.global_position, enemy.radius * 2.0, TomatoVisuals.MOZZARELLA)
			enemy.vanish()
		MayoEnemy.EnemyKind.PRESS_KING:
			enemy.collision_layer = 0
		_:
			enemy.collision_layer = CORPSE_LAYER | SauceParts.MORTAR_PREVIEW_ACTOR_MASK


func _leave_debris(centre: Vector3, radius: float, skin: Color, floor_y := 0.0) -> void:
	# Spread scene and mesh setup for clustered deaths across draws.
	if map_kind == MapKind.TOMATINA and (_blast_grid_in_tick or not _is_authority()):
		_pending_tomato_debris.append({"centre": centre, "radius": radius, "skin": skin, "floor_y": floor_y})
		return
	_spawn_debris(centre, radius, skin, floor_y)


func _spawn_debris(centre: Vector3, radius: float, skin: Color, floor_y: float) -> void:
	var debris: TomatoDebris
	var capacity := TEXAS_FAIR_DEBRIS_CAP if map_kind == MapKind.TEXAS_FAIR else TOMATO_DEBRIS_CAP
	if _debris.size() >= capacity:
		debris = _debris.pop_front()
	else:
		debris = TomatoDebris.new()
		debris.name = "TomatoDebris%d" % _debris.size()
		add_child(debris)
	debris.terrain_height = _floor.terrain_height
	debris.dissolve_on_landing = map_kind == MapKind.TOMATINA and skin in [TomatoVisuals.TOMATO, TomatoVisuals.OVERRIPE]
	debris.setup(centre, radius, skin, floor_y)
	_debris.push_back(debris)


func _blast_fragments(centre: Vector3, radius: float, sauce := -1) -> void:
	if _speck_multimesh == null:
		return
	var now := Time.get_ticks_msec() * 0.001
	var count := clampi(int(8.0 + radius * 4.0), 8, 40)
	var speed := 3.0 + radius * 0.9
	var fragment_sauce := ContaminationGrid.KIND_KETCHUP if sauce < 0 else sauce
	# Part blasts already paint from the impact on the host.
	var fragment_peer := 1 if sauce < 0 else 0
	for _index in count:
		var angle := _feel_rng.randf_range(0.0, TAU)
		var lift := _feel_rng.randf_range(0.3, 1.0)
		var out := Vector3(cos(angle), 0.0, sin(angle)) * _feel_rng.randf_range(0.5, 1.0)
		var thrown := (out + Vector3.UP * lift).normalized()
		_take_speck(now, centre + thrown * 0.3,
			thrown * speed * _feel_rng.randf_range(0.7, 1.3),
			_feel_rng.randf_range(ketchup_fragment_radius_min, ketchup_fragment_radius_max),
			fragment_peer, fragment_sauce)


## The spitter fired. Authority only: the lump is launched here, aimed at
## where the target will be about half-way through its flight, and the peers
## are told the same launch so every screen draws the same lump -- see
## `show_spit`. It used to be a hitscan: the stains arrived on the frame the
## body decided to spit, so there was nothing to see coming and nothing to
## step out of. Now there is a lump crossing the street at `spit_speed`.
func _launch_spit(spitter: MayoEnemy, victim: MayoPlayer) -> void:
	var origin := spitter.global_position + Vector3.UP * (spitter.height * 0.3)
	var chest := victim.global_position + Vector3.UP * 0.4
	var flight := origin.distance_to(chest) / maxf(spit_speed, 0.01)
	var aim := chest + Vector3(victim.velocity.x, 0.0, victim.velocity.z) * flight * 0.5
	var toward := aim - origin
	if toward.length_squared() < 0.000001:
		return
	var velocity := toward.normalized() * spit_speed
	var seconds := flight + 0.6
	_add_spit(origin, velocity, seconds, spitter)
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_spit(origin, velocity, seconds)


func _warn_press_king_lob(at: Vector3, duration: float, primary: bool) -> void:
	var cue := PRESS_KING_LOB_CUE if primary else PRESS_KING_LOB_EXTRA_CUE
	show_combat_warning(at, Vector3.ZERO, duration, cue)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(at, Vector3.ZERO, duration, cue)


func _launch_press_king_lob(origin: Vector3, velocity: Vector3, seconds: float) -> void:
	_add_spit(origin, velocity, seconds, _press_king, true)
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_spit(origin, velocity, seconds, true)


## A client's side of a launch: the same lump along the same line, drawn until
## it meets something or runs out. It hurts nothing here; the stains and the
## damage are the authority's and arrive as they always did.
func show_spit(origin: Vector3, velocity: Vector3, seconds: float, lob := false) -> void:
	_add_spit(origin, velocity, seconds, _press_king if lob else null, lob)


## The replicated launch only contains a position. Locate the visible nozzle
## without changing the owner, exclusion list or hit logic on guests.
func _nearby_spitter(origin: Vector3) -> MayoEnemy:
	var nearest: MayoEnemy
	var best := 1.5 * 1.5
	for actor in _enemies:
		if actor.kind != MayoEnemy.EnemyKind.KETCHUP_SPITTER or not actor.is_alive():
			continue
		var gap := (actor.global_position + Vector3.UP * (actor.height * .3)).distance_squared_to(origin)
		if gap < best:
			best = gap
			nearest = actor
	return nearest


func _add_spit(origin: Vector3, velocity: Vector3, seconds: float, spitter: MayoEnemy,
		lob := false) -> void:
	var spit := Spit.new()
	spit.position = origin
	spit.velocity = velocity
	spit.left = clampf(seconds, 0.05, 5.0)
	spit.spitter = spitter
	spit.lob = lob
	if _spit_material == null:
		_spit_material = StandardMaterial3D.new()
		_spit_material.albedo_color = TomatoVisuals.BOTTLE
		_spit_material.roughness = 0.35
	var mesh := MeshInstance3D.new()
	mesh.name = "Spit"
	var sphere := SphereMesh.new()
	sphere.radius = PressKing.LOB_PROJECTILE_RADIUS if lob else spit_radius
	sphere.height = sphere.radius * 2.0
	if lob:
		sphere.radial_segments = 12
		sphere.rings = 6
	sphere.material = _spit_material
	mesh.mesh = sphere
	add_child(mesh)
	mesh.global_position = origin
	spit.mesh = mesh
	if not lob:
		var source := spitter if spitter else _nearby_spitter(origin)
		if source and source.near_visuals and source._produce_player and source.is_visible_in_tree():
			var rig := source._produce_player.get_parent().get_node("Skeleton3D") as Skeleton3D
			spit.jet = SpitMotion.new()
			spit.jet.start(rig,mesh,origin)
	_spits.push_back(spit)


## Every peer flies its lumps; only the authority's land on anything that
## counts. One ray a tick along the step, so a lump at sixteen metres a second
## cannot pass through a player between two ticks. The ray starts inside the
## spitter and the spitter is excluded, so it never lands on its own thrower.
func _advance_spits(delta: float) -> void:
	if _spits.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for index in range(_spits.size() - 1, -1, -1):
		var spit: Spit = _spits[index]
		spit.left -= delta
		var from := spit.position
		var to := from + spit.velocity * delta
		if spit.lob:
			var gravity_step := Vector3.DOWN * PressKing.LOB_GRAVITY * delta
			to += gravity_step * delta * 0.5
			spit.velocity += gravity_step
		var query := PhysicsRayQueryParameters3D.create(from, to, GAMEPLAY_RAY_MASK)
		query.collide_with_areas = false
		if spit.spitter != null and is_instance_valid(spit.spitter):
			query.exclude = [spit.spitter.get_rid()]
		var hit := space.intersect_ray(query)
		var landed := not hit.is_empty()
		spit.position = hit["position"] if landed else to
		if is_instance_valid(spit.mesh):
			spit.mesh.global_position = spit.position
			if is_instance_valid(spit.jet) and not landed:
				spit.jet.place(spit.position)
		if landed:
			# The splash everyone sees, off their own dice like a burst's pieces.
			_blast_fragments(spit.position, PressKing.LOB_SPLASH_RADIUS if spit.lob else 0.6)
			if _is_authority() and spit.spitter != null and is_instance_valid(spit.spitter):
				if spit.lob:
					_press_king_lob_lands(hit["collider"] as MayoPlayer, spit.position)
				else:
					_spit_lands(spit.spitter, hit["collider"] as Node, spit.position)
		if landed or spit.left <= 0.0:
			if is_instance_valid(spit.mesh):
				spit.mesh.queue_free()
			_spits.remove_at(index)


## Where a spit came down, on the authority. On a player: the glasses, the
## body, a puddle at the feet and the damage. Anywhere else: the puddle where
## it fell -- a lump of ketchup is ketchup on the road wherever it lands. The
## stains go out through the splat batch as they always did. The puddle is
## several layers, which the floor draws as the deep band; whether deep
## ketchup should also be slippery is an open call and is left as it was: it
## is not.
func _spit_lands(spitter: MayoEnemy, collider: Node, at: Vector3) -> void:
	var victim := collider as MayoPlayer
	if victim == null:
		_spit_puddle(at)
		return
	_coat_player_splash(victim, at)
	_spit_puddle(victim.global_position)
	if _tutorial != null and not _tutorial.allows_contact_damage(spitter, victim):
		return
	_damage_player(victim, spit_damage)


func _coat_player_splash(player: MayoPlayer, at: Vector3) -> void:
	_record_visor_splat(player, at, ContaminationGrid.KIND_KETCHUP)
	_stain_player_torso(player, at, ContaminationGrid.KIND_KETCHUP)


func _stain_player_torso(player: MayoPlayer, source: Vector3, sauce: int) -> void:
	var body := player.contamination
	if body == null:
		return
	# The shirt sits below the capsule midpoint. Project ground-level splashes
	# onto the side facing the source, in the current model's scale.
	var toward := player.to_local(source) - body.axis_offset
	toward.y = 0.0
	if toward.length_squared() < 0.000001:
		toward = Vector3.FORWARD
	toward = toward.normalized()
	# The hands and bottle cover the middle of the shirt when aiming.
	for angle in [0.0, -0.52, 0.52]:
		var normal := toward.rotated(Vector3.UP, angle)
		var offset := normal * body.radius + Vector3.DOWN * body.height * 0.15
		_record_body_splat(player, player.to_global(body.axis_offset + offset),
			player.global_basis * normal, sauce)


func _record_body_splat(player: MayoPlayer, at: Vector3, normal: Vector3, sauce: int,
		brush := ContaminationGrid.BRUSH_POOL) -> void:
	var cell := player.paint_mayo(at, normal, sauce, brush)
	if cell.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_BODY, sauce, brush), player.peer_id, cell.x, cell.y]))


## 사무실 연습장(`sync_embedded_body_splats`)에서 사람의 몸과 안경에 묻는 자국은 그 일을 일으킨 사람의
## 화면이 칠하고 팀원 화면으로 보낸다(`_share_player_stains`). 연습장 월드는 화면마다 따로 돌아서, 팀원이
## 일으킨 일까지 여기서 칠하면 같은 자국이 두 번 묻는다. 일으킨 사람이 없는 일은 화면마다 제각기 칠한다.
func _stains_players_here(cause: Shooter) -> bool:
	return not sync_embedded_body_splats or cause == null or cause == _local


## 사무실: `from`부터 `_pending_splats`에 쌓인 사람 몸·안경의 자국을 팀원 화면으로 보낸다. 전에는 소스
## 줄기의 자국만 갔고, 토마토와 폭발의 자국은 던진 사람의 화면에만 남았다(2026-12-14). 맞은 사람의 안경에도,
## 다른 팀원이 보는 그 몸에도 아무것도 묻지 않았다. 스테이지에서는 `_pending_splats`가 통째로 가므로
## 할 일이 없다.
func _share_player_stains(from: int, cause: Shooter) -> void:
	if not sync_embedded_body_splats or cause == null or cause != _local:
		return
	for i in range(from, _pending_splats.size() - SPLAT_STRIDE + 1, SPLAT_STRIDE):
		var kind := _pending_splats[i] & SPLAT_SURFACE_MASK
		if kind == SPLAT_BODY or kind == SPLAT_VISOR:
			_embedded_body_splats.append_array(_pending_splats.slice(i, i + SPLAT_STRIDE))


func _press_king_lob_lands(direct_hit: MayoPlayer, at: Vector3) -> void:
	_spit_puddle(at, PressKing.LOB_SPLASH_RADIUS, 121)
	for shooter: Shooter in _shooters.values():
		var victim := shooter.player
		if victim.state == MayoPlayer.State.DEAD:
			continue
		if victim != direct_hit:
			var gap := victim.global_position - at
			if Vector2(gap.x, gap.z).length_squared() > PressKing.LOB_DAMAGE_RADIUS ** 2:
				continue
			if absf(gap.y) > 2.8 or not _nav.line_is_walkable(at, victim.global_position):
				continue
		_coat_player_splash(victim, at)
		_damage_player(victim, PressKing.LOB_DIRECT_DAMAGE if victim == direct_hit else PressKing.LOB_SPLASH_DAMAGE)


func _spit_puddle(centre: Vector3, radius := 2.2, samples := 37) -> void:
	for index in samples:
		var angle := float(index) * 2.399963
		var reach := radius * sqrt(float(index) / (samples - 1))
		var at := centre + Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
		var floor_cell := _floor.paint_mayo(at, -1, ContaminationGrid.KIND_KETCHUP)
		if floor_cell.x >= 0:
			_pending_splats.append_array(PackedInt32Array([
				_splat_code(SPLAT_FLOOR, ContaminationGrid.KIND_KETCHUP), -1,
				floor_cell.x, floor_cell.y]))


## Running through deep juice, or landing in it, flicks it up: a mark low on
## the body and, about half the time, a drop on the glasses. Authority only,
## through the splat batch. Only ketchup
## that has been laid down `JUICE_SPLASH_MIN_COATS` deep or more does it --
## walking, or running over a thin stain, is what the shallow floor is for.
func _update_juice_splash(shooter: Shooter, delta: float) -> void:
	if _floor == null:
		return
	var player := shooter.player
	if not is_instance_valid(player):
		return
	var grounded := player.is_on_floor()
	var landed := grounded and not bool(_juice_grounded.get(shooter.peer_id, true)) \
		and player.state == MayoPlayer.State.NORMAL
	_juice_grounded[shooter.peer_id] = grounded
	var left := float(_juice_splash_clock.get(shooter.peer_id, 0.0)) - delta
	if left > 0.0 and not landed:
		_juice_splash_clock[shooter.peer_id] = left
		return
	_juice_splash_clock[shooter.peer_id] = 0.0
	if not grounded or not (landed or player.is_running()) or not _feet_at_floor(player):
		return
	var under := player.global_position
	if _floor.thickness_at(under) < JUICE_SPLASH_MIN_COATS \
			or _floor.sauce_kind_at(under) != ContaminationGrid.KIND_KETCHUP:
		return
	_juice_splash_clock[shooter.peer_id] = JUICE_SPLASH_INTERVAL
	# A mark on the leg, which is where the juice came up from.
	var angle := _tomato_rng.randf_range(0.0, TAU)
	var on_leg := player.global_position + Vector3(cos(angle), 0.0, sin(angle)) \
		* MayoPlayer.CAPSULE_RADIUS + Vector3.DOWN * 0.8
	var cell := player.paint_mayo(on_leg, Vector3(cos(angle), 0.0, sin(angle)),
		ContaminationGrid.KIND_KETCHUP)
	if cell.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_BODY, ContaminationGrid.KIND_KETCHUP),
			player.peer_id, cell.x, cell.y]))
	# And, now and then, a small drop low on the lens.
	if player.visor == null or _tomato_rng.randf() > JUICE_VISOR_CHANCE:
		return
	var on_lens := player.visor.to_global(Vector3(
		_tomato_rng.randf_range(-0.5, 0.5), _tomato_rng.randf_range(-0.55, -0.15), -1.0))
	_record_visor_splat(player, on_lens, ContaminationGrid.KIND_KETCHUP)


## Juice kicked up by the feet: landing from a jump in it throws a ring of
## pieces up around the jumper, and every stride of a run through it throws a smaller,
## lower one. Every peer, decoration only, like a burst's fragments: the jump
## and the run are what travel, as the velocity in the player packet, and each
## peer throws its own pieces off what it sees in that. The pieces carry no
## shooter, so a landing one marks nothing -- `_land_speck` would otherwise
## paint whatever bottle the runner happens to hold, and this is juice off the
## road, not sauce from a bottle. (The leg mark and the drop on the glasses a
## run earns are the authority's, in `_update_juice_splash`, and travel as
## stains as they always did.) None of it is thrown at the player: the ring
## starts outside the capsule and travels away from it.
func _update_juice_kickup(delta: float) -> void:
	if _floor == null or _speck_multimesh == null:
		return
	for shooter in _shooters.values():
		var player: MayoPlayer = shooter.player
		if not is_instance_valid(player):
			continue
		var rising := player.velocity.y
		var before := float(_juice_jump_rise.get(shooter.peer_id, 0.0))
		_juice_jump_rise[shooter.peer_id] = rising
		var clock := float(_juice_kick_clock.get(shooter.peer_id, 0.0)) - delta
		_juice_kick_clock[shooter.peer_id] = maxf(clock, 0.0)
		if player.state != MayoPlayer.State.NORMAL:
			continue
		# **The landing, not the take-off**: the edge between falling at a good
		# part of a jump's speed and having stopped. Read off the velocity, as
		# every peer sees it in the player packet; stepping off a kerb falls too
		# slowly to count. A harder landing throws more, up to half as much again.
		var jumped := before <= -player.jump_speed * 0.5 and rising > -0.5
		var impact := clampf(-before / maxf(player.jump_speed, 0.1), 0.75, 1.5) if jumped else 1.0
		# A run is the feet going faster than a walk while on the ground, read
		# the same way on every peer -- off the velocity rather than the key.
		var pace := Vector2(player.velocity.x, player.velocity.z).length()
		var running := not jumped and clock <= 0.0 and absf(rising) < 0.5 and pace > player.walk_speed * 1.15
		if not (jumped or running) or not _feet_at_floor(player):
			continue
		var feet := player.global_position + Vector3.DOWN * (MayoPlayer.CAPSULE_HEIGHT * 0.5 - 0.05)
		var thickness := _floor.thickness_at(feet)
		if thickness <= 0 or _floor.sauce_kind_at(feet) != ContaminationGrid.KIND_KETCHUP:
			continue
		if running:
			_juice_kick_clock[shooter.peer_id] = JUICE_SPLASH_INTERVAL
		# A stride kicks up a third of what a jump does, and half as high.
		var share := impact if jumped else 0.35
		var height := 1.0 if jumped else 0.5
		# Deeper juice throws more of itself, up to half as much again.
		var deep := 1.0 + 0.25 * float(clampi(thickness, 1, 3) - 1)
		var count := maxi(1, int(round(float(juice_jump_pieces) * share * deep)))
		var now := Time.get_ticks_msec() * 0.001
		for _index in count:
			var angle := _feel_rng.randf_range(0.0, TAU)
			var out := Vector3(cos(angle), 0.0, sin(angle))
			var lift := _feel_rng.randf_range(juice_jump_lift_min, juice_jump_lift_max) * height
			var thrown := out * juice_jump_spread * _feel_rng.randf_range(0.5, 1.4) + Vector3.UP * lift
			_take_speck(now, feet + out * (MayoPlayer.CAPSULE_RADIUS + 0.15),
				thrown,
				_feel_rng.randf_range(ketchup_fragment_radius_min, ketchup_fragment_radius_max),
				0, ContaminationGrid.KIND_KETCHUP)
		if jumped and not splat_sounds.is_empty():
			_play_contact_accent(splat_sounds[_feel_rng.randi() % splat_sounds.size()],
				feet, _feel_rng.randf_range(0.8, 0.95), 0.0)


func _reset_tomatina_finale() -> void:
	if is_instance_valid(play_support):
		play_support.reset_party_alerts()
	for door in _refuge_doors:
		door.authoritative = true
		door.set_open(false, true)
	if is_instance_valid(_truck_arrival):
		_truck_arrival.reset_intro()
	_truck_exit_requested = false
	_truck_results_ready = false
	_overripe_bursts.clear()
	_burst_floor_points.clear()
	_burst_body_stains.clear()
	_burst_floor_next = 0
	_burst_floor_frame = -1
	_burst_floor_frame_left = TOMATO_BURST_PAINT_PER_FRAME
	_splash_ripples.clear()
	_pending_tomato_debris.clear()
	_press_king_rise_at = Vector3.INF
	_press_king_rise_left = 0.0
	if is_instance_valid(_boss_entrance):
		_boss_entrance.reset_intro()
	_finale_specials_pending.clear()
	_press_king_wave_pending = 0
	_press_king_wave_left = 0.0
	_press_king_wave_wait = 0.0
	_press_king_wave_side = 0
	for thread: CheeseThread in _cheese_threads.values():
		thread.queue_free()
	_cheese_threads.clear()
	_cheese_snag_sources.clear()
	_free_hose_visuals()
	_hose_users.clear()
	_hose_wave_pending = 0
	_hose_wave_called = false
	_flank_reserve = 0
	_flank_delay = 0.0
	_last_push = false
	_announced_edge = Vector3.INF
	_approach_left = 0.0
	_approach_at = Vector3.INF
	_flank_at = Vector3.INF
	_flank_left = 0.0
	_flank_requested = false
	_plaza_stalled = 0.0
	_plaza_previous = -1
	_entry_wait = 0.0
	_sweep_wait = 0.0
	_last_guard = Vector3.INF
	_boss_wait = 0.0
	_plaza_reinforcement_frame = -1
	for shooter: Shooter in _shooters.values():
		if is_instance_valid(shooter.player):
			shooter.player.external_drift = Vector3.ZERO
	while not _enemies.is_empty() and _enemies.back().has_meta("horde"):
		var enemy: MayoEnemy = _enemies.pop_back()
		enemy.free()
	_tutorial_spawned.clear()
	if is_instance_valid(_spawner):
		_spawner.reset()
	if is_instance_valid(_truck_rescue):
		_truck_rescue.reset()
	if is_instance_valid(_rubble_gate):
		_rubble_gate.reset()
	if is_instance_valid(_lost_items):
		_lost_items.reset()
	_horde_spawned = false
	_horde_pending = 0
	_horde_spawned_count = 0
	_finale_elapsed = 0.0
	_finale_wave = -1
	_horde_spawn_wait = 0.0
	_tomatina_checkpoint = -1
	_tomatina_healed_room = -1
	_press_king = null
	_finale_remaining = 0
	if is_instance_valid(_siren_label):
		_siren_label.text = "발전기"
		_siren_label.show()


func _start_finale(player: MayoPlayer) -> void:
	if not _stage_input_enabled or map_kind != MapKind.TOMATINA or _horde_spawned or practice_range \
			or not TomatinaMap.in_rect(_siren_zone, player.global_position):
		return
	_horde_spawned = true
	_siren_label.text = "발전기 · 가동 중"
	show_combat_warning(player.global_position, Vector3.ZERO, 0.9, 0)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(player.global_position, Vector3.ZERO, 0.9, 0)


func _advance_horde_spawn(delta: float) -> void:
	if is_instance_valid(_tomatina_sectors) and _tomatina_sectors.active_sector != TomatinaMap.safe_rooms().size():
		return
	if not _horde_spawned or is_instance_valid(_press_king):
		return
	_entry_wait = maxf(0.0, _entry_wait - delta)
	_finale_elapsed = minf(_finale_elapsed + delta, FINALE_DURATION)
	while _finale_wave + 1 < FINALE_WAVES.size() and _finale_elapsed >= FINALE_WAVES[_finale_wave + 1]:
		_finale_wave += 1
		_finale_specials_pending.push_back(_finale_wave)
		var share := float(minion_spawn_count(TOMATINA_HORDE_BASE)) / FINALE_WAVES.size()
		_horde_pending += roundi(share * (_finale_wave + 1)) - roundi(share * _finale_wave)
		_horde_spawn_wait = 0.0
		_announce_plaza_side(_finale_wave, false)
		if _flank_requested:
			_queue_hose_wave()
	# The last group crosses from the west instead of following the brute.
	# Only divert grunts which have not already entered the square.
	if not _last_push and _finale_elapsed >= FINAL_PUSH_AT and _finale_elapsed < FINALE_DURATION \
			and _horde_pending > _finale_specials_pending.size() and _hose_wave_pending == 0:
		_last_push = true
		_announce_plaza_side(0, false)
		_horde_spawn_wait = maxf(_horde_spawn_wait, 0.9 + delta)
	_horde_spawn_wait -= delta
	if _horde_pending <= 0 or _horde_spawn_wait > 0.0 or not _can_spawn_plaza_reinforcement():
		return
	_horde_spawn_wait = FINALE_SPAWN_INTERVAL / (1.0 + 0.35 * (party_size() - 1))
	# Keep the wave size and spread arrivals across separate ticks.
	var slots := 1
	if not _finale_specials_pending.is_empty():
		var wave: int = _finale_specials_pending.front()
		var blockers := PackedVector3Array()
		_collect_horde_blockers(blockers)
		if _spawn_plaza_reinforcement(FINALE_SPECIALS[wave], wave, blockers):
			_finale_specials_pending.pop_front()
			_horde_pending -= 1
			slots -= 1
	var grunts := mini(slots, _horde_pending - _finale_specials_pending.size())
	_horde_pending -= _spawn_plaza_grunts(grunts, 0 if _last_push else _finale_wave)


func _spawn_plaza_grunts(count: int, side: int, try_other_sides := true, hose := false) -> int:
	if count <= 0:
		return 0
	var blockers := PackedVector3Array()
	var available := _collect_horde_blockers(blockers, active_grunt_limit())
	var spawned := 0
	for index in mini(count, maxi(0, available)):
		if not _spawn_plaza_reinforcement(MayoTutorial.KIND_TOMATO_GRUNT, side, blockers, try_other_sides, hose):
			break
		blockers.append(_enemies.back().global_position)
		spawned += 1
	return spawned


func _spawn_plaza_reinforcement(kind: int, side: int, blockers: PackedVector3Array,
		try_other_sides := true, hose := false) -> bool:
	var side_count := TomatinaMap.HORDE_EDGES.size()
	var watching := []
	for shooter: Shooter in _shooters.values():
		if shooter.player.state == MayoPlayer.State.NORMAL:
			watching.append(shooter.player)
	if watching.is_empty():
		return false
	var visible_edge := Vector3.INF
	for offset in (side_count if try_other_sides else 1):
		var edges: Array = TomatinaMap.HORDE_EDGES[(side + offset) % side_count]
		for attempt in edges.size():
			var at := TomatinaMap.at_cell(edges[_horde_spawned_count % edges.size()])
			_horde_spawned_count += 1
			if not _nav.is_walkable(StreetMap.cell_at(at)) or not _horde_spawn_clear(at, blockers):
				continue
			var visible_to_party := is_instance_valid(_spawner) and _spawner.in_front_of_any(at, watching)
			if visible_to_party and visible_edge != Vector3.INF and at != _announced_edge:
				continue
			var reachable := false
			for player: MayoPlayer in watching:
				if _nav.line_is_walkable(at, player.global_position) or _nav.has_route(at, player.global_position):
					reachable = true
					break
			if not reachable:
				continue
			if visible_to_party:
				visible_edge = at
				continue
			return _place_reinforcement(kind, at, offset > 0, hose)
	if visible_edge == Vector3.INF:
		return false
	# If every entrance is watched, show the stirring tomatoes before materialising.
	if visible_edge != _announced_edge:
		_announced_edge = visible_edge
		_entry_wait = 0.85
		show_combat_warning(visible_edge, Vector3.ZERO, _entry_wait, TomatinaSpawner.STIR_CUE)
		if is_instance_valid(_net) and _net.is_online():
			_net.broadcast_combat_warning(visible_edge, Vector3.ZERO, _entry_wait, TomatinaSpawner.STIR_CUE)
		return false
	if _entry_wait > 0.0:
		return false
	return _place_reinforcement(kind, visible_edge, true, hose)


func _place_reinforcement(kind: int, at: Vector3, redirected: bool, hose: bool) -> bool:
	var index := tutorial_spawn_enemy(kind, at)
	if index < 0:
		return false
	_announced_edge = Vector3.INF
	_enemies[index].set_meta(&"plaza_reinforcement", true)
	_plaza_reinforcement_frame = Engine.get_process_frames()
	var last := _flank_at if hose else _approach_at
	var remaining := _flank_left if hose else _approach_left
	if redirected and (remaining <= 0.0 or last.distance_squared_to(at) > 18.0 ** 2):
		var cue := HOSE_COUNTERATTACK_CUE if hose else 1
		show_combat_warning(at, Vector3.ZERO, 0.6, cue)
		if is_instance_valid(_net) and _net.is_online():
			_net.broadcast_combat_warning(at, Vector3.ZERO, 0.6, cue)
	return true


## Share one arrival slot across plaza waves and any catch-up physics ticks.
func _can_spawn_plaza_reinforcement() -> bool:
	return not _blast_grid_in_tick or _plaza_reinforcement_frame != Engine.get_process_frames()


# Count plaza grunts while collecting occupied positions. Specials only need positions.
func _collect_horde_blockers(positions: PackedVector3Array, available := -1) -> int:
	for enemy in _enemies:
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL or not enemy.is_alive() \
				or enemy.get_meta(&"tomatina_suspended", false):
			continue
		var at := enemy.global_position
		positions.append(at)
		if available > 0 and enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT \
				and (enemy.has_meta(&"plaza_reinforcement") or TomatinaMap.in_rect(_plaza_rect, at)):
			available -= 1
			if available == 0:
				break
	return available


func _horde_spawn_clear(at: Vector3, blockers: PackedVector3Array) -> bool:
	for peer in _shooters:
		var shooter: Shooter = _shooters[peer]
		if shooter.player.global_position.distance_squared_to(at) < 49.0:
			return false
	for position_at in blockers:
		if position_at.distance_squared_to(at) < 5.0:
			return false
	return true


# After the timer, only recover guards that cannot reach anyone. Never award a kill.
func _audit_plaza(delta: float, guards: Array[MayoEnemy]) -> void:
	var pending := _horde_pending + _hose_wave_pending
	_last_guard = guards[0].global_position if guards.size() == 1 and pending == 0 else Vector3.INF
	_plaza_stalled = _plaza_stalled + delta if pending == _plaza_previous else 0.0
	_plaza_previous = pending
	if pending > 0 and guards.is_empty() and _plaza_stalled >= 6.0:
		# No valid entry remained after repeatedly trying every edge.
		_horde_pending = 0
		_hose_wave_pending = 0
		_finale_specials_pending.clear()
	_sweep_wait -= delta
	if _sweep_wait > 0.0 or guards.size() > 6:
		return
	_sweep_wait = 1.5
	for guard in guards:
		var reachable := false
		var living := false
		for shooter: Shooter in _shooters.values():
			if shooter.player.state == MayoPlayer.State.DEAD:
				continue
			living = true
			if _nav.is_walkable(StreetMap.cell_at(guard.global_position)) and _nav.has_route(guard.global_position, shooter.player.global_position):
				reachable = true
				break
		if not living or reachable:
			if guard.has_meta(&"plaza_blocked"):
				guard.remove_meta(&"plaza_blocked")
			continue
		var checks := int(guard.get_meta(&"plaza_blocked", 0)) + 1
		guard.set_meta(&"plaza_blocked", checks)
		if checks >= 4:
			retire_tomatina_enemy(_enemy_index(guard))


func _advance_press_king_spawn(delta: float) -> void:
	if is_instance_valid(_tomatina_sectors) and _tomatina_sectors.active_sector != TomatinaMap.safe_rooms().size():
		return
	if not _horde_spawned or _finale_elapsed < FINALE_DURATION or is_instance_valid(_press_king):
		return
	var guards: Array[MayoEnemy] = []
	_finale_remaining = _horde_pending + _hose_wave_pending
	var sweep_point := TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL)
	var sweep_walkable := _nav.is_walkable(StreetMap.cell_at(sweep_point))
	for enemy in _enemies:
		if not enemy.get_meta(&"tomatina_suspended", false) \
				and (enemy.has_meta(&"finale_guard") or enemy.has_meta(&"plaza_reinforcement")) \
				and (enemy.is_alive() or _overripe_bursts.has(enemy)):
			_finale_remaining += 1
			if enemy.is_alive():
				guards.append(enemy)
			if sweep_walkable and enemy.is_alive() and enemy.move_speed > 0.0:
				enemy.plaza_sweep_point = sweep_point
	_audit_plaza(delta, guards)
	if _finale_remaining > 0:
		_press_king_rise_at = Vector3.INF
		return
	if _press_king_rise_at != Vector3.INF:
		_press_king_rise_left -= delta
		if _press_king_rise_left > 0.0:
			return
		var at := _press_king_rise_at
		_press_king_rise_at = Vector3.INF
		tutorial_spawn_enemy(MayoTutorial.KIND_PRESS_KING, at)
		return
	var entrance_at := TomatinaMap.at_cell(Vector2(21.5, 29.5))
	if is_instance_valid(_boss_entrance):
		entrance_at = _boss_entrance.spawn_point()
	var candidates := [entrance_at]
	for offset: float in [-1.0, 1.0, -2.0, 2.0]:
		var near_breach := entrance_at + Vector3.BACK * StreetMap.CELL * offset
		near_breach.y = TomatinaMap.ground_height(near_breach)
		candidates.append(near_breach)
	for cell: Vector2 in [TomatinaMap.PRESS_KING_CELL, Vector2(33.5, 26.5), Vector2(32.5, 31.5), Vector2(26.5, 32.5)]:
		candidates.append(TomatinaMap.at_cell(cell))
	_boss_wait += delta
	if _boss_wait > 2.0:
		for edge: Array in TomatinaMap.HORDE_EDGES:
			for cell: Vector2 in edge:
				candidates.append(TomatinaMap.at_cell(cell))
	var blockers := PackedVector3Array()
	_collect_horde_blockers(blockers)
	for at: Vector3 in candidates:
		if not _nav.is_walkable(StreetMap.cell_at(at)) or not _horde_spawn_clear(at, blockers):
			continue
		_press_king_rise_at = at
		_press_king_rise_left = PRESS_KING_RISE_WARNING
		show_combat_warning(at, Vector3.ZERO, PRESS_KING_RISE_WARNING, PRESS_KING_RISE_CUE)
		if is_instance_valid(_net) and _net.is_online():
			_net.broadcast_combat_warning(at, Vector3.ZERO, PRESS_KING_RISE_WARNING, PRESS_KING_RISE_CUE)
		return


func horde_spawned() -> bool:
	return _horde_spawned


func needs_regroup(player: MayoPlayer) -> bool:
	return player.state != MayoPlayer.State.DEAD or is_tomatina_rescuable(player)


func truck_prompt() -> String:
	var missing := PackedStringArray()
	var total := 0
	for shooter: Shooter in _shooters.values():
		if not needs_regroup(shooter.player):
			continue
		total += 1
		if not TomatinaMap.in_rect(_fire_truck_zone, shooter.player.global_position):
			missing.append("P%d" % (shooter.spawn_slot + 1))
	if not missing.is_empty():
		return L10n.t("소방차 집결 %d/%d · %s 대기") % [total - missing.size(), total, ", ".join(missing)]
	return L10n.t("구조대에 현장 인계")


func _party_at_fire_truck() -> bool:
	var arrived := false
	for shooter: Shooter in _shooters.values():
		if not needs_regroup(shooter.player):
			continue
		if not TomatinaMap.in_rect(_fire_truck_zone, shooter.player.global_position):
			return false
		arrived = true
	return arrived


## The stalls that hand out sauce, as position and facing. The tutorial picks the
## one it sends the party to out of this list rather than keeping a copy.
func refill_stations() -> Array:
	return _refill_stations


## The layer a body goes on once it is down: one nothing walks into, and one the
## stream's raycast still finds, so a corpse can be painted but cannot be leant on.
const CORPSE_LAYER := 2
const HOSE_RAY_MASK := 1 | CORPSE_LAYER | PressKing.SAUCE_SURFACE_LAYER
const GAMEPLAY_RAY_MASK := 0xffffffff ^ (StageBoundary.GUARD_MASK | PressKing.SAUCE_SURFACE_LAYER | LooseProp.MOTION_LAYER)


## Takes a body that is down out of everybody's way.
##
## A toppled toast is a shape lying flat in the road, and it was being treated as
## a wall: the opening fight's two rushers converge on whoever they are charging,
## so they die side by side, and the pair of them walled off the very lane the
## escape runs down. The player could not get past their own kill.
##
## The layer is changed rather than the body freed -- it is still there to look
## at, still carries the sauce that killed it, and a ray still finds it, because
## rays test every layer.
func tutorial_clear_corpse(index: int) -> void:
	var enemy: MayoEnemy = enemy_at(index)
	if enemy == null or not is_instance_valid(enemy):
		return
	enemy.collision_layer = CORPSE_LAYER


## Whether the floor under this spot is thick enough to put somebody down: the
## floor's own answer, the same fact that trips them.
func floor_is_slippery_at(at: Vector3) -> bool:
	return _floor != null and _floor.is_slippery_at(at)


## The heavy footsteps behind you (`EFFECT_THUMP`) and the burger jamming itself
## into the gap (`EFFECT_WEDGE`), heard where they happen.
func tutorial_effect(kind: int, at: Vector3) -> void:
	apply_tutorial_effect(kind, at)
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tutorial_effect(kind, at)


func apply_tutorial_effect(kind: int, at: Vector3) -> void:
	if _tutorial != null:
		_tutorial.apply_effect(kind)
	if kind > MayoTutorial.EFFECT_WEDGE:
		return
	if is_instance_valid(_footstep_voice):
		_footstep_voice.global_position = at
		_footstep_voice.stream = TUTORIAL_STOMP_SOUND if kind == 0 else TUTORIAL_WEDGE_SOUND
		_footstep_voice.play()
	if _local != null:
		_local.shake_span = 0.35 if kind == 0 else 0.65
		_local.shake_left = _local.shake_span
		_local.shake_degrees = 0.85 if kind == 0 else 1.8
		_local.shake_direction = (at - _local.player.global_position).normalized()
	if kind == MayoTutorial.EFFECT_WEDGE and _tutorial_course != null:
		_tutorial_course.play_impact()


## Who did how much, for the result screen: one `[peer id, seat, damage,
## character]` per player, most first. Authority only -- it is read off the bodies' own books.
func damage_report() -> Array:
	var totals := {}
	for shooter: Shooter in _shooters.values():
		totals[shooter.peer_id] = 0.0
	for enemy in _enemies:
		if not is_instance_valid(enemy):
			continue
		for peer_id in enemy.damage_by:
			if totals.has(peer_id):
				totals[peer_id] += float(enemy.damage_by[peer_id])
	var rows: Array = []
	for peer_id in totals:
		var who := _shooters[peer_id] as Shooter
		rows.push_back([peer_id, who.spawn_slot, roundi(totals[peer_id]), who.character_index])
	rows.sort_custom(func(a, b): return a[2] > b[2])
	return rows


## Where the local player's shake has got to, for the HUD: x the charge still
## being built, 0 to 1; y the seconds the primed bottle has left; z 1 while
## the boosted shot is being fired.
func local_bottle_charge() -> Vector3:
	if _local == null:
		return Vector3.ZERO
	return Vector3(_local.bottle_charge, _local.bottle_charge_hold, _local.bottle_boost_strength if _local.bottle_boosting else 0.0)


var _boss_bounty_paid_for := 0


func _check_stage_clear() -> void:
	if not stage_mode or not _stage_roster_initialized or _stage_clear_emitted:
		return
	if map_kind == MapKind.TEXAS_FAIR:
		return # The Cotton Bowl extraction interaction completes Texas Fair.
	if map_kind == MapKind.TOMATINA:
		_update_stage_objective()
		# 보스를 쓰러뜨린 값. 한 번만 준다 -- 어느 보스에게 주었는지 적어 둔다.
		if _is_authority() and is_instance_valid(_press_king) and not _press_king.is_alive() \
				and _sauce_parts != null and _boss_bounty_paid_for != _press_king.get_instance_id():
			_boss_bounty_paid_for = _press_king.get_instance_id()
			_sauce_parts.grant_coins(SauceParts.BOSS_BOUNTY, _press_king.global_position + Vector3.UP * 1.5)
		if _is_authority() and is_instance_valid(_press_king) and not _press_king.is_alive() and _press_king.act_time >= 1.9 and is_instance_valid(_truck_arrival) and not _truck_arrival.played:
			show_combat_warning(_truck_arrival.final_at,Vector3.ZERO,6.2,TRUCK_ARRIVAL_CUE)
			if is_instance_valid(_net) and _net.is_online():
				_net.broadcast_combat_warning(_truck_arrival.final_at,Vector3.ZERO,6.2,TRUCK_ARRIVAL_CUE)
			return
		if is_instance_valid(_press_king) and not _press_king.is_alive() \
				and _press_king.act_time >= 1.9 and is_instance_valid(_truck_arrival) \
				and _truck_arrival.arrived and _party_at_fire_truck() \
				and _truck_exit_requested and _truck_results_ready:
			_stage_clear_emitted = true
			set_gameplay_input_enabled(false)
			stage_cleared.emit()
		return
	var alive := 0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.is_alive():
			alive += 1
	_update_stage_objective(alive)
	if alive == 0:
		_stage_clear_emitted = true
		set_gameplay_input_enabled(false)
		stage_cleared.emit()


func _tomatina_refuge_status() -> String:
	if _local == null or _horde_spawned:
		return ""
	var room := TomatinaMap.safe_room_at(StreetMap.cell_at(_local.player.global_position))
	if room < 0:
		return ""
	var present := 0
	var standing := 0
	for shooter: Shooter in _shooters.values():
		if not needs_regroup(shooter.player):
			continue
		standing += 1
		if TomatinaMap.safe_room_at(StreetMap.cell_at(shooter.player.global_position)) == room:
			present += 1
	if present == standing and room <= _tomatina_checkpoint:
		if room > _tomatina_healed_room:
			return L10n.t("%s · 문을 닫으면 체력이 회복돼요") % L10n.t(TomatinaMap.safe_room_names()[room])
		var next := [L10n.t("시장 골목"), L10n.t("축제 본부"), L10n.t("교회 광장")]
		return L10n.t("%s · 체크포인트 확보  /  다음 · %s") % [L10n.t(TomatinaMap.safe_room_names()[room]), next[room]]
	return L10n.t("%s · 집결 %d/%d") % [L10n.t(TomatinaMap.safe_room_names()[room]), present, standing]


func _tomatina_action_hint() -> String:
	if not _local_loot_hold.is_empty():
		return ""
	if is_instance_valid(play_support) and _local != null:
		return play_support.interaction_hint()
	if _local == null or _local.player.state != MayoPlayer.State.NORMAL:
		return ""
	for teammate: Shooter in _shooters.values():
		if _can_rescue_teammate(_local.player, teammate.player):
			return ""
	var key := "[%s] " % preload("res://scripts/game_options.gd").key_label("interact", "E")
	var at := _local.player.global_position
	if is_instance_valid(_press_king) and not _press_king.is_alive() and is_instance_valid(_truck_arrival) and _truck_arrival.in_reach(_local.player) and TomatinaMap.in_rect(_fire_truck_zone,at):
		return key + L10n.t("구조대에 맡기고 출발") if _party_at_fire_truck() else L10n.t("생존 팀원이 소방차에 모이면 출발할 수 있어요")
	if not _horde_spawned and TomatinaMap.in_rect(_siren_zone, at):
		return key + L10n.t("발전기 켜기")
	if _hose_slot_of(_local.peer_id) >= 0:
		return key + L10n.t("호스 끄기")
	var slot := _hose_slot(at)
	if slot >= 0 and _hose_ready() and not _hose_users.has(slot):
		return key + L10n.t("물 호스 사용")
	if _refuge_shower_in_reach(at) >= 0:
		return key + L10n.t("몸에 묻은 토마토 자국 씻기")
	if _refuge_shop_room < 0 and _refuge_shop_in_reach(at) >= 0:
		return key + L10n.t("상점 열기")
	return ""


func _update_stage_objective(alive := -1) -> void:
	if _stage_objective == null:
		return
	if practice_range:
		# 사무실의 안내판이 같은 자리에 있다(`OfficeLobby`): 이 판은 띄우지 않는다.
		_objective_card.hide()
		return
	if is_instance_valid(_texas_fair):
		_stage_objective.show_fair(_texas_fair, _local != null and _local.sauce_kind != ContaminationGrid.KIND_MAYO)
		return
	if map_kind == MapKind.TOMATINA:
		var objective := ""
		if not _horde_spawned:
			objective = L10n.t("교회 광장으로 이동")
			if _local != null and TomatinaMap.in_rect(_plaza_rect, _local.player.global_position):
				objective = L10n.t("발전기를 켜세요")
			elif is_instance_valid(_rubble_gate) and _rubble_gate.is_active():
				objective = _rubble_gate.objective_text()
			if is_instance_valid(_lost_items):
				objective += _lost_items.objective_suffix().replace("\n", "\n◇  ")
			if is_instance_valid(_truck_rescue):
				objective += _truck_rescue.objective_suffix().replace("\n", "\n◇  ")
		elif _finale_elapsed < FINALE_DURATION:
			objective = L10n.t("광장 방어 %d초") % ceili(FINALE_DURATION - _finale_elapsed)
			var flank := _hose_wave_pending > 0 and _flank_left > 0
			objective += L10n.t("  ·  버티면 호스 사용 가능")
			if _hose_wave_pending > 0:
				objective += L10n.t("\n측면 %d마리") % _hose_wave_pending
			if (flank or (_hose_wave_pending == 0 and _approach_left > 0)) and _local != null:
				var toward := _local.player.to_local(_flank_at if flank else _approach_at)
				var direction := [L10n.t("정면"), L10n.t("오른쪽"), L10n.t("뒤쪽"), L10n.t("왼쪽")][posmod(roundi(atan2(toward.x, -toward.z) / (PI * 0.5)), 4)] as String
				objective += ("  ·  " if _hose_wave_pending > 0 else "\n") + direction + L10n.t(" 접근")
		elif not is_instance_valid(_press_king):
			var pending := _horde_pending + _hose_wave_pending
			objective = L10n.t("광장 방어 · 남은 적 %d") % maxi(0, _finale_remaining - pending) if _finale_remaining > 0 else L10n.t("광장 방어 · 종소리가 들린다")
			if pending > 0:
				objective += L10n.t(" · 접근 중 %d") % pending
			elif _last_guard.is_finite() and _local != null:
				var offset := _local.player.to_local(_last_guard)
				var bearing := [L10n.t("정면"), L10n.t("오른쪽"), L10n.t("뒤쪽"), L10n.t("왼쪽")][posmod(roundi(atan2(offset.x, -offset.z) / (PI * 0.5)), 4)] as String
				objective += " · %s %dm" % [bearing, roundi(offset.length())]
			if _hose_users.is_empty():
				objective += L10n.t("  ·  호스 사용 가능")
			elif _local != null and _hose_slot_of(_local.peer_id) < 0:
				objective += L10n.t("  ·  호스 엄호")
		elif _press_king.is_alive():
			var armor := L10n.t("갑옷 · 호스를 맞혀 세척")
			if _press_king.armor_broken:
				armor = L10n.t("갑옷 파괴 · 드러난 속살 조준")
			elif _press_king.exposed_left > 0.0:
				armor = L10n.t("속살 노출 %d초 · 소스 분사") % ceili(_press_king.exposed_left)
			elif _press_king.wash_progress() > 0.0:
				armor = L10n.t("갑옷 세척 %d%%") % floori(_press_king.wash_progress() * 100.0)
			objective = L10n.t("토마토 압착왕  %d%%  |  %s") % [ceili(_press_king.health_fraction() * 100.0), armor]
		else:
			objective = L10n.t("소방차가 외벽을 뚫고 진입합니다")
			if is_instance_valid(_truck_arrival) and _truck_arrival.arrived:
				objective = truck_prompt()
				if _party_at_fire_truck():
					objective = "[%s] " % preload("res://scripts/game_options.gd").key_label("interact", "E") + objective
		var refuge := _tomatina_refuge_status()
		if _refuge_status_label.text != refuge:
			_refuge_status_label.text = refuge
		_refuge_status_label.visible = not refuge.is_empty()
		if _stage_objective.text == objective:
			return
		var phase := objective.get_slice("\n", 0).get_slice(" ", 0)
		if phase != _objective_phase:
			_objective_phase = phase
			if _objective_pulse != null and _objective_pulse.is_valid():
				_objective_pulse.kill()
			_stage_objective.modulate = Color("ffbd72")
			_objective_pulse = _stage_objective.create_tween()
			_objective_pulse.tween_property(_stage_objective, "modulate", Color.WHITE, 0.75)
		_stage_objective.text = objective
		return
	if alive < 0:
		alive = 0
		for enemy in _enemies:
			if is_instance_valid(enemy) and enemy.is_alive():
				alive += 1
	_stage_objective.present(L10n.t("목표 · 남은 적 %d명 처치") % alive)


## One caption, to everybody. Only the line's index travels: the text itself is a
## table both ends already have.
func tutorial_broadcast_line(line_id: int, urgent := false, tag := 0) -> void:
	if not _is_authority():
		return
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tutorial_line(line_id, urgent, tag)


## A caption that has stopped applying, withdrawn everywhere at once.
func tutorial_broadcast_cancel(tag: int) -> void:
	if not _is_authority():
		return
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tutorial_cancel(tag)


func apply_tutorial_cancel(tag: int) -> void:
	if _tutorial != null:
		_tutorial.cancel_lines(tag)


## The stage, the roster and who has topped up. Sent when one of them changes and
## to a peer as it joins -- never per frame, so no ordinary state packet can make
## a caption play twice.
func tutorial_broadcast_state() -> void:
	if not _is_authority() or _tutorial == null:
		return
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tutorial_state(_tutorial.state())


func apply_tutorial_state(data: PackedInt32Array) -> void:
	if _tutorial != null:
		_tutorial.apply_state(data)


func apply_tutorial_line(line_id: int, urgent := false, tag := 0) -> void:
	if _tutorial != null:
		_tutorial.show_line(line_id, urgent, tag)


const ALLEY_AMBUSH_HALF_LENGTH := 6.0
const ALLEY_AMBUSH_HALF_WIDTH := 12.0
var _sprung_alley_ambushes := {}


func _build_street_breakout(enemy: MayoEnemy, tag: StringName, leg: int) -> void:
	var breakout := TomatinaBreakout.new()
	var truck_ambush := TomatinaMap.is_truck_ambush(tag)
	breakout.name = "TruckBreakout" + String(tag).trim_prefix("truck_ambush") if truck_ambush else "MarketBreakout"
	breakout.tag = tag
	breakout.leg = leg
	var cab: ContaminableObject
	if truck_ambush:
		var truck := TomatinaMap.breakout_truck_boxes(tag)
		_create_wall(truck[1].name, truck[1].position, truck[1].size, truck[1].color, true, true)
		cab = _walls.back()
		_create_wall(truck[0].name, truck[0].position, truck[0].size, truck[0].color, true, true)
		var occupied := TomatinaMap.blocked_cells(false)
		occupied.merge(TomatinaMap._box_cells([truck[1]] as Array[Dictionary]))
		var floor_cells := TomatinaMap.floor_cells()
		for cell: Vector2i in TomatinaMap._box_cells([truck[0]] as Array[Dictionary]):
			if floor_cells.has(cell) and not occupied.has(cell):
				breakout.parking_cells.append(cell)
	else:
		var sill := TomatinaMap.at_cell(TomatinaMap.STREET_PROFILE.MARKET_SHUTTER)
		var size := TomatinaBreakout.SHUTTER_SIZE
		_create_wall("MarketShutter", sill + Vector3.UP * (size.y * 0.5), size, Color("725045"), true, true)
	add_child(breakout)
	breakout.build(enemy, _walls.back(), cab, _tomatina_art)
	# The panels stand proud of the boxes and burst off with the monster.
	_add_mesh_paint_each(breakout)
	_street_breakouts.append(breakout)


func _advance_street_breakout(breakout: TomatinaBreakout, delta: float, players: Array) -> void:
	if not _is_authority() or breakout.opened:
		return
	if breakout.windup > 0.0:
		breakout.windup = maxf(0.0, breakout.windup - delta)
		if breakout.windup <= 0.0001:
			breakout.windup = 0.0
			var direction := breakout.charge.normalized()
			breakout.enemy.begin_breach_charge(direction, breakout.charge.length() + 2.8)
			_emit_breakout_cue(breakout, BREAKOUT_BREACH_CUE, direction, 0.36)
		return
	var nearest := BREAKOUT_RANGE * BREAKOUT_RANGE
	var charge := Vector3.ZERO
	for player: MayoPlayer in players:
		if player.state != MayoPlayer.State.NORMAL:
			continue
		var at := player.global_position
		var offset := at - breakout.global_position
		var ground := TomatinaMap.ground_height(at)
		var distance := Vector2(offset.x, offset.z).length_squared()
		if offset.z > -1.4 or distance > nearest \
				or absf(at.y - ground - MayoPlayer.CAPSULE_HEIGHT * 0.5) > 1.5:
			continue
		if not _breakout_lane_clear(breakout, at, ground):
			continue
		nearest = distance
		charge = at - breakout.enemy.global_position
		charge.y = 0.0
	if not charge.is_zero_approx():
		breakout.charge = charge
		breakout.windup = 0.75 if breakout.tag == &"truck_ambush" else BREAKOUT_RATTLE_SECONDS
		_emit_breakout_cue(breakout, BREAKOUT_RATTLE_CUE, Vector3.ZERO, breakout.windup)


## Which brute truck this player is standing at the cargo door of, or -1. One
## that has gone off, or is rattling already, has nothing left to try.
func ambush_truck_in_reach(player: MayoPlayer) -> int:
	for index in _street_breakouts.size():
		var breakout := _street_breakouts[index]
		if breakout.opened or breakout.windup > 0.0 or not TomatinaMap.is_truck_ambush(breakout.tag):
			continue
		var offset := player.global_position - breakout.global_position
		if Vector2(offset.x, offset.z).length_squared() < AMBUSH_TRUCK_REACH * AMBUSH_TRUCK_REACH:
			return index
	return -1


## Somebody tried the cargo door: the brute comes out at them, by the same
## rattle and charge as when the party walks past, without waiting for a lane.
func _spring_ambush_truck(index: int, player: MayoPlayer) -> void:
	if not _is_authority() or index < 0 or index >= _street_breakouts.size():
		return
	var breakout := _street_breakouts[index]
	if breakout.opened or breakout.windup > 0.0:
		return
	var charge := player.global_position - breakout.enemy.global_position
	charge.y = 0.0
	if charge.is_zero_approx():
		charge = Vector3.BACK
	breakout.charge = charge
	breakout.windup = BREAKOUT_RATTLE_SECONDS
	_emit_breakout_cue(breakout, BREAKOUT_RATTLE_CUE, Vector3.ZERO, BREAKOUT_RATTLE_SECONDS)
	if is_instance_valid(_truck_rescue):
		_truck_rescue.warn_of_trap(breakout.global_position)


func _breakout_lane_clear(breakout: TomatinaBreakout, at: Vector3, ground: float) -> bool:
	# Sweep the brute's width so a clear eye line around the pier can't send
	# its shoulders into stone. Only the breakable part is removed by the charge.
	var brute := breakout.enemy
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = (brute.get_node("Body") as CollisionShape3D).shape
	query.collision_mask = 1
	query.transform.origin = brute.global_position + Vector3.UP * 0.14
	query.motion = Vector3(at.x, ground + brute.stand_height() + 0.14, at.z) - query.transform.origin
	var ignored: Array[RID] = [breakout.solid.get_rid()]
	for shooter: Shooter in _shooters.values():
		ignored.append(shooter.player.get_rid())
	for body: MayoEnemy in _enemies:
		if body.global_position.distance_squared_to(brute.global_position) < (BREAKOUT_RANGE + 5.0) ** 2:
			ignored.append(body.get_rid())
	for prop in _charge_props:
		ignored.append(prop.wall.get_rid())
		for slot in prop.slot_fills:
			ignored.append(slot.get_rid())
	query.exclude = ignored
	var fraction := get_world_3d().direct_space_state.cast_motion(query)
	return fraction.size() == 2 and fraction[0] >= 0.999


func _emit_breakout_cue(breakout: TomatinaBreakout, cue: int, direction: Vector3, duration: float) -> void:
	var at := breakout.global_position
	show_combat_warning(at, direction, duration, cue)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(at, direction, duration, cue)


func _advance_alley_ambushes(encounter_targets: Array) -> void:
	for group in TomatinaMap.ALLEY_AMBUSHES.size():
		if _sprung_alley_ambushes.has(group):
			continue
		var plan: Array = TomatinaMap.ALLEY_AMBUSHES[group]
		var trip_cell: Vector2 = plan[1]
		var trip := TomatinaMap.at_cell(trip_cell)
		var front_cell := Vector2(plan[2][0][1]) + Vector2.ONE * 0.5
		var forward := trip_cell.direction_to(front_cell)
		for player: MayoPlayer in encounter_targets[plan[0]]:
			if player.state != MayoPlayer.State.NORMAL or player.global_position.y > 2.8:
				continue
			var offset := player.global_position - trip
			var flat := Vector2(offset.x, offset.z)
			if absf(flat.dot(forward)) <= ALLEY_AMBUSH_HALF_LENGTH \
					and absf(flat.cross(forward)) <= ALLEY_AMBUSH_HALF_WIDTH:
				_sprung_alley_ambushes[group] = true
				break


func _park_tomatina_grunt(index: int, enemy: MayoEnemy, at: Vector3) -> void:
	var key := Vector2i(floori(at.x / DORMANT_GRUNT_CELL_SIZE), floori(at.z / DORMANT_GRUNT_CELL_SIZE))
	var members: Array = _dormant_grunt_cells.get_or_add(key, [])
	members.append(index)
	_dormant_cell_by_enemy[index] = key
	_max_dormant_sight_range = maxf(_max_dormant_sight_range, enemy.sight_range + 1.0)
	_active_tomatina_enemies.erase(index)
	_active_tomatina_order_dirty = true
	enemy.set_simulation_dormant(true)


func _wake_tomatina_enemy(index: int) -> void:
	if not _dormant_cell_by_enemy.has(index):
		return
	var key := _dormant_cell_by_enemy[index]
	_dormant_cell_by_enemy.erase(index)
	var members := _dormant_grunt_cells[key]
	members.erase(index)
	if members.is_empty():
		_dormant_grunt_cells.erase(key)
	var enemy := _enemies[index]
	enemy.set_simulation_dormant(false)
	_active_tomatina_enemies[index] = true
	_active_tomatina_order_dirty = true


func _wake_nearby_tomatina_grunts(encounter_targets: Array) -> void:
	if _dormant_grunt_cells.is_empty():
		return
	for leg in encounter_targets.size():
		var nearby_players: Array = encounter_targets[leg]
		for player: MayoPlayer in nearby_players:
			var at := player.global_position
			var first_x := floori((at.x - _max_dormant_sight_range) / DORMANT_GRUNT_CELL_SIZE)
			var last_x := floori((at.x + _max_dormant_sight_range) / DORMANT_GRUNT_CELL_SIZE)
			var first_z := floori((at.z - _max_dormant_sight_range) / DORMANT_GRUNT_CELL_SIZE)
			var last_z := floori((at.z + _max_dormant_sight_range) / DORMANT_GRUNT_CELL_SIZE)
			for z in range(first_z, last_z + 1):
				for x in range(first_x, last_x + 1):
					var members: Variant = _dormant_grunt_cells.get(Vector2i(x, z))
					if members == null:
						continue
					for offset in range(members.size() - 1, -1, -1):
						var index: int = members[offset]
						var enemy := _enemies[index]
						if posmod(int(enemy.get_meta("encounter", 3)), encounter_targets.size()) != leg:
							continue
						var reach := enemy.sight_range + 1.0
						var gap := enemy.global_position - at
						if nearby_players.size() > 1 and gap.length_squared() > reach * reach:
							continue
						if absf(gap.x) <= reach and absf(gap.z) <= reach:
							_wake_tomatina_enemy(index)


func _advance_enemies(delta: float) -> void:
	if _enemies.is_empty() and not is_instance_valid(_texas_encounters):
		return
	# This world's own players, not `get_nodes_in_group`. Groups are tree-wide,
	# and the two-player harness runs four whole worlds side by side in one
	# tree: a group lookup hands this world's enemies the other worlds' players
	# to chase, walk at and knock about. Physics groups are safe because the
	# raycast is already scoped to a world; tree groups are not.
	var targets: Array = []
	for shooter in _shooters.values():
		targets.push_back(shooter.player)
	if is_instance_valid(_texas_encounters) and _stage_input_enabled and not _stage_clear_emitted:
		_texas_encounters.advance(delta, targets)
		_texas_fair.objectives.advance(delta, self)
	var encounter_targets := [[], [], [], []]
	var encounter_bounds: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2()]
	var refuge_targets: Dictionary[int, Array] = {}
	var alley_targets := []
	var indices: Variant = _enemies.size()
	if map_kind == MapKind.TOMATINA:
		_update_tomatina_checkpoint(targets)
		var entrances: Dictionary[int, int] = {}
		for player: MayoPlayer in targets:
			var position := player.global_position
			var room := _nav.refuge_at(position)
			if room >= 0:
				if not refuge_targets.has(room):
					refuge_targets[room] = []
					entrances[room] = _nav.open_refuge_encounters(room)
				refuge_targets[room].append(player)
				for entrance_leg in encounter_targets.size():
					if entrances[room] & (1 << entrance_leg):
						_add_encounter_target(encounter_targets, encounter_bounds, entrance_leg, player)
				continue
			var leg := TomatinaMap.encounter_at(StreetMap.cell_at(position))
			if leg >= 0:
				_add_encounter_target(encounter_targets, encounter_bounds, leg, player)
				if leg == 3 and not TomatinaMap.in_rect(_plaza_rect, position):
					alley_targets.push_back(player)
		if not _horde_spawned:
			_advance_alley_ambushes(encounter_targets)
		for breakout in _street_breakouts:
			if breakout.leg >= 0:
				_advance_street_breakout(breakout, delta, encounter_targets[breakout.leg])
		_wake_nearby_tomatina_grunts(encounter_targets)
		if _active_tomatina_order_dirty:
			_active_tomatina_order.assign(_active_tomatina_enemies.keys())
			# Keep the original roster order for the shared sensing budget.
			_active_tomatina_order.sort()
			_active_tomatina_order_dirty = false
		indices = _active_tomatina_order
	elif is_instance_valid(_texas_encounters):
		indices = _texas_encounters.active_enemies
	# A summoned grunt comes for whoever is on the street, whichever leg it
	# popped on: it follows the party out of its section until it is left behind.
	var street_targets: Array = _spawner.street_players() if is_instance_valid(_spawner) else []
	# The first active steerer takes a spatial snapshot for the rest of the tick.
	# A quiet encounter needs no buckets even if the whole roster is loaded.
	var buckets: Dictionary
	var buckets_ready := false
	var neighbours_by_cell := {}
	var target_load := {}
	if map_kind == MapKind.TOMATINA and targets.size() > 1:
		for index in indices:
			var enemy := _enemies[index]
			if enemy.is_alive() and is_instance_valid(enemy._visible_target):
				var peer := enemy._visible_target.peer_id
				target_load[peer] = int(target_load.get(peer, 0)) + 1
	var frame := Engine.get_physics_frames()
	var budgeted := map_kind == MapKind.TOMATINA and _nav != null
	if budgeted:
		_nav.begin_enemy_tick(debug_profile_enabled)
	for index: int in indices:
		var enemy: MayoEnemy = _enemies[index]
		# Rebuild the ordered snapshot next tick. Preserve the network slot.
		if enemy.vanished and enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT and map_kind == MapKind.TOMATINA:
			_active_tomatina_enemies.erase(index)
			_active_tomatina_order_dirty = true
			continue
		if enemy.hidden_in_breakout or enemy.vanished or enemy.get_meta(&"tomatina_suspended", false):
			continue
		# Still hopping down from where it popped: the spawner is moving it.
		if is_instance_valid(_spawner) and _spawner.is_jumping(index):
			continue
		# Which of the party this one is coming for. Normally all of them, and the
		# body picks the nearest; the tutorial narrows it for the opening fight so
		# a party of two is not both rushers' problem while the other player
		# watches. The rule lives there, not here.
		var walk_ticks := 1
		var chasing: Array = targets
		if map_kind == MapKind.TOMATINA:
			var leg := int(enemy.get_meta("encounter", 3))
			chasing = encounter_targets[leg]
			if enemy.has_meta(TomatinaSpawner.STREET_SPAWN):
				chasing = street_targets
			elif enemy.has_meta("alley_ambush"):
				var group := int(enemy.get_meta("alley_ambush"))
				if _horde_spawned or not _sprung_alley_ambushes.has(group):
					chasing = []
				elif leg == 3:
					chasing = alley_targets
				# In co-op, both ends move on the same cue, even around a blind corner.
				# Their special attacks still require their ordinary line of sight.
				enemy.horde_alert = chasing.size() > 1
			elif enemy.has_meta(TomatinaMap.ALLEY_REINFORCEMENT):
				if _horde_spawned:
					chasing = []
				elif leg == 3:
					chasing = alley_targets
			var at := enemy.global_position
			var room := -1
			if not refuge_targets.is_empty():
				room = _nav.refuge_at(at)
				if refuge_targets.has(room):
					chasing = refuge_targets[room]
			if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
				if enemy.vanished or enemy._rested:
					continue
				if enemy.burst_tier >= 2 and _prime_nearby_overripe(enemy, chasing):
					continue
				enemy.street_floor = _floor
				enemy.plaza_floor = _floor if _horde_spawned and leg == 3 and TomatinaMap.in_rect(_plaza_rect, at) else null
				if enemy.plaza_floor != null and enemy.is_alive() and not chasing.is_empty():
					walk_ticks = enemy.plaza_walk_ticks(frame, targets)
					if walk_ticks == 0:
						continue
				var reach := enemy.sight_range + 1.0
				var can_sense := not chasing.is_empty() and (room >= 0 \
					or encounter_bounds[leg].grow(reach).has_point(Vector2(at.x, at.z)))
				if not can_sense and not chasing.is_empty() and refuge_targets.is_empty():
					can_sense = _nav.refuge_at(at) >= 0
				if can_sense and chasing.size() > 1:
					# A split team can enclose a long, empty stretch of street.
					can_sense = false
					for player: MayoPlayer in chasing:
						if at.distance_squared_to(player.global_position) <= reach * reach:
							can_sense = true
							break
				if not can_sense and enemy.rest_outside_sight(float(index % 6) / 60.0):
					# Scripted waves and ambushes still react to their encounter cues.
					if not enemy.has_meta("horde") and not enemy.has_meta("alley_ambush") \
							and not enemy.has_meta(TomatinaMap.ALLEY_REINFORCEMENT):
						_park_tomatina_grunt(index, enemy, at)
					continue
			if enemy.is_alive() and not enemy.vanished \
					and (enemy.kind != MayoEnemy.EnemyKind.TOMATO_BALL or enemy.is_ball_live()):
				enemy.in_mustard = _floor.is_slowing_at(at)
		elif is_instance_valid(_texas_encounters):
			chasing = _texas_encounters.targets_for(enemy, targets)
			if chasing.is_empty() and enemy.is_alive() and enemy.has_meta(&"fair_standing") \
					and not (enemy is TexasFairEncounters.PopLote and enemy.is_shaking()):
				# Distant guards keep their authored positions and don't run physics.
				continue
			enemy.in_mustard = _floor.is_slowing_at(enemy.global_position)
		elif _tutorial != null:
			chasing = _tutorial.targets_for(enemy, targets)
		# Dead ones are advanced too: they are still toppling.
		var previous_position: Vector3 = enemy.global_position
		enemy._crowd_side = 1.0 if index % 2 == 0 else -1.0
		# Half the bodies re-steer each tick and the other half hold last tick's
		# smoothed answer. The steering is smoothed over a fifth of a second
		# anyway, so a tick of age is nothing it can see.
		enemy.crowd_hold = (frame + index) % 2 == 1 if walk_ticks == 1 else (frame + index) / walk_ticks % 2 == 1
		if not enemy.crowd_hold and enemy.is_alive() and enemy.needs_crowd_steering():
			if not buckets_ready:
				var use_active := is_instance_valid(_texas_encounters) or (budgeted and _horde_spawned)
				buckets = _crowd_buckets(indices if use_active else _enemies.size())
				buckets_ready = true
			var cell := _crowd_cell(previous_position)
			if not neighbours_by_cell.has(cell):
				neighbours_by_cell[cell] = _crowd_neighbours(buckets, cell)
			enemy.crowd_peers = neighbours_by_cell[cell]
		var hit := enemy.advance_walk(delta * walk_ticks, chasing, target_load, walk_ticks) \
			if walk_ticks > 1 else enemy.advance(delta, chasing, target_load)
		if map_kind == MapKind.TOMATINA and enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL and enemy.is_ball_live():
			_sweep_bowled_grunts(enemy, previous_position)
		if _blast_grid_built and _blast_grid_in_tick:
			_update_blast_cell(index, enemy.global_position)
			for ball_index in enemy.ball_pool.size():
				_update_blast_cell(index + 1 + ball_index, enemy.ball_pool[ball_index].global_position)
		if _tutorial != null and _tutorial.holds_bruiser(enemy):
			enemy.global_position = TutorialCourseScript.constrain_bruiser(
				enemy.global_position, previous_position, enemy.radius)
		if map_kind == MapKind.TOMATINA:
			if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT or enemy.kind == MayoEnemy.EnemyKind.TOMATO_BRUTE:
				_paint_crawl_trail(enemy, previous_position)
			if enemy.kind == MayoEnemy.EnemyKind.CAPRESE_CRAWLER:
				_try_cast_cheese_thread(index, enemy, delta)
			var burst_at: Vector3 = enemy.take_burst_request()
			if burst_at != Vector3.INF:
				_burst_tomato(enemy, burst_at)
			var victim: MayoPlayer = enemy.take_spit_request()
			if victim != null:
				_launch_spit(enemy, victim)
		if hit == null:
			continue
		# The swing landed. Whether it costs anything is the sequence's to say
		# during its scripted beats -- and it is asked about *this* body hitting
		# *this* player, so a hold on the tutorial's burger never covers anything
		# else on the street.
		if _tutorial != null and not _tutorial.allows_contact_damage(enemy, hit):
			continue
		_damage_player(hit, enemy.contact_damage)
	if budgeted:
		_nav.end_enemy_tick()
		if debug_profile_enabled:
			debug_timings_us.enemy_navigation += _nav.enemy_navigation_us
			debug_timings_us.enemy_visibility += _nav.enemy_visibility_us
			debug_timings_us.enemy_movement += _nav.enemy_movement_us
			debug_timings_us.enemy_crowd += _nav.enemy_crowd_us


## The live bodies, by the coarse `CROWD_CELL` they stand in. Bowled tomatoes
## are left out here as they are in `_crowd_direction`: nothing steers round
## a thing that rolls through it.
func _crowd_buckets(indices: Variant) -> Dictionary:
	var buckets := {}
	for index: int in indices:
		var other := _enemies[index]
		if not is_instance_valid(other) or not other.is_alive() \
				or other.kind == MayoEnemy.EnemyKind.TOMATO_BALL:
			continue
		if other.hidden_in_breakout or other.get_meta(&"tomatina_suspended", false):
			continue
		var key := _crowd_cell(other.global_position)
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].push_back(other)
	return buckets


func _crowd_cell(at: Vector3) -> Vector2i:
	return Vector2i(int(floor(at.x / CROWD_CELL)), int(floor(at.z / CROWD_CELL)))


## Only build the blast index if an explosion needs it. During the tick, moved
## bodies update their cells before burst requests are resolved.
func _blast_candidates(centre: Vector3, radius: float) -> Array[MayoEnemy]:
	var extent := Vector3(radius, 0.0, radius)
	return _blast_candidates_in_box(centre - extent, centre + extent)


func _blast_candidates_in_box(lower: Vector3, upper: Vector3) -> Array[MayoEnemy]:
	if not _blast_grid_in_tick:
		return _enemies
	if not _blast_grid_built:
		_blast_cells.clear()
		_blast_buckets.clear()
		for index in _enemies.size():
			var enemy := _enemies[index]
			if is_instance_valid(enemy) and not enemy.vanished:
				_update_blast_cell(index, enemy.global_position)
		_blast_grid_built = true
	var low := _crowd_cell(lower)
	var high := _crowd_cell(upper)
	var indexes: Array[int] = []
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, z)
			if _blast_buckets.has(cell):
				indexes.append_array(_blast_buckets[cell])
	# Preserve the order of simultaneous hits and the order they queue bursts.
	indexes.sort()
	var candidates: Array[MayoEnemy] = []
	for index in indexes:
		candidates.append(_enemies[index])
	return candidates


func _update_blast_cell(index: int, at: Vector3) -> void:
	var cell := _crowd_cell(at)
	if _blast_cells.has(index):
		var previous := _blast_cells[index]
		if previous == cell:
			return
		_blast_buckets[previous].erase(index)
	_blast_cells[index] = cell
	if not _blast_buckets.has(cell):
		_blast_buckets[cell] = []
	_blast_buckets[cell].append(index)


## The bodies within a cell of this one in every direction: everything the
## steering could be pushed by, and nothing it could not. It includes the body
## itself, which `_crowd_direction` already skips.
func _crowd_neighbours(buckets: Dictionary, centre: Vector2i) -> Array:
	var out: Array = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var bucket = buckets.get(centre + Vector2i(dx, dz))
			if bucket != null:
				out.append_array(bucket)
	return out


func _add_encounter_target(groups: Array, bounds: Array[Rect2], leg: int, player: MayoPlayer) -> void:
	var at := Vector2(player.global_position.x, player.global_position.z)
	bounds[leg] = Rect2(at, Vector2.ZERO) if groups[leg].is_empty() else bounds[leg].expand(at)
	groups[leg].append(player)


## Record a checkpoint once all surviving players regroup in the same refuge, and heal them when its
## doors are shut behind them. Each refuge heals the party once.
func _update_tomatina_checkpoint(players: Array) -> void:
	var room := -1
	for player: MayoPlayer in players:
		if not needs_regroup(player):
			continue
		var current := TomatinaMap.safe_room_at(StreetMap.cell_at(player.global_position))
		if current <= _tomatina_healed_room or (room >= 0 and room != current):
			return
		room = current
	if room < 0:
		return
	_tomatina_checkpoint = maxi(_tomatina_checkpoint, room)
	for door in _refuge_doors:
		if door.room_index == room and not door.is_fully_closed():
			return
	_tomatina_healed_room = room
	for player: MayoPlayer in players:
		if player.state != MayoPlayer.State.DEAD:
			player.heal_to_full()


## Only consume the mine if the victim can actually launch. Health and the
## resulting fall travel together in the normal player state packet.
func hit_popcorn_mine(victim: MayoPlayer, origin: Vector3) -> bool:
	if not _is_authority() or is_cinematic_active() or practice_range:
		return false
	if not victim.try_floor_launch(origin, POPCORN_PUSH_SPEED, POPCORN_LIFT_SPEED):
		return false
	_damage_player(victim, POPCORN_DAMAGE)
	return true


## The authority runs the death clock. Tomatina allows teammate rescues
## before checkpoint fallback; other maps return the player to the start.
## Clients see the DEAD state and timer in the normal player-state packet.
##
## What it does not do is wash them. The sauce on the body and on the glasses is
## the player's to deal with: the glasses come clean when they wipe them, and
## nothing cleans the body. Handing back a spotless body on death would make
## dying the fastest way to clean your glasses.
func _damage_player(player: MayoPlayer, amount: float) -> void:
	if is_cinematic_active() or practice_range:
		return
	var before := player.health
	var died := player.take_damage(amount)
	if is_instance_valid(play_support):
		play_support.note_damage(player.peer_id, before - player.health, died)
	if not died:
		return
	player.begin_death()
	# 쓰러지면 2~5번 칸에 든 것(토마토, 명품, 이네스 물건)을 그 자리에 쏟는다(2026-12-06).
	if stage_mode:
		var fallen := _shooter_of(player)
		if fallen != null:
			_drop_carried_items(fallen)
	# Where a teammate can pick them up they can also drag themselves toward
	# one, at a fraction of a walk, once the clip has played out.
	player.crawl_allowed = map_kind == MapKind.TOMATINA and stage_mode
	# The clip starts on the frame they die, not the frame after: `_process`
	# would pick the state up a render frame later, and on the frame it matters
	# most the body would still be standing in its carry pose.
	var shooter := _shooter_of(player)
	if shooter != null:
		_update_player_animation(shooter)


func _advance_player_respawns() -> void:
	for shooter in _shooters.values():
		var player := shooter.player as MayoPlayer
		if player.state != MayoPlayer.State.DEAD or player.state_time() < player.death_duration:
			continue
		var tomatina := map_kind == MapKind.TOMATINA and stage_mode
		if tomatina and player.state_time() < TOMATINA_RESCUE_WINDOW and _has_standing_teammate(player):
			continue
		_tomato_charge_started.erase(shooter.peer_id)
		var spawn := _tomatina_respawn_position(shooter.spawn_slot) if tomatina else spawn_position_for(shooter.spawn_slot)
		player.finish_respawn(spawn)
		if map_kind == MapKind.TOMATINA:
			_clear_respawn_visor(shooter)
		# 구조받지 못하고 다시 살아난 사람의 병은 가득 차 있다. 스테이지 2도 마찬가지다(2026-11-26).
		# 팀원이 일으켜 세운 경우는 다르다 -- `_advance_tomatina_rescues`.
		shooter.sauce = 1.0
		shooter.player_animation_name = StringName()
		if shooter.player_animation != null:
			shooter.player_animation.stop()
		# **The sauce on them stays on them.** Dying does not wash you: the body
		# and the glasses keep every cell, on every peer, and the glasses come
		# clean the one way they ever did -- the player wipes them.
		#
		# `reset_state` cancelled a wipe that was running, so the server's note
		# that this player is mid-wipe has to go with it. Without this line
		# `_finish_wipes` sees a wipe whose timer has "run out", and clears the
		# lenses for everybody -- exactly the free clean this rule is against.
		_wiping.erase(player.peer_id)


func _clear_respawn_visor(shooter: Shooter) -> void:
	if shooter.player.visor != null:
		shooter.player.visor.clear()
	_pending_splats.append_array(PackedInt32Array([SPLAT_VISOR_CLEAR, shooter.peer_id, 0, 0]))
	shooter.player.damage_grace = 0.8
	shooter.player.slip_grace = 1.2


func resident_rescue_counts() -> Array:
	if not is_instance_valid(_truck_rescue) or _truck_rescue.vans.is_empty():
		return []
	return [_truck_rescue.rescued_count(), _truck_rescue.vans.size()]


func resident_rescue_summary() -> String:
	var counts := resident_rescue_counts()
	return "" if counts.is_empty() else L10n.t("주민 구조 %d/%d") % counts


func mission_report() -> Dictionary:
	return play_support.report() if is_instance_valid(play_support) else {}


func can_admit_waiting_player() -> bool:
	if map_kind != MapKind.TOMATINA or _horde_spawned or is_cinematic_active() \
			or (is_instance_valid(_tomatina_sectors) and _tomatina_sectors.is_transitioning()):
		return false
	return _party_refuge_room() >= 0


func _party_refuge_room() -> int:
	var room := -1
	for shooter: Shooter in _shooters.values():
		if shooter.player.state == MayoPlayer.State.DEAD:
			continue
		var current := TomatinaMap.safe_room_at(StreetMap.cell_at(shooter.player.global_position))
		if current < 0 or (room >= 0 and room != current):
			return -1
		room = current
	return room


func waiting_player_spawn(slot: int) -> Vector3:
	var room := _party_refuge_room()
	return _tomatina_refuge_spawn(room, slot) if room >= 0 else _tomatina_respawn_position(slot)


func _tomatina_respawn_position(slot: int) -> Vector3:
	var room := _tomatina_checkpoint
	if is_instance_valid(_tomatina_sectors):
		var sector := _tomatina_sectors.active_sector
		room = clampi(room, sector - 1, mini(sector, TomatinaMap.safe_rooms().size() - 1))
	if room < 0:
		return spawn_position_for(slot)
	return _tomatina_refuge_spawn(room, slot)


func _tomatina_refuge_spawn(index: int, slot: int) -> Vector3:
	var room: Rect2i = TomatinaMap.safe_rooms()[index]
	return TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5) \
		+ Vector3(-2.1 if slot % 2 == 0 else 2.1, MayoPlayer.CAPSULE_HEIGHT * 0.5, -2.1 if slot % 4 < 2 else 2.1)


func _shooter_of(player: MayoPlayer) -> Shooter:
	for id in _shooters:
		var shooter: Shooter = _shooters[id]
		if shooter.player == player:
			return shooter
	return null


## What is left in the local player's tank, for the HUD.
func local_sauce() -> float:
	return _local.sauce if _local != null else 0.0


## Takes the enemies out of the world, for the checks that are not about them.
##
## Most of what this project measures -- how a body moves relative to its aim,
## whether two screens agree on a fall, what a strand does in the air -- is
## measured over several seconds with the player standing still or walking a
## fixed line. An enemy that walks up and shoves them mid-measurement produces a
## real failure about something the check was not asking after, and it does it
## intermittently, depending on how far away the nearest one happened to spawn.
## Cheaper and clearer than every such check teleporting them over the horizon.
func debug_clear_enemies() -> void:
	for enemy in _enemies:
		enemy.queue_free()
	_enemies.clear()
	if is_instance_valid(_texas_encounters):
		_texas_encounters.active_enemies.clear()
	if is_instance_valid(_spawner):
		_spawner.reset()
	_active_tomatina_enemies.clear()
	_active_tomatina_order.clear()
	_active_tomatina_order_dirty = false
	_dormant_grunt_cells.clear()
	_dormant_cell_by_enemy.clear()
	_max_dormant_sight_range = 0.0
	_bowled_tomatoes.clear()
	_pending_healing_deaths.clear()
	_healing_deaths.clear()
	_largest_enemy_radius = 0.0


func enemy_count() -> int:
	return _enemies.size()


func enemy_at(index: int) -> MayoEnemy:
	if index < 0 or index >= _enemies.size():
		return null
	return _enemies[index]


## Position, yaw, health and health ceiling for every enemy, in index order --
## the order every peer built them in. The ceiling is in here because the party
## scaling moves it and only the server knows the party -- see
## `MayoEnemy.network_state`.
func enemy_state(start := 0, count := -1) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	fill_enemy_state(data, start, count)
	return data


func fill_enemy_state(data: PackedFloat32Array, start: int, count: int) -> void:
	var end := _enemies.size() if count < 0 else mini(_enemies.size(), start + count)
	if end <= start:
		data.clear()
		return
	data.resize((end - start) * ENEMY_STATE_STRIDE)
	for index in range(start, end):
		var enemy := _enemies[index]
		var position := enemy.global_position
		var offset := (index - start) * ENEMY_STATE_STRIDE
		data[offset] = position.x
		data[offset + 1] = position.y
		data[offset + 2] = position.z
		data[offset + 3] = enemy.facing_yaw
		data[offset + 4] = enemy.health
		data[offset + 5] = enemy.network_pose()
		data[offset + 6] = enemy.max_health


func apply_enemy_state(data: PackedFloat32Array, interpolate := false, start := 0, indexed := false) -> void:
	if start < 0:
		return
	var fair := is_instance_valid(_texas_encounters)
	var stride := ENEMY_STATE_STRIDE + int(indexed)
	if indexed and (not fair or data.size() % stride != 0):
		return
	for row in range(data.size() / stride):
		var at := row * stride
		var index := start + row
		if indexed:
			index = int(data[at])
			at += 1
		# Unreliable movement may beat the reliable vendor spawn.
		if index < 0 or index >= _enemies.size():
			continue
		var enemy := _enemies[index]
		if fair and enemy.vanished:
			continue
		var was_alive := enemy.is_alive()
		var was_at := enemy.global_position
		enemy.apply_network_state(
			Vector3(data[at], data[at + 1], data[at + 2]),
			data[at + 3], data[at + 4], data[at + 5], data[at + 6], interpolate)
		# A client throws its own fragments when the packet says a tomato died
		# -- or a bowled one vanished under the floor, which is how it retires
		# after a wall. The stains arrived down the splat batch already; the
		# radius is the same on every peer by construction.
		if was_alive and not enemy.is_alive() and not _is_authority():
			# Taken away rather than killed (`retire_tomatina_enemy`): nothing to draw.
			if fair:
				_texas_encounters.hide_enemy(enemy, index, enemy.global_position.y > RETIRED_ENEMY_DEPTH + 1.0)
				continue
			if enemy.global_position.y <= RETIRED_ENEMY_DEPTH + 1.0 					and enemy.kind != MayoEnemy.EnemyKind.TOMATO_BALL:
				enemy.vanish()
				continue
			if _is_overripe(enemy):
				enemy.vanish()
				continue
			_tomato_down(enemy)
		if enemy.burst_radius <= 0.0:
			continue
		if was_alive and not enemy.is_alive():
			_blast_fragments(enemy.global_position, enemy.burst_radius)
		elif enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL \
				and was_at.y > -10.0 and enemy.global_position.y < -40.0:
			_blast_fragments(was_at, enemy.burst_radius)


func set_enemy_authority(authority: bool) -> void:
	for enemy in _enemies:
		enemy.authority = authority
		if is_instance_valid(_texas_encounters):
			enemy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON if authority else Node.PHYSICS_INTERPOLATION_MODE_OFF
			enemy.reset_physics_interpolation()


## The yellow arrow off the sketch, flat on the ground in the start plaza,
## pointing the way out. Meshes only, no collider: it is a sign, and a strand
## that crosses it has to reach the floor grid underneath.
func _build_start_marker(at := Vector3.ZERO) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("f0a500")
	material.emission_enabled = true
	material.emission = Color("f0a500")
	material.emission_energy_multiplier = 0.15 if map_kind == MapKind.TOMATINA else 0.6
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var marker := Node3D.new()
	marker.name = "StartArrow"
	add_child(marker)
	marker.position = at
	if map_kind == MapKind.TOMATINA:
		marker.scale = Vector3(0.36, 0.10, 0.36)

	# Painted on the road, so it is sized by the road rather than in metres.
	var scale: float = StreetMap.SCALE

	var shaft := MeshInstance3D.new()
	shaft.name = "Shaft"
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(1.1 * scale, 0.04, 4.2 * scale)
	shaft.mesh = shaft_mesh
	shaft.position = Vector3(0.0, 0.02, 3.0 * scale)
	marker.add_child(shaft)

	var head := MeshInstance3D.new()
	head.name = "Head"
	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.0
	head_mesh.bottom_radius = 1.5 * scale
	head_mesh.height = 0.04
	head_mesh.radial_segments = 3
	head.mesh = head_mesh
	head.position = Vector3(0.0, 0.02, 0.4 * scale)
	# A 3-sided cylinder points +x in its own frame; turn the point north.
	head.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	marker.add_child(head)

	for child in marker.get_children():
		(child as MeshInstance3D).material_override = material
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_stream_visual(visual_name: String, material: Material, point_capacity := -1) -> StreamVisual:
	var visual := StreamVisualScript.new() as StreamVisual
	visual.name = visual_name
	visual.setup(material, maximum_point_count if point_capacity < 0 else point_capacity)
	add_child(visual)
	return visual


## 발이 바닥에서 이만큼 안에 있어야 바닥의 소스를 밟은 것이다: 연석이나 얇은 잔해는 들고, 트럭은 안 든다.
const FLOOR_SAUCE_REACH := 0.35


## 이 사람의 발이 바닥 높이에 있는가. 바닥 소스의 격자는 높이를 버려서, 트럭 지붕 위에서 물어도 그 밑
## 도로의 소스를 답한다. 그래서 바닥 소스가 사람에게 하는 일(튀는 케찹, 머스타드, 마요)은 모두 이것부터
## 묻는다. 텍사스 박람회는 격자가 땅과 높은 층을 스스로 나눈다(`FloorContamination.raised_layer_width`).
func _feet_at_floor(player: MayoPlayer) -> bool:
	if map_kind == MapKind.TEXAS_FAIR:
		return true
	var at := player.global_position
	var ground: float = _floor.terrain_height.call(at) if _floor.terrain_height.is_valid() \
		else _floor.global_position.y
	return absf(at.y - MayoPlayer.CAPSULE_HEIGHT * 0.5 - ground) <= FLOOR_SAUCE_REACH


## Running over a painted cell trips the player. The test is a plain cell
## lookup on the same grid the floor draws, so it is exact and repeatable:
## there is no probability anywhere in it.
func _update_slip(shooter: Shooter) -> void:
	var player := shooter.player
	if not player.can_slip() or not player.is_running() or not _feet_at_floor(player):
		return
	# Asked of the floor, not decided here. "Is this spot slippery" is a fact
	# about the floor, and the floor is what the shader draws from -- so what
	# trips you and what you can see cannot come apart. Nothing about this is
	# player-shaped: when the enemies are meant to slip too, they call the same
	# function and get the same answer.
	var contact := player.global_position
	if map_kind == MapKind.TEXAS_FAIR:
		contact.y -= MayoPlayer.CAPSULE_HEIGHT * 0.5
	if _floor.is_slippery_at(contact):
		player.begin_slip()
		# The sequence is told *that this player just went over*, rather than
		# being left to notice a body that is not upright. A state poll cannot
		# tell a fresh slip from the tail of an old one, and the opening fight
		# leaves plenty of old ones lying around.
		if _tutorial != null:
			_tutorial.note_slip(shooter.peer_id)


## **Who is standing in mustard, asked once a frame for every body there is.**
##
## Pushed onto the bodies rather than pulled by them: a player and a monster have
## no handle on the floor node, and the slip test is arranged the same way round
## for the same reason. One `is_slowing_at` per body per frame is a single cell
## lookup each -- the same cost the slip test already pays.
##
## Unlike the slip test this does not care whether anyone is running. Mayo trips
## you at a run and is harmless at a walk; mustard drags whatever is in it, which
## is the whole of what it is for.
func _update_mustard_field() -> void:
	for shooter in _shooters.values():
		var player: MayoPlayer = shooter.player
		if is_instance_valid(player):
			var contact := player.global_position
			if map_kind == MapKind.TEXAS_FAIR:
				contact.y -= MayoPlayer.CAPSULE_HEIGHT * 0.5
			player.in_mustard = _feet_at_floor(player) and _floor.is_slowing_at(contact)
	if is_instance_valid(_texas_encounters):
		for index in _texas_encounters.active_enemies:
			var enemy := _enemies[index]
			if enemy.is_alive():
				enemy.in_mustard = _floor.is_slowing_at(enemy.global_position)
		return
	if map_kind == MapKind.TOMATINA:
		# Query enemy footing when it is about to move. Resting grunts have
		# no movement to slow, and recheck the surface on their first tick back.
		return
	for enemy in _enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.vanished or enemy.hidden_in_breakout:
			continue
		if enemy.kind != MayoEnemy.EnemyKind.TOMATO_BALL or enemy.is_ball_live():
			enemy.in_mustard = _floor.is_slowing_at(enemy.global_position)
			if enemy.grade == MayoEnemy.Grade.MINION and enemy.kind != MayoEnemy.EnemyKind.TOMATO_BALL \
					and enemy.is_on_floor() and _floor.is_slippery_at(enemy.global_position):
				var momentum := enemy.velocity + enemy._shove + enemy._blast_push
				if Vector2(momentum.x, momentum.z).length() > 2.0:
					enemy.skid(momentum * 1.4, 0.82)


## World-space aim for the nozzle and its shots.
func _aim_basis(shooter: Shooter = null) -> Basis:
	if shooter == null:
		shooter = _local
	return Basis.from_euler(Vector3(effective_aim_pitch(shooter), shooter.aim_yaw + shooter.stream_recoil_yaw, 0.0))


func aim_pitch_offset(shooter: Shooter) -> float:
	return shooter.aim_recoil_pitch + shooter.stream_recoil_pitch


func effective_aim_pitch(shooter: Shooter) -> float:
	return _clamp_aim_pitch(shooter.aim_pitch + aim_pitch_offset(shooter))


func _clamp_aim_pitch(pitch: float) -> float:
	var limit := deg_to_rad(pitch_limit_degrees)
	return clampf(pitch, -limit, limit)


func _update_camera() -> void:
	if _local == null or not is_instance_valid(_camera) or not is_instance_valid(_player):
		return
	_sniper_zoom = move_toward(_sniper_zoom, 1.0 if _sniper_aiming() else 0.0,
		get_process_delta_time() * 7.0)
	_camera.fov = _rendered_fov * lerpf(1.0, SauceParts.SNIPER_ZOOM, smoothstep(0.0, 1.0, _sniper_zoom))
	if _crosshair is Crosshair:
		(_crosshair as Crosshair).scope = smoothstep(0.0, 1.0, _sniper_zoom)
	var aim_basis := _aim_basis()
	var body_position := _player.render_position()
	var eye := body_position + Vector3.UP * player_eye_offset(_local)
	var tilt := _player.fall_tilt()
	# The stumble shakes the view in both camera modes; it is small enough that
	# the shoulder camera keeps the capsule in frame.
	var wobble := _player.stumble_wobble()
	if wobble != 0.0:
		aim_basis = aim_basis.rotated(aim_basis.z, deg_to_rad(stumble_camera_roll_degrees) * wobble)
		aim_basis = aim_basis.rotated(aim_basis.x, deg_to_rad(stumble_camera_pitch_degrees) * wobble)
	if _player.confusion_left > 0.0:
		var time := PressKing.CHARGE_CONFUSION_SECONDS - _player.confusion_left
		var strength := smoothstep(0.0, 0.7, _player.confusion_left) * camera_motion_scale
		aim_basis = aim_basis.rotated(aim_basis.z, deg_to_rad(9.0) * sin(time * 8.0) * strength)
		aim_basis = aim_basis.rotated(aim_basis.x, deg_to_rad(3.5) * sin(time * 5.0) * strength)
	# Hit and hose feedback offsets are independent of bottle recoil.
	var shake := _shake_offset(_local) * camera_motion_scale
	var kick := shake.x \
		+ (_local.hose_kick_pitch * 0.42 + _hose_rumble(_local)) * camera_motion_scale
	if kick != 0.0:
		aim_basis = aim_basis.rotated(aim_basis.x, kick)
	if _first_person:
		var shove := clampf(_local.hose_kick_pitch / deg_to_rad(HOSE_KICK_DEGREES), 0.0, 1.0)
		eye += aim_basis.z * (0.07 * shove * camera_motion_scale)
	if shake.y != 0.0:
		aim_basis = aim_basis.rotated(aim_basis.y, shake.y)
	if _first_person:
		if tilt > 0.0:
			# Landing on your back means you end up looking up, so the view
			# pitches back rather than down; going over forwards mirrors it and
			# ends up staring at the floor. Crude on purpose; timing matters more.
			var fall_sign := _player.fall_direction
			aim_basis = aim_basis.rotated(aim_basis.z, deg_to_rad(fall_camera_roll_degrees) * tilt * fall_sign * camera_motion_scale)
			aim_basis = aim_basis.rotated(aim_basis.x, deg_to_rad(fall_camera_pitch_degrees) * tilt * fall_sign * camera_motion_scale)
			eye.y = _falling_eye_height(body_position, eye, tilt)
	else:
		# The shoulder camera keeps the capsule in frame from behind and to the side.
		eye += aim_basis.x * shoulder_offset_right \
			+ aim_basis.y * shoulder_offset_up \
			+ aim_basis.z * shoulder_distance
	_camera.global_transform = Transform3D(aim_basis, eye)


func _falling_eye_height(body_position: Vector3, eye: Vector3, tilt: float) -> float:
	# The capsule stays upright through the fall. Use its feet as the reference
	# in midair, and the higher pavement or platform beneath the rendered eye
	# when the player is sliding across a slope, kerb, or prop.
	var floor_y := body_position.y - MayoPlayer.CAPSULE_HEIGHT * 0.5
	var query := _fall_camera_ground_ray
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	query.from = Vector3(eye.x, body_position.y + 0.12, eye.z)
	query.to = Vector3(eye.x, floor_y - 0.18, eye.z)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	if ground.get("normal", Vector3.ZERO).y > 0.55:
		floor_y = maxf(floor_y, ground.position.y)
	if map_kind == MapKind.TOMATINA and not practice_range:
		floor_y = maxf(floor_y, TomatinaMap.ground_height(eye))
	var clearance := maxf(fall_camera_height, _camera.near * 2.0)
	return maxf(lerpf(eye.y, floor_y + clearance, tilt), floor_y + _camera.near * 2.0)


## Eye height is measured from the feet so a shorter capsule lowers the view.
func player_eye_offset(shooter: Shooter) -> float:
	var foot := MayoPlayer.CAPSULE_HEIGHT * 0.5
	return (eye_height + foot) * float(PLAYER_CHARACTER_SIZE_MULTIPLIERS[shooter.character_index]) - foot


func player_eye_position(shooter: Shooter) -> Vector3:
	return shooter.player.global_position + Vector3.UP * player_eye_offset(shooter)


func _update_aim(shooter: Shooter = null) -> void:
	if shooter == null:
		shooter = _local
	if shooter == null or not is_instance_valid(shooter.player):
		return
	# Recoil turns the aim pivot while movement keeps the body's mouse yaw.
	shooter.player.rotation.y = shooter.aim_yaw
	shooter.aim_pivot.position = Vector3.UP * player_eye_offset(shooter)
	shooter.stream_target = Vector3.INF
	var aim := Vector3(effective_aim_pitch(shooter), shooter.stream_recoil_yaw, 0.0)
	shooter.aim_pivot.rotation = aim
	aim.y += shooter.aim_yaw
	shooter.view_direction = -Basis.from_euler(aim).z
	if is_instance_valid(shooter.procedural_motion):
		aim.x = shooter.procedural_motion.raised_pitch(aim.x)
	shooter.attack_basis = Basis.from_euler(aim)
	shooter.attack_direction = -shooter.attack_basis.z


## Aims at an explicit yaw/pitch in degrees. Used by the headless checks, which
## have no mouse to move.
func debug_set_aim(yaw_degrees: float, pitch_degrees: float) -> void:
	var limit := deg_to_rad(pitch_limit_degrees)
	_local.aim_yaw = deg_to_rad(yaw_degrees) - _local.stream_recoil_yaw
	_local.aim_pitch = clampf(deg_to_rad(pitch_degrees) - aim_pitch_offset(_local), -limit, limit)
	_update_aim()
	_update_camera()


## Aims from the weapon pivot at a world position.
func debug_aim_at(target: Vector3) -> void:
	var to_target := target - _local.aim_pivot.global_position
	if to_target.length_squared() < 0.000001:
		return
	to_target = to_target.normalized()
	debug_set_aim(rad_to_deg(atan2(-to_target.x, -to_target.z)), rad_to_deg(asin(to_target.y)))


func sauce_self_exclusions(shooter: Shooter) -> Array[RID]:
	var excluded: Array[RID] = [shooter.player.get_rid()]
	if is_instance_valid(shooter.visor_hitbox):
		excluded.append(shooter.visor_hitbox.get_rid())
	return excluded


## Glasses face forwards and can protrude past the player collision capsule.
## Treat a ray into the lens like a hit on its wearer.
func cast_sauce_ray(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	var original_mask := query.collision_mask
	var precision := is_instance_valid(_press_king) and _press_king.is_alive() \
		and (original_mask & _press_king.collision_layer) != 0 \
		and Geometry3D.get_closest_point_to_segment(_press_king.global_position,
			query.from, query.to).distance_squared_to(_press_king.global_position) <= 64.0
	var original_exclusions: Array[RID] = []
	if precision:
		original_exclusions = query.exclude
		var excluded := original_exclusions.duplicate()
		excluded.append(_press_king.get_rid())
		query.exclude = excluded
		query.collision_mask |= PressKing.SAUCE_SURFACE_LAYER
	var hit := space.intersect_ray(query)
	var skipped_areas := false
	# Areas, and unseen blockers (`sauce_pass_through`) that only keep bodies out
	# of a gap: the sauce goes on to whatever is actually drawn behind them.
	while not hit.is_empty() and (hit.collider is Area3D \
			or (is_instance_valid(hit.collider) and (hit.collider as Object).has_meta(&"sauce_pass_through"))):
		var area := hit.collider as CollisionObject3D
		# `get_meta` with a null default still reports a missing key.
		var wearer: MayoPlayer = null
		if area.has_meta("visor_player"):
			wearer = area.get_meta("visor_player") as MayoPlayer
		if area is Area3D and is_instance_valid(wearer) \
				and (query.to - query.from).dot(area.global_basis.z) > 0.0:
			hit.collider = wearer
			break
		var excluded := query.exclude
		if not skipped_areas and not precision:
			original_exclusions = excluded.duplicate()
		skipped_areas = true
		excluded.append(area.get_rid())
		query.exclude = excluded
		hit = space.intersect_ray(query)
	# A collider whose shape is not the drawn surface (a door blocker, a brick
	# that falls later) hands the stain to the surface it stands for.
	if not hit.is_empty() and is_instance_valid(hit.collider) \
			and (hit.collider as Object).has_meta(&"sauce_paint_proxy"):
		var proxy := (hit.collider as Object).get_meta(&"sauce_paint_proxy") as ContaminableObject
		if is_instance_valid(proxy):
			hit.collider = proxy
	if skipped_areas or precision:
		query.exclude = original_exclusions
	if precision:
		query.collision_mask = original_mask
		if not hit.is_empty() and hit.collider.has_meta(&"press_king_sauce_surface"):
			return _press_king.sauce_contact(hit)
	return hit


func _target_along_aim(shooter: Shooter, reach: float, stream_offset := Vector3.INF) -> Vector3:
	var eye := shooter.aim_pivot.global_position
	# A wall can intercept a strong stream before its free arc meets the
	# sight. Solve to that surface instead of aiming into the space behind it.
	var depth := _free_stream_depth(shooter, stream_offset, reach) if stream_offset.is_finite() else reach
	var end := eye + shooter.attack_direction * maxf(reach, depth)
	var query := PhysicsRayQueryParameters3D.create(eye, end, GAMEPLAY_RAY_MASK)
	query.exclude = sauce_self_exclusions(shooter)
	query.collide_with_areas = true
	var hit := cast_sauce_ray(get_world_3d().direct_space_state, query)
	if hit.is_empty():
		return eye + shooter.attack_direction * depth
	if stream_offset.is_finite() and eye.distance_squared_to(hit.position) <= reach * reach:
		# Near hits still use their own minimum speed. A distant hit must
		# never buy more pressure than the same squeeze into open space.
		shooter.free_stream_speed_floor = 0.0
	var player := hit.collider as MayoPlayer
	if player != null:
		var other: Shooter = _shooters.get(player.peer_id)
		if other != null and is_instance_valid(other.face_anchor) and other.face_width > 0.0:
			# The reticle's ray already crosses the lens. Use that point on the
			# ray when the capsule's surface is set back from the visible face.
			var lens := _face_mask_position(other, hit.position, shooter.attack_direction)
			if lens.is_finite() and absf(lens.x) <= 0.5 and absf(lens.y) <= 0.5:
				var frame := other.face_anchor.global_transform * other.face_frame
				var height := other.face_width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x
				return frame * Vector3(lens.x * other.face_width, (lens.y - 0.5) * height, 0.0)
	return hit.position


func _stream_launch_speed(shooter: Shooter, full_speed: float) -> float:
	var speed := full_speed * squeeze_pressure(shooter)
	if shooter.sauce_part == SauceParts.Part.FOCUS:
		speed *= 1.28
	if shooter.bottle_boosting and not _is_three_way(shooter):
		speed *= 1.0 + bottle_charge_speed_bonus * shooter.bottle_boost_strength
	return speed


static func _stream_speed_floor(to_target: Vector3, gravity: float, full_speed: float) -> float:
	# Reserve enough pressure for the low arc as the squeeze winds down.
	return minf(full_speed, 1.25 * sqrt(maxf(0.0, gravity * (to_target.length() + to_target.y))))


## With no surface to hit, just graze the sight line instead of crossing it
## on the way up. In the sight's up axis the apex time satisfies h = g*t²/2.
## Spend the remaining launch speed along the sight, accounting for pitch.
func _free_stream_depth(shooter: Shooter, offset: Vector3, reach: float) -> float:
	var up := shooter.attack_basis.y
	var height := -offset.dot(up)
	var travel_scale := extend_speed / maxf(emission_speed, 0.001)
	var gravity := gravity_acceleration * travel_scale * travel_scale
	var pull := gravity * up.y
	if height <= 0.001 or pull <= 0.001:
		return reach
	var time := sqrt(2.0 * height / pull)
	var forward := shooter.attack_direction
	var full_speed := extend_speed * STREAM_PRESSURE_BOOST * sauce_speed_scale(shooter)
	# Keep the original pressure reserve even when a weak jet peaks closer.
	shooter.free_stream_speed_floor = _stream_speed_floor(forward * reach - offset, gravity, full_speed)
	var speed := maxf(_stream_launch_speed(shooter, full_speed), shooter.free_stream_speed_floor)
	var side_speed := offset.dot(shooter.attack_basis.x) / time
	var forward_squared := speed * speed - 2.0 * height * pull - side_speed * side_speed
	if forward_squared <= 0.0:
		return reach
	var distance := sqrt(forward_squared) * time - 0.5 * gravity * forward.y * time * time
	return offset.dot(forward) + distance if distance > 0.05 else reach


func _stream_aim_target(shooter: Shooter) -> Vector3:
	if not shooter.stream_target.is_finite():
		var eye := shooter.aim_pivot.global_position
		var offset := part_launch_origin(shooter, shooter.sauce_part) - eye
		var reach := aim_convergence_distance + maxf(0.0, offset.dot(shooter.attack_direction))
		shooter.free_stream_speed_floor = 0.0
		shooter.stream_target = _target_along_aim(shooter, reach, offset)
	return shooter.stream_target


func _emit_point(shooter: Shooter = null, first_step := -1.0) -> void:
	if shooter == null:
		shooter = _local
	var point := MayoPoint.new()
	point.first_step = first_step
	# Both jitters use the aim's own axes rather than the world up axis, which
	# degenerates to a zero vector when aiming straight up or down.
	var aim_basis := shooter.attack_basis
	var focused := shooter.sauce_part == SauceParts.Part.FOCUS
	var spread := 0.28 if focused else 1.0
	var jitter := shooter.rng.randf_range(-lateral_position_jitter, lateral_position_jitter) * spread
	var launch := part_launch_origin(shooter, shooter.sauce_part)
	var forward_offset := 0.0 if is_instance_valid(shooter.character_muzzle) else muzzle_forward_offset
	point.position = launch + shooter.attack_direction * forward_offset + aim_basis.x * jitter
	var to_target := _stream_aim_target(shooter) - point.position
	if shooter == _local and _first_person and is_instance_valid(shooter.weapon_sway):
		var eye := shooter.aim_pivot.global_position
		var view := -shooter.aim_pivot.global_basis.z
		var tip := _first_person_tip(shooter, shooter.sauce_part) - eye
		var tip_depth := tip.dot(view)
		# Match the viewmodel on screen without sliding the strand backwards
		# toward the camera before it rejoins the world-space trajectory.
		# Against a wall the real bottle stands closer to the eye than the drawn one.
		if tip_depth > 0.05:
			var offset := eye + tip * maxf(1.0, (launch - eye).dot(view) / tip_depth) - launch
			var side := Vector3(aim_basis.x.x, 0.0, aim_basis.x.z).normalized()
			point.draw_lateral = side * offset.dot(side)
			point.draw_offset = offset - point.draw_lateral
	var angle := shooter.rng.randf_range(-yaw_angle_jitter, yaw_angle_jitter) * spread
	point.last_collision_position = _bottle_sweep_origin(shooter, launch)
	# Speed jitter is independent of the yaw jitter above: it spreads where a
	# point runs out of pressure, and so spreads the landing point along the
	# strand axis rather than across it.
	# The squeeze's own pressure, which falls away across a burst -- this is what
	# shortens the throw as the hand closes. Applied here rather than to the
	# points already out: those have left the nozzle and keep whatever they were
	# given.
	var full_speed := extend_speed * STREAM_PRESSURE_BOOST * sauce_speed_scale(shooter)
	var speed := _stream_launch_speed(shooter, full_speed) \
		* (1.0 + shooter.rng.randf_range(-speed_magnitude_jitter, speed_magnitude_jitter))
	if focused:
		point.range_scale = 1.6
	# A shaken bottle throws further: faster out of the nozzle, and carried
	# longer before the pressure leaves it.
	# 3갈래는 흔들어 쏘면 멀리 가는 대신 가닥이 모인다(`_emit_lanes`).
	if shooter.bottle_boosting and not _is_three_way(shooter):
		point.range_scale *= 1.0 + bottle_charge_range_bonus * shooter.bottle_boost_strength
	var travel_scale := extend_speed / maxf(emission_speed, 0.001)
	var gravity := gravity_acceleration * travel_scale * travel_scale
	var flight_time := 0.0
	if to_target.dot(shooter.attack_direction) > 0.05:
		var minimum := shooter.free_stream_speed_floor
		if minimum <= 0.0:
			minimum = _stream_speed_floor(to_target, gravity, full_speed)
		speed = maxf(speed, minimum)
		flight_time = _reticle_flight_time(to_target, speed, gravity)
	var velocity: Vector3
	if flight_time > 0.0:
		velocity = to_target / flight_time + Vector3.UP * (gravity * flight_time * 0.5)
		point.aimed_until = flight_time + 1.0 / float(Engine.physics_ticks_per_second)
		point.sight_origin = shooter.aim_pivot.global_position
		point.sight_time = flight_time
		# In sight space the height left to climb is proportional to
		# (1-t)*(1-drop/height*t). Use that same fraction on both axes.
		var height := to_target.dot(aim_basis.y)
		if height > 0.001:
			point.draw_curve = minf(1.0, 0.5 * gravity * aim_basis.y.y * flight_time * flight_time / height)
	else:
		var movement := shooter.player.velocity
		velocity = shooter.attack_direction * speed + Vector3(movement.x, 0.0, movement.z) \
			* inherited_player_velocity * travel_scale
	point.velocity = velocity.rotated(aim_basis.y, angle + shooter.lane_angle)
	point.launch_direction = point.velocity.normalized()
	point.collision_slot = shooter.next_collision_slot
	point.burst_index = shooter.burst_index
	point.sauce = shooter.sauce_kind
	var slots := maxi(raycast_frame_stride, 2)
	shooter.next_collision_slot = (shooter.next_collision_slot + 1) % slots
	shooter.points.push_back(point)


const STREAM_PRESSURE_BOOST := 1.32


## Solve the shorter flight time at the selected speed. This form also works
## when the sight points straight up or down, since it divides by time, not XZ reach.
static func _reticle_flight_time(offset: Vector3, speed: float, gravity: float) -> float:
	var distance_squared := offset.length_squared()
	var term := speed * speed - gravity * offset.y
	var discriminant := term * term - gravity * gravity * distance_squared
	if term <= 0.0 or discriminant < 0.0 or distance_squared < 0.000001:
		return 0.0
	return sqrt(2.0 * distance_squared / (term + sqrt(discriminant)))


## Latches the pairs that have come apart, once a frame, before anything asks.
func _update_connections(shooter: Shooter) -> void:
	StrandDynamics.update_connections(shooter.points, strand_break_distance,
		falling_break_distance, extend_speed * STREAM_PRESSURE_BOOST, emission_speed)
func _break_distance_squared(front: MayoPoint = null, back: MayoPoint = null) -> float:
	return StrandDynamics.break_distance_squared(front, back,
		strand_break_distance, falling_break_distance, extend_speed * STREAM_PRESSURE_BOOST, emission_speed)


func _apply_inertial_follow(player_movement: Vector3, shooter: Shooter = null) -> void:
	if shooter == null:
		shooter = _local
	StrandDynamics.apply_inertial_follow(shooter.points, shooter.burst_index,
		player_movement, PointPhase.AIR, front_follow, follow_curve_power)
func _apply_release_pressure_loss(shooter: Shooter = null) -> void:
	if shooter == null:
		shooter = _local
	StrandDynamics.apply_release_pressure_loss(shooter.points, shooter.burst_index,
		PointPhase.AIR, release_pressure_loss, release_pressure_curve)


func _simulate_points(delta: float, shooter: Shooter = null) -> void:
	if shooter == null:
		shooter = _local
	var points := shooter.points
	if points.is_empty():
		return
	var space_state := get_world_3d().direct_space_state
	var query := _stream_ray
	query.collision_mask = GAMEPLAY_RAY_MASK
	query.collide_with_areas = true
	var own_body := sauce_self_exclusions(shooter)
	var no_exclusions: Array[RID] = []
	var excluded_self := false
	query.exclude = no_exclusions
	var physics_frame := int(Engine.get_physics_frames())
	var stride := maxi(raycast_frame_stride, 1)
	var authority := _is_authority()
	# Distant teammate ribbons are visual on guests. Sweep their accumulated
	# path in staggered slots, while keeping floor contacts immediate.
	var distant_remote := not authority and _local != null \
		and shooter != _local \
		and shooter.player.global_position.distance_squared_to(_local.player.global_position) > 40.0 ** 2
	if distant_remote:
		stride = maxi(stride, 2)
	var catch_up_motion := point_spacing * float(stride + 1)
	if distant_remote:
		catch_up_motion = maxf(catch_up_motion, extend_speed * 2.0 * delta)
	# Faster travel compresses the entire flight, including the falling tail.
	# Scaling velocity by k requires gravity * k² for the same spatial arc.
	# stream_range only ends pressure; it does not stop a point or its damage.
	var travel_scale := extend_speed / maxf(emission_speed, 0.001)
	var gravity := gravity_acceleration * travel_scale * travel_scale
	var pressure_lifetime := point_time_lifetime * emission_speed / maxf(extend_speed, 0.001)
	var motion_floor_squared := raycast_min_accumulated_motion * raycast_min_accumulated_motion
	var catch_up_squared := catch_up_motion * catch_up_motion
	var near_floor_height := strand_thickness * 1.25
	var phase_slot := physics_frame % stride
	var cut_cheese := authority and not _cheese_threads.is_empty()
	var three_way := _is_three_way(shooter)
	for point in points:
		if point.phase == PointPhase.LANDING:
			point.landing_age += delta
			continue

		var step := point.first_step if point.first_step >= 0.0 else delta
		point.first_step = -1.0
		var previous_age := point.age
		point.age += step
		if point.powered:
			var time_expired := use_time_lifetime and point.age >= pressure_lifetime * point.range_scale
			var distance_expired := use_distance_lifetime and point.distance_travelled >= stream_range * point.range_scale
			if time_expired or distance_expired:
				point.powered = false
		var travel_velocity := point.velocity
		# A trigger release cannot pull back liquid that is approaching the sight.
		var drag_step := point.age - maxf(previous_age, point.aimed_until)
		if point.release_time >= 0.0 and drag_step > 0.0:
			var elapsed := point.release_time / RELEASE_SETTLE_TIME
			point.release_time += drag_step * travel_scale
			var end := point.release_time / RELEASE_SETTLE_TIME
			var average := (_release_ease_area(end) - _release_ease_area(elapsed)) / (end - elapsed)
			var before := maxf(0.00001, lerpf(1.0, point.release_speed_scale, smoothstep(0.0, 1.0, elapsed)))
			var after := lerpf(1.0, point.release_speed_scale, smoothstep(0.0, 1.0, end))
			var travel_ratio := lerpf(1.0, lerpf(1.0, point.release_speed_scale, average) / before, drag_step / step)
			var speed_ratio := after / before
			travel_velocity.x *= travel_ratio
			travel_velocity.z *= travel_ratio
			point.velocity.x *= speed_ratio
			point.velocity.z *= speed_ratio
			if end >= 1.0:
				point.release_time = -1.0
		# Pressure controls the stream's reach and cohesion. Every emitted drop
		# is already in free flight, including while the trigger stays down.
		var pull := gravity * step
		point.velocity.y -= pull
		travel_velocity.y -= pull * 0.5

		var previous := point.position
		var next := previous + travel_velocity * step
		point.distance_travelled += previous.distance_to(next)
		var accumulated_squared := point.last_collision_position.distance_squared_to(next)
		var should_cast := accumulated_squared >= motion_floor_squared and (phase_slot == point.collision_slot % stride \
			or next.y <= near_floor_height or accumulated_squared >= catch_up_squared)
		if should_cast:
			query.from = point.last_collision_position
			query.to = next
			var exclude_self := point.distance_travelled < self_hit_distance
			if excluded_self != exclude_self:
				query.exclude = own_body if exclude_self else no_exclusions
				excluded_self = exclude_self
			query.hit_from_inside = point.first_collision
			point.first_collision = false
			if debug_profile_enabled:
				debug_raycast_count += 1
			var hit := cast_sauce_ray(space_state, query)
			if not hit.is_empty() and (hit.normal as Vector3).is_zero_approx():
				hit.normal = (query.from - query.to).normalized()
			if cut_cheese and not _cheese_threads.is_empty():
				var end: Vector3 = next if hit.is_empty() else hit.position
				_cut_cheese_by_stream(point.last_collision_position, end)
			if not hit.is_empty():
				# Everything the strand touches is landed on. Only the server's
				# copy marks anything: every peer runs this same code for every
				# shooter, but a client's splats would be its own guess, so it
				# waits for the broadcast.
				var collider := hit.collider as Node
				var sauce := point.sauce if point.sauce >= 0 else shooter.sauce_kind
				var on_floor: bool = collider != null and collider.is_in_group("mayo_floor")
				# Presentation first, and **above the authority test on purpose**:
				# the spray and the splat are what the hit looks and sounds like,
				# and a client that waited for the server's splat broadcast would
				# see the sauce arrive, pause, and only then react. Nothing below
				# paints, damages or is sent.
				if collider != null:
					var on_body := collider is MayoEnemy
					if on_body and (collider as MayoEnemy).is_alive():
						_note_stream_contact(collider as MayoEnemy, hit.position,
							hit.normal, point.velocity, shooter, sauce)
					else:
						_spawn_impact_spray(hit.position, hit.normal, point.velocity, false, shooter, 1.0, false, sauce)
						if not muted and not on_body and not splat_sounds.is_empty() and Time.get_ticks_msec() >= _surface_accent_at:
							var local_hit := shooter == _local
							_surface_accent_at = Time.get_ticks_msec() + (185 if local_hit else 290)
							var pitch := 0.84 if on_floor else 1.18
							var distance_gain := clampf(hit.position.distance_to(_camera.global_position) * 0.42, 0.0, 7.0)
							_play_contact_accent(splat_sounds[_feel_rng.randi() % splat_sounds.size()], hit.position,
								pitch + _feel_rng.randf_range(-0.04, 0.04), (-7.0 if local_hit else -12.0) - distance_gain)
				if authority and collider != null:
					if on_floor:
						_record_floor_splat(shooter, point.burst_index, hit.position, sauce, point.velocity)
					elif collider.is_in_group("mayo_contaminable"):
						# 3갈래의 가닥은 한 점이 주는 피해가 기본 줄기보다 적다.
						var lane_damage := -1.0
						if three_way and collider is MayoEnemy:
							lane_damage = (collider as MayoEnemy).sauce_damage_per_hit * SauceParts.THREE_WAY_SCALE
						_record_splat(collider, hit.position, hit.normal, shooter, true, sauce, lane_damage,
							query.to - query.from, ContaminationGrid.BRUSH_POOL,
							hit.get("paint_position", hit.position), hit.get("paint_normal", hit.normal))
				_begin_landing(point, hit.position, hit.normal, on_floor)
			else:
				point.position = next
				point.last_collision_position = next
		else:
			point.position = next

	# Keep strand order and the existing back-to-front droplet order while
	# removing points in one pass, even when a whole strand lands together.
	var strand_cutoff := _strand_cutoff()
	var first_kept := points.size()
	for i in range(points.size() - 1, -1, -1):
		var point := points[i]
		if point.phase == PointPhase.LANDING and point.landing_age >= landing_transition_time:
			if droplets_on_floor if point.landed_on_floor else droplets_on_surfaces:
				_spawn_landing_droplets(point.position, point.sauce if point.sauce >= 0 else shooter.sauce_kind,
					point.landed_on_floor)
		elif point.position.y >= strand_cutoff:
			first_kept -= 1
			if first_kept != i:
				points[first_kept] = point
	if first_kept > 0:
		var retained := points.size() - first_kept
		for i in retained:
			points[i] = points[i + first_kept]
		points.resize(retained)


## The height under which a point of sauce has fallen out of the world and is
## dropped. A metre under the lowest ground there is, not a metre under zero:
## stage 2's street dips to 2.45 m below zero before the last refuge, and with
## the line at -1 every point there was dropped the tick it left the nozzle --
## the bottle hissed and emptied and nothing came out.
func _strand_cutoff() -> float:
	if is_nan(_strand_floor):
		_strand_floor = -1.0
		if map_kind == MapKind.TOMATINA and not practice_range and TomatinaMap.street_profile_enabled():
			var lowest := 0.0
			for cell: Vector2i in TomatinaMap.floor_cells():
				for corner: Vector2 in [Vector2(0.5, 0.5), Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
					lowest = minf(lowest, TomatinaMap.at_cell(Vector2(cell) + corner).y)
			_strand_floor = lowest - 1.0
	return _strand_floor


var _strand_floor := NAN


## Settles a point onto whatever it hit. The offset is along the surface's own
## normal rather than straight up, which is the same thing on a floor and the
## difference between hugging a wall and sinking into it.
func _begin_landing(point: MayoPoint, hit_position: Vector3, hit_normal: Vector3,
		on_floor: bool) -> void:
	point.position = hit_position + hit_normal * 0.008
	point.landed_on_floor = on_floor
	point.last_collision_position = point.position
	point.velocity = Vector3.ZERO
	point.powered = false
	point.phase = PointPhase.LANDING
	point.landing_age = 0.0


## The server paints the floor and queues the same splat for the peers.
##
## The coat travels with the splat. A cell rises once per trigger pull rather
## than once per splat, so every peer has to agree on which pull a splat came
## from -- and it is the server that decides, in the field a floor splat was not
## using. Working it out independently on each machine would mean agreeing on
## burst boundaries as well as on cells, for nothing.
func _record_floor_splat(shooter: Shooter, burst_index: int,
		hit_position: Vector3, stored_sauce := -1, impact_direction := Vector3.ZERO,
		brush := ContaminationGrid.BRUSH_POOL) -> void:
	var sauce := shooter.sauce_kind if stored_sauce < 0 else stored_sauce
	if brush == ContaminationGrid.BRUSH_POOL and not impact_direction.is_zero_approx():
		var travel := _floor.global_basis.inverse() * impact_direction.normalized()
		brush = ContaminationGrid.stroke_brush(Vector2(travel.x, travel.z))
	var frame := int(Engine.get_physics_frames())
	var span := maxi(1, roundi(coat_seconds * float(Engine.physics_ticks_per_second)))
	if shooter.coat_burst != burst_index or frame - shooter.coat_frame >= span:
		shooter.coat_burst = burst_index
		shooter.coat_frame = frame
		_next_coat += 1
		shooter.coat_id = _next_coat
	var impact := _floor.paint_impact(hit_position, shooter.coat_id, sauce, brush)
	if impact.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_FLOOR, sauce, impact.z), shooter.coat_id,
			impact.x, impact.y]))


## The server paints whatever was hit and queues the same splat for the peers.
## Walls and bodies differ only in how the surface is addressed; the strand and
## the batch do not care which one it was.
## `damaging` is false for a lump of thrown spray landing rather than a strand
## point arriving. It marks the surface exactly the same way and does nothing
## else: no contamination damage, no shove, no hit credit. Spray is what the
## impact threw off, not a second impact -- letting it hurt would make the
## damage depend on how many decorative lumps happened to come back down on the
## thing that threw them.
func _record_splat(surface: Node, hit_position: Vector3, hit_normal: Vector3,
		shooter: Shooter, damaging := true, stored_sauce := -1, damage := -1.0,
		impact_direction := Vector3.ZERO, brush := ContaminationGrid.BRUSH_POOL,
		paint_position := Vector3.INF, paint_normal := Vector3.ZERO) -> void:
	var sauce := shooter.sauce_kind if stored_sauce < 0 else stored_sauce
	if is_instance_valid(_texas_fair) and surface.has_meta(&"fair_target"):
		if damaging and _is_authority() and _stage_input_enabled and not _stage_clear_emitted:
			# Valves and the pig's plates both check which sauce landed.
			_texas_fair.objectives.hit(self, surface, sauce)
		return
	if surface is RefugeSurvivors.SauceTarget:
		# They answer back the first time each player does it. The mark itself
		# is painted below, where it landed, like on any other surface.
		var id := (surface as RefugeSurvivors.SauceTarget).survivor_id
		if damaging and _refuge_survivors.register_hit(id, shooter.peer_id):
			if shooter == _local:
				_refuge_survivors.queue_reaction(id)
			else:
				_net.send_refuge_reaction(shooter.peer_id, id)
	var directional := brush == ContaminationGrid.BRUSH_POOL \
		and not impact_direction.is_zero_approx()
	if surface is ContaminableObject:
		var wall := surface as ContaminableObject
		if damaging and wall is LooseProp.Coat and _is_authority():
			wall.struck.emit(hit_position, -hit_normal if impact_direction.is_zero_approx() else impact_direction, _floor)
		if directional:
			brush = ContaminationGrid.stroke_brush(wall.paint_tangent(hit_normal, impact_direction.normalized()))
		brush = wall.position_brush(hit_position, hit_normal, brush)
		var splat := wall.paint_mayo(hit_position, hit_normal, sauce, brush)
		var index := _wall_index(wall)
		if splat.x < 0 or index < 0:
			return
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_WALL, sauce, brush),
			index * FACES_PER_WALL + splat.x, splat.y, splat.z]))
		return
	if directional and (surface is MayoPlayer or surface is MayoEnemy):
		var travel := impact_direction.normalized()
		var u_axis := Vector3.UP.cross(hit_normal).normalized()
		brush = ContaminationGrid.stroke_brush(Vector2(travel.dot(u_axis), travel.y))
	if surface is MayoPlayer:
		var player := surface as MayoPlayer
		# **Mustard slows whoever it lands on, and that includes the party.**
		# The sauce is a tool rather than a side, so friendly fire drags a
		# teammate exactly as it drags a monster -- the alternative is a stream
		# that stops at a body it plainly hit.
		if damaging and sauce == ContaminationGrid.KIND_MUSTARD:
			player.splash_mustard()
		if not _stains_players_here(shooter):
			return
		var splat_start := _pending_splats.size()
		var body_brush := brush
		if player.contamination != null:
			var body := player.contamination
			body_brush = body.grid.position_brush(body._to_grid(hit_position, hit_normal), brush)
		_record_body_splat(player, hit_position, hit_normal, sauce, body_brush)
		_record_visor_splat(player, hit_position, sauce, impact_direction, brush)
		_share_player_stains(splat_start, shooter)
		return
	if surface is StallRoof:
		var roof := surface as StallRoof
		var roof_index := _roofs.find(roof)
		if roof_index < 0:
			return
		if roof.contamination != null:
			brush = roof.contamination.grid.position_brush(roof.contamination._to_grid(hit_position), brush)
		var roof_cell := roof.paint_mayo(hit_position, hit_normal, sauce, brush)
		if roof_cell.x < 0:
			return
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_ROOF, sauce, brush), roof_index,
			roof_cell.x, roof_cell.y]))
		return
	if surface is MayoEnemy:
		var enemy := surface as MayoEnemy
		var stain_at := paint_position if paint_position.is_finite() else hit_position
		var stain_normal := paint_normal if not paint_normal.is_zero_approx() else hit_normal
		if enemy.vanished:
			return
		var index := _enemy_index(enemy)
		if index < 0:
			return
		# The damage and the stain come off the same hit, so what you can see on
		# it is what you have actually done to it. A fallen body still takes the stain.
		# Credit first: the flinch this hit may cause has to shake the view of
		# whoever has been hitting it, this shooter included.
		if damaging and enemy.is_alive():
			if _tutorial != null:
				_tutorial.note_enemy_hit(enemy, sauce)
			_credit_hit(enemy, shooter)
			# Pushed away from whoever is hosing it, for as long as they keep
			# doing it. Set per hit rather than accumulated -- see `take_shove`.
			#
			# A heavy shares the shove out between however many players are on
			# it, counted straight off the credit book updated just above: one
			# bottle barely slows it, the party together holds it off. A minion
			# is pushed by whoever hits it.
			var shove_share := 1.0
			if enemy.shove_needs_party:
				var book: Dictionary = _hit_credit.get(enemy.get_instance_id(), {})
				shove_share = float(book.size()) / float(maxi(shove_full_party, 1))
			enemy.take_shove(shooter.player.global_position, shove_share)
			var crossed_before := enemy._flinch_crossed
			if enemy is PressKing:
				var boss := enemy as PressKing
				if boss.is_weak_spot_hit(stain_at):
					var now_ms := Time.get_ticks_msec()
					if now_ms - shooter.last_weak_spot_ms >= 180:
						shooter.last_weak_spot_ms = now_ms
						var recipient := PackedInt32Array([shooter.peer_id])
						if is_instance_valid(_net) and _net.is_online():
							_net.send_enemy_shake(index, recipient, 0.0, 0.0, 3)
						apply_enemy_shake(index, recipient, 0.0, 0.0, 3)
				boss.take_aimed_sauce_hit(stain_at, damage)
			else:
				# **From behind it hurts more.** A body chasing one player has
				# its back to the rest, so this is what the rest are for. Not
				# the boss, whose answer to "where do I hit it" is its weak spot.
				var dealt := damage
				if backstab_multiplier > 1.0 and enemy.is_behind(shooter.player.global_position):
					dealt = (enemy.sauce_damage_per_hit if damage < 0.0 else damage) * backstab_multiplier
					var now_ms := Time.get_ticks_msec()
					if now_ms - shooter.last_weak_spot_ms >= 180:
						shooter.last_weak_spot_ms = now_ms
						var recipient := PackedInt32Array([shooter.peer_id])
						if is_instance_valid(_net) and _net.is_online():
							_net.send_enemy_shake(index, recipient, 0.0, 0.0, 3)
						apply_enemy_shake(index, recipient, 0.0, 0.0, 3)
				enemy.take_sauce_hit(shooter.player.global_position, dealt)
			_confirm_server_contact(shooter)
			if not enemy.is_alive():
				_broadcast_enemy_shake(enemy, kill_shake_degrees, kill_shake_seconds, 2, stored_sauce)
				_finish_tomato_kill(enemy, shooter)
			elif enemy._flinch_crossed > crossed_before:
				_broadcast_enemy_shake(enemy, flinch_shake_degrees, flinch_shake_seconds, 1, stored_sauce)
			# Ketchup piles up on the body rather than on the floor, and the stack
			# that fills it sets it off. After the hit, so a body the stream has
			# just killed goes off as the corpse it now is instead of soaking one
			# more layer it will never use.
			if sauce == ContaminationGrid.KIND_KETCHUP:
				var before_stack := enemy.ketchup_stacks
				var pop := enemy.soak_ketchup(Time.get_ticks_msec() * 0.001)
				if before_stack != enemy.ketchup_stacks:
					_show_sauce_build_up(enemy, index, stain_at, pop)
				if pop:
					_burst_ketchup(enemy, shooter)
		if damaging and enemy.is_alive() and sauce == ContaminationGrid.KIND_MUSTARD:
			enemy.splash_mustard()
		if enemy.vanished:
			return
		if enemy.contamination != null:
			var body := enemy.contamination
			brush = body.grid.position_brush(body._to_grid(stain_at, stain_normal), brush)
		var enemy_cell := enemy.paint_mayo(stain_at, stain_normal, sauce, brush)
		if enemy_cell.x < 0:
			return
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_ENEMY, sauce, brush), index,
			enemy_cell.x, enemy_cell.y]))


func _part_projectile_impact(hit: Dictionary, shot: Dictionary, profile: Dictionary,
		shooter: Shooter, authority: bool) -> void:
	if shooter == null:
		return
	var at: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var target := hit.collider as Node
	var blast: float = profile.blast
	var blast_damage := float(profile.get("blast_damage", profile.damage * SauceParts.BLAST_DAMAGE_SHARE))
	if shot.part == SauceParts.Part.CANNON:
		# 흔들어 쏜 대포는 더 넓게, 더 세게 터진다.
		blast = SauceParts.cannon_blast(float(shot.get("shake", 0.0)))
		blast_damage = SauceParts.cannon_blast_damage(float(shot.get("shake", 0.0)))
	var sauce: int = shot.sauce
	_spawn_impact_spray(at, normal, shot.velocity, target is MayoEnemy, shooter,
		1.0 if blast <= 0.0 else 3.0, blast > 0.0, sauce)
	if not muted and (shot.part == SauceParts.Part.BURST or shot.part == SauceParts.Part.SNIPER):
		var gain := 1.0 if target is MayoEnemy else -4.0
		_play_contact_accent(first_contact_sound, at, 1.32, gain)
	if not authority or target == null:
		return
	# The mortar's blast replaces the direct hit.
	if shot.part == SauceParts.Part.ARC:
		if is_instance_valid(_texas_fair) and (target.has_meta(&"fair_target") or target is LooseProp.Coat):
			_record_splat(target, at, normal, shooter, true, sauce, -1., shot.velocity)
		_explode_lob_cap(at + normal * 0.08, shooter, sauce,
			SauceParts.mortar_charge(shot.launch_velocity))
		return
	if target.is_in_group("mayo_floor"):
		_record_floor_splat(shooter, shooter.burst_index, at, sauce, shot.velocity)
	elif target.is_in_group("mayo_contaminable"):
		var direct: float = float(profile.damage) * float(shot.get("damage_scale", 1.0))
		if target is MayoEnemy:
			direct = SauceParts.scaled_damage(direct, target as MayoEnemy)
		_record_splat(target, at, normal, shooter, true, sauce, direct, shot.get("impact_direction", shot.velocity),
			ContaminationGrid.BRUSH_POOL, hit.get("paint_position", at), hit.get("paint_normal", normal))
	if blast <= 0.0:
		return

	var center := at + normal * 0.08
	_cut_cheese_by_blast(center, blast)
	for enemy: MayoEnemy in _enemies:
		if enemy == target or not enemy.is_alive() or enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL:
			continue
		if enemy.global_position.distance_squared_to(center) <= blast * blast \
				and _tomato_blast_reaches(center, enemy):
			_record_splat(enemy, enemy.global_position, Vector3.UP, shooter,
				true, sauce, SauceParts.scaled_damage(blast_damage, enemy))
	for teammate: Shooter in _shooters.values():
		var player := teammate.player
		if player.state == MayoPlayer.State.DEAD:
			continue
		if player != target and player.global_position.distance_squared_to(center) <= blast * blast \
				and _tomato_blast_reaches(center, player):
			_record_splat(player, center, Vector3.UP, shooter, false, sauce)
		elif player == target and player.visor != null and _stains_players_here(shooter):
			var lens_from := _pending_splats.size()
			for lens_offset: Vector2 in [Vector2(-0.30, -0.24), Vector2(0.30, -0.24),
					Vector2(-0.30, 0.24), Vector2(0.30, 0.24)]:
				_record_visor_splat(player, player.visor.to_global(Vector3(lens_offset.x, lens_offset.y, -0.75)), sauce)
			_share_player_stains(lens_from, shooter)
	for index in 9:
		var angle := TAU * float(index) / 9.0
		var foot := Vector3(center.x, 0.14, center.z) \
			+ Vector3(cos(angle), 0.0, sin(angle)) * blast * 0.65
		if _tomatina_static_hit(center, foot).is_empty():
			_record_floor_splat(shooter, shooter.burst_index, foot, sauce)


## Replays a batch of splat centre cells from the server. `paint_cell` depends
## on nothing but the centre cell, so this reproduces the server's grid exactly
## rather than approximately -- see probe_determinism.
func apply_splats(data: PackedInt32Array) -> void:
	var index := 0
	while index + 3 < data.size():
		var code := data[index]
		var kind := code & SPLAT_SURFACE_MASK
		var sauce := (code >> SPLAT_SAUCE_SHIFT) & ContaminationGrid.KIND_MASK
		var brush := code >> SPLAT_BRUSH_SHIFT
		if sauce == ContaminationGrid.KIND_DRINK:
			sauce += (code >> SPLAT_DRINK_SHIFT) & 3
			brush = (code & ((1 << SPLAT_DRINK_SHIFT) - 1)) >> SPLAT_BRUSH_SHIFT
		var target := data[index + 1]
		var cell := Vector2i(data[index + 2], data[index + 3])
		index += 4
		if kind == SPLAT_FLOOR:
			_floor.paint_mayo_cell(cell, target, sauce, brush)
			continue
		if kind == SPLAT_FLOOR_CLEAR:
			if target >= 0 and target < HOSE_FLOOR_WASH_RADII.size():
				_floor.wash_cell(cell, HOSE_FLOOR_WASH_RADII[target])
			continue
		if kind == SPLAT_BODY:
			var body_shooter: Shooter = _shooters.get(target)
			if body_shooter != null:
				body_shooter.player.paint_mayo_cell(cell, sauce, brush)
			continue
		if kind == SPLAT_BODY_WASH:
			_apply_refuge_shower(target, cell.x)
			continue
		if kind == SPLAT_BODY_HOSE or kind == SPLAT_VISOR_HOSE:
			var washed_shooter: Shooter = _shooters.get(target)
			if washed_shooter != null:
				var washed_player := washed_shooter.player
				if kind == SPLAT_BODY_HOSE and washed_player.contamination != null:
					washed_player.contamination.wash_cell(cell, HOSE_BODY_WASH_RADIUS)
				elif kind == SPLAT_VISOR_HOSE and washed_player.visor != null:
					washed_player.visor.wash_cell(cell, HOSE_VISOR_WASH_RADIUS)
			continue
		if kind == SPLAT_WALL_CLEAR:
			var cleared_wall := target / FACES_PER_WALL
			if cleared_wall >= 0 and cleared_wall < _walls.size() and is_instance_valid(_walls[cleared_wall]):
				_walls[cleared_wall].wash_cell(target % FACES_PER_WALL, cell, HOSE_WALL_WASH_RADIUS)
			continue
		if kind == SPLAT_ROOF or kind == SPLAT_ROOF_CLEAR:
			if target >= 0 and target < _roofs.size():
				if kind == SPLAT_ROOF_CLEAR:
					_roofs[target].contamination.wash_cell(cell, HOSE_WALL_WASH_RADIUS)
				else:
					_roofs[target].paint_mayo_cell(cell, sauce, brush)
			continue
		if kind == SPLAT_ENEMY or kind == SPLAT_ENEMY_CLEAR:
			if target >= 0 and target < _enemies.size():
				var enemy := _enemies[target]
				if kind == SPLAT_ENEMY_CLEAR:
					if enemy.contamination != null:
						enemy.contamination.wash_cell(cell, HOSE_BODY_WASH_RADIUS)
				elif not enemy.vanished:
					enemy.paint_mayo_cell(cell, sauce, brush)
			continue
		if kind == SPLAT_FACE_WIPE:
			var face_shooter: Shooter = _shooters.get(target)
			if face_shooter != null and face_shooter.player.contamination != null:
				face_shooter.player.contamination.wash_cell(cell, _face_wipe_radius(face_shooter))
			continue
		if kind == SPLAT_VISOR or kind == SPLAT_VISOR_CLEAR:
			var visor_shooter: Shooter = _shooters.get(target)
			if visor_shooter != null and visor_shooter.player.visor != null:
				if kind == SPLAT_VISOR_CLEAR:
					visor_shooter.player.visor.clear()
				else:
					visor_shooter.player.visor.paint_cell(cell, sauce, brush)
			continue
		var wall_index := target / FACES_PER_WALL
		var face := target % FACES_PER_WALL
		if wall_index >= 0 and wall_index < _walls.size() and is_instance_valid(_walls[wall_index]):
			_walls[wall_index].paint_mayo_cell(face, cell, sauce, brush)


## The bottle and all three visible ribbons use the equipped sauce.
func _apply_sauce_look(shooter: Shooter) -> void:
	_update_bottle_gauge(shooter)
	if not is_instance_valid(shooter.air_visual):
		return
	var material := SAUCE_STREAM_MATERIALS[shooter.sauce_kind]
	shooter.air_visual.set_ribbon_material(material)
	shooter.nozzle_visual.set_ribbon_material(material)
	shooter.landing_visual.set_ribbon_material(material)


## **Six stacks of ketchup going off on a body.**
##
## Authority only, and everything it does travels by a road that already exists:
## the damage rides the state packet the enemies' health already rides, and every
## splat it lays down goes into `_pending_splats` like any other. So there is no
## new message for this, and a client cannot make one happen.
##
## **The blast marks; the fragments do not.** What a fragment hits is a matter of
## where the pool happened to throw it, which is not the same on two machines and
## has no business deciding where sauce lands. The stains are worked out here from
## the blast's own centre and radius -- deterministic, and the same on every peer
## because only the splats travel.
# Only the dollop at the impact point grows. The actor and collision stay unchanged.
func _show_sauce_build_up(enemy: MayoEnemy, index: int, at: Vector3, pop: bool) -> void:
	var local_point := enemy.to_local(at)
	var level := 0 if pop else enemy.ketchup_stacks
	show_ketchup_layer(index, local_point, level)
	if is_instance_valid(_net) and _net.is_online():
		_net.send_ketchup_layer(index, local_point, level)


func show_ketchup_layer(index: int, point: Vector3, level: int) -> void:
	if index < 0 or index >= _enemies.size():
		return
	var enemy := _enemies[index]
	if not is_instance_valid(enemy):
		return
	# 죽었거나 사라진 몸에는 덩어리를 다시 붙이지 않는다: 늦게 도착한 쌓임 소식이 허공에 띄운다.
	if level > 0 and (enemy.vanished or not enemy.is_alive()):
		return
	if not _is_authority():
		enemy.ketchup_stacks = level
	if level > 0 and is_instance_valid(_stage_music):
		_stage_music.street_combat(enemy.global_position, false)
	var dollop := enemy.get_node_or_null("KetchupDollop") as MeshInstance3D
	if level == 0:
		# Secondary releases use the carrier's local origin. Only the attached
		# sauce flashes. Damage is resolved immediately on the authority.
		var secondary := point.is_zero_approx()
		if is_instance_valid(dollop):
			dollop.remove_meta("placed")
			point = dollop.position
			dollop.hide()
		if _local != null:
			var at := enemy.to_global(point)
			_spawn_impact_spray(at, Vector3.UP, Vector3.DOWN, true, _local, 2.5, true, ContaminationGrid.KIND_KETCHUP)
			if secondary and map_kind == MapKind.TOMATINA and not practice_range:
				var ground := Vector3(at.x, TomatinaMap.ground_height(at) + 0.06, at.z)
				_pulse_blast_radius(ground, ketchup_burst_radius, 0.28, Color("ff9b42"))
			_play_contact_accent(_tomato_blast_sound, at, 1.88 if secondary else 1.65, -2.0 if secondary else 1.5)
		return
	if not is_instance_valid(dollop):
		dollop = MeshInstance3D.new()
		dollop.name = "KetchupDollop"
		if _ketchup_mesh == null:
			_ketchup_mesh = SphereMesh.new()
			_ketchup_mesh.radial_segments = 12
			_ketchup_mesh.rings = 6
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("e62d13")
			material.roughness = 0.18
			_ketchup_mesh.material = material
		dollop.mesh = _ketchup_mesh
		dollop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		enemy.add_child(dollop)
	if dollop.has_meta("pulse"):
		var pulse: Tween = dollop.get_meta("pulse")
		if pulse.is_valid():
			pulse.kill()
	dollop.show()
	dollop.position = point if level == 1 or not dollop.has_meta("placed") else dollop.position.lerp(point, 0.22)
	dollop.set_meta("placed", true)
	var amount := float(level) / enemy.ketchup_burst_stacks
	var radius := clampf(enemy.radius * 0.65, 0.24, 0.66) * (0.35 + amount)
	dollop.scale = Vector3.ONE * radius
	if level + 1 == enemy.ketchup_burst_stacks:
		var pulse := dollop.create_tween().set_loops(4)
		dollop.set_meta("pulse", pulse)
		pulse.tween_property(dollop, "scale", Vector3(1.18, 0.86, 1.1) * radius, 0.07)
		pulse.tween_property(dollop, "scale", Vector3.ONE * radius, 0.07)
		_play_combat_warning(enemy.global_position, 345.0, 0.18, first_contact_sound, -2.0)


func _burst_ketchup(enemy: MayoEnemy, shooter: Shooter) -> void:
	var chain: Array[MayoEnemy] = [enemy]
	var queued := {enemy: true}
	while not chain.is_empty():
		var source: MayoEnemy = chain.pop_front()
		if source != enemy:
			_show_sauce_build_up(source, _enemy_index(source), source.global_position, true)
		_release_ketchup(source, shooter, chain, queued)


func _release_ketchup(enemy: MayoEnemy, shooter: Shooter, chain: Array[MayoEnemy], queued: Dictionary) -> void:
	var centre := enemy.global_position
	enemy.clear_ketchup()
	if _tutorial != null:
		_tutorial.note_burst(enemy)

	# **Bodies in the blast, the one that carried it included.** Everything inside
	# the radius takes the same hit, and the rim is a hard edge.
	#
	# BALANCE, to come back to) **damage falling off towards the rim.** The obvious
	# alternative: `damage * (1 - gap / radius)`, full at the centre and nothing at
	# the edge, so a blast is worth more the closer the bodies are packed and
	# setting one off in the middle of a crowd beats setting it off at the side of
	# one. It was written that way first and flattened deliberately -- a uniform
	# blast is the one a player can predict from the ring on the floor, and
	# predictable is what a six-stack setup wants to be paid in. Worth trying again
	# once there is a fight big enough to tell the two apart.
	for other in _enemies:
		if not is_instance_valid(other) or not other.is_alive():
			continue
		var gap := other.global_position.distance_to(centre)
		if gap > ketchup_burst_radius or other.get_meta(&"tomatina_suspended", false):
			continue
		if other.ketchup_stacks >= other.ketchup_burst_stacks - 1 and not queued.has(other):
			queued[other] = true
			chain.append(other)
		var damage := ketchup_burst_damage
		# Dealt through the same door a strand hit uses, one notional hit at a
		# time, so a body killed by a blast dies the way a body killed by a stream
		# does -- the flinch, the turn and the topple are all in there.
		var hits := maxi(1, int(round(damage / maxf(other.sauce_damage_per_hit, 0.001))))
		var killed := false
		var crossed_before := other._flinch_crossed
		_credit_hit(other, shooter)
		for _hit in hits:
			if not other.is_alive():
				break
			killed = other.take_sauce_hit(centre)
		# **Sauce landing, not a blast**: the stack going off is ketchup thrown
		# outwards, so what it does to a body is what a stream does -- the same
		# shove, once -- and not the throw a tomato gives.
		other.take_shove(centre)
		if map_kind == MapKind.TOMATINA and other != enemy and other.is_alive() and other.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
			other.take_blast(centre, 6.0)
		_broadcast_blast_hit(other, ContaminationGrid.KIND_KETCHUP)
		if killed or not other.is_alive():
			_broadcast_enemy_shake(other, kill_shake_degrees, kill_shake_seconds, 2)
			_finish_tomato_kill(other, shooter)
		elif other._flinch_crossed > crossed_before:
			_broadcast_enemy_shake(other, flinch_shake_degrees, flinch_shake_seconds, 1)
		_stain_body_with_sauce(other, centre, ContaminationGrid.KIND_KETCHUP)

	# **Players get sauce and nothing else.** A blast the party set off itself, on
	# a body the party was standing next to, that then took their health would be a
	# punishment for using the sauce as intended. It blinds them instead, which
	# costs them the seconds they were about to spend aiming.
	var stains_from := _pending_splats.size()
	if _stains_players_here(shooter):
		for other_shooter in _shooters.values():
			var player: MayoPlayer = other_shooter.player
			if not is_instance_valid(player):
				continue
			if player.global_position.distance_to(centre) > ketchup_burst_radius:
				continue
			_coat_player_splash(player, centre)
	_share_player_stains(stains_from, shooter)

	_ketchup_ground(centre)
	_ketchup_fragments(centre, shooter)


## The mess it leaves on the ground: splats scattered out to the radius, thicker
## in the middle because that is where it went off.
func _ketchup_ground(centre: Vector3) -> void:
	for index in ketchup_ground_splats:
		var angle := _rng.randf_range(0.0, TAU)
		# Square-rooted, so the points are spread evenly over the disc rather than
		# bunched at the middle the way a flat random radius would put them.
		var reach := sqrt(_rng.randf()) * ketchup_burst_radius
		var at := centre + Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
		var cell := _floor.paint_mayo(at, -1, ContaminationGrid.KIND_KETCHUP)
		if cell.x >= 0:
			_pending_splats.append_array(PackedInt32Array([
				_splat_code(SPLAT_FLOOR, ContaminationGrid.KIND_KETCHUP), -1,
				cell.x, cell.y]))


## The pieces that fly. Thrown straight into the impact pool rather than through
## `_spawn_impact_spray`, which is rate-limited so that a stream does not fill the
## pool -- a blast is the one thing that should fill it.
func _ketchup_fragments(centre: Vector3, shooter: Shooter) -> void:
	if _speck_multimesh == null:
		return
	var now := Time.get_ticks_msec() * 0.001
	for index in ketchup_fragments:
		var angle := _rng.randf_range(0.0, TAU)
		# Up and out rather than flat: flat pieces skim the floor and read as the
		# stream, where a body going off throws sauce over everything near it.
		var lift := _rng.randf_range(0.35, 1.0)
		var out := Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(0.5, 1.0)
		var thrown := (out + Vector3.UP * lift).normalized()
		_take_speck(now, centre + thrown * 0.3,
			thrown * ketchup_fragment_speed * _rng.randf_range(0.7, 1.3),
			_rng.randf_range(ketchup_fragment_radius_min, ketchup_fragment_radius_max),
			shooter.peer_id if shooter != null else 1,
			ContaminationGrid.KIND_KETCHUP)


## A body caught in a blast wears it.
func _stain_body_with_sauce(enemy: MayoEnemy, from: Vector3, sauce: int) -> void:
	var index := _enemy_index(enemy)
	if index < 0:
		return
	var toward := enemy.global_position.direction_to(from)
	if toward.length_squared() < 0.000001:
		toward = Vector3.UP
	var cell := enemy.paint_mayo(enemy.global_position + toward * enemy.radius, toward, sauce)
	if cell.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_ENEMY, sauce), index,
			cell.x, cell.y]))


## The surface, sauce and brush share one word in the four-int splat.
func _splat_code(surface: int, sauce: int, brush := ContaminationGrid.BRUSH_POOL) -> int:
	if sauce >= ContaminationGrid.KIND_DRINK and sauce <= ContaminationGrid.KIND_LAST_DRINK:
		return surface | (ContaminationGrid.KIND_DRINK << SPLAT_SAUCE_SHIFT) \
			| (brush << SPLAT_BRUSH_SHIFT) | ((sauce - ContaminationGrid.KIND_DRINK) << SPLAT_DRINK_SHIFT)
	return surface | (sauce << SPLAT_SAUCE_SHIFT) | (brush << SPLAT_BRUSH_SHIFT)


## A hit that lands in front of a player's eyes goes on their glasses as well
## as on their body. Decided by the server off the same hit, so the mask that
## blinds them and the mask everyone else sees on their face are one thing.
##
## Project an incoming hit onto the character's lens plane in its posed head space.
## The body sweep can stop just in front of or behind that plane.
func _face_mask_position(shooter: Shooter, at: Vector3, direction: Vector3) -> Vector2:
	var frame := shooter.face_anchor.global_transform * shooter.face_frame
	var into_face := frame.affine_inverse()
	var local := into_face * at
	var travel := into_face.basis * direction.normalized()
	if travel.z <= 0.001:
		return Vector2.INF
	var distance := -local.z / travel.z
	if absf(distance) > 0.85:
		return Vector2.INF
	local += travel * distance
	var height := shooter.face_width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x
	return Vector2(local.x / shooter.face_width, local.y / height + 0.5)


func _record_visor_splat(player: MayoPlayer, hit_position: Vector3,
		sauce := ContaminationGrid.KIND_MAYO, impact_direction := Vector3.ZERO,
		brush := ContaminationGrid.BRUSH_POOL) -> void:
	if player.visor == null:
		return
	var shooter: Shooter = _shooters.get(player.peer_id)
	var cell: Vector2i
	if not impact_direction.is_zero_approx() and shooter != null \
			and is_instance_valid(shooter.face_anchor) and shooter.face_width > 0.0:
		if brush == ContaminationGrid.BRUSH_POOL or (brush & ContaminationGrid.BRUSH_KIND_MASK) >= ContaminationGrid.BRUSH_STROKE:
			var lens := shooter.face_anchor.global_transform * shooter.face_frame
			var local := lens.basis.orthonormalized().transposed() * impact_direction.normalized()
			brush = ContaminationGrid.stroke_brush(Vector2(local.x, local.y))
		var at := _face_mask_position(shooter, hit_position, impact_direction)
		if at.is_finite():
			brush = player.visor.grid.position_brush(at * VisorContamination.LENS_SIZE, brush)
		cell = player.visor.paint_face_mask(at, sauce, brush)
	else:
		# Diffuse bursts and splashes do not have a single incoming shot.
		cell = player.visor.paint_from_hit(player.visor.to_local(hit_position), sauce, brush)
	if cell.x >= 0:
		_pending_splats.append_array(PackedInt32Array([
			_splat_code(SPLAT_VISOR, sauce, brush), player.peer_id, cell.x, cell.y]))


## Which supply point the player can reach, or -1. Counters are front-facing.
## Tomatina cargo trucks and crates are reached around their footprint.
func station_in_reach(player: MayoPlayer, look := Vector3.ZERO) -> int:
	if player == null or not is_instance_valid(player):
		return -1
	var best := -1
	var best_distance := minf(refill_reach, TexasFair.COUNTER_REACH) if is_instance_valid(_texas_fair) else refill_reach
	var best_drop := -1
	var best_drop_distance := minf(refill_reach, 1.8)
	for index in _refill_stations.size():
		var station: Dictionary = _refill_stations[index]
		if not station.get("active", true):
			continue
		var to_player: Vector3 = player.global_position - station["position"]
		if station.has("drop"):
			var gap := to_player.length()
			if gap > best_drop_distance:
				continue
			if not _tomatina_supply_line_clear(player.global_position,
					station.position + Vector3.UP * 0.1, [player.get_rid()]):
				continue
			best_drop_distance = gap
			best_drop = index
			continue
		var elevation := absf(to_player.y)
		to_player.y = 0.0
		var distance: float
		if station.has("service_half_width"):
			var facing: Vector3 = station["facing"]
			var front := to_player.dot(facing)
			# Both edges of the open cart share one supply. Some damaged
			# carts have a truck blocking the front edge of the 1.78 m top.
			if front < 0.0 and station.get("vendor_type") == &"cart":
				front = -front - 1.78
			if front <= 0.15 or elevation > 1.70 or player.state != MayoPlayer.State.NORMAL:
				continue
			var across := absf(to_player.dot(facing.cross(Vector3.UP)))
			distance = Vector2(front, maxf(0.0, across - float(station["service_half_width"]))).length()
			if is_instance_valid(_texas_fair):
				if distance > best_distance:
					continue
				var tangent := facing.cross(Vector3.UP)
				var width := float(station.service_half_width)
				var point: Vector3 = station.position + tangent * clampf(to_player.dot(tangent), -width, width)
				if to_player.dot(facing) < 0.0:
					point -= facing * 1.78
				if look != Vector3.ZERO and not _fair_looking_at(player.global_position, point, look):
					continue
				var shooter: Shooter = _shooters.get(player.peer_id)
				if shooter != null and not _fair_unobstructed(shooter, point + Vector3.UP * .55):
					continue
		elif station.has("half_footprint"):
			var half: Vector2 = station["half_footprint"]
			var offset := Vector2(absf(to_player.x), absf(to_player.z)) - half
			distance = offset.max(Vector2.ZERO).length()
		else:
			distance = to_player.length()
			if distance <= 0.001 or to_player.dot(station["facing"]) < distance * 0.25:
				continue
		if distance > best_distance or distance <= 0.001:
			continue
		best_distance = distance
		best = index
	# An intact counter's footprint can be closer than a tomato at the player's feet.
	return best_drop if best_drop >= 0 else best


## Shared by the proximity prompt and the authority's refill checks.
func can_select_refill_sauce(sauce: int) -> bool:
	return sauce >= 0 and sauce < STATION_SAUCES.size() \
		and (map_kind != MapKind.TOMATINA or practice_range
			or STATION_SAUCES[sauce] == ContaminationGrid.KIND_KETCHUP)


## Passed for `sauce` to mean "whatever this station hands out".
const STATION_SAUCE_HERE := -1


## Which sauce the station this player is standing at hands out, as an index
## into `STATION_SAUCES`, or -1 away from one.
func station_sauce_for(player: MayoPlayer) -> int:
	var station := station_in_reach(player)
	if station < 0:
		return -1
	if _refill_stations[station].get("choice", false):
		var shooter: Shooter = _shooters.get(player.peer_id)
		return STATION_SAUCES.find(shooter.sauce_kind) if shooter != null else -1
	return int(_refill_stations[station].get("sauce", 0))


func local_fair_counter() -> Dictionary:
	if not is_instance_valid(_texas_fair) or not _fair_input_available():
		return {}
	var index := station_in_reach(_local.player, Vector3.FORWARD.rotated(Vector3.UP, _local.aim_yaw))
	return _refill_stations[index] if index >= 0 else {}


## The same for the local player, for the prompt.
func local_station_sauce() -> int:
	return -1 if _local == null else station_sauce_for(_local.player)


## Whether E should refill the bottle or restore missing health at a fair stall.
func _wants_station_refill(counter := {}) -> bool:
	var sauce := local_station_sauce() if counter.is_empty() else (STATION_SAUCES.find(
		_local.sauce_kind) if counter.get("choice", false) else int(counter.sauce))
	if sauce < 0 or not can_select_refill_sauce(sauce):
		return false
	return _local.sauce < 0.999 or _local.sauce_kind != STATION_SAUCES[sauce] \
		or (map_kind == MapKind.TEXAS_FAIR and _local.player.state == MayoPlayer.State.NORMAL
			and _local.player.health < _local.player.max_health)


## E takes the station's bottle. The server checks the stall's reach, and it
## is the server that says which sauce that is.
func _request_refill(sauce: int) -> void:
	if _local == null:
		return
	if sauce != STATION_SAUCE_HERE and not can_select_refill_sauce(sauce):
		return
	if _is_authority():
		refill_for(_local.peer_id, sauce)
		return
	_net.request_refill(sauce)


## The authority's side of a refill request, wherever it came from. A client
## asking is not proof it is standing at a station, so the reach is tested here
## against the body the server is simulating.
## `sauce` is one of `STATION_SAUCES`, or `STATION_SAUCE_HERE` for the one the
## station in reach hands out -- which is all a player's key can ask for.
func refill_for(peer_id: int, sauce: int) -> bool:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null:
		return false
	if practice_range:
		# 연습장에서는 모든 소스를 무료로 충전한다.
		if not can_select_refill_sauce(sauce):
			return false
		apply_refill(peer_id, sauce)
		if is_instance_valid(_net) and _net.is_online() and _net.is_server():
			_net.broadcast_refill(peer_id, sauce)
		return true
	var station := station_in_reach(shooter.player)
	if station < 0:
		return false
	var source := _refill_stations[station]
	var loose_tomato := source.has("drop")
	var choice: bool = source.get("choice", false)
	if sauce == STATION_SAUCE_HERE:
		sauce = STATION_SAUCES.find(shooter.sauce_kind) if choice else int(source.get("sauce", 0))
	if source.has("service_half_width") and not choice and sauce != int(source["sauce"]):
		return false
	if not can_select_refill_sauce(sauce):
		return false
	if loose_tomato:
		if shooter.player.state != MayoPlayer.State.NORMAL or sauce != int(source.sauce) \
				or (shooter.sauce >= 0.999 and shooter.sauce_kind == STATION_SAUCES[sauce]):
			return false
		_consume_tomatina_supply_drop(source)
	apply_refill(peer_id, sauce)
	if map_kind == MapKind.TEXAS_FAIR and shooter.player.state == MayoPlayer.State.NORMAL:
		shooter.player.heal_to_full()
	# The tutorial counts this one. Read off the top-up the game already did
	# rather than from a request a client made, so a client cannot declare itself
	# supplied -- and a full bottle still counts, because standing at the machine
	# is what this function succeeds on.
	if _tutorial != null:
		_tutorial.note_refill(peer_id, station)
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_refill(peer_id, sauce)
	return true


## Everyone's side: that peer's bottle is full again. Broadcast as an event
## rather than derived, because unlike the drain -- which every peer works out
## from the firing flag it already has -- a refill is not something a peer can
## see coming.
func apply_refill(peer_id: int, sauce: int) -> void:
	if not can_select_refill_sauce(sauce):
		return
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null:
		return
	shooter.sauce = 1.0
	shooter.sauce_kind = STATION_SAUCES[sauce]
	shooter.fire_hold = 0.0
	shooter.fire_cooldown = BOTTLE_PICKUP_SECONDS
	shooter.catch_hold = 0.0
	shooter.catch_roll = 0.0
	shooter.catches_in_a_row = 0
	shooter.bottle_pickup_left = BOTTLE_PICKUP_SECONDS
	_apply_nozzle_sway(shooter)
	_apply_sauce_look(shooter)
	if shooter == _local and is_instance_valid(_texas_fair) and _texas_fair.active_sector == 1:
		_update_stage_objective()


## True when the local player is standing at a station, for the HUD prompt.
func local_at_station() -> bool:
	return _local != null and station_in_reach(_local.player) >= 0


## Which sauce the local bottle holds, as an index into `STATION_SAUCES`, for the
## prompt to mark. -1 when there is no local player to ask about.
func local_sauce_kind() -> int:
	if _local == null or (_tutorial != null and not _tutorial.has_bottle(_local.peer_id)):
		return -1
	return STATION_SAUCES.find(_local.sauce_kind)


## R. The wipe is a shared state change -- everyone watches the lenses come up
## and the mask disappear -- so a client asks and the server decides.
func _request_wipe() -> void:
	if _local == null:
		return
	if _is_authority():
		begin_wipe_for(_local.peer_id)
		return
	_net.request_wipe()


## The authority's side of a wipe request, wherever it came from.
func begin_wipe_for(peer_id: int) -> bool:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null or not shooter.player.begin_wipe():
		return false
	_wiping[peer_id] = true
	return true


## Ends the wipes that ran out this frame, on the authority, and queues the
## clear for everyone else.
func _finish_wipes() -> void:
	for shooter in _shooters.values():
		var player: MayoPlayer = shooter.player
		if not _wiping.has(player.peer_id):
			continue
		if player.is_wiping():
			continue
		_wiping.erase(player.peer_id)
		if player.visor != null:
			player.visor.clear()
		var wiped := PackedInt32Array([SPLAT_VISOR_CLEAR, player.peer_id, 0, 0])
		# 안경을 닦은 손은 얼굴 앞면도 훔친다(2026-12-13): 남들과 거울에 보이는 얼굴의 자국은 몸의 것이다.
		# 닦다가 쓰러져 누운 채 시간이 다 된 것은 닦은 것이 아니다. 안경은 그때도 맑아지지만(알려진 일,
		# 2026-12-10에 그대로 두기로 했다) 얼굴까지 그 길로 씻기지는 않는다.
		if player.state != MayoPlayer.State.DOWN and player.state != MayoPlayer.State.DEAD:
			for cell in _wash_face(shooter):
				wiped.append_array(PackedInt32Array([SPLAT_FACE_WIPE, player.peer_id, cell.x, cell.y]))
		_pending_splats.append_array(wiped)
		# 사무실: 화면마다 따로 도는 세계라서, 내가 닦은 것은 몸에 묻은 자국과 같은 길로 알린다.
		if sync_embedded_body_splats and _local != null and player == _local.player:
			_embedded_body_splats.append_array(wiped)


## 안경을 다 닦은 손이 훔친 얼굴 앞면: 몸의 자국 가운데 안경알 자리(눈 둘레에서 입까지)를 지우고 지운
## 칸을 돌려준다. 안경알을 가운데와 좌우의 원 셋으로 덮는다(둘이면 미간 위가 남는다). 이마 위, 머리 옆과
## 뒤, 몸통은 그대로다 -- 몸의 나머지는 여전히 물로 씻는다(사무실의 호스, 피난처의 샤워).
## 얼굴은 안경을 맞춘 자리(`_fit_glasses_to_face`)로 잰다. 자세에 따라 조금씩 다르니 칸으로 보낸다.
func _wash_face(shooter: Shooter) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var body := shooter.player.contamination
	if body == null or body.painted_cell_count() == 0 or not is_instance_valid(shooter.face_anchor) \
			or shooter.face_width <= 0.0:
		return cells
	var top := shooter.face_anchor.global_transform * shooter.face_frame
	var width := shooter.face_width * shooter.player_visual.scale.x
	var height := width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x
	var forward := (top.basis * Vector3.FORWARD).normalized()
	var across := (top.basis * Vector3.RIGHT).normalized()
	var down := (top.basis * Vector3.DOWN).normalized()
	var centre := top.origin + down * height * (0.5 + FACE_WIPE_DROP)
	for side in [0.0, -1.0, 1.0]:
		var cell := body.wash_at(centre + across * width * 0.25 * side, forward, _face_wipe_radius(shooter))
		if cell.x >= 0:
			cells.push_back(cell)
	return cells


## 얼굴을 훔치는 원의 반지름(m): 안경알 높이의 반보다 조금 크게, 눈 위에서 입까지 덮는다.
func _face_wipe_radius(shooter: Shooter) -> float:
	if shooter.face_width <= 0.0 or not is_instance_valid(shooter.player_visual):
		return 0.0
	var width := shooter.face_width * shooter.player_visual.scale.x
	return width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x * FACE_WIPE_RADIUS


## 얼굴을 훔치는 원: 안경알 높이에 대한 반지름의 비, 안경알 한가운데에서 아래로 내려 잡는 몫(입까지 닿게).
const FACE_WIPE_RADIUS := 0.55
const FACE_WIPE_DROP := 0.1


## Whole-grid state for a peer that has just joined, so it starts from what is
## already on the floor rather than from clean.
func grid_snapshot() -> Array:
	var snapshot := [_floor.snapshot_cells()]
	for wall_index in _walls.size():
		var wall := _walls[wall_index]
		for face in FACES_PER_WALL:
			var address := wall_index * FACES_PER_WALL + face + 1
			snapshot.push_back(wall.snapshot_cells(face) if is_instance_valid(wall)
				else _fair_guest_paint.get(address, PackedByteArray()))
	return snapshot


## Only the surfaces that have sauce on them, as [index, cells] with the index
## `apply_grid_snapshot_part` takes. The office has hundreds of surfaces and a
## newcomer needs the handful that are marked, not a message for each clean one.
func painted_grid_snapshot(include_clean_floor := false) -> Array:
	var snapshot: Array = []
	# A fully washed fairground must replace the stains seeded on the guest.
	if include_clean_floor or _floor.grid.painted_count > 0:
		snapshot.push_back([0, _floor.snapshot_cells()])
	for wall_index in _walls.size():
		var wall := _walls[wall_index]
		if not is_instance_valid(wall) or wall.painted_cell_count() == 0:
			continue
		for face in FACES_PER_WALL:
			var address := wall_index * FACES_PER_WALL + face + 1
			if wall.painted_face_cell_count(face) > 0:
				snapshot.push_back([address, wall.snapshot_cells(face)])
	for address in _fair_guest_paint:
		snapshot.push_back([address, _fair_guest_paint[address]])
	return snapshot


func clear_fair_wall_paint() -> void:
	# A direct join can reuse a world that has already been played offline.
	# Empty faces are omitted from the incoming snapshot.
	_fair_guest_paint.clear()
	for wall in _walls:
		if not is_instance_valid(wall) or wall.painted_cell_count() == 0:
			continue
		for face in FACES_PER_WALL:
			if wall.painted_face_cell_count(face) > 0:
				wall.restore_cells(face, PackedByteArray())


## The pieces arrive one message each, in the order `grid_snapshot` produced
## them: the floor, then every wall face.
func apply_grid_snapshot_part(index: int, cells: PackedByteArray) -> bool:
	if index == 0:
		return _floor.restore_cells(cells)
	if index < 0:
		return false
	var address := index - 1
	var wall_index := address / FACES_PER_WALL
	if wall_index >= _walls.size():
		return false
	if not is_instance_valid(_walls[wall_index]):
		if not stream_texas_fair_sectors:
			return false
		_fair_guest_paint[index] = cells
		return true
	return _walls[wall_index].restore_cells(address % FACES_PER_WALL, cells)


func _wall_index(wall: ContaminableObject) -> int:
	var id := wall.get_instance_id()
	var index := _wall_indices.get(id, -1) as int
	if index < 0 or index >= _walls.size() or _walls[index] != wall:
		index = _walls.find(wall)
		if index >= 0:
			_wall_indices[id] = index
	return index


## A body's stain, for a peer joining a session that is already messy. Bodies
## are not part of `grid_snapshot`: which ones exist depends on who is in the
## session, so they are sent per player as the players themselves are spawned.
func body_snapshot(peer_id: int) -> PackedByteArray:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null or shooter.player.contamination == null:
		return PackedByteArray()
	return shooter.player.contamination.snapshot_cells()


func apply_body_snapshot(peer_id: int, cells: PackedByteArray) -> bool:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null or shooter.player.contamination == null:
		return false
	return shooter.player.contamination.restore_cells(cells)


## The glasses go over with the body: someone joining a messy session should see
## who is already blinded, not a room of clean lenses.
func visor_snapshot(peer_id: int) -> PackedByteArray:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null or shooter.player.visor == null:
		return PackedByteArray()
	return shooter.player.visor.snapshot_cells()


func apply_visor_snapshot(peer_id: int, cells: PackedByteArray) -> bool:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null or shooter.player.visor == null:
		return false
	return shooter.player.visor.restore_cells(cells)


func body_md5(peer_id: int) -> String:
	var shooter: Shooter = _shooters.get(peer_id)
	if shooter == null or shooter.player.contamination == null:
		return ""
	return shooter.player.contamination.cells_md5()


func grid_md5() -> String:
	var parts := PackedStringArray([_floor.cells_md5()])
	for wall in _walls:
		parts.push_back(wall.cells_md5() if is_instance_valid(wall) else "")
	return "|".join(parts)


func _enforce_spacing_constraint(shooter: Shooter = null) -> void:
	if shooter == null:
		shooter = _local
	StrandDynamics.enforce_spacing(shooter.points, shooter.burst_index,
		shooter.attack_direction, PointPhase.AIR, spacing_constraint_passes,
		point_spacing, extend_speed * STREAM_PRESSURE_BOOST, emission_speed)
func _trim_safety_cap(shooter: Shooter = null) -> void:
	if shooter == null:
		shooter = _local
	while shooter.points.size() > maximum_point_count:
		shooter.points.pop_front()


func _update_visuals(shooter: Shooter = null, air_only := false) -> void:
	if shooter == null:
		shooter = _local
	if shooter.air_visual == null:
		return
	var has_points := not shooter.points.is_empty()
	if not has_points:
		for lane in shooter.side_points:
			if not lane.is_empty():
				has_points = true
				break
	if not has_points:
		shooter.nozzle_ribbon_ends.clear()
		shooter.air_visual.hide()
		shooter.landing_visual.hide()
		shooter.shadow_visual.hide()
		shooter.nozzle_visual.hide()
		return
	var camera_position := _camera.global_position
	var tick := Engine.get_physics_frames()
	if shooter != _local \
			and shooter.player.global_position.distance_squared_to(camera_position) > 40.0 ** 2 \
			and shooter.last_ribbon_tick >= 0 and tick - shooter.last_ribbon_tick < 2:
		return
	shooter.last_ribbon_tick = tick
	var camera_forward := -_camera.global_basis.z
	# 3갈래의 세 가닥은 한 리본에 이어 그린다. 가닥마다 굵기가 기본보다 가늘다.
	var air_segments: Array = []
	var landing_segments: Array = []
	var shadow_segments: Array = []
	var local_view := shooter == _local and _first_person
	_ribbon_points_used = 0
	var centre := shooter.points
	for lane_index in shooter.side_points.size() + 1:
		shooter.points = centre if lane_index == 0 else shooter.side_points[lane_index - 1]
		if shooter.points.is_empty():
			if lane_index < shooter.nozzle_ribbon_ends.size():
				shooter.nozzle_ribbon_ends[lane_index].anchor = null
			continue
		var end: NozzleRibbonEnd = null
		if local_view:
			while shooter.nozzle_ribbon_ends.size() <= lane_index:
				shooter.nozzle_ribbon_ends.append(NozzleRibbonEnd.new())
			end = shooter.nozzle_ribbon_ends[lane_index]
			if shooter.was_firing or (end.anchor != null and not _has_releasing_nozzle_end(end, tick)):
				end.anchor = null
				end.path.clear()
		var near_contact := _near_floor_stream_contact(shooter, camera_position, camera_forward) if local_view else null
		var cover_close_root := near_contact != null or (end != null and end.anchor != null and end.floor_contact)
		var lane := _lane_ribbons(shooter, camera_position, cover_close_root, true,
			RibbonPass.AIR_ONLY if air_only else RibbonPass.FULL)
		var airborne: Array = lane[PointPhase.AIR]
		if near_contact != null:
			var strip := _floor_nozzle_strip(shooter, near_contact)
			airborne.push_back(strip)
			end.anchor = near_contact
			end.path = strip.duplicate()
			end.path.reverse()
			end.floor_contact = true
			end.release_tick = -1
		elif local_view:
			if end.anchor != null:
				var released := _released_nozzle_path(end, tick)
				if end.floor_contact:
					released.reverse()
					airborne.push_back(released)
				elif not _join_nozzle_path(released, airborne):
					airborne.push_back(released)
			elif shooter.was_firing:
				var bridge := _nozzle_segments(shooter, camera_position)
				if not bridge.is_empty() and _join_nozzle_path(bridge[0], airborne):
					end.anchor = shooter.points.back()
					end.path = bridge[0]
					end.floor_contact = false
					end.release_tick = -1
		air_segments.append_array(airborne)
		landing_segments.append_array(lane[PointPhase.LANDING])
		shadow_segments.append_array(lane[RIBBON_SHADOW])
	shooter.points = centre
	if not local_view:
		shooter.nozzle_ribbon_ends.clear()
	var thickness := strand_thickness * (SauceParts.THREE_WAY_SCALE if _is_three_way(shooter) else 1.0)
	shooter.air_visual.update_ribbon(air_segments, camera_position, camera_forward, thickness)
	if air_only:
		return
	shooter.landing_visual.update_ribbon(landing_segments, camera_position, camera_forward, thickness, 0.004)
	shooter.shadow_visual.update_ribbon(shadow_segments, camera_position, camera_forward,
		thickness * 0.72, 0.012)


## Skeleton modifiers and bone attachments settle after _process. Join the
## short world-space ends here so teammates and third person see that pose.
func _finish_sauce_draw() -> void:
	if not is_inside_tree() or not is_processing() or _local == null:
		return
	if is_instance_valid(_sauce_parts):
		_sauce_parts.draw_projectiles()
	for shooter: Shooter in _shooters.values():
		if shooter.was_firing or (shooter.nozzle_visual != null and shooter.nozzle_visual.visible):
			_update_nozzle_visual(shooter)


## The camera bottle and the life-size bottle can be over a metre apart.
## Reuse the same simulated points and impacts, but never reflect the camera
## offsets, close-floor substitute or recoil of the first-person ribbon.
func draw_sauce_reflection(camera: Camera3D) -> void:
	if is_instance_valid(_sauce_parts):
		_sauce_parts.draw_projectiles(camera)
	var strands: Array = []
	if _local != null and _first_person and is_instance_valid(_local.air_visual):
		_ribbon_points_used = 0
		_for_each_lane(_local, _append_reflected_lane.bind(strands, camera.global_position))
	if strands.is_empty():
		if is_instance_valid(_reflected_air):
			_reflected_air.hide()
		return
	if not is_instance_valid(_reflected_air):
		_reflected_air = _make_stream_visual("ReflectedAirRibbon", _local.air_visual.ribbon_material)
		_reflected_air.layers = OfficeMirror.AVATAR_MASK
		_reflected_air.smooth_centres = true
	_reflected_air.set_ribbon_material(_local.air_visual.ribbon_material)
	var thickness := strand_thickness * (SauceParts.THREE_WAY_SCALE if _is_three_way(_local) else 1.0)
	_reflected_air.update_ribbon(strands, camera.global_position, -camera.global_basis.z, thickness)


func _append_reflected_lane(strands: Array, eye: Vector3) -> void:
	if _local.points.is_empty():
		return
	var air: Array = _lane_ribbons(_local, eye, false, true, RibbonPass.REFLECTION)[PointPhase.AIR]
	var bridge := _nozzle_segments(_local, eye, true)
	if not bridge.is_empty() and not _join_nozzle_path(bridge[0], air):
		air.append(bridge[0])
	strands.append_array(air)


const CLOSE_FLOOR_STREAM_REACH := 0.65
const CLOSE_FLOOR_STREAM_AGE := 0.06
const NOZZLE_RELEASE_SECONDS := 0.055


## With a steep shot, the character's tube is almost touching the floor.
## A swept sample can land before the first render frame, even though the
## first-person bottle visibly sits further back. Use the actual impact.
func _near_floor_stream_contact(shooter: Shooter, camera_position: Vector3,
		camera_forward: Vector3) -> MayoPoint:
	if not shooter.was_firing or shooter.nozzle != Nozzle.STREAM or shooter.points.is_empty():
		return null
	if not is_instance_valid(shooter.weapon_sway) or not is_instance_valid(shooter.viewmodel_muzzle):
		return null
	var mouth := part_launch_origin(shooter, shooter.sauce_part)
	for index in range(shooter.points.size() - 1, maxi(-1, shooter.points.size() - 25), -1):
		var point: MayoPoint = shooter.points[index]
		if point.burst_index != shooter.burst_index:
			break
		if point.phase != PointPhase.LANDING or not point.landed_on_floor or point.landing_age > CLOSE_FLOOR_STREAM_AGE:
			continue
		var to_contact := point.position - camera_position
		if to_contact.dot(camera_forward) <= _camera.near or to_contact.normalized().dot(shooter.attack_direction) < 0.88:
			continue
		if mouth.distance_squared_to(point.position) <= CLOSE_FLOOR_STREAM_REACH ** 2:
			return point
	return null


func _floor_nozzle_strip(shooter: Shooter, contact: MayoPoint) -> Array:
	var origin := _first_person_tip(shooter, shooter.sauce_part)
	var tip := RibbonPoint.new()
	tip.position = origin
	tip.width_scale = clampf(bottle_radius * 0.45 / maxf(strand_thickness, 0.001), 0.08, 0.7)
	var middle := RibbonPoint.new()
	middle.position = origin.lerp(contact.position, 0.45)
	middle.width_scale = 0.70
	var impact := RibbonPoint.new()
	impact.position = contact.position
	impact.width_scale = 0.56
	if contact.range_scale > 1.0:
		tip.width_scale *= 0.62
		middle.width_scale *= 0.62
		impact.width_scale *= 0.62
	return [tip, middle, impact]


func _join_nozzle_path(path: Array, air_segments: Array) -> bool:
	var tail: Vector3 = path[0].position
	for segment: Array in air_segments:
		if tail.is_equal_approx(segment[-1].position):
			for index in range(1, path.size()):
				segment.push_back(path[index])
			return true
	return false



func _has_releasing_nozzle_end(end: NozzleRibbonEnd, tick: int) -> bool:
	if end.release_tick < 0:
		end.release_tick = tick
	return float(tick - end.release_tick) < NOZZLE_RELEASE_SECONDS * Engine.physics_ticks_per_second



func _released_nozzle_path(end: NozzleRibbonEnd, tick: int) -> Array:
	var progress := clampf(float(tick - end.release_tick)
		/ (NOZZLE_RELEASE_SECONDS * Engine.physics_ticks_per_second), 0.0, 1.0)
	var remaining := 1.0 - smoothstep(0.0, 1.0, progress)
	var offset: Vector3 = _ribbon_point_position(end.anchor, true) - end.path[0].position
	var last := end.path.size() - 1
	var shortened: Array = []
	# The detached end keeps the curve it had at release. Slide the tip along
	# that curve while the entire piece follows the real leading sample.
	for index in end.path.size():
		var along := float(index) * remaining
		var first := floori(along)
		var a: RibbonPoint = end.path[first]
		var b: RibbonPoint = end.path[mini(first + 1, last)]
		var blend := along - float(first)
		var width := lerpf(a.width_scale, b.width_scale, blend)
		width *= lerpf(1.0, remaining, float(index) / float(last))
		shortened.append(_ribbon_sample(a.position.lerp(b.position, blend) + offset, width, 1.0, true))
	return shortened


## A tapered visual connection from the recoiling nozzle to the newest sauce.
## Never added to the simulation, so recoil cannot move hits or extend range.
func _nozzle_segments(shooter: Shooter, camera_position: Vector3, reflected := false) -> Array:
	if not shooter.was_firing or shooter.nozzle != Nozzle.STREAM or shooter.points.is_empty():
		return []
	if not is_instance_valid(shooter.weapon_sway) or not is_instance_valid(shooter.muzzle):
		return []
	var tail: MayoPoint = shooter.points.back()
	var local_view := shooter == _local and _first_person and not reflected
	# No tethers to an earlier squirt, an old point waiting at the cap, or a
	# fading stain. A freshly landed point can close the gap against a nearby wall.
	if tail.burst_index != shooter.burst_index or tail.age > 0.08 \
			or (tail.phase == PointPhase.LANDING and tail.landing_age > 0.001) \
			or _is_near_camera(tail, camera_position, local_view):
		return []
	var tip := visible_nozzle_tip(shooter, shooter.sauce_part, local_view)
	var forward := -shooter.weapon_sway.global_basis.z if local_view else _world_nozzle_forward(shooter)
	var tail_drawn := _ribbon_point_position(tail, local_view)
	var gap := tip.distance_to(tail_drawn)
	if gap < 0.001:
		return []
	# The camera's tube is closer to the eye than the rig's. A fresh sample
	# projected along that sight line can be more than 0.8 m away even when
	# it has barely left the real nozzle. Only reject a detached sample.
	if gap > 0.8 and (not local_view or tail.position.distance_squared_to(
			part_launch_origin(shooter, shooter.sauce_part)) > 0.8 ** 2):
		return []
	var bend := tip + forward * minf(0.06, gap * 0.3)
	var nozzle_width := clampf(bottle_radius * 0.32 / maxf(strand_thickness, 0.001), 0.05, 1.0)
	var tail_width := _strand_width(tail)
	var segment: Array = []
	for index in 4:
		var t := 1.0 - float(index) / 3.0
		var point := RibbonPoint.new()
		point.position = tip.lerp(bend, t).lerp(bend.lerp(tail_drawn, t), t)
		point.width_scale = lerpf(nozzle_width, tail_width, t)
		segment.push_back(point)
	return [segment]


func _update_nozzle_visual(shooter: Shooter) -> void:
	if shooter.nozzle_visual == null:
		return
	if shooter == _local and _first_person:
		shooter.nozzle_visual.hide()
		return
	var segments := _nozzle_segments(shooter, _camera.global_position)
	if _is_three_way(shooter):
		var centre := shooter.points
		for lane in shooter.side_points:
			shooter.points = lane
			segments.append_array(_nozzle_segments(shooter, _camera.global_position))
		shooter.points = centre
	var thickness := strand_thickness * (SauceParts.THREE_WAY_SCALE if _is_three_way(shooter) else 1.0)
	shooter.nozzle_visual.update_ribbon(segments, _camera.global_position, -_camera.global_basis.z, thickness)


## True for points sitting on top of the camera, which in first person would
## otherwise fill the screen with the strand root.
func _is_near_camera(point: MayoPoint, camera_position: Vector3, local_view := false) -> bool:
	if strand_near_cull_distance <= 0.0:
		return false
	return _ribbon_point_position(point, local_view).distance_squared_to(camera_position) \
		< strand_near_cull_distance * strand_near_cull_distance


const RELEASE_SETTLE_TIME := 0.12
const STREAM_MUZZLE_BLEND_DISTANCE := 1.55
const STREAM_RISING_MUZZLE_BLEND_DISTANCE := 4.8
const STREAM_SIDE_BLEND_DISTANCE := 6.0


# Integral of smoothstep, including its constant part past the release ramp.
static func _release_ease_area(t: float) -> float:
	var x := minf(t, 1.0)
	return x * x * x * (1.0 - 0.5 * x) + maxf(0.0, t - 1.0)


func _ribbon_point_position(point: MayoPoint, local_view: bool) -> Vector3:
	if local_view and point.phase == PointPhase.AIR and point.sight_time > 0.0:
		if point.age >= point.sight_time:
			return point.position
		var t := point.age / point.sight_time
		var remaining := (1.0 - t) * (1.0 - point.draw_curve * t)
		return point.position + (point.draw_offset + point.draw_lateral) * remaining
	if local_view and point.phase == PointPhase.AIR and point.distance_travelled < STREAM_SIDE_BLEND_DISTANCE:
		var rise := smoothstep(0.05, 0.45, point.launch_direction.y)
		var join := lerpf(STREAM_MUZZLE_BLEND_DISTANCE, STREAM_RISING_MUZZLE_BLEND_DISTANCE, rise)
		var root := 1.0 - smoothstep(0.0, join, point.distance_travelled)
		var side := 1.0 - smoothstep(0.0, STREAM_SIDE_BLEND_DISTANCE, point.distance_travelled)
		return point.position + point.draw_offset * root + point.draw_lateral * side
	return point.position


const RIBBON_SHADOW := 2
enum RibbonPass { FULL, AIR_ONLY, REFLECTION }


func _strand_width(point: MayoPoint) -> float:
	var width := 0.62 if point.range_scale > 1.0 else 1.0
	if point.phase == PointPhase.AIR:
		width *= lerpf(0.36, 1.0, smoothstep(0.0, 0.72, point.distance_travelled))
	return width


func _segments_for_phase(phase: PointPhase, camera_position: Vector3, shooter: Shooter = null,
		cover_close_root := false) -> Array:
	return _lane_ribbons(_local if shooter == null else shooter, camera_position, cover_close_root)[phase]


func _shadow_segments(camera_position: Vector3, shooter: Shooter = null) -> Array:
	return _lane_ribbons(_local if shooter == null else shooter, camera_position)[RIBBON_SHADOW]


## Build all three views of a lane in the same pass. The mesh consumes the
## pooled render samples synchronously, so the next shooter can reuse them.
func _lane_ribbons(shooter: Shooter, camera_position: Vector3, cover_close_root := false,
		reuse_points := false, draw_pass := RibbonPass.FULL) -> Array:
	var segments := [[], [], []]
	var phase_run: Array = []
	var shadow_run: Array = []
	var previous: MayoPoint = null
	var local_view := shooter == _local and _first_person and draw_pass != RibbonPass.REFLECTION
	var air_only := draw_pass != RibbonPass.FULL
	for point in shooter.points:
		if (air_only and point.phase != PointPhase.AIR) or _is_near_camera(point, camera_position, local_view):
			phase_run = []
			shadow_run = []
			previous = null
			continue
		var breaks := previous == null or previous.burst_index != point.burst_index or point.severed
		if breaks and not air_only:
			shadow_run = []
			segments[RIBBON_SHADOW].push_back(shadow_run)
		if breaks or previous.phase != point.phase:
			phase_run = []
		previous = point

		var fade := 1.0
		if point.phase == PointPhase.LANDING:
			fade -= clampf(point.landing_age / landing_transition_time, 0.0, 1.0)
		if not air_only:
			shadow_run.push_back(_ribbon_sample(Vector3(point.position.x, 0.0, point.position.z), fade, fade,
				reuse_points))

		var covered := cover_close_root and point.phase == PointPhase.AIR and point.burst_index == shooter.burst_index \
			and point.age <= CLOSE_FLOOR_STREAM_AGE and point.distance_travelled <= CLOSE_FLOOR_STREAM_REACH
		if covered:
			phase_run = []
			continue
		if phase_run.is_empty():
			segments[point.phase].push_back(phase_run)
		phase_run.push_back(_ribbon_sample(_ribbon_point_position(point, local_view), _strand_width(point) * fade, fade,
			reuse_points))
	return segments


func _ribbon_sample(at: Vector3, width: float, opacity: float, reuse: bool) -> RibbonPoint:
	var sample: RibbonPoint
	if reuse:
		if _ribbon_points_used == _ribbon_point_pool.size():
			_ribbon_point_pool.append(RibbonPoint.new())
		sample = _ribbon_point_pool[_ribbon_points_used]
		_ribbon_points_used += 1
	else:
		sample = RibbonPoint.new()
	sample.position = at
	sample.width_scale = width
	sample.opacity = opacity
	return sample


## Builds the landing droplets' pool. The sizing argument is the whole of what
## this still decides: 512 slots, which at four droplets a landing and a third of
## a second of life is room for twice what two players firing at once produce.
func _build_droplet_pool(pool_material: Material) -> void:
	const POOL_SIZE := 512
	_landing_droplets.build(self, pool_material, POOL_SIZE,
		MULTIMESH_STRIDE, MULTIMESH_COLOR_OFFSET)
func _build_impact_pool(_unused_material: Material) -> void:
	# **Lit, unlike everything else made of sauce here.**
	#
	# The strand and the landing droplets are unshaded, which is right for them:
	# a stream of sauce reads as one bright mass and shading it only breaks that
	# up. A lump thrown off an impact is the opposite -- it is a small solid
	# object in the air, and unshaded it is a flat pale silhouette, which is
	# exactly what a splash of paint looks like. Lighting each one gives it a
	# highlight and a shaded side, and that alone is most of the difference
	# between paint and something thick.
	var spray_material := StandardMaterial3D.new()
	# White, with the sauce arriving as the instance's own colour: this pool is
	# shared by everyone firing, so the material cannot know which sauce it is
	# drawing. Left at the cream swatch it multiplied every sauce by cream and
	# mustard came out of a hit pale.
	spray_material.albedo_color = Color.WHITE
	spray_material.vertex_color_use_as_albedo = true
	# Not shiny -- mayonnaise is a soft matte gloss, not a wet plastic bead --
	# but far from flat, so the highlight rolls across a lump as it tumbles.
	spray_material.roughness = 0.42
	spray_material.metallic = 0.0
	spray_material.metallic_specular = 0.35
	# A little of its own light so a lump in shadow still reads as sauce rather
	# than as a dark speck, without going back to flat.
	spray_material.emission_enabled = true
	# Neutral rather than cream, for the same reason the albedo is: a warm glow
	# added to every sauce is cream leaking back in through the other channel.
	spray_material.emission = Color.WHITE
	spray_material.emission_energy_multiplier = 0.18
	var speck_mesh := _build_lump_mesh(spray_material)

	_speck_multimesh = MultiMesh.new()
	_speck_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_speck_multimesh.mesh = speck_mesh
	_speck_multimesh.use_colors = true
	_speck_multimesh.instance_count = impact_pool_size
	_speck_multimesh.visible_instance_count = 0
	_speck_buffer.resize(impact_pool_size * MULTIMESH_STRIDE)
	_speck_buffer.fill(0.0)
	_speck_multimesh.buffer = _speck_buffer
	var instance := MultiMeshInstance3D.new()
	instance.name = "ImpactSprayPool"
	instance.add_to_group("mayo_droplets")
	instance.multimesh = _speck_multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_speck_pool = instance
	_update_speck_bounds()
	add_child(instance)

	_specks.resize(impact_pool_size)
	for i in impact_pool_size:
		_specks[i] = MayoSpeck.new()


## One irregular lump, built once and used by every instance in the pool.
##
## A `SphereMesh` is a ball however it is scaled, and a ball reads as a bead of
## water. Squashing the instances unevenly only makes it an egg. What is needed
## is a silhouette with dents in it, so the mesh itself is pushed in and out
## before it is ever drawn.
##
## The offset is a hash of the vertex's **direction** rather than a fresh random
## number per vertex, so the two copies of a vertex on the seam move together
## and the surface does not split open. It is then flat-shaded, which suits a
## blob of something thick and makes each dent catch the light as its own facet.
##
## Every instance shares this one lump; what makes them look different is the
## per-instance roll and the uneven axis scaling applied on top.
func _build_lump_mesh(material: Material) -> ArrayMesh:
	var source := SphereMesh.new()
	source.radius = 0.5
	source.height = 1.0
	source.radial_segments = 11
	source.rings = 6
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var dented := PackedVector3Array()
	dented.resize(vertices.size())
	for i in vertices.size():
		var vertex := vertices[i]
		var direction := vertex.normalized()
		# A cheap stable hash of the direction, 0 to 1.
		var noise := sin(direction.x * 12.9898 + direction.y * 78.233
			+ direction.z * 37.719) * 43758.5453
		noise -= floor(noise)
		var second := sin(direction.x * 39.346 - direction.y * 11.135
			+ direction.z * 83.155) * 24634.6345
		second -= floor(second)
		dented[i] = vertex * (1.0 + (noise - 0.5) * impact_lump_dents
			+ (second - 0.5) * impact_lump_dents * 0.5)
	# Flat shading: the triangles are expanded so each carries its own normal.
	var out_vertices := PackedVector3Array()
	var out_normals := PackedVector3Array()
	for at in range(0, indices.size(), 3):
		var a := dented[indices[at]]
		var b := dented[indices[at + 1]]
		var c := dented[indices[at + 2]]
		var face := (b - a).cross(c - a)
		if face.length_squared() < 0.0000001:
			continue
		face = face.normalized()
		out_vertices.push_back(a)
		out_vertices.push_back(b)
		out_vertices.push_back(c)
		for _n in 3:
			out_normals.push_back(face)
	var built := []
	built.resize(Mesh.ARRAY_MAX)
	built[Mesh.ARRAY_VERTEX] = out_vertices
	built[Mesh.ARRAY_NORMAL] = out_normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built)
	mesh.surface_set_material(0, material)
	return mesh


## A hit: one fat blob and a scatter of small stuff, thrown back off the
## surface.
##
## `direction` is what the point was doing when it arrived. The spray comes off
## along the bounce -- reflected about the surface normal -- rather than along
## the normal itself, so sauce hitting a wall at a glance runs along it instead
## of jumping straight out of it.
##
## **Called on every peer, before the authority test**, because this is
## presentation: a client that waited for the splat broadcast would see the
## sauce arrive, pause, and only then spit. Nothing here paints, damages or is
## sent -- the pool, the dice and the sound are all local.
func _spawn_impact_spray(at: Vector3, normal: Vector3, direction: Vector3,
		on_body := false, shooter: Shooter = null, accent := 1.0, force := false,
		stored_sauce := -1) -> void:
	if _speck_multimesh == null or (_impact_clock > 0.0 and not force):
		return
	_impact_clock = impact_min_interval
	var bounce := direction
	if direction.length_squared() > 0.000001:
		bounce = direction.normalized().bounce(normal)
	if bounce.length_squared() < 0.000001:
		bounce = normal
	bounce = bounce.normalized()
	var now := Time.get_ticks_msec() * 0.001
	var sauce := stored_sauce
	if sauce < 0:
		sauce = shooter.sauce_kind if shooter != null else ContaminationGrid.KIND_MAYO
	# Sauce hitting a body throws more of itself, and throws it wider, than
	# sauce hitting a kerb. Without this a monster and a wall spit identically
	# and the spray says nothing about what is being hit.
	var plenty := (body_impact_multiplier if on_body else 1.0) * accent
	var blobs := impact_blobs if not on_body else maxi(1, int(round(float(impact_blobs) * plenty)))
	var specks := impact_specks if not on_body else int(round(float(impact_specks) * plenty))
	for index in blobs + specks:
		var is_blob := index < blobs
		var speed := impact_blob_speed if is_blob else impact_speck_speed
		var radius := impact_blob_radius if is_blob else impact_speck_radius
		# A direction anywhere in the hemisphere the surface faces, mixed toward
		# the bounce by however much scatter allows. Built this way round rather
		# than as a cone so that at full scatter it really is every direction,
		# including back along the surface -- see `impact_scatter`.
		var loose := Vector3(_feel_rng.randfn(), _feel_rng.randfn(), _feel_rng.randfn())
		if loose.length_squared() < 0.000001:
			loose = normal
		loose = loose.normalized()
		# Never into the surface it just came off.
		if loose.dot(normal) < 0.0:
			loose = -loose
		# The big lump keeps more of the bounce; the small stuff goes wherever.
		var scatter := clampf(impact_scatter * (0.4 if is_blob else 1.0)
			* (1.15 if on_body else 1.0), 0.0, 1.0)
		var thrown := bounce.lerp(loose, scatter)
		if thrown.length_squared() < 0.000001:
			thrown = normal
		thrown = thrown.normalized()
		_take_speck(now, at + normal * 0.02, thrown * speed * _feel_rng.randf_range(0.7, 1.3),
			radius * sqrt(accent) * _feel_rng.randf_range(0.75, 1.3),
			shooter.peer_id if shooter != null else 1, sauce)


## Takes the next slot in the pool, replacing whatever is in it. The cursor
## walks in order and every speck is given the same lifetime, so the slot it
## arrives at holds the one taken longest ago.
func _take_speck(now: float, at: Vector3, velocity: Vector3, radius: float,
		peer_id := 1, sauce := ContaminationGrid.KIND_MAYO) -> void:
	var slot := _speck_cursor
	var speck: MayoSpeck = _specks[slot]
	if not speck.active:
		_active_speck_indices.push_back(slot)
	_speck_cursor = (_speck_cursor + 1) % _specks.size()
	speck.active = true
	speck.position = at
	speck.velocity = velocity
	speck.radius = radius
	# Drawn once and kept: a lump that changed shape every frame would boil.
	var lump := impact_lumpiness
	speck.lumps = Vector3(
		1.0 + _feel_rng.randf_range(-lump, lump),
		1.0 + _feel_rng.randf_range(-lump, lump),
		1.0 + _feel_rng.randf_range(-lump, lump))
	speck.heading = velocity.normalized() if velocity.length_squared() > 0.000001 \
		else Vector3.FORWARD
	_settle_speck_axes(speck, _feel_rng.randf_range(0.0, TAU))
	speck.last_tested = at
	speck.peer_id = peer_id
	speck.sauce = sauce
	speck.cast_slot = _speck_cursor % maxi(impact_raycast_stride, 1)
	speck.expires_at = now + impact_lifetime
	_speck_buffer_dirty = true


## Sweeps a lump against the world and, if it came down on something, marks it.
## Returns true when the lump has landed and should be taken out of the air.
##
## **Every peer runs the sweep; only the authority marks.** The lump has to stop
## visibly on the floor on every screen, and it can, because each peer throws
## its own -- but where they were thrown is drawn from `_feel_rng`, which is
## randomized per machine, so the lumps are in *different places* on each one.
## Letting a client mark off its own would put the two grids permanently out of
## step. So the host marks and broadcasts the cell down the same splat batch the
## strand uses, and the client's lump simply stops.
##
## Budgeted like the strand's own casts: one lump in `impact_raycast_stride`
## frames, swept from where it was last tested rather than from last frame, so
## spreading the tests out cannot let one tunnel through a floor.
func _land_speck(speck: MayoSpeck, space_state: PhysicsDirectSpaceState3D,
		query: PhysicsRayQueryParameters3D, phase_slot: int, paints: bool) -> bool:
	if phase_slot != speck.cast_slot:
		return false
	var from := speck.last_tested
	var to := speck.position
	speck.last_tested = to
	if from.distance_squared_to(to) < 0.000001:
		return false
	query.from = from
	query.to = to
	var hit := cast_sauce_ray(space_state, query)
	if hit.is_empty():
		return false
	if debug_profile_enabled:
		debug_raycast_count += 1
	var collider := hit.collider as Node
	if collider == null or not paints:
		return true
	var shooter: Shooter = _shooters.get(speck.peer_id)
	if shooter == null:
		return true
	var brush := ContaminationGrid.BRUSH_BEAD if speck.radius >= 0.105 else ContaminationGrid.BRUSH_FLECK
	if collider.is_in_group("mayo_floor"):
		# The same coat as the burst that threw it, so a spatter landing on
		# ground the stream has already covered does not stack a second layer on
		# a cell the same trigger pull already raised.
		_record_floor_splat(shooter, shooter.burst_index, hit.position, speck.sauce, speck.velocity, brush)
	elif collider.is_in_group("mayo_contaminable"):
		_record_splat(collider, hit.position, hit.normal, shooter, false, speck.sauce, -1.0, speck.velocity,
			brush, hit.get("paint_position", hit.position), hit.get("paint_normal", hit.normal))
	return true


## Advance flight and staggered landing rays at the physics tick rate.
func _simulate_specks(delta: float) -> void:
	if _speck_multimesh == null or _active_speck_indices.is_empty():
		return
	var now := Time.get_ticks_msec() * 0.001
	var space_state := get_world_3d().direct_space_state
	var phase_slot := int(Engine.get_physics_frames()) % maxi(impact_raycast_stride, 1)
	_speck_landing_ray.collision_mask = GAMEPLAY_RAY_MASK
	var paints := impact_paints and _is_authority()
	var drag := maxf(1.0 - impact_drag * delta, 0.0)
	var gravity_step := gravity_acceleration * impact_gravity_scale * delta
	_speck_buffer_dirty = true
	for active_index in range(_active_speck_indices.size() - 1, -1, -1):
		var i := _active_speck_indices[active_index]
		var speck: MayoSpeck = _specks[i]
		if now >= speck.expires_at:
			speck.active = false
			_active_speck_indices.remove_at(active_index)
			continue
		speck.velocity *= drag
		# A fraction of real weight: see `impact_gravity_scale`. At full gravity
		# the fan is over before it can be seen.
		speck.velocity.y -= gravity_step
		speck.position += speck.velocity * delta
		if _land_speck(speck, space_state, _speck_landing_ray, phase_slot, paints):
			speck.active = false
			_active_speck_indices.remove_at(active_index)


## Catch-up physics ticks share one visual upload. Draw only occupied slots.
func _upload_specks() -> void:
	_speck_buffer_dirty = false
	var count := _active_speck_indices.size()
	_speck_multimesh.visible_instance_count = count
	if count > 0:
		var now := Time.get_ticks_msec() * 0.001
		for draw_index in count:
			var speck: MayoSpeck = _specks[_active_speck_indices[draw_index]]
			var remaining := speck.expires_at - now
			_write_speck_transform(draw_index, speck, impact_lifetime - remaining, remaining)
		_speck_multimesh.buffer = _speck_buffer
	_update_speck_bounds()


func _update_speck_bounds() -> void:
	if _speck_pool == null:
		return
	if _active_speck_indices.is_empty():
		_speck_pool.custom_aabb = AABB()
		return
	var low := Vector3.INF
	var high := -Vector3.INF
	for i in _active_speck_indices:
		var speck: MayoSpeck = _specks[i]
		# The stretch can take a lump well past its own radius along its travel,
		# so the box has to allow for it or a fast one is culled at the edge of
		# the view while still on screen.
		var reach: float = speck.radius * 2.0 \
			* (1.0 + impact_stretch * speck.velocity.length()) \
			* maxf(speck.lumps.x, maxf(speck.lumps.y, speck.lumps.z))
		var extent := Vector3.ONE * reach
		low = low.min(speck.position - extent)
		high = high.max(speck.position + extent)
	_speck_pool.custom_aabb = AABB(low, high - low)


## Fixes the three axes a lump is drawn on. Run once, at spawn -- see `axis_x`.
func _settle_speck_axes(speck: MayoSpeck, roll: float) -> void:
	var forward := speck.heading
	var across := forward.cross(Vector3.UP)
	if across.length_squared() < 0.000001:
		across = forward.cross(Vector3.RIGHT)
	across = across.normalized()
	var other := across.cross(forward).normalized()
	# Rolled about its own travel, differently per lump. Every instance shares
	# one dented mesh, so without this they would all present the same face and
	# the dents would read as a repeated decal rather than as variety.
	var turn_cos := cos(roll)
	var turn_sin := sin(roll)
	speck.axis_x = (across * turn_cos + other * turn_sin) * speck.lumps.x
	speck.axis_y = (other * turn_cos - across * turn_sin) * speck.lumps.y
	speck.axis_z = forward * speck.lumps.z


## Writes one lump as an oriented, stretched, irregular box rather than as a
## uniformly scaled ball.
##
## The ball is what made these read as water. Three things change it: the lump
## is drawn out along the way it is travelling and by how fast, so a thrown one
## is a streak and a spent one is a blob; its three axes are scaled unevenly by
## `lumps`, so no two are the same shape; and because the drag above kills the
## speed in a few frames, the stretch relaxes on its own as it slows -- which is
## exactly how a flicked lump of something thick behaves.
func _write_speck_transform(index: int, speck: MayoSpeck,
		age := 999.0, remaining := 999.0) -> void:
	# Cartoon timing, not physical: it pops up to full size in the first few
	# frames and holds there for the whole flight, and only shrinks away at the
	# very end -- which almost none of them reach, because landing takes them
	# out of the air first.
	var popping := clampf(age / maxf(impact_pop_seconds, 0.001), 0.0, 1.0)
	# Rises quickly, swells past full size, and settles back to it: the sine
	# reaches 1.0 at the end of the pop while the bulge peaks around two thirds
	# of the way through and is gone by the end. Both terms land at exactly 1.0
	# when `popping` is 1, so the pop hands over without a step.
	var pop := sin(popping * PI * 0.5) * (1.0 + impact_pop_overshoot * sin(popping * PI))
	var fading := clampf(remaining / maxf(impact_fade_seconds, 0.001), 0.0, 1.0)
	var shrink := lerpf(impact_end_scale, 1.0, fading)
	var size := speck.radius * 2.0 * pop * shrink
	# Drawn out along its travel, and pinched across it by as much as it gains,
	# so a stretched lump keeps roughly the volume a round one had. The axes
	# themselves were settled at spawn; all that is left per frame is scaling
	# three stored vectors.
	var stretched := 1.0 + impact_stretch * speck.velocity.length()
	var pinch := size / sqrt(stretched)
	var x_axis := speck.axis_x * pinch
	var y_axis := speck.axis_y * pinch
	var z_axis := speck.axis_z * (size * stretched)
	var at := index * MULTIMESH_STRIDE
	var position := speck.position
	_speck_buffer[at] = x_axis.x
	_speck_buffer[at + 1] = y_axis.x
	_speck_buffer[at + 2] = z_axis.x
	_speck_buffer[at + 3] = position.x
	_speck_buffer[at + 4] = x_axis.y
	_speck_buffer[at + 5] = y_axis.y
	_speck_buffer[at + 6] = z_axis.y
	_speck_buffer[at + 7] = position.y
	_speck_buffer[at + 8] = x_axis.z
	_speck_buffer[at + 9] = y_axis.z
	_speck_buffer[at + 10] = z_axis.z
	_speck_buffer[at + 11] = position.z
	var tint: Color = SAUCE_TINTS[speck.sauce]
	var colour := at + MULTIMESH_COLOR_OFFSET
	_speck_buffer[colour] = tint.r
	_speck_buffer[colour + 1] = tint.g
	_speck_buffer[colour + 2] = tint.b
	_speck_buffer[colour + 3] = tint.a


## One enemy being hit, heard at most every `splat_interval_min`..`_max`.
##
## The timer is the **enemy's**, not the strand's. Four players hosing one
## monster is one monster being hit: a timer per stream would give four
## overlapping trains of the same noise out of one event. Keyed by instance id
## so it survives anything that reorders `_enemies`.
##
## Local presentation, run on every peer off its own copy of the hit -- see
## `_spawn_impact_spray`.
func _note_stream_contact(enemy: MayoEnemy, at: Vector3, normal: Vector3,
		direction: Vector3, shooter: Shooter, sauce := -1) -> void:
	var key := enemy.get_instance_id()
	var first := not _enemy_contact_clock.has(key)
	_enemy_contact_clock[key] = 0.22
	shooter.on_target_left = on_target_window
	if first or not _enemy_impact_clock.has(key):
		_spawn_impact_spray(at, normal, direction, true, shooter, 1.6 if first else 1.0, true, sauce)
		_enemy_impact_clock[key] = impact_min_interval
	if first:
		if _texas_encounters and enemy is TexasFairEncounters.PopLote:
			var tint := SAUCE_TINTS[sauce if sauce >= 0 else shooter.sauce_kind]
			_texas_encounters.offer_splash(enemy,at,tint,shooter.player_visual)
		if _is_authority() and shooter.is_local and _crosshair is Crosshair:
			(_crosshair as Crosshair).confirm_impact(false)
		_play_contact_accent(first_contact_sound, at, 1.0, 2.0)
		_enemy_splat_clock[key] = splat_interval_max
	else:
		_play_enemy_splat(enemy, at)


func _confirm_server_contact(shooter: Shooter) -> void:
	if not _is_authority() or shooter == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_contact_feedback_clock.get(shooter.peer_id, -1000)) < 80:
		return
	_contact_feedback_clock[shooter.peer_id] = now
	if shooter.is_local:
		_confirmed_contact_until = now + 180
	elif is_instance_valid(_net):
		_net.send_contact_confirmation(shooter.peer_id)


func _play_contact_accent(clip: AudioStream, at: Vector3, pitch: float, gain: float) -> void:
	if muted or clip == null:
		return
	var voice := _free_splat_voice()
	if voice == null and not _splat_voices.is_empty():
		voice = _splat_voices[_splat_voice_cursor]
	if voice == null:
		return
	voice.global_position = at
	voice.stream = clip
	voice.pitch_scale = pitch
	voice.volume_db = splat_volume_db + gain
	if is_instance_valid(play_support):
		voice.volume_db += play_support.sound_duck_db()
	voice.play()


func _play_enemy_splat(enemy: MayoEnemy, at: Vector3) -> void:
	var key := enemy.get_instance_id()
	if _enemy_splat_clock.get(key, 0.0) > 0.0:
		return
	_enemy_splat_clock[key] = _feel_rng.randf_range(
		minf(splat_interval_min, splat_interval_max),
		maxf(splat_interval_min, splat_interval_max))
	# Keep timing active even when regular splat clips have been cleared.
	if splat_sounds.is_empty():
		return
	var voice := _free_splat_voice()
	# No free voice: the hit goes unheard rather than cutting one that is still
	# sounding. A clipped splat is more obvious than a missing one.
	if voice == null:
		return
	voice.global_position = at
	voice.volume_db = splat_volume_db
	if is_instance_valid(play_support):
		voice.volume_db += play_support.sound_duck_db()
	voice.pitch_scale = _feel_rng.randf_range(
		minf(splat_pitch_min, splat_pitch_max), maxf(splat_pitch_min, splat_pitch_max))
	if _local != null:
		var distance := at.distance_to(_local.player.global_position)
		voice.pitch_scale *= lerpf(1.07, 0.91, clampf(distance / 14.0, 0.0, 1.0))
		voice.pitch_scale *= 1.0 + 0.035 * enemy.ketchup_stacks
	voice.stream = splat_sounds[_feel_rng.randi_range(0, splat_sounds.size() - 1)]
	voice.play()


## Notes that this shooter is hitting this enemy, for `hit_credit_seconds`.
## Authority only: it is the book the shake list is drawn from.
## How many players the fight is being scaled for. Never below one: a world
## mid-teardown has no shooters, and a zero would divide the scaling away.
func party_size() -> int:
	if fixed_party_size > 0:
		return fixed_party_size
	return maxi(_shooters.size(), 1)


## Set by the session when a party sets out from the office: the fight is sized
## for the players who left together and stays that size, whoever drops on the
## way. Zero (a world run without the office) counts the bodies as before.
var fixed_party_size := 0


## Where the game camera will be the moment play begins. The arrival shot
## (`StageArrival`) ends here, so the cut into play does not jump.
func arrival_view_transform() -> Transform3D:
	_update_camera()
	return _camera.global_transform if is_instance_valid(_camera) else Transform3D.IDENTITY


## The arrival shot borrows the screen: the HUD goes away while it runs, and
## the game camera is put back when it is done.
func set_arrival_view(active: bool) -> void:
	if is_instance_valid(_hud_layer):
		_hud_layer.visible = not active
	if not active and is_instance_valid(_camera):
		if _local != null:
			_local.player.wait_for_jump_release()
		_camera.make_current()


## What a heavy's maximum contamination should be for the party as it stands.
func heavy_health_for(solo_health: float, players := -1) -> float:
	var count := players if players > 0 else party_size()
	if map_kind == MapKind.TOMATINA:
		return solo_health * (1.0 + 0.35 * float(count - 1))
	return solo_health * (1.0 + heavy_health_per_player * float(count - 1))


## Separate boss curve: concentrated team fire should matter without making
## ordinary tomatoes harder to burst. Only connected combat avatars count.
func boss_health_for(solo_health: float, players := -1) -> float:
	var count := clampi(players if players > 0 else party_size(), 1, 4)
	return solo_health * (1.0 + 0.60 * float(count - 1))


func active_grunt_limit(players := -1) -> int:
	if map_kind != MapKind.TOMATINA:
		return tomatina_active_grunt_cap
	var count := clampi(players if players > 0 else party_size(), 1, 4)
	return tomatina_active_grunt_cap + 4 * (count - 1)


## How many minions a wave of `base_count` should put out for the party.
##
## Used by finale waves and the hose counterattack. Existing waves keep their
## allocated total when somebody joins/leaves; the next wave uses the new party.
func minion_spawn_count(base_count: int, players := -1) -> int:
	var count := players if players > 0 else party_size()
	if map_kind == MapKind.TOMATINA:
		count = clampi(count, 1, 4)
		return int(round(float(base_count) * (1.0 + 0.35 * float(count - 1))))
	return int(round(float(base_count) * (1.0 + minion_spawn_per_player * float(count - 1))))


## Re-scales every heavy to the party as it now stands, **keeping how ruined
## each one already is**.
##
## The fraction is what is preserved rather than the absolute figure: a heavy
## three quarters of the way down stays three quarters of the way down when a
## fourth player joins, instead of suddenly being a third of the way down
## because the ceiling moved under it. Somebody leaving works the same way in
## reverse, so a party that loses a player does not inherit a body it cannot
## hurt.
##
## Authority only. `health` and nothing else travels, so the clients follow.
func rescale_enemies() -> void:
	if not _is_authority():
		return
	var count := party_size()
	for enemy in _enemies:
		if enemy.grade != MayoEnemy.Grade.HEAVY:
			continue
		var fraction := enemy.health_fraction()
		enemy.max_health = boss_health_for(enemy.solo_health, count) if map_kind == MapKind.TOMATINA and enemy is PressKing else heavy_health_for(enemy.solo_health, count)
		enemy.health = enemy.max_health * fraction


func _credit_hit(enemy: MayoEnemy, shooter: Shooter) -> void:
	# And theirs is the damage that follows -- see `MayoEnemy.note_damage`.
	enemy.hurt_by = shooter.peer_id
	var key := enemy.get_instance_id()
	var book: Dictionary = _hit_credit.get(key, {})
	book[shooter.peer_id] = hit_credit_seconds
	_hit_credit[key] = book


## Runs the credit down, and forgets an enemy nobody is hitting any more.
func _advance_hit_credit(delta: float) -> void:
	for key in _hit_credit.keys():
		var book: Dictionary = _hit_credit[key]
		for peer_id in book.keys():
			var left: float = book[peer_id] - delta
			if left <= 0.0:
				book.erase(peer_id)
			else:
				book[peer_id] = left
		if book.is_empty():
			_hit_credit.erase(key)


## The authority tells everyone who should feel this enemy flinch or go down.
##
## **Reliable, and its own message.** The enemy state packet is
## `unreliable_ordered` and carries a position rather than an event: a flinch
## lasts a fifth of a second and a peer that dropped the packet it started on
## would simply never see it, while a kill inferred from health crossing zero
## would land on whichever frame the packet happened to arrive. An event that
## happens once has to be sent once, and arrive.
##
## Offline there is no net, so it is applied directly.
func _broadcast_enemy_shake(enemy: MayoEnemy, degrees: float, seconds: float,
		accent := 0, sauce := -1) -> void:
	var index := _enemy_index(enemy)
	if index < 0:
		return
	var book: Dictionary = _hit_credit.get(enemy.get_instance_id(), {})
	if book.is_empty():
		return
	var peers := PackedInt32Array()
	for peer_id in book:
		peers.append(peer_id)
	if is_instance_valid(_net) and _net.is_online():
		_net.send_enemy_shake(index, peers, degrees, seconds, accent, sauce)
	apply_enemy_shake(index, peers, degrees, seconds, accent, sauce)


## A blast or a ketchup burst hurt this body, and every peer should see it land.
## Rides the shake message as accent 4, with nobody listed: it is not a shake.
func _broadcast_blast_hit(enemy: MayoEnemy, sauce := -1) -> void:
	var index := _enemy_index(enemy)
	if index < 0:
		return
	var nobody := PackedInt32Array()
	if is_instance_valid(_net) and _net.is_online():
		_net.send_enemy_shake(index, nobody, 0.0, 0.0, 4, sauce)
	apply_enemy_shake(index, nobody, 0.0, 0.0, 4, sauce)


## The hit itself: a flash the size of the body, gone in a tenth of a second,
## and fragments of the sauce that reached it.
##
## A shell round the body rather than a tint on it: the body's overlay slot is
## the stain's -- see `BodyContamination` -- and the hit must not wipe it.
func _show_blast_hit(enemy: MayoEnemy, sauce: int) -> void:
	if not is_instance_valid(enemy):
		return
	var at := enemy.global_position
	_blast_fragments(at, 0.0, sauce)
	if _horde_spawned:
		var draw := Engine.get_process_frames()
		if enemy.last_blast_flash == draw:
			return
		enemy.last_blast_flash = draw
	_prepare_tomatina_blast_effects()
	var flash := _blast_hits.pop_back() as MeshInstance3D if not _blast_hits.is_empty() \
		else _make_blast_hit()
	var diameter := enemy.radius * 2.2
	flash.scale = Vector3(diameter, maxf(enemy.height, enemy.radius * 2.0) * 1.05, diameter)
	var tint := flash.material_override as StandardMaterial3D
	tint.albedo_color = Color(SAUCE_TINTS[sauce] if sauce >= 0 else Color.WHITE, 0.6)
	flash.global_position = at
	flash.show()
	var fade := create_tween()
	fade.tween_property(tint, "albedo_color:a", 0.0, 0.1)
	fade.tween_callback(_release_blast_effect.bind(flash, _blast_hits))


## A blast near the local player rocks their view: `blast_shake_degrees` at the
## centre, fading to nothing at twice the radius. Called wherever the blast is
## drawn, so it needs no message of its own.
func _shake_from_blast(at: Vector3, radius: float) -> void:
	if _local == null or not is_instance_valid(_local.player) or blast_shake_degrees <= 0.0:
		return
	var gap := at - _local.player.global_position
	var strength := 1.0 - gap.length() / maxf(radius * 2.0, 0.01)
	if strength <= 0.0:
		return
	gap.y = 0.0
	if gap.length_squared() < 0.000001:
		gap = -_aim_basis(_local).z
	_local.shake_span = 0.3
	_local.shake_left = 0.3
	_local.shake_degrees = blast_shake_degrees * strength
	_local.shake_direction = gap.normalized()


## Starts the shake on this peer, for the listed players. Everybody runs it and
## each keeps only its own: the list is short and the alternative is a message
## per player.
func apply_enemy_shake(enemy_index: int, peers: PackedInt32Array,
		degrees: float, seconds: float, accent := 0, sauce := -1) -> void:
	if enemy_index < 0 or enemy_index >= _enemies.size():
		return
	# A blast landing on a body is for every screen, not just the credited ones.
	if accent == 4:
		_show_blast_hit(_enemies[enemy_index], sauce)
		return
	if _local == null or not peers.has(_local.peer_id):
		return
	var enemy := _enemies[enemy_index]
	if accent == 3:
		if _health_hud != null:
			_health_hud.notify_action("약점 명중", Color("6de5f2"))
		if _crosshair is Crosshair:
			(_crosshair as Crosshair).confirm_impact(false, true)
		return
	if accent > 0:
		_play_contact_accent(defeat_sound if accent == 2 else first_contact_sound,
			enemy.global_position, 0.85 if accent == 2 else 0.92, 4.0 if accent == 2 else 1.0)
		_spawn_impact_spray(enemy.global_position, Vector3.UP, Vector3.DOWN,
			true, _local, 2.0 if accent == 2 else 1.3, true, sauce)
		if _crosshair is Crosshair:
			(_crosshair as Crosshair).confirm_impact(accent == 2)
	var toward := enemy.global_position - _local.player.global_position
	toward.y = 0.0
	if toward.length_squared() < 0.000001:
		toward = -_aim_basis(_local).z
	_local.shake_left = seconds
	_local.shake_span = seconds
	_local.shake_degrees = degrees
	_local.shake_direction = toward.normalized()


## Runs the shake down. Its shape is a decaying wobble rather than a single
## kick: a kick is what *firing* does, and the two would be indistinguishable.
func _advance_shake(shooter: Shooter, delta: float) -> void:
	if shooter.shake_left <= 0.0:
		return
	shooter.shake_left = maxf(shooter.shake_left - delta, 0.0)


## How far the view is thrown by the hit shake this frame, as pitch and yaw in
## radians. Zero once it has run out.
func _shake_offset(shooter: Shooter) -> Vector2:
	if shooter.shake_left <= 0.0 or shooter.shake_span <= 0.0:
		return Vector2.ZERO
	var left := shooter.shake_left / shooter.shake_span
	# Three swings, fading out: enough to read as a jolt rather than a nudge.
	var swing := sin((1.0 - left) * TAU * 3.0) * left * left
	var magnitude := deg_to_rad(shooter.shake_degrees) * swing
	# Thrown about the axis across the line to the enemy, so the view rocks
	# toward what hit rather than in a direction nothing in the fight caused.
	var basis := _aim_basis(shooter)
	var forward := -basis.z
	var alignment := forward.dot(shooter.shake_direction)
	var sideways := basis.x.dot(shooter.shake_direction)
	return Vector2(magnitude * alignment, magnitude * sideways)


## The first voice that is not sounding, or null when they are all busy.
func _free_splat_voice() -> AudioStreamPlayer3D:
	for offset in _splat_voices.size():
		var index := (_splat_voice_cursor + offset) % _splat_voices.size()
		var voice := _splat_voices[index]
		if not voice.playing:
			_splat_voice_cursor = (index + 1) % _splat_voices.size()
			return voice
	return null


## Steps both impact budgets: how soon another impact may be thrown at all, and
## how soon each enemy may next be heard.
func _advance_impact_clocks(delta: float) -> void:
	_impact_clock = maxf(_impact_clock - delta, 0.0)
	for clocks in [_enemy_contact_clock, _enemy_impact_clock]:
		for key in clocks.keys():
			clocks[key] -= delta
			if clocks[key] <= 0.0:
				clocks.erase(key)
	for key in _enemy_splat_clock:
		var left: float = _enemy_splat_clock[key] - delta
		_enemy_splat_clock[key] = maxf(left, 0.0)


## A landing threw sauce. Every number the burst needs is passed in rather than
## read off this node by the pool, so a value changed in the inspector reaches the
## next landing without the pool knowing anything changed -- and `_rng` is handed
## over rather than copied, because the order its numbers come out in is shared
## with the rest of the simulation.
func _spawn_landing_droplets(position: Vector3,
		sauce := ContaminationGrid.KIND_MAYO, on_floor := true) -> void:
	# Keep the same RNG draws per landing. Only a brief, fine spray sits over
	# the painted street while the stream is moving.
	var fine := on_floor and map_kind == MapKind.TOMATINA and sauce == ContaminationGrid.KIND_KETCHUP
	var radius_scale := 0.3 if fine else 1.0
	_landing_droplets.spawn(position, sauce, SAUCE_TINTS[sauce],
		droplets_per_landing, minf(droplet_lifetime, 0.075) if fine else droplet_lifetime,
		droplet_radius_min * radius_scale, droplet_radius_max * radius_scale,
		_rng, Time.get_ticks_msec() * 0.001)


func _simulate_droplets(_delta: float) -> void:
	_landing_droplets.advance(Time.get_ticks_msec() * 0.001)






func debug_reset_profile() -> void:
	debug_profile_frames = 0
	debug_raycast_count = 0
	debug_max_points = 0
	for key in debug_timings_us:
		debug_timings_us[key] = 0
	if is_instance_valid(_floor):
		_floor.reset_debug_counters()
	for wall in _walls:
		if is_instance_valid(wall):
			wall.reset_debug_counters()


# Server owns rolls and consumption; clients receive the full active set.
@export_range(0.0, 1.0) var healing_tomato_chance := 0.3
@export var healing_tomato_amount := 25.0
## A thrown tomato is a grenade with a stem: what it takes off every tomato
## inside this radius of where it lands, through the same splash a burst
## deals, credited to whoever threw it. Dearer than a burst's splash, because
## it costs the heal the tomato was worth.
@export var thrown_tomato_damage := 65.0
@export_range(0.5, 12.0, 0.1, "suffix:m") var thrown_tomato_splash_radius := 4.5
## What the same blast takes off a player standing in it -- the thrower and
## their teammates alike, a grenade does not check sides -- at the centre,
## falling to about a quarter at the rim. See `_blast_players`.
@export var thrown_tomato_player_damage := 30.0
const THROWN_TOMATO_MAX_FLIGHT := 10.0
## Where a thrown tomato leaves the body, in the thrower's yaw frame: the right
## hand, a little off the centre line. The throw and its preview both start
## here, so the arc on screen comes up from the lower right like the hand does.
const TOMATO_THROW_HAND := Vector3(0.28, 0.65, 0.0)


## Aim preview and launch share the forward release point. The windup can
## take the visible tomato behind the shoulder without moving the ray there.
func thrown_tomato_origin(shooter: Shooter) -> Vector3:
	if not is_instance_valid(shooter.aim_pivot):
		return shooter.player.global_position + Basis(Vector3.UP, shooter.aim_yaw) * TOMATO_THROW_HAND
	var eye := shooter.aim_pivot.global_position
	var at := eye + _aim_basis(shooter) * held_tomato_offset(tomato_charge_fraction(shooter.peer_id))
	# Held up against a wall, the tomato must not start on the far side of it.
	var query := PhysicsRayQueryParameters3D.create(eye, at, 1)
	query.exclude = [shooter.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		at = eye.lerp(hit.position, 0.8)
	return at


## Gameplay release offset in eye space.
func held_tomato_offset(charge: float) -> Vector3:
	var pullback := 0.18 if map_kind == MapKind.TOMATINA else 0.4
	return Vector3(0.37 + charge * 0.06, -0.25 - charge * 0.08, -0.95 + charge * pullback)
var _tomato_blast_sound: AudioStreamWAV
var _healing_deaths: Dictionary = {}
var _pending_healing_deaths: Dictionary = {}
var _healing_tomatoes: Dictionary = {}
var _healing_rng := RandomNumberGenerator.new()
var _tomatina_tomato_materials: Array[ShaderMaterial] = []


const TOMATINA_TOMATO_HEIGHT := 0.67


func grounded_tomatina_pickups() -> bool:
	return map_kind == MapKind.TOMATINA and not practice_range


## Keep a passing player or enemy from becoming the permanent landing surface.
func pickup_ground(at: Vector3, lift: float, exclude: Array[RID] = []) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * lift, at - Vector3.UP * 30.0, 1, exclude)
	var space := get_world_3d().direct_space_state
	if grounded_tomatina_pickups():
		var ground := _static_body_on_ray(space, query)
		return ground.position if not ground.is_empty() else Vector3(at.x, TomatinaMap.ground_height(at), at.z)
	var hit := space.intersect_ray(query)
	return hit.position if not hit.is_empty() else at


## Resolve the local slope once on each peer from the shared landing position.
func tomatina_pickup_tilt(at: Vector3) -> Basis:
	var hit := _tomatina_static_hit(at + Vector3.UP * 0.16, at - Vector3.UP * 0.16)
	if hit.is_empty() or hit.normal.y < 0.5:
		return Basis.IDENTITY
	return Basis(Quaternion(Vector3.UP, hit.normal))


func _make_healing_tomato(at: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = TOMATINA_TOMATO_HEIGHT if map_kind == MapKind.TOMATINA else 0.55
	item.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ed4932")
	material.emission_enabled = true
	material.emission = Color("85301b")
	item.material_override = material
	if map_kind == MapKind.TOMATINA:
		_ensure_tomatina_tomato_materials()
		item.material_override = _tomatina_tomato_materials[0]
	add_child(item)
	item.global_position = at
	var stem := MeshInstance3D.new()
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.05
	stem_mesh.bottom_radius = 0.07
	stem_mesh.height = 0.22
	stem.mesh = stem_mesh
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("66dcd0") if map_kind == MapKind.TOMATINA else Color("65b840")
	stem.material_override = green
	if map_kind == MapKind.TOMATINA:
		stem.material_override = _tomatina_tomato_materials[1]
	item.add_child(stem)
	stem.name = "Stem"
	stem.position.y = 0.37 if map_kind == MapKind.TOMATINA else 0.32
	return item


## The festival uses the surface highlight alone. Only range targets hover.
func set_tomatina_tomato_pickup_visual(tomato: MeshInstance3D, enabled: bool) -> void:
	if map_kind != MapKind.TOMATINA:
		return
	var index := 2 if enabled else 0
	var stem := tomato.get_node("Stem") as MeshInstance3D
	tomato.material_override = _tomatina_tomato_materials[index]
	stem.material_override = _tomatina_tomato_materials[index + 1]
	tomato.extra_cull_margin = 0.65 if enabled and practice_range else 0.0
	stem.extra_cull_margin = tomato.extra_cull_margin


func _ensure_tomatina_tomato_materials() -> void:
	if not _tomatina_tomato_materials.is_empty():
		return
	var classic := preload("res://assets/enemies/Stage2_PressKing/press_king_toon.gdshader")
	var pickup := preload("res://assets/cartoon/tomatina_pickup_tomato.gdshader")
	for shader in [classic, pickup]:
		for color in [TomatoVisuals.TOMATO, Color("3a9e87")]:
			var material := ShaderMaterial.new()
			material.shader = shader
			material.set_shader_parameter("pigment", color)
			if shader == pickup:
				material.set_shader_parameter("range_hover", practice_range)
				if _tomatina_tomato_materials.size() == 3:
					material.set_shader_parameter("stem_offset", 0.37)
			_tomatina_tomato_materials.append(material)


func _queue_healing_drop(index: int) -> void:
	if _is_authority() and not _healing_deaths.has(index):
		_pending_healing_deaths[index] = true


## 팀이 쓰러뜨린 토마토의 수. 호스트만 센다. 치워진 몸(`retire_tomatina_enemy`)은 쓰러뜨린 것이 아니다.
var _tomatina_kills := 0


func _count_tomatina_kill(index: int) -> void:
	if _is_authority() and not _healing_deaths.has(index):
		_tomatina_kills += 1


## A tomato put down may have been carrying Inés's bag or keys (`TomatinaLostItems`).
func _note_lost_item_kill(index: int) -> void:
	if _is_authority() and is_instance_valid(_lost_items) and index < _enemies.size():
		var enemy := _enemies[index]
		if is_instance_valid(enemy):
			_lost_items.queue_kill(enemy.global_position, enemy.get_rid())


func _advance_healing_tomatoes(delta: float) -> void:
	# Only Tomatina defeats enqueue drops. Held and thrown items still update everywhere.
	var deaths: Array
	if map_kind == MapKind.TOMATINA:
		deaths = _pending_healing_deaths.keys()
		deaths.sort()
	for index in deaths:
		var enemy := _enemies[index]
		if _overripe_bursts.has(enemy):
			continue
		_pending_healing_deaths.erase(index)
		if not is_instance_valid(enemy) or enemy.is_alive() or _healing_deaths.has(index) \
				or enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL:
			continue
		_healing_deaths[index] = true
		if _healing_rng.randf() >= healing_tomato_chance:
			continue
		var at := pickup_ground(enemy.global_position, 2.0, [enemy.get_rid()])
		at.y += TOMATINA_TOMATO_HEIGHT * 0.5 if grounded_tomatina_pickups() else 0.4
		var tomato := _make_healing_tomato(at)
		set_tomatina_tomato_pickup_visual(tomato, true)
		_healing_tomatoes[index] = {"node": tomato, "age": 0.0}
	for id in _healing_tomatoes.keys():
		var entry: Dictionary = _healing_tomatoes[id]
		entry.age += delta
		if entry.age > 120.0:
			entry.node.queue_free()
			_healing_tomatoes.erase(id)
	_advance_thrown_tomatoes(delta)
	for peer in _held_tomatoes.keys():
		if not _shooters.has(peer):
			_held_tomatoes[peer].queue_free()
			_held_tomatoes.erase(peer)
			continue
		var shooter = _shooters[peer]
		if selected_item_slot(peer) != 0:
			shooter.firing = false
			shooter.fire_hold = 0.0



func healing_tomato_state() -> PackedFloat64Array:
	var data := PackedFloat64Array()
	for id in _healing_tomatoes:
		var at: Vector3 = _healing_tomatoes[id].node.global_position
		data.append_array(PackedFloat64Array([id, at.x, at.y, at.z]))
	for peer in _held_tomatoes:
		var at: Vector3 = _held_tomatoes[peer].global_position
		data.append_array(PackedFloat64Array([-peer,at.x,at.y,at.z]))
	for id in _thrown_tomatoes:
		if not _thrown_tomatoes[id].node.visible:
			continue # The held mesh still represents this tomato during the swing.
		var at: Vector3 = _thrown_tomatoes[id].node.global_position
		data.append_array(PackedFloat64Array([id,at.x,at.y,at.z]))
	return data


func apply_healing_tomato_state(data: PackedFloat64Array) -> void:
	if _is_authority() or data.size() % 4 != 0:
		return
	var active := {}
	for offset in range(0, data.size(), 4):
		var id := int(data[offset])
		active[id] = true
		var at := Vector3(data[offset+1], data[offset+2], data[offset+3])
		if not _healing_tomatoes.has(id):
			# With an age like the host's own entries: a peer that drops offline
			# becomes the authority and ages whatever it still holds.
			var tomato := _make_healing_tomato(at)
			if id >= 0 and id < TOMATO_PROJECTILE_ID_START:
				set_tomatina_tomato_pickup_visual(tomato, true)
			_healing_tomatoes[id] = {"node": tomato, "age": 0.0}
		_healing_tomatoes[id].node.global_position = at
	for id in _healing_tomatoes.keys():
		if not active.has(id):
			_healing_tomatoes[id].node.queue_free()
			_healing_tomatoes.erase(id)


var _held_tomatoes: Dictionary = {}
var _thrown_tomatoes: Dictionary = {}
const TOMATO_PROJECTILE_ID_START := 1000000
var _next_thrown_tomato := TOMATO_PROJECTILE_ID_START
var _tomato_fire_block := false


func local_holds_tomato() -> bool:
	if _local == null:
		return false
	return selected_item_slot(_local.peer_id) > 0 and item_slots(_local.peer_id)[selected_item_slot(_local.peer_id)] == 1


func _has_standing_teammate(player: MayoPlayer) -> bool:
	for shooter: Shooter in _shooters.values():
		if shooter.player != player and shooter.player.state != MayoPlayer.State.DEAD:
			return true
	return false


func _start_tomatina_rescue(shooter: Shooter) -> bool:
	if not _stage_input_enabled:
		return false
	for teammate: Shooter in _shooters.values():
		if _can_rescue_teammate(shooter.player, teammate.player):
			if not _rescue_attempts.has(shooter.peer_id):
				_rescue_attempts[shooter.peer_id] = {
					"peer": teammate.peer_id, "left": TOMATINA_RESCUE_TIME,
					"health": shooter.player.health,
				}
				_play_combat_warning(teammate.player.global_position, 220.0, 0.3, REVIVE_GRAB_SOUND)
			return true
	return false


## What `RescueHud` draws for the local player. Downed: the clock, whether anyone is still standing to
## come, whether someone is on them and how far along, and whether the
## body can crawl yet. Standing: every downed teammate with their clock and
## whether they are in reach, plus the local hold's progress if one is on.
func rescue_hud_state() -> Dictionary:
	if not stage_mode or _local == null:
		return {}
	var loot_progress := -1.0 if _local_loot_hold.is_empty() else \
		1.0 - clampf(float(_local_loot_hold.left) / TomatinaVictims.LOOT_TIME, 0.0, 1.0)
	if map_kind == MapKind.TEXAS_FAIR:
		return {"loot_progress": loot_progress} if loot_progress >= 0.0 else {}
	if map_kind != MapKind.TOMATINA:
		return {}
	var me := _local.player
	var state := {}
	if me.state == MayoPlayer.State.DEAD:
		state["downed"] = true
		state["window"] = TOMATINA_RESCUE_WINDOW
		state["left"] = maxf(TOMATINA_RESCUE_WINDOW - me.state_time(), 0.0)
		state["standing_teammate"] = _has_standing_teammate(me)
		state["crawling"] = me.is_crawling()
		state["can_return"] = me.state_time() >= 5.0
		var nearest := INF
		for teammate: Shooter in _shooters.values():
			if teammate != _local and teammate.player.state != MayoPlayer.State.DEAD:
				nearest = minf(nearest, me.global_position.distance_to(teammate.player.global_position))
		state["nearest_teammate"] = nearest
		state["rescue_progress"] = -1.0
		for rescuer in _rescue_attempts:
			var attempt: Dictionary = _rescue_attempts[rescuer]
			if int(attempt.peer) == _local.peer_id:
				state["rescue_progress"] = 1.0 - clampf(float(attempt.left) / TOMATINA_RESCUE_TIME, 0.0, 1.0)
		return state
	state["downed"] = false
	var downed := []
	var any_in_reach := false
	for teammate: Shooter in _shooters.values():
		if teammate == _local or teammate.player.state != MayoPlayer.State.DEAD:
			continue
		var in_reach := _can_rescue_teammate(me, teammate.player)
		any_in_reach = any_in_reach or in_reach
		downed.append({
			"peer": teammate.peer_id,
			"seat": teammate.spawn_slot + 1,
			"position": teammate.player.global_position,
			"left": maxf(TOMATINA_RESCUE_WINDOW - teammate.player.state_time(), 0.0),
			"in_reach": in_reach,
		})
	state["downed_teammates"] = downed
	state["in_reach"] = any_in_reach
	state["rescue_progress"] = -1.0
	state["loot_progress"] = loot_progress
	if _rescue_attempts.has(_local.peer_id):
		var attempt: Dictionary = _rescue_attempts[_local.peer_id]
		state["rescue_progress"] = 1.0 - clampf(float(attempt.left) / TOMATINA_RESCUE_TIME, 0.0, 1.0)
	return state


func _can_rescue_teammate(rescuer: MayoPlayer, target: MayoPlayer) -> bool:
	return rescuer.state == MayoPlayer.State.NORMAL and is_tomatina_rescuable(target) \
		and _rescue_in_reach(rescuer, target)


func is_tomatina_rescuable(player: MayoPlayer) -> bool:
	return player.state == MayoPlayer.State.DEAD \
		and player.state_time() <= TOMATINA_RESCUE_WINDOW - TOMATINA_RESCUE_TIME


func _rescue_in_reach(rescuer: MayoPlayer, target: MayoPlayer) -> bool:
	return rescuer.global_position.distance_squared_to(target.global_position) <= 6.25 \
		and _nav.line_is_walkable(rescuer.global_position, target.global_position)


func _advance_tomatina_rescues(delta: float) -> void:
	for peer in _rescue_attempts.keys():
		var attempt: Dictionary = _rescue_attempts[peer]
		var rescuer: Shooter = _shooters.get(peer)
		var target: Shooter = _shooters.get(attempt.peer)
		if rescuer == null or target == null or rescuer.player.is_incapacitated() \
				or rescuer.player.health < float(attempt.health) or rescuer.firing \
				or target.player.state != MayoPlayer.State.DEAD \
				or (attempt.has("position") and rescuer.player.global_position.distance_to(attempt.position) > 0.45) \
				or not _rescue_in_reach(rescuer.player, target.player):
			_rescue_attempts.erase(peer)
			continue
		attempt.left -= delta
		if attempt.left <= 0.0:
			target.player.finish_respawn(target.player.global_position)
			target.player.health = target.player.max_health * 0.40
			# 병은 그대로다: 팀원이 일으켜 세운 사람은 쓰러질 때 들고 있던 잔량으로 일어난다.
			_clear_respawn_visor(target)
			if is_instance_valid(play_support):
				play_support.note_rescue(int(peer))
				play_support.play_chime(play_support.Chime.RESCUE)
				if is_instance_valid(_net) and _net.is_online():
					_net.broadcast_combat_warning(target.player.global_position, Vector3.ZERO, 0.75, RESCUE_CHIME)
			_wiping.erase(target.peer_id)
			_rescue_attempts.erase(peer)


func _new_loot_hold(shooter: Shooter, body: int) -> Dictionary:
	return {"body": body, "left": TomatinaVictims.LOOT_TIME, "finished": false,
		"health": shooter.player.health, "position": shooter.player.global_position}


func _start_local_loot_hold(body: int) -> void:
	if not _local_loot_hold.is_empty() or _rescue_attempts.has(_local.peer_id) or _local.firing:
		return
	_local_loot_hold = _new_loot_hold(_local, body)
	_send_loot_action("loot", body)


func _send_loot_action(kind: String, body: int) -> void:
	if _is_authority():
		perform_context_action(_local.peer_id, kind, body)
	elif is_instance_valid(_net):
		_net.request_context_action(kind, body)


func _end_local_loot_hold(kind: String) -> void:
	var body := int(_local_loot_hold.body)
	_local_loot_hold.clear()
	if _local != null:
		_send_loot_action(kind, body)


func _loot_hold_valid(shooter: Shooter, attempt: Dictionary) -> bool:
	return shooter != null and shooter.player.state == MayoPlayer.State.NORMAL and not shooter.firing \
		and shooter.player.health >= float(attempt.health) \
		and shooter.player.global_position.distance_to(attempt.position) <= 0.45 \
		and _can_search_body(shooter, int(attempt.body))


func _can_search_body(shooter: Shooter, body: int) -> bool:
	if is_instance_valid(_texas_fair):
		return _victims.can_loot(body, shooter.player.global_position) and _fair_body_visible(body, shooter)
	return is_instance_valid(play_support) and play_support.can_search_body(shooter, body)


func _fair_body_visible(body: int, shooter: Shooter) -> bool:
	return _fair_pickup_visible(shooter, _victims.positions[body] + Vector3.UP * .35, shooter.is_local)


func _texas_fair_search_target() -> int:
	if _local.player.state != MayoPlayer.State.NORMAL:
		return -1
	return _victims.in_reach(_local.player.global_position, _fair_body_visible.bind(_local))


## 텍사스 축제에서 E로 주울 바닥 물건(`FloorItems`): 손이 닿고 보이는 것 중 가장 가까운 것, 없으면 -1.
## 토마티나는 `TomatinaPlaySupport`의 "floor_item"이 맡는다. `need_room`이면 2~5번 칸에 빈칸이
## 있을 때만 고른다: 칸이 꽉 찼으면 E는 구역 문 같은 다른 일에 간다. 빈칸이 있으면 구역 문보다
## 먼저다(문 옆에 떨어뜨린 물건도 다시 줍게, 2026-12-07).
func _fair_floor_item_target(need_room: bool) -> int:
	if not is_instance_valid(_floor_items) or _floor_items.items.is_empty() or _local == null \
			or _local.player.state != MayoPlayer.State.NORMAL:
		return -1
	if need_room and item_slots(_local.peer_id).find(0, 1) < 0:
		return -1
	for id: int in _floor_items.in_reach(_local.player.global_position):
		if _floor_item_visible(_local, id, true):
			return id
	return -1


func _fair_pickup_visible(shooter: Shooter, at: Vector3, facing: bool) -> bool:
	var gap := shooter.player.global_position - at
	if absf(gap.y) > 1.85 or gap.x * gap.x + gap.z * gap.z > TexasFair.PICKUP_REACH ** 2:
		return false
	if facing and (-_aim_basis(shooter).z).dot(player_eye_position(shooter).direction_to(at)) < .12:
		return false
	return _fair_unobstructed(shooter, at)


func _floor_item_visible(shooter: Shooter, id: int, facing: bool) -> bool:
	return _fair_pickup_visible(shooter, _floor_items.position_of(id) + Vector3.UP * .2, facing)


func _fair_tomato_target(shooter: Shooter) -> int:
	var best := -1
	var distance := INF
	for id: int in _healing_tomatoes:
		# A negative ID is held, a million and above is in flight.
		if id < 0 or id >= 1000000:
			continue
		var at: Vector3 = _healing_tomatoes[id].node.global_position
		var gap := shooter.player.global_position.distance_squared_to(at)
		if gap < distance and _fair_pickup_visible(shooter, at, shooter.is_local):
			best = id
			distance = gap
	return best


func _fair_input_available() -> bool:
	return _local != null and _input_enabled and _stage_input_enabled and _refuge_shop_room < 0 \
		and _fair_pending_sector < 0 and not _stage_clear_emitted and not is_cinematic_active() \
		and _local.player.state == MayoPlayer.State.NORMAL and _local_loot_hold.is_empty()


func _fair_unobstructed(shooter: Shooter, point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(player_eye_position(shooter), point,
		1 | StageBoundary.GUARD_MASK, [shooter.player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Camera direction is local. The host checks physical reach and walls, not
## a remote player's last reported aim, which can be several frames older.
func _fair_looking_at(at: Vector3, point: Vector3, facing: Vector3) -> bool:
	var offset := point - at
	offset.y = 0.0
	if offset.length_squared() >= .01 and facing.dot(offset.normalized()) < .58:
		return false
	# Allow a low box near the player's feet without requiring an exact
	# crosshair hit. Looking up at the sky should still clear the prompt.
	return (-_aim_basis(_local).z).dot(player_eye_position(_local).direction_to(point)) >= .22


func _fair_board_hit(at: Vector3) -> Vector3:
	if not _texas_fair.board_in_reach(at) or not is_instance_valid(_texas_fair._refuge_interior):
		return Vector3.INF
	var hall := _texas_fair._refuge_interior
	return hall.board_point(hall.to_local(player_eye_position(_local)),
		hall.global_basis.inverse() * -_aim_basis(_local).z)


func _fair_team_in_shelter() -> bool:
	for teammate: Shooter in _shooters.values():
		if teammate.player.state != MayoPlayer.State.DEAD \
				and not _texas_fair.contains_refuge_player(teammate.player.global_position):
			return false
	return true


func _fair_stew_in_reach(shooter: Shooter) -> bool:
	var at := shooter.player.global_position
	if _texas_fair.active_sector != 0 or not _texas_fair.contains_refuge_player(at):
		return false
	var hall := _texas_fair._refuge_interior
	var rim := TexasFair.FAIR_REFUGE.stew_point(hall.to_local(at))
	return rim.is_finite() and _fair_unobstructed(shooter, hall.to_global(rim))


## The tins and the cook share a counter. Looking down at the stack refills
## the bottle, looking across it keeps the conversation available.
func _fair_aims_at_tins() -> bool:
	var at := _local.player.global_position
	if not _texas_fair.objectives.in_reach(TexasFair.HUB_SUPPLY, at):
		return false
	var point := _texas_fair.points[TexasFair.HUB_SUPPLY]
	var stack := AABB(point - Vector3(1.1, .40, .7), Vector3(2.2, .72, 1.2))
	var eye := player_eye_position(_local)
	return stack.intersects_ray(eye, -_aim_basis(_local).z) != null and _fair_unobstructed(_local, point)


func _advance_board_pose(delta: float) -> void:
	# The close-wall pose raises the bottle across the posted briefing.
	# Lower only the local presentation, keeping the simulated nozzle intact.
	var reading := _first_person and is_instance_valid(_texas_fair) and is_instance_valid(_local.player) \
		and _local.player.state == MayoPlayer.State.NORMAL and not _local.firing \
		and _local.bottle_shake_pose < .01 and _fair_board_hit(_local.player.global_position).is_finite()
	_fair_board_lower = move_toward(_fair_board_lower, 1. if reading else 0., delta * 6.)


## The HUD, the E key and the numbered sauce-bar shortcuts use the same
## selection. Re-evaluate on press so a prompt from last frame cannot fire.
func texas_fair_context() -> Dictionary:
	if not is_instance_valid(_texas_fair) or not _fair_input_available():
		return {}
	var fair := _texas_fair
	var at := _local.player.global_position
	var facing := Vector3.FORWARD.rotated(Vector3.UP, _local.aim_yaw)
	var item := _fair_floor_item_target(true)
	var door := fair.sector_door_near(at)
	if item < 0 and door >= 0:
		var inward := FairSectors.inside(fair.active_sector, door)
		if (facing.dot(-inward) >= .58 and absf(_local.aim_pitch) < 1.15) \
				or _fair_door_votes.get(_local.peer_id, -1) == door:
			return {"kind": "fair_sector", "id": door}
	var hall := fair._refuge_interior
	if item < 0 and fair.active_sector == 0 and fair.contains_refuge_player(at):
		var hit := _fair_board_hit(at)
		if hit.is_finite() and _fair_unobstructed(_local, hall.to_global(hit)):
			if fair.pending_mission >= 0:
				return {"kind": "fair_report" if _fair_team_in_shelter() else "fair_wait", "id": fair.pending_mission}
			return {"kind": "fair_board", "id": hall.board_sector(hit)}
		# At the corner of the counter both are in reach. Prefer a direct
		# hit on the tins to the wider aiming tolerance for the pot.
		if _fair_aims_at_tins():
			if _local.sauce >= .999 and _local.sauce_kind == STATION_SAUCES[0]:
				return {}
			return {"kind": "texas_fair", "id": TexasFair.HUB_SUPPLY}
		if _fair_stew_in_reach(_local):
			var pot := hall.to_global(TexasFair.FAIR_REFUGE.STEW_AT)
			if (-_aim_basis(_local).z).dot(player_eye_position(_local).direction_to(pot)) >= .72:
				var full_health := _local.player.health >= _local.player.max_health
				return {"kind": "stew_full" if full_health else "fair_stew", "id": 0}
		var person := fair.refuge_survivor_near(at, facing)
		var shop_point := fair.shop_point(at)
		var shop := fair.refuge_shop_in_reach(at) and _fair_looking_at(at, shop_point, facing) \
			and _fair_unobstructed(_local, shop_point)
		if person >= 0:
			var point := hall.to_global(hall.talk_point(person))
			var delta := point - at
			delta.y = 0.0
			var toward_shop := Vector3(shop_point.x - at.x, 0, shop_point.z - at.z)
			if (not shop or facing.dot(delta.normalized()) > facing.dot(toward_shop.normalized())) \
					and _fair_looking_at(at, point, facing) and _fair_unobstructed(_local, point):
				if hall.is_talking_to(person):
					return {}
				return {"kind": "survivor", "id": person}
		if shop:
			return {"kind": "shop", "id": 1}
	var counter := local_fair_counter()
	if item >= 0:
		return {"kind": "floor_item", "id": item, "counter": counter}
	if not counter.is_empty() and _wants_station_refill(counter):
		return {"kind": "refill", "counter": counter}
	var target := fair.near_target(at)
	if target >= 0 and target != TexasFair.HUB_SUPPLY:
		var point := fair.objectives.action_point(target, at)
		# The pig and the hen are talked to from a few metres away, and a
		# chick is called from its side, so the view has to be on the
		# animal, not only turned its way.
		var look: Vector3 = fair.objectives.look_point(target)
		var aimed: bool = not look.is_finite() or (-_aim_basis(_local).z).dot(
			player_eye_position(_local).direction_to(look)) >= PigOrder.TALK_LOOK
		if aimed and _fair_looking_at(at, point, facing) and _fair_unobstructed(_local, point):
			return {"kind": "texas_fair", "id": target}
	var body := _texas_fair_search_target()
	if body >= 0 and not _local.firing:
		return {"kind": "loot", "id": body, "counter": counter}
	var full := _fair_floor_item_target(false)
	if full >= 0:
		return {"kind": "full", "id": full, "counter": counter}
	var tomato := _fair_tomato_target(_local)
	if tomato >= 0:
		var room := item_slots(_local.peer_id).find(0, 1) >= 0
		return {"kind": "pickup" if room else "tomato_full", "id": tomato, "counter": counter}
	if counter.get("choice", false):
		return {"kind": "choice", "counter": counter}
	return {}


func _use_fair_context(target: Dictionary) -> void:
	var kind: String = target.get("kind", "")
	var id: int = target.get("id", -1)
	if not kind.is_empty() and kind != "survivor":
		_texas_fair._refuge_interior.dismiss()
	match kind:
		"fair_board":
			_open_fair_board(id)
		"shop":
			_try_open_refuge_shop()
		"refill":
			_request_refill(STATION_SAUCE_HERE)
		"survivor":
			_texas_fair.talk_to_refuge_survivor(id)
		"loot":
			_start_local_loot_hold(id)
		"floor_item", "fair_sector", "texas_fair", "fair_stew", "fair_report", "pickup":
			if _is_authority():
				perform_context_action(_local.peer_id, kind, id)
			else:
				_net.request_context_action(kind, id)


func _open_fair_board(sector: int) -> void:
	# This is a local menu, not a context RPC or a pause for the whole team.
	if not _fair_input_available() or not _texas_fair.board_in_reach(_local.player.global_position):
		return
	if _fair_board == null:
		_fair_board = FairBoard.new()
		_hud_layer.add_child(_fair_board)
		_fair_board.close_requested.connect(_close_fair_board)
	set_menu_input_enabled(false)
	_fair_board.open(_texas_fair, sector)


func _close_fair_board() -> void:
	if _fair_board == null or not _fair_board.visible:
		return
	_fair_board.hide()
	_tomato_fire_block = Input.is_action_pressed("fire_mayo")
	set_menu_input_enabled(true)
	_update_stage_objective()


func texas_fair_hint(target: Dictionary) -> String:
	var kind: String = target.get("kind", "")
	var id: int = target.get("id", -1)
	var key := preload("res://scripts/game_options.gd").key_label("interact", "E")
	match kind:
		"pickup":
			return _texas_fair._interact_text("[E]  %s") % (L10n.t("토마토 줍기 · 회복 +%d") % int(healing_tomato_amount))
		"tomato_full":
			return L10n.t("인벤토리가 가득 찼어요")
		"floor_item":
			return L10n.t("[%s] %s 줍기") % [key, L10n.t(LuxuryItems.name_of(_floor_items.kind_of(id)))]
		"loot":
			return L10n.t("[%s] 시체 수색 · %d초간 누르기") % [key, TomatinaVictims.LOOT_TIME]
		"full":
			return L10n.t(preload("res://scripts/tomatina_play_support.gd").FULL_SLOTS) \
				% L10n.t(LuxuryItems.name_of(_floor_items.kind_of(id)))
	return _texas_fair.action_prompt(kind, id, _shooters.size() > 1, _fair_door_votes.get(_local.peer_id, -1) == id)


func _advance_local_loot_hold(delta: float) -> void:
	if _local_loot_hold.is_empty():
		return
	if not _input_enabled or not Input.is_action_pressed("interact") \
			or not _loot_hold_valid(_local, _local_loot_hold):
		_end_local_loot_hold("loot_cancel")
		return
	_local_loot_hold.left -= delta
	if _local_loot_hold.left <= 0.0:
		_end_local_loot_hold("loot_finish")


func searching_peer(body: int) -> int:
	if not _is_authority():
		return int(_remote_searchers.get(body, 0))
	for peer in _loot_attempts:
		if _loot_attempts[peer].body == body:
			return int(peer)
	return 0


func _advance_body_loot(delta: float) -> void:
	for peer in _loot_attempts.keys():
		var attempt: Dictionary = _loot_attempts[peer]
		if not _loot_hold_valid(_shooters.get(peer), attempt):
			_loot_attempts.erase(peer)
			continue
		attempt.left = maxf(0.0, float(attempt.left) - delta)
		# A late or lost release must not turn a tap into a completed search.
		if attempt.left == 0.0 and attempt.finished:
			_loot_attempts.erase(peer)
			var found := _victims.loot(int(attempt.body), int(peer))
			if found == 0:
				_send_body_search_result(int(peer), 0)
			elif found == TomatinaVictims.WOKE_UP:
				_send_body_search_result(int(peer), TomatinaVictims.WOKE_UP_RESULT)
			# Inés's wallet is on one of the second leg's bodies.
			if is_instance_valid(_lost_items):
				_lost_items.searched(int(attempt.body), int(peer))


## Authority: tells the searcher what the body had. 0 for nothing, an item code
## for an item that went into their slots, minus the code for one left beside
## the body because their slots were full.
func _send_body_search_result(peer: int, code: int) -> void:
	if _local != null and peer == _local.peer_id:
		receive_body_search_result(code)
	elif is_instance_valid(_net):
		_net.send_body_search_result(peer, code)


func receive_body_search_result(code: int) -> void:
	if not is_instance_valid(_health_hud):
		return
	if code == 0:
		if is_instance_valid(_texas_fair):
			_health_hud.notify_action("꽝 · 아무것도 없음", UI.MUTED)
		return
	if code == TomatinaVictims.WOKE_UP_RESULT:
		_health_hud.notify_action("살아 있는 사람이었어요! · 피난처로 도망쳤어요", UI.ACCENT)
		return
	if is_instance_valid(play_support):
		play_support.play_chime(play_support.Chime.RARE)
	var found := L10n.t(LuxuryItems.name_of(absi(code)))
	if code > 0:
		_health_hud.notify_action(L10n.t("%s 발견! · 빈 칸에 넣었어요") % found, UI.GOLD)
	else:
		_health_hud.notify_action(L10n.t("%s 발견! · 칸이 꽉 차 옆에 두었어요") % found, UI.GOLD)


## How many hose reels this map has, and where each one stands. Tomatina's ring
## the plaza; the office firing range has its own (`PracticeRange.HOSES`).
func hose_count() -> int:
	return PracticeRange.HOSES.size() if practice_range else TOMATINA_HOSES.size()


func hose_reel(slot: int) -> Vector3:
	if practice_range:
		return PracticeRange.HOSES[slot]
	return TomatinaMap.at_cell(TOMATINA_HOSES[slot])


## How far the line pays out. The office's hose is for cleaning the whole
## building, so its line never runs out.
func _hose_tether() -> float:
	return INF if practice_range else HOSE_TETHER


func _hose_slot(at: Vector3) -> int:
	if practice_range and not PracticeRange.HUB.has_point(Vector2(at.x, at.z)):
		return -1
	for index in hose_count():
		if hose_reel(index).distance_squared_to(at) <= 8.0:
			return index
	return -1


## Which hose stand this peer is holding, or -1.
func _hose_slot_of(peer: int) -> int:
	for slot in _hose_users:
		if int(_hose_users[slot]) == peer:
			return slot
	return -1


## Tomatina's mains open once the truck is in. The office's hose is always on.
func _hose_ready() -> bool:
	return practice_range or (_horde_spawned and _finale_elapsed >= WATER_READY_AT)


func _hose_wait_seconds() -> int:
	return ceili(maxf(0.0, WATER_READY_AT - _finale_elapsed))


## [E] at a hose stand. A toggle: the hose opens and stays open until the same
## key closes it. It also closes by itself when the hose line runs out, or the
## player goes down -- see `_advance_fire_hoses`. One player per stand. A hose
## opened while the square is still being held also turns waiting tomatoes to a
## flank (`_queue_hose_wave`); with `WATER_READY_AT` at the end of the defence
## that never happens. The sounds and the lurch are not here:
## they fire on every peer off the open/close edge in `_update_hose_visuals`,
## since this runs on the authority alone.
func _toggle_fire_hose(shooter: Shooter) -> void:
	if not _stage_input_enabled or map_kind != MapKind.TOMATINA:
		return
	var held := _hose_slot_of(shooter.peer_id)
	if held >= 0:
		_close_fire_hose(held, shooter)
		return
	var slot := _hose_slot(shooter.player.global_position)
	if not _hose_ready() or slot < 0 or _hose_users.has(slot):
		return
	_hose_users[slot] = shooter.peer_id
	shooter.hose_path_frame = -1
	shooter.hose_path = {}
	# The office's hose is for cleaning up: nothing comes running when it opens.
	if not practice_range:
		_queue_hose_wave()
	_update_stage_objective()


func _close_fire_hose(slot: int, shooter: Shooter) -> void:
	_hose_users.erase(slot)
	if shooter != null:
		if shooter.hose_flow_age > 0.0 and not shooter.hose_path.is_empty():
			var visual: Dictionary = _hose_visuals.get(slot, {})
			_begin_hose_release(shooter.peer_id, shooter.hose_path,
				visual.get("flow_tip", shooter.hose_path.origin) if visual.get("flow_peer") == shooter.peer_id
				else shooter.hose_path.origin)
		shooter.hose_flow_age = 0.0
		if is_instance_valid(shooter.player):
			shooter.player.external_drift = Vector3.ZERO
	_update_stage_objective()


func _hose_eye(shooter: Shooter) -> Vector3:
	return player_eye_position(shooter)


## Closed-form flight under gravity and linear air resistance.
func _hose_water_position(origin: Vector3, velocity: Vector3, age: float) -> Vector3:
	var settling := Vector3.DOWN * (HOSE_GRAVITY / HOSE_AIR_DRAG)
	var carry := (1.0 - exp(-HOSE_AIR_DRAG * age)) / HOSE_AIR_DRAG
	return origin + (velocity - settling) * carry + settling * age


func _hose_water_velocity(velocity: Vector3, age: float) -> Vector3:
	var settling := Vector3.DOWN * (HOSE_GRAVITY / HOSE_AIR_DRAG)
	return settling + (velocity - settling) * exp(-HOSE_AIR_DRAG * age)


func _hose_nozzle_aim(shooter: Shooter) -> Basis:
	var aim := _aim_basis(shooter)
	var age := shooter.hose_flow_age
	var lift := deg_to_rad(9.0) * (1.0 - exp(-age * 26.0)) * exp(-age * 6.0)
	return aim.rotated(aim.x, lift)


## Physics and rendering use the same nozzle pose and first surface hit.
func _hose_path(shooter: Shooter, max_flight_time := HOSE_MAX_FLIGHT_TIME) -> Dictionary:
	var aim := _hose_nozzle_aim(shooter)
	var eye := _hose_eye(shooter)
	var origin := eye + aim * (HOSE_HOLD + HOSE_TIP)
	var velocity := -aim.z * HOSE_EXIT_SPEED
	var frame := Engine.get_physics_frames()
	if shooter.hose_path_frame == frame and shooter.hose_path_limit == max_flight_time \
			and origin == shooter.hose_path.origin and velocity == shooter.hose_path.velocity:
		return shooter.hose_path

	# Fallen bodies and the office's paintable props are on the corpse layer.
	var query := PhysicsRayQueryParameters3D.create(eye, origin, HOSE_RAY_MASK)
	query.exclude = [shooter.player.get_rid()]
	var hit := _hose_ray(get_world_3d().direct_space_state, query)
	shooter.hose_path_frame = frame
	shooter.hose_path_limit = max_flight_time
	shooter.hose_path = _trace_hose_water(origin, velocity, max_flight_time, query, hit)
	return shooter.hose_path


## In Tomatina the jet passes through regular enemies and stops at the Press
## King's animated surfaces, walls, and corpses. In the office bodies stop it,
## and like the sauce it goes on through a box that only keeps bodies out
## (`sauce_pass_through`: a placed decor piece's `OfficeDecor` solid) to the
## paint on the parts inside it.
func _hose_ray(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	if practice_range:
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not is_instance_valid(hit.collider) \
				or not (hit.collider as Object).has_meta(&"sauce_pass_through"):
			return hit
		var original := query.exclude
		var skipped := original.duplicate()
		while not hit.is_empty() and is_instance_valid(hit.collider) \
				and (hit.collider as Object).has_meta(&"sauce_pass_through"):
			skipped.append(hit.rid)
			query.exclude = skipped
			hit = space.intersect_ray(query)
		query.exclude = original
		return hit
	var hit := _static_body_on_ray(space, query, true)
	if not hit.is_empty() and hit.collider.has_meta(&"press_king_sauce_surface"):
		hit.collider = hit.collider.get_parent()
	return hit


func _trace_hose_water(origin: Vector3, velocity: Vector3, limit: float,
		query: PhysicsRayQueryParameters3D, hit: Dictionary) -> Dictionary:
	var points := PackedVector3Array([origin])
	var space := get_world_3d().direct_space_state
	var duration := 0.0
	while hit.is_empty() and duration < limit:
		var next_time := minf(duration + HOSE_TRACE_STEP, limit)
		query.from = points[-1]
		query.to = _hose_water_position(origin, velocity, next_time)
		hit = _hose_ray(space, query)
		if not hit.is_empty():
			var fraction := query.from.distance_to(hit.position) / maxf(query.from.distance_to(query.to), 0.001)
			duration = lerpf(duration, next_time, clampf(fraction, 0.0, 1.0))
			points.append(hit.position)
			break
		points.append(query.to)
		duration = next_time
	return {"origin": origin, "velocity": velocity, "points": points, "hit": hit, "duration": duration}


func _begin_hose_release(peer: int, active_path: Dictionary, shown_tip: Vector3) -> void:
	var emitted: float = active_path.duration
	if emitted <= 0.01:
		return
	var path := active_path
	if active_path.hit.is_empty() and emitted < HOSE_MAX_FLIGHT_TIME:
		# A short shot was only traced as far as its front had travelled.
		# Continue this same parabola once to find where it will land.
		var query := PhysicsRayQueryParameters3D.new()
		query.collision_mask = HOSE_RAY_MASK
		# Not whoever let it go: in the office the water stops at bodies.
		var holder: Shooter = _shooters.get(peer)
		if holder != null and is_instance_valid(holder.player):
			query.exclude = [holder.player.get_rid()]
		path = _trace_hose_water(active_path.origin, active_path.velocity, HOSE_MAX_FLIGHT_TIME, query, {})
	if path.duration <= 0.01:
		return
	if _released_hose_streams.size() >= MAX_RELEASED_HOSE_STREAMS:
		_recycle_released_hose_visual(_released_hose_streams.pop_front())
	var released := ReleasedHoseStream.new()
	released.peer_id = peer
	released.path = path
	released.emitted_age = emitted
	released.tip_offset = shown_tip - active_path.origin
	_released_hose_streams.append(released)


func _released_hose_path(released: ReleasedHoseStream) -> Dictionary:
	var trajectory := released.path
	# Water let go of keeps the place it was going to land, and in the office
	# that can be somebody who has since left the room.
	if not trajectory.hit.is_empty() and not is_instance_valid(trajectory.hit.get("collider")):
		trajectory.hit = {}
	var first := released.elapsed if released.elapsed < trajectory.duration else released.previous_elapsed
	var last := minf(released.elapsed + released.emitted_age, trajectory.duration)
	var tail := _hose_water_position(trajectory.origin, trajectory.velocity, first)
	var points := PackedVector3Array([tail])
	var traced: PackedVector3Array = trajectory.points
	var reaches_surface: bool = last == trajectory.duration
	for index in range(floori(first / HOSE_TRACE_STEP) + 1,
			mini(traced.size() - 1, ceili(last / HOSE_TRACE_STEP))):
		points.append(traced[index])
	points.append(traced[-1] if reaches_surface else _hose_water_position(trajectory.origin, trajectory.velocity, last))
	return {"origin": tail, "velocity": trajectory.velocity, "points": points,
		"hit": trajectory.hit if reaches_surface else {}, "duration": last - first}


func _advance_released_hoses(delta: float, authority: bool) -> void:
	for index in range(_released_hose_streams.size() - 1, -1, -1):
		var released := _released_hose_streams[index]
		released.previous_elapsed = released.elapsed
		released.elapsed += delta
		if released.previous_elapsed < released.path.duration:
			var path := _released_hose_path(released)
			if authority:
				var shooter: Shooter = _shooters.get(released.peer_id)
				var forward := Vector3(path.velocity.x, 0.0, path.velocity.z).normalized()
				var impact_age := clampf(released.elapsed + released.emitted_age - float(released.path.duration),
					0.0, released.emitted_age)
				_apply_hose_water(shooter, path, forward, delta, impact_age)
			else:
				_wash_hose_debris(path)
		if released.elapsed >= float(released.path.duration) + HOSE_RELEASE_SPLASH_TIME:
			_recycle_released_hose_visual(released)
			_released_hose_streams.remove_at(index)


func _wash_hose_floor(points: PackedVector3Array, side: Vector3, washed: Dictionary[Vector2i, bool]) -> void:
	for index in range(1, points.size()):
		var from := points[index - 1]
		var to := points[index]
		var count := maxi(1, ceili(from.distance_to(to) / HOSE_STEP))
		for step in range(1, count + 1):
			var at := from.lerp(to, float(step) / float(count))
			var height := at.y - TomatinaMap.ground_height(at)
			if height < -0.1 or height > HOSE_FLOOR_WASH_HEIGHT:
				continue
			for offset in HOSE_FLOOR_WASH_OFFSETS:
				var cell := _floor.wash_cell_at(at + side * float(offset))
				if not washed.has(cell):
					washed[cell] = true
					_wash_floor_cell(cell, 0)


func _wash_floor_impact(shooter: Shooter, at: Vector3, delta: float) -> void:
	var cell := _floor.wash_cell_at(at)
	# A moving stream sweeps a narrow stripe. Splash water spreads around a
	# point only while the stream keeps landing in that spot.
	var anchor_cell := cell
	if practice_range:
		# Preserve the office hose's impact tolerance on the finer paint grid.
		var local := _floor._to_grid(at) + _floor.floor_size * 0.5
		anchor_cell = Vector2i((local / OFFICE_HOSE_IMPACT_CELL_SIZE).floor())
	if shooter.hose_impact_age == 0.0 or shooter.hose_flow_age <= delta \
			or (anchor_cell - shooter.hose_impact_anchor).length_squared() > 4:
		shooter.hose_impact_anchor = anchor_cell
		shooter.hose_impact_age = 0.0
	var size := mini(int(shooter.hose_impact_age / HOSE_IMPACT_WASH_STEP), HOSE_FLOOR_WASH_RADII.size() - 1)
	_wash_floor_cell(cell, size)
	shooter.hose_impact_age = minf(shooter.hose_impact_age + delta, HOSE_IMPACT_WASH_STEP * HOSE_FLOOR_WASH_RADII.size())


func _wash_floor_cell(cell: Vector2i, size: int) -> void:
	if _floor.grid.painted_count == 0:
		return
	# A rinse can only remove paint. The same or smaller brush has nothing
	# further to erase here until the floor receives another deposit.
	var revision := _floor.grid.paint_revision
	if revision != _hose_floor_paint_revision or _hose_washed_floor_cells.size() >= HOSE_WASH_CACHE_LIMIT:
		_hose_washed_floor_cells.clear()
		_hose_floor_paint_revision = revision
	if int(_hose_washed_floor_cells.get(cell, -1)) >= size:
		return
	_hose_washed_floor_cells[cell] = size
	if _floor.wash_cell(cell, HOSE_FLOOR_WASH_RADII[size]):
		_pending_splats.append_array(PackedInt32Array([SPLAT_FLOOR_CLEAR, size, cell.x, cell.y]))


func _hose_hits_floor(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	if hit.collider == _floor:
		return true
	if hit.collider is TomatinaVictimCorpse or hit.collider is MayoEnemy:
		return false
	# The office's low, flat things -- the rug, a drain, a tray -- carry their own
	# sauce. Water landing on one has to wash that surface, not the floor under it:
	# counted as floor, the rug's marks could never be cleaned off.
	if practice_range and hit.collider is ContaminableObject:
		return false
	return (hit.normal as Vector3).y > 0.6 and hit.position.y <= TomatinaMap.ground_height(hit.position) + 0.22


func _jet_bounds(points: PackedVector3Array) -> AABB:
	var bounds := AABB(points[0], Vector3.ZERO)
	for at in points:
		bounds = bounds.expand(at)
	return bounds


func _wash_hose_debris(path: Dictionary, bounds := AABB()) -> void:
	var points: PackedVector3Array = path.points
	if _debris.is_empty() or points.size() < 2:
		return
	if bounds == AABB():
		bounds = _jet_bounds(points)
	var floor_hit := _hose_hits_floor(path.hit)
	var impact: Vector3 = path.hit.position if floor_hit else Vector3.INF
	bounds = bounds.grow(HOSE_DEBRIS_SPLASH_RADIUS if floor_hit else HOSE_JET_RADIUS)
	var segments: Array[AABB] = []
	for index in range(1, points.size()):
		segments.append(AABB(points[index - 1], Vector3.ZERO).expand(points[index]).grow(HOSE_JET_RADIUS))
	for debris in _debris:
		debris.wash_in_jet(points, bounds, segments, HOSE_JET_RADIUS, impact, HOSE_DEBRIS_SPLASH_RADIUS,
			_tomatina_static_hit)


## Authority, once a tick. Every open hose shoves whoever holds it, washes the
## floor under its jet and deals continuous damage to enemies in its core.
##
## **The hose line, not the stand, is the leash.** Opening needs the player at
## the stand; staying open needs the player within `HOSE_TETHER` of the reel.
## The thrust walks a player off the end of it if they do nothing, which is
## the point of the thrust: a fire main is held, not stood next to.
##
## Water washes the floor where the falling stream reaches it, coats a wider
## patch at impact, and strips the walls or teammates it reaches.
## The clear is a splat packet to every peer, so clean cells are never sent.
##
## The core damages enemies and stops bowling balls. The surrounding mist
## pushes enemies away, and only the core washes the Press King's armor.
func _advance_fire_hoses(delta: float) -> void:
	if map_kind != MapKind.TOMATINA:
		return
	for pushed: Shooter in _shooters.values():
		if _hose_slot_of(pushed.peer_id) < 0 and is_instance_valid(pushed.player):
			pushed.player.external_drift = Vector3.ZERO
			pushed.hose_flow_age = 0.0
	if _hose_users.is_empty():
		return
	for slot in _hose_users.keys():
		var shooter: Shooter = _shooters.get(int(_hose_users[slot]))
		var reel := hose_reel(slot)
		if shooter == null or shooter.player.is_incapacitated() or not _stage_input_enabled \
				or reel.distance_to(shooter.player.global_position) > _hose_tether():
			_close_fire_hose(slot, shooter)
			continue
		shooter.hose_flow_age = minf(shooter.hose_flow_age + delta, HOSE_MAX_FLIGHT_TIME)
		var path := _hose_path(shooter, shooter.hose_flow_age)
		var flat: Vector3 = path.velocity / HOSE_EXIT_SPEED
		flat.y = 0.0
		var forward := flat.normalized()
		var age := shooter.hose_flow_age
		var pressure := 1.0 - exp(-age * 32.0)
		var surge := HOSE_OPENING_SURGE * exp(-age * 4.5)
		var push := (HOSE_STEADY_RECOIL + surge) * pressure
		var move := shooter.player.movement_input()
		var step := shooter.player.global_basis * Vector3(move.x, 0.0, move.y)
		if shooter.player.is_on_floor():
			push *= 1.0 - 0.24 * maxf(0.0, step.dot(forward))
		shooter.player.external_drift = -flat * push
		_apply_hose_water(shooter, path, forward, delta)


func _apply_hose_water(shooter: Shooter, path: Dictionary, forward: Vector3, delta: float,
		released_impact_age := -1.0) -> void:
	var points: PackedVector3Array = path.points
	var hit: Dictionary = path.hit
	if not hit.is_empty() and not is_instance_valid(hit.get("collider")):
		hit = {}
	var washed_ground := _hose_hits_floor(hit)
	if washed_ground:
		if released_impact_age < 0.0:
			_wash_floor_impact(shooter, hit.position, delta)
		else:
			var size := mini(int(released_impact_age / HOSE_IMPACT_WASH_STEP), HOSE_FLOOR_WASH_RADII.size() - 1)
			_wash_floor_cell(_floor.wash_cell_at(hit.position), size)
	elif not hit.is_empty() and hit.collider is PressKing:
		(hit.collider as PressKing).wash_armor(delta, hit.position)
	elif not hit.is_empty():
		_wash_hose_surface(hit)
	if practice_range and not hit.is_empty():
		_wash_office_surfaces_near(hit.position, hit.normal, hit.collider as Node)
	if not washed_ground and released_impact_age < 0.0:
		shooter.hose_impact_age = 0.0
	if _floor.grid.painted_count > 0:
		var washed: Dictionary[Vector2i, bool] = {}
		_wash_hose_floor(points, forward.cross(Vector3.UP), washed)
	if points.size() < 2:
		return
	_wash_players_in_jet(shooter, points)
	if not _cheese_threads.is_empty():
		_cut_cheese_in_jet(points)
	var from := points[0]
	# Drag and gravity preserve the horizontal direction. Bound the swept
	# arc first, then reject bodies outside the diagonal strip as well.
	var bounds := _jet_bounds(points)
	var side := (points[-1] - from).cross(Vector3.UP).normalized()
	var candidates := _enemies
	if _blast_grid_built or _hose_users.size() + _released_hose_streams.size() > 1:
		var search := bounds.grow(HOSE_SPRAY_RADIUS + _largest_enemy_radius + 0.01)
		candidates = _blast_candidates_in_box(search.position, search.end)
	for enemy in candidates:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy is PressKing \
				or enemy.get_meta(&"tomatina_suspended", false):
			continue
		var at := enemy.global_position
		var reach := HOSE_SPRAY_RADIUS + enemy.radius + 0.01
		if at.x < bounds.position.x - reach or at.x > bounds.end.x + reach \
				or at.z < bounds.position.z - reach or at.z > bounds.end.z + reach \
				or absf((at - from).dot(side)) > reach:
			continue
		var vertical := maxf(enemy.height * 0.5, enemy.radius) + HOSE_SPRAY_RADIUS + 0.01
		if at.y < bounds.position.y - vertical or at.y > bounds.end.y + vertical:
			continue
		var contact := _hose_contact(points, at, enemy.radius, enemy.height)
		if contact == HoseContact.NONE:
			continue
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL:
			if contact == HoseContact.CORE:
				enemy.stop_ball_in_water()
			continue
		if contact == HoseContact.MIST:
			if not enemy.undying:
				enemy.take_shove(from, 0.65)
			continue
		if enemy.undying:
			# 연습장의 허수아비: 물은 때리지 않고 묻은 소스를 씻어 낸다.
			_wash_enemy_in_jet(enemy, points)
			continue
		if shooter != null:
			_credit_hit(enemy, shooter)
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_BRUTE and enemy.intercept_charge(from):
			_hose_save(at, HOSE_PARRY_CUE)
		var damage_rate := HOSE_BRUTE_DAMAGE_PER_SECOND if enemy.kind == MayoEnemy.EnemyKind.TOMATO_BRUTE \
			else HOSE_DAMAGE_PER_SECOND
		var damage := damage_rate * delta
		if is_equal_approx(damage, enemy.health):
			damage = enemy.health
		if not enemy.take_sauce_hit(from, damage):
			continue
		_broadcast_enemy_shake(enemy, kill_shake_degrees, kill_shake_seconds, 2)
		_finish_tomato_kill(enemy, shooter)
	_wash_hose_debris(path, bounds)


func _cut_cheese_in_jet(points: PackedVector3Array) -> void:
	if _cheese_threads.is_empty():
		return
	for index: int in _cheese_threads.keys():
		var thread: CheeseThread = _cheese_threads[index]
		if not thread.armed():
			continue
		var bounds := thread.bounds.grow(HOSE_JET_RADIUS + CheeseThread.CUT_RADIUS + 0.001)
		for i in range(1, points.size()):
			if not bounds.intersects(AABB(points[i-1], Vector3.ZERO).expand(points[i])):
				continue
			var nearest := Geometry3D.get_closest_points_between_segments(points[i-1], points[i], thread.from, thread.to)
			if nearest[0].distance_squared_to(nearest[1]) > (HOSE_JET_RADIUS + CheeseThread.CUT_RADIUS) ** 2:
				continue
			if not _tomatina_static_hit(nearest[0].move_toward(points[i-1], 0.02), nearest[1]).is_empty():
				continue
			_remove_cheese_thread(index)
			_hose_save(nearest[1], HOSE_CUT_CUE)
			break


func _hose_save(at: Vector3, cue: int) -> void:
	show_combat_warning(at, Vector3.ZERO, 0.35, cue)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(at, Vector3.ZERO, 0.35, cue)


## Measure against the curved path and the body's upright capsule.
func _hose_contact(points: PackedVector3Array, centre: Vector3,
		radius: float, height: float, max_gap := HOSE_SPRAY_RADIUS, surface_hit: Variant = null) -> int:
	if points.size() < 2 or (centre - points[0]).dot(points[1] - points[0]) < 0.0:
		return HoseContact.NONE
	var half_body := maxf(height * 0.5 - radius, 0.0)
	var top := centre + Vector3.UP * half_body
	var bottom := centre - Vector3.UP * half_body
	var core_sq := (radius + HOSE_JET_RADIUS) ** 2
	var spray_sq := (radius + max_gap) ** 2
	var contact := HoseContact.NONE
	var bounds := Vector3.ONE * (radius + max_gap)
	var low := bottom - bounds
	var high := top + bounds
	for index in range(1, points.size()):
		var from := points[index - 1]
		var to := points[index]
		if maxf(from.x, to.x) < low.x or minf(from.x, to.x) > high.x \
				or maxf(from.z, to.z) < low.z or minf(from.z, to.z) > high.z \
				or maxf(from.y, to.y) < low.y or minf(from.y, to.y) > high.y:
			continue
		var nearest := Geometry3D.get_closest_points_between_segments(from, to, bottom, top)
		var gap := nearest[0].distance_squared_to(nearest[1])
		if gap > spray_sq or (contact == HoseContact.MIST and gap > core_sq):
			continue
		# Cast from inside the water segment so a wall still shields the body at the end.
		var inside := nearest[0].move_toward(from, 0.02)
		if not _tomatina_static_hit(inside, nearest[1]).is_empty():
			continue
		if gap <= core_sq:
			if surface_hit != null:
				var direction := (to - from).normalized()
				# Find the near side of the capsule, where the water first meets
				# it. Using the axis's closest point alone misses the face on
				# a head-height shot.
				var across := (nearest[0] - nearest[1]).slide(direction)
				var entry := sqrt(maxf(0.0, radius * radius - across.length_squared()))
				var normal := (across - direction * entry).normalized()
				surface_hit.append(nearest[1] + normal * radius)
				surface_hit.append(normal)
				surface_hit.append(direction)
			return HoseContact.CORE
		contact = HoseContact.MIST
	return contact


## Flat faces and the stalls' unrolled roofs share the round wash footprint.
## The office is built out of small things standing on, in and against each
## other -- a rug is five thin layers, a shelf is boards and what is on them --
## and water landing on one of them splashes the rest. Everything with sauce on
## it within the splash is washed where it is nearest the impact, so a rug comes
## clean under the hose instead of one layer at a time.
##
## **A small thing is washed all round.** A lamp hanging from the ceiling, a
## mug, a pot: sauce comes down onto the top of it and the far side of it, where
## water thrown from the floor never lands, and washing only the face the water
## hit left marks nobody could get off. Anything no bigger than
## `OFFICE_WASH_ALL_ROUND` across that the splash reaches is washed clean, every
## face of it, the one that was struck included. A wall or a counter is still
## washed only on the side the water came at, and only where it landed.
func _wash_office_surfaces_near(at: Vector3, normal: Vector3, struck: Node) -> void:
	for index in _walls.size():
		var wall := _walls[index]
		if not is_instance_valid(wall) or wall.painted_cell_count() == 0:
			continue
		var local := wall.to_local(at)
		var half := wall.size * 0.5
		var nearest := local.clamp(-half, half)
		if nearest.distance_to(local) > HOSE_WALL_WASH_RADIUS:
			continue
		var small := maxf(wall.size.x, maxf(wall.size.y, wall.size.z)) <= OFFICE_WASH_ALL_ROUND
		if not small or wall is TomatinaVictimCorpse:
			if wall == struck:
				continue
			# Washed on whichever of its faces looks back at the water.
			var washed := wall.wash_at(wall.to_global(nearest), normal, HOSE_WALL_WASH_RADIUS)
			if washed.x >= 0:
				_pending_splats.append_array(PackedInt32Array([SPLAT_WALL_CLEAR,
					index * FACES_PER_WALL + washed.x, washed.y, washed.z]))
			continue
		for face in wall.face_count():
			if wall.painted_face_cell_count(face) == 0:
				continue
			var out: Vector3 = ContaminableObject.FACE_BASIS[face][0]
			var across: Vector3 = ContaminableObject.FACE_BASIS[face][1]
			var along: Vector3 = ContaminableObject.FACE_BASIS[face][2]
			var reach := Vector2(half.dot(across.abs()), half.dot(along.abs()))
			# The whole face, not the disc nearest the impact: one wash disc from
			# the middle covers a face up to 1.2 m across, and four, one a
			# quarter, cover the largest thing that counts as small.
			var spots: Array[Vector2] = [Vector2.ZERO]
			if maxf(reach.x, reach.y) > 0.6:
				spots = [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]
			for spot in spots:
				var on_face := out * half.dot(out.abs()) + across * reach.x * spot.x + along * reach.y * spot.y
				var cleaned := wall.wash_at(wall.to_global(on_face), wall.global_basis * out, HOSE_WALL_WASH_RADIUS)
				if cleaned.x >= 0:
					_pending_splats.append_array(PackedInt32Array([SPLAT_WALL_CLEAR,
						index * FACES_PER_WALL + cleaned.x, cleaned.y, cleaned.z]))


func _wash_hose_surface(hit: Dictionary) -> void:
	var enemy := hit.collider as MayoEnemy
	if enemy != null:
		if enemy.is_alive() or enemy.contamination == null or enemy.contamination.painted_cell_count() == 0:
			return
		var enemy_index := _enemy_index(enemy)
		if enemy_index >= 0:
			var cell := enemy.contamination.wash_at(hit.position, hit.normal, HOSE_BODY_WASH_RADIUS)
			if cell.x >= 0:
				_pending_splats.append_array(PackedInt32Array([SPLAT_ENEMY_CLEAR, enemy_index, cell.x, cell.y]))
		return
	var wall := hit.collider as ContaminableObject
	if wall != null:
		if wall.painted_cell_count() == 0:
			return
		var index := _wall_index(wall)
		if index >= 0:
			var washed := wall.wash_at(hit.position, hit.normal, HOSE_WALL_WASH_RADIUS)
			if washed.x >= 0:
				_pending_splats.append_array(PackedInt32Array([SPLAT_WALL_CLEAR,
					index * FACES_PER_WALL + washed.x, washed.y, washed.z]))
		return
	var roof := hit.collider as StallRoof
	if roof == null:
		return
	var index := _roofs.find(roof)
	if index < 0:
		return
	var cell := roof.contamination.wash_at(hit.position, HOSE_WALL_WASH_RADIUS)
	if cell.x >= 0:
		_pending_splats.append_array(PackedInt32Array([SPLAT_ROOF_CLEAR, index, cell.x, cell.y]))


## Only the spot hit by the core is washed. Its cell can be replayed without
## reconstructing the other player's pose on the receiving machine.
func _wash_players_in_jet(user: Shooter, points: PackedVector3Array) -> void:
	var surface_hit: Array[Vector3] = []
	for other: Shooter in _shooters.values():
		if other == user or not is_instance_valid(other.player):
			continue
		var player := other.player
		var body_dirty := player.contamination != null and player.contamination.painted_cell_count() > 0
		var visor_dirty := player.visor != null and player.visor.painted_cell_count() > 0
		if not body_dirty and not visor_dirty:
			continue
		surface_hit.clear()
		var capsule := other.player_collision.shape as CapsuleShape3D
		if _hose_contact(points, other.player_collision.global_position, capsule.radius,
				capsule.height, HOSE_JET_RADIUS, surface_hit) != HoseContact.CORE:
			continue
		if practice_range:
			# 사무실의 물 호스는 청소 도구다: 물줄기에 맞은 사람은 몸도 안경도 한 번에 깨끗해진다.
			if body_dirty:
				player.contamination.clear()
			if visor_dirty:
				player.visor.clear()
			continue
		if body_dirty:
			var cell := player.contamination.wash_at(surface_hit[0], surface_hit[1], HOSE_BODY_WASH_RADIUS)
			if cell.x >= 0:
				_pending_splats.append_array(PackedInt32Array([SPLAT_BODY_HOSE, player.peer_id, cell.x, cell.y]))
		if visor_dirty:
			var cell: Vector2i
			if is_instance_valid(other.face_anchor) and other.face_width > 0.0:
				cell = player.visor.wash_face_mask(
					_face_mask_position(other, surface_hit[0], surface_hit[2]), HOSE_VISOR_WASH_RADIUS)
			else:
				cell = player.visor.wash_from_hit(player.visor.to_local(surface_hit[0]), HOSE_VISOR_WASH_RADIUS)
			if cell.x >= 0:
				_pending_splats.append_array(PackedInt32Array([SPLAT_VISOR_HOSE, player.peer_id, cell.x, cell.y]))


## 물줄기 속에 선 허수아비에게서 소스를 씻어 낸다(연습장).
func _wash_enemy_in_jet(enemy: MayoEnemy, points: PackedVector3Array) -> void:
	if enemy.contamination == null or enemy.contamination.painted_cell_count() == 0:
		return
	if _hose_contact(points, enemy.global_position, enemy.radius, enemy.height,
			HOSE_JET_RADIUS) != HoseContact.CORE:
		return
	enemy.contamination.clear()


## 틀어 놓은 샤워기 아래에 선 사람은 몸과 안경의 소스가 모두 씻긴다(사무실). 스테이지의 피난처
## 샤워와 같은 일이고, 화면마다 같은 자리를 보고 스스로 씻긴다.
func wash_under_shower(at: Vector3, reach: float) -> void:
	for shooter: Shooter in _shooters.values():
		if not is_instance_valid(shooter.player):
			continue
		var player := shooter.player
		var offset := player.global_position - at
		if absf(offset.y) > 2.5 or Vector2(offset.x, offset.z).length_squared() > reach * reach:
			continue
		if player.contamination != null and player.contamination.painted_cell_count() > 0:
			player.contamination.clear()
		if player.visor != null and player.visor.painted_cell_count() > 0:
			player.visor.clear()


## The first hose opening calls one announced counterattack before the boss.
func _queue_hose_wave() -> void:
	if _hose_wave_called or _finale_elapsed >= FINALE_DURATION or not _is_authority() or is_instance_valid(_press_king) \
			or _press_king_rise_at != Vector3.INF:
		return
	# Redirect already budgeted grunts. Taking a hose never adds a cleanup wave.
	var available := maxi(0, _horde_pending - _finale_specials_pending.size())
	_hose_wave_pending = mini(available, HOSE_WAVE_SOLO_COUNT if party_size() == 1 else minion_spawn_count(HOSE_WAVE_COUNT))
	_horde_pending -= _hose_wave_pending
	if _hose_wave_pending == 0:
		_flank_requested = _finale_wave + 1 < FINALE_WAVES.size()
		return
	_flank_requested = false
	_hose_wave_called = true
	_flank_reserve = floori(_hose_wave_pending * 0.45) if _hose_wave_pending >= 5 and _finale_elapsed < 22.0 else 0
	_flank_delay = 0.0
	_flank = (_finale_wave + 1) % TomatinaMap.HORDE_EDGES.size()
	_hose_wave_wait = 1.2
	_announce_plaza_side(_flank, true)


func _announce_plaza_side(side: int, hose: bool) -> void:
	var entry := TomatinaMap.at_cell(TomatinaMap.HORDE_EDGES[side][0])
	var cue := HOSE_COUNTERATTACK_CUE if hose else 1
	var seconds := 1.2 if hose else 0.6
	show_combat_warning(entry, Vector3.ZERO, seconds, cue)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(entry, Vector3.ZERO, seconds, cue)


## The hose counterattack prefers the next flank and tries the others when
## it is blocked, using the finale's active cap and clearances.
func _advance_hose_wave(delta: float) -> void:
	if map_kind != MapKind.TOMATINA:
		return
	if is_instance_valid(_tomatina_sectors) and _tomatina_sectors.active_sector != TomatinaMap.safe_rooms().size():
		return
	if _hose_wave_pending <= 0:
		return
	# Leave time for a pickup instead of pinning the last standing teammate
	# between two streams. The reserved flank returns to the normal budget.
	for shooter: Shooter in _shooters.values():
		if is_tomatina_rescuable(shooter.player):
			_flank_reserve = 0
			_flank_delay = 0.0
			_horde_pending += _hose_wave_pending
			_hose_wave_pending = 0
			_horde_spawn_wait = maxf(_horde_spawn_wait, TOMATINA_RESCUE_TIME + 0.5)
			_flank_left = 0.0
			return
	if _flank_delay > 0.0:
		_flank_delay = maxf(0.0, _flank_delay - delta)
		if _flank_delay <= 0.0:
			_flank = (_flank + 1) % TomatinaMap.HORDE_EDGES.size()
			_flank_reserve = 0
			_announce_plaza_side(_flank, true)
			_hose_wave_wait = 1.2
		return
	_hose_wave_wait -= delta
	if _hose_wave_wait > 0.0 or not _can_spawn_plaza_reinforcement():
		return
	_hose_wave_wait = HOSE_REINFORCEMENT_INTERVAL
	var arrived := _spawn_plaza_grunts(1, _flank, true, true)
	_hose_wave_pending -= arrived
	if arrived > 0 and _flank_reserve > 0 and _hose_wave_pending == _flank_reserve:
		_flank_delay = 2.0 if party_size() == 1 else 1.3


func _queue_press_king_wave() -> void:
	if not _is_authority() or not _horde_spawned or not is_instance_valid(_press_king):
		return
	if not _press_king.is_alive():
		return
	_press_king_wave_pending = minion_spawn_count(PRESS_KING_ROAR_WAVE_COUNT)
	_press_king_wave_left = PRESS_KING_ROAR_WAVE_WINDOW
	_press_king_wave_wait = 0.35


func _advance_press_king_wave(delta: float) -> void:
	if is_instance_valid(_tomatina_sectors) and _tomatina_sectors.active_sector != TomatinaMap.safe_rooms().size():
		return
	if _press_king_wave_pending <= 0:
		return
	_press_king_wave_left -= delta
	if _press_king_wave_left <= 0.0 or not is_instance_valid(_press_king) or not _press_king.is_alive():
		_press_king_wave_pending = 0
		return
	_press_king_wave_wait -= delta
	if _press_king_wave_wait > 0.0 or not _can_spawn_plaza_reinforcement():
		return
	_press_king_wave_wait = FINALE_SPAWN_INTERVAL
	var spawned := _spawn_plaza_grunts(1, _press_king_wave_side)
	_press_king_wave_pending -= spawned
	if spawned > 0:
		_press_king_wave_side = (_press_king_wave_side + 1) % TomatinaMap.HORDE_EDGES.size()


func _hose_material(color: Color, metallic := 0.0, roughness := 0.6) -> Material:
	if metallic > 0.0:
		return PropMetal.solid(color, 0.58 if metallic < 0.5 else 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _hose_part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3,
		rotation_degrees := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation_degrees = rotation_degrees
	parent.add_child(part)
	return part


## A brass nozzle with a black grip and a short red coupling, built pointing
## down -Z with its mouth at `Tip` and the hose coming in at `Rear`. The same
## model sits on the stand while nobody holds the hose and hangs under a
## player's aim pivot while somebody does.
func _build_hose_nozzle(nozzle_name: String) -> Node3D:
	var nozzle := Node3D.new()
	nozzle.name = nozzle_name
	var brass := _hose_material(Color(0.82, 0.62, 0.24), 0.8, 0.35)
	var dark_brass := _hose_material(Color(0.5, 0.38, 0.16), 0.8, 0.4)
	var rubber := _hose_material(Color(0.09, 0.09, 0.1), 0.0, 0.9)
	var red := _hose_material(Color(0.78, 0.14, 0.1), 0.0, 0.7)
	var coupling := CylinderMesh.new()
	coupling.top_radius = 0.085
	coupling.bottom_radius = 0.085
	coupling.height = 0.14
	_hose_part(nozzle, coupling, red, Vector3(0.0, 0.0, 0.16), Vector3(-90.0, 0.0, 0.0))
	var grip := CylinderMesh.new()
	grip.top_radius = 0.07
	grip.bottom_radius = 0.075
	grip.height = 0.3
	_hose_part(nozzle, grip, rubber, Vector3(0.0, 0.0, -0.06), Vector3(-90.0, 0.0, 0.0))
	var lever := BoxMesh.new()
	lever.size = Vector3(0.035, 0.14, 0.05)
	_hose_part(nozzle, lever, red, Vector3(0.0, 0.12, -0.1), Vector3(-25.0, 0.0, 0.0))
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.052
	barrel.bottom_radius = 0.07
	barrel.height = 0.3
	_hose_part(nozzle, barrel, brass, Vector3(0.0, 0.0, -0.36), Vector3(-90.0, 0.0, 0.0))
	var mouth := CylinderMesh.new()
	mouth.top_radius = 0.085
	mouth.bottom_radius = 0.085
	mouth.height = 0.07
	_hose_part(nozzle, mouth, dark_brass, Vector3(0.0, 0.0, -0.53), Vector3(-90.0, 0.0, 0.0))
	var tip := Marker3D.new()
	tip.name = "Tip"
	tip.position = HOSE_TIP
	nozzle.add_child(tip)
	var rear := Marker3D.new()
	rear.name = "Rear"
	rear.position = Vector3(0.0, 0.0, 0.23)
	nozzle.add_child(rear)
	var right_grip := Marker3D.new()
	right_grip.name = "RightGrip"
	right_grip.position = Vector3(0.064, -0.047, 0.065)
	right_grip.rotation.z = -0.62
	nozzle.add_child(right_grip)
	var left_grip := Marker3D.new()
	left_grip.name = "LeftGrip"
	left_grip.position = Vector3(-0.069, -0.056, -0.33)
	left_grip.rotation.z = 0.66
	nozzle.add_child(left_grip)
	return nozzle


## A hose stand: a red post on a plate with the hose coiled round it, a brass
## cap, the nozzle hooked on the side, and the sign above. Built once with the
## map; `_update_hose_visuals` takes the nozzle off it while it is held.
func _build_hose_stand(slot: int, at: Vector3) -> void:
	var stand := Node3D.new()
	stand.name = "HoseStand%d" % slot
	stand.position = at
	add_child(stand)
	var steel := _hose_material(Color(0.22, 0.23, 0.25), 0.6, 0.5)
	var red := _hose_material(Color(0.8, 0.12, 0.1), 0.1, 0.55)
	var hose := _hose_material(Color(0.18, 0.56, 0.63), 0.0, 0.75)
	var brass := _hose_material(Color(0.82, 0.62, 0.24), 0.8, 0.35)
	var plate := CylinderMesh.new()
	plate.top_radius = 0.46
	plate.bottom_radius = 0.5
	plate.height = 0.08
	_hose_part(stand, plate, steel, Vector3(0.0, 0.04, 0.0))
	var post := CylinderMesh.new()
	post.top_radius = 0.15
	post.bottom_radius = 0.17
	post.height = 1.0
	_hose_part(stand, post, red, Vector3(0.0, 0.58, 0.0))
	for coil in 4:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.17
		torus.outer_radius = 0.42
		_hose_part(stand, torus, hose, Vector3(0.0, 0.42 + float(coil) * 0.17, 0.0))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.17
	cap.bottom_radius = 0.2
	cap.height = 0.1
	_hose_part(stand, cap, brass, Vector3(0.0, 1.12, 0.0))
	var hose_label: Label3D
	if practice_range:
		# The hub reel moved to the opposite wall. Keep the nozzle on the aisle side.
		stand.rotation.y = PI
		hose_label = Label3D.new()
		hose_label.position = Vector3.UP * 1.6
		hose_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hose_label.pixel_size = 0.009
		stand.add_child(hose_label)
	else:
		# Face the plaza, not the camera. The mounting stem seats in the cap.
		var inward := _plaza_rect.get_center() - Vector2(at.x, at.z)
		stand.rotation.y = atan2(inward.x, inward.y)
		var stem := BoxMesh.new()
		stem.size = Vector3(0.085, 0.13, 0.045)
		_hose_part(stand, stem, steel, Vector3(0, 1.21, 0))
		hose_label = WorldSign.equipment(stand, Vector3(0, 1.36, 0), 0.98, "급수 준비 · 99초")
	hose_label.text = "급수 대기"
	# Before the nozzle goes on: it is lifted off the stand and carried away.
	_add_mesh_paint(stand)
	var anchor := Marker3D.new()
	anchor.name = "Anchor"
	anchor.position = Vector3(0.0, 1.0, 0.0)
	stand.add_child(anchor)
	var resting := _build_hose_nozzle("RestingNozzle")
	resting.position = Vector3(0.36, 0.95, 0.0)
	resting.rotation_degrees = Vector3(-55.0, 0.0, 0.0)
	stand.add_child(resting)
	var nozzle_paint := _add_mesh_paint(resting)
	_hose_stands[slot] = {"anchor": anchor, "nozzle": resting, "paint": nozzle_paint, "label": hose_label}


## First-person hands and nozzle share the same render-rate camera transform.
## In third person the nozzle follows the world-space aim pivot.
func _hose_nozzle_for(shooter: Shooter, camera_view: bool) -> Node3D:
	var nozzle: Node3D = _hose_nozzles.get(shooter.peer_id)
	var parent := _camera if camera_view else shooter.aim_pivot
	if not is_instance_valid(nozzle):
		nozzle = Node3D.new()
		nozzle.name = "HoseHold"
		nozzle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		parent.add_child(nozzle)
		nozzle.add_child(_build_hose_nozzle("HoseNozzle"))
		nozzle.hide()
		_hose_nozzles[shooter.peer_id] = nozzle
	elif nozzle.get_parent() != parent:
		nozzle.reparent(parent, false)
	return nozzle


func _hose_nozzle_marker(nozzle: Node3D, marker_name: String) -> Node3D:
	return nozzle.get_node("HoseNozzle/" + marker_name) as Node3D


func hose_grip_poses(shooter: Shooter) -> Array[Transform3D]:
	var nozzle: Node3D = _hose_nozzles.get(shooter.peer_id)
	if not is_instance_valid(nozzle) or not nozzle.visible:
		return []
	return [_hose_nozzle_marker(nozzle, "LeftGrip").global_transform,
		_hose_nozzle_marker(nozzle, "RightGrip").global_transform]


## A run of cylinders laid end to end through `points`, from a pool that grows
## to the longest run asked for and hides what a shorter one leaves over.
## `radius_at(segment, steps)` gives each new segment its own radius, so a run
## can taper along its length; without it every segment is the hose's width.
func _lay_segments(pool: Array, points: PackedVector3Array, material: Material,
		radius_at := Callable()) -> void:
	var needed := maxi(points.size() - 1, 0)
	while pool.size() < needed:
		var segment := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.height = 1.0
		mesh.radial_segments = 10
		mesh.rings = 1
		var radius: float = radius_at.call(pool.size(), needed) if radius_at.is_valid() else 0.075
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		segment.mesh = mesh
		segment.material_override = material
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(segment)
		pool.append(segment)
	for index in pool.size():
		var segment: MeshInstance3D = pool[index]
		if index >= needed:
			segment.hide()
			continue
		var span: Vector3 = points[index + 1] - points[index]
		if span.length_squared() < 0.0001:
			segment.hide()
			continue
		# `CylinderMesh` stands on Y; `looking_at` puts the span on -Z. A quarter
		# turn about X lays the cylinder's +Y along -Z. Stretched a little past
		# its share so the joints between segments do not show on a curve.
		var basis := (Basis.looking_at(span) * Basis(Vector3.RIGHT, -PI * 0.5)) \
			.scaled_local(Vector3(1.0, span.length() * 1.08, 1.0))
		segment.global_transform = Transform3D(basis, (points[index] + points[index + 1]) * 0.5)
		segment.show()


func _make_hose_flow(effect_name: String, start_radius: float, end_radius: float,
		spread_distance: float, fan_widening: float, mist := false) -> MeshInstance3D:
	var flow := WaterSpray.make_flow(effect_name, start_radius, end_radius, spread_distance, fan_widening, mist)
	add_child(flow)
	return flow


func _make_hose_droplets() -> MultiMeshInstance3D:
	var droplets := MultiMesh.new()
	droplets.transform_format = MultiMesh.TRANSFORM_3D
	droplets.mesh = WaterSpray.DROPLET_MESH
	droplets.instance_count = 104
	for i in droplets.instance_count:
		droplets.set_instance_transform(i, Transform3D.IDENTITY)
	var water := ShaderMaterial.new()
	water.shader = WaterSpray.STREAM
	water.set_shader_parameter("flow_type", 3)
	water.set_shader_parameter("start_radius", 0.22)
	water.set_shader_parameter("end_radius", 1.23)
	water.set_shader_parameter("spread_distance", 12.0)
	water.set_shader_parameter("fan_widening", 0.15)
	water.set_shader_parameter("flow_gravity", HOSE_GRAVITY)
	water.set_shader_parameter("flow_drag", HOSE_AIR_DRAG)
	water.render_priority = 1
	var spray := MultiMeshInstance3D.new()
	spray.name = "AirborneHoseDroplets"
	spray.multimesh = droplets
	spray.material_override = water
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.hide()
	add_child(spray)
	return spray


func _place_hose_flow(flow: GeometryInstance3D, path: Dictionary, start_time: float, tip_offset: Vector3) -> void:
	var duration: float = path.duration - start_time
	if duration <= 0.01:
		flow.hide()
		return
	var points: PackedVector3Array = path.points
	var velocity := _hose_water_velocity(path.velocity, start_time)
	var origin := _hose_water_position(path.origin, path.velocity, start_time)
	var finish := points[-1]
	var span := finish - origin
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var forward := flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	var side := Vector3.UP.cross(forward)
	var basis := Basis(side, Vector3.UP, forward)
	var to_local := basis.transposed()
	flow.global_transform = Transform3D(basis, origin)
	var water := flow.material_override as ShaderMaterial
	water.set_shader_parameter("flow_velocity", to_local * velocity)
	water.set_shader_parameter("flow_duration", duration)
	_update_hose_flow_tip(flow, tip_offset, 1.0 - start_time / float(path.duration))
	# The ray hits a short chord of the trajectory. Match its endpoint exactly.
	var correction := span - _hose_water_position(Vector3.ZERO, velocity, duration)
	water.set_shader_parameter("flow_correction", to_local * correction)
	var radius := float(water.get_shader_parameter("end_radius")) * 1.2
	var pad := radius + HOSE_TIP_CULL_MARGIN
	var side_pad := radius * (1.0 + float(water.get_shader_parameter("fan_widening"))) + HOSE_TIP_CULL_MARGIN
	var apex_time := clampf(log(1.0 + maxf(velocity.y, 0.0) * HOSE_AIR_DRAG / HOSE_GRAVITY)
		/ HOSE_AIR_DRAG, 0.0, duration)
	var top := maxf(span.y, _hose_water_position(Vector3.ZERO, velocity, apex_time).y)
	var bottom := minf(0.0, span.y)
	var rear := Vector3(-side_pad, bottom - pad, -pad)
	flow.custom_aabb = AABB(rear, Vector3(2.0 * side_pad, top - bottom + 2.0 * pad,
		Vector2(span.x, span.z).length() + 2.0 * pad))
	flow.show()


func _update_hose_flow_tip(flow: GeometryInstance3D, offset: Vector3, weight: float) -> void:
	var water := flow.material_override as ShaderMaterial
	water.set_shader_parameter("flow_tip_offset", flow.global_basis.transposed() * offset * weight)


func _make_hose_splash() -> GPUParticles3D:
	var spray := WaterSpray.make(124, 0.55, 0.12, Vector2(1.6, 6.3), Vector2(0.55, 1.85))
	spray.name = "HoseImpactSpray"
	spray.visibility_aabb = AABB(Vector3.ONE * -5.5, Vector3.ONE * 11.0)
	var motion := spray.process_material as ParticleProcessMaterial
	motion.lifetime_randomness = 0.48
	motion.spread = 76.0
	motion.gravity = Vector3.DOWN * 9.8
	add_child(spray)
	return spray


func _make_hose_impact_foam() -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.name = "HoseImpactFoam"
	var surface := QuadMesh.new()
	surface.size = Vector2(3.2, 3.2)
	patch.mesh = surface
	var foam := ShaderMaterial.new()
	foam.shader = WaterSpray.IMPACT
	foam.render_priority = -2
	patch.material_override = foam
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.hide()
	add_child(patch)
	return patch


func _update_hose_impact(visual: Dictionary, path: Dictionary, delta: float) -> void:
	var spray: GPUParticles3D = visual["splash"]
	var patch: MeshInstance3D = visual["foam"]
	var hit: Dictionary = path.get("hit", {})
	var old_strength: float = visual["foam_strength"]
	var has_hit := not hit.is_empty()
	var strength := move_toward(old_strength, 1.0 if has_hit else 0.0, delta * (12.0 if has_hit else 4.0))
	if strength != old_strength:
		visual["foam_strength"] = strength
		(patch.material_override as ShaderMaterial).set_shader_parameter("strength", strength)
		patch.visible = strength > 0.01
	if spray.emitting != has_hit:
		if has_hit:
			spray.show()
		spray.emitting = has_hit
	if not has_hit:
		visual.erase("impact_normal")
		return
	var normal: Vector3 = hit.normal
	var position: Vector3 = hit.position
	var velocity := _hose_water_velocity(path.velocity, path.duration)
	if normal == visual.get("impact_normal") and position == visual.get("impact_position") \
			and velocity == visual.get("impact_velocity"):
		return
	visual["impact_normal"] = normal
	visual["impact_position"] = position
	visual["impact_velocity"] = velocity
	var flow_direction := velocity.normalized()
	var along_surface := flow_direction.slide(normal)
	spray.global_position = position + normal * 0.045
	var motion := spray.process_material as ParticleProcessMaterial
	motion.direction = (normal + along_surface * 0.90).normalized()
	var across := along_surface.normalized()
	if across.is_zero_approx():
		var reference := Vector3.UP if absf(normal.y) < 0.9 else Vector3.FORWARD
		across = reference.cross(normal).normalized()
	var surface_up := normal.cross(across)
	var size := Vector2(1.0, 0.86) if normal.y > 0.6 else Vector2(0.72, 0.62)
	patch.global_transform = Transform3D(Basis(across * size.x, surface_up * size.y, normal),
		position + normal * 0.035 + across * 0.14)


func _make_hose_water_visual() -> Dictionary:
	return {
		"jet": _make_hose_flow("HoseJet", 0.075, 0.39, 10.0, 0.25),
		"mist": _make_hose_flow("HoseMist", 0.21, 1.36, 13.0, 0.12, true),
		"droplets": _make_hose_droplets(),
		"splash": _make_hose_splash(),
		"foam": _make_hose_impact_foam(),
		"foam_strength": 0.0,
	}


func _make_hose_slot_visual() -> Dictionary:
	var visual := _make_hose_water_visual()
	visual["line"] = []
	visual["rubber"] = _hose_material(Color(0.16, 0.42, 0.47), 0.0, 0.8)
	visual["jet_voice"] = _make_hose_voice("HoseJetVoice", 0, HOSE_JET_UNIT_SIZE, HOSE_JET_NEAR_DB)
	visual["splash_voice"] = _make_hose_voice("HoseSplashVoice", 1, HOSE_SPLASH_UNIT_SIZE,
		HOSE_SPLASH_NEAR_DB)
	return visual


func _make_hose_voice(voice_name: String, loop: int, unit: float, near_db: float) -> AudioStreamPlayer3D:
	if _hose_water_loops.is_empty():
		_hose_water_loops = [_looping_sauce_clip(HOSE_JET_SOUND), _looping_sauce_clip(HOSE_SPLASH_SOUND)]
	var voice := AudioStreamPlayer3D.new()
	voice.name = voice_name
	voice.bus = "SFX"
	voice.stream = _hose_water_loops[loop]
	voice.unit_size = unit
	voice.max_db = near_db
	voice.max_distance = 60.0
	# 호스마다 조금씩 다른 높이라 여러 개가 같이 돌아도 한 소리로 뭉치지 않는다.
	voice.pitch_scale = _feel_rng.randf_range(0.96, 1.04)
	add_child(voice)
	return voice


## 이 호스대의 물소리를 이번 프레임의 물줄기에 맞춘다. `path`가 비었으면 잠긴 호스다.
## 노즐 소리는 노즐 끝에서, 떨어지는 소리는 물이 닿는 곳에서 나고, 물이 아무 데도
## 닿지 않는 동안에는 떨어지는 소리가 없다.
func _update_hose_water_sound(visual: Dictionary, tip: Vector3, path: Dictionary, delta: float) -> void:
	var hit: Dictionary = path.get("hit", {})
	_fade_hose_voice(visual, "jet_voice", not path.is_empty(), tip, HOSE_JET_VOLUME_DB,
		HOSE_JET_FADE_OUT, delta)
	_fade_hose_voice(visual, "splash_voice", not hit.is_empty(), hit.get("position", Vector3.ZERO),
		HOSE_SPLASH_VOLUME_DB, HOSE_SPLASH_FADE_OUT, delta)


func _fade_hose_voice(visual: Dictionary, key: String, on: bool, at: Vector3, volume_db: float,
		fade_out: float, delta: float) -> void:
	var voice: AudioStreamPlayer3D = visual.get(key)
	if voice == null:
		return
	var level_key := key + "_level"
	var level := move_toward(float(visual.get(level_key, 0.0)), 1.0 if on else 0.0,
		delta / (HOSE_WATER_FADE_IN if on else fade_out))
	visual[level_key] = level
	if on:
		voice.global_position = at
	if level <= 0.0:
		if voice.playing:
			voice.stop()
		return
	voice.volume_db = volume_db + linear_to_db(level)
	if is_instance_valid(play_support):
		voice.volume_db += play_support.sound_duck_db()
	if not voice.playing:
		# 고리의 아무 곳에서나 시작해야 틀 때마다 같은 소리로 들리지 않는다.
		voice.play(_feel_rng.randf_range(0.0, voice.stream.get_length()))


func _recycle_released_hose_visual(released: ReleasedHoseStream) -> void:
	var visual := released.visual
	if visual.is_empty():
		return
	for effect in ["jet", "mist", "droplets", "splash", "foam"]:
		visual[effect].hide()
	visual.splash.emitting = false
	visual.foam_strength = 0.0
	visual.erase("impact_normal")
	_released_hose_visual_pool.append(visual)
	released.visual = {}


func _update_released_hose_visuals(delta: float) -> void:
	var interpolation := Engine.get_physics_interpolation_fraction()
	for released in _released_hose_streams:
		var path := released.path
		if released.visual.is_empty():
			released.visual = _make_hose_water_visual() if _released_hose_visual_pool.is_empty() \
				else _released_hose_visual_pool.pop_back()
			var visual := released.visual
			visual.splash.show()
			_place_hose_flow(visual.jet, path, 0.0, released.tip_offset)
			_place_hose_flow(visual.mist, path, _hose_mist_start_time, released.tip_offset)
			_place_hose_flow(visual.droplets, path, _hose_mist_start_time, released.tip_offset)
		var visual := released.visual
		var first := lerpf(released.previous_elapsed, released.elapsed, interpolation)
		var last := minf(first + released.emitted_age, path.duration)
		_trim_hose_flow(visual.jet, first, last)
		_trim_hose_flow(visual.mist, first - _hose_mist_start_time, last - _hose_mist_start_time)
		_trim_hose_flow(visual.droplets, first - _hose_mist_start_time, last - _hose_mist_start_time)
		var splashing: bool = first < path.duration + 0.05 and last >= path.duration
		_update_hose_impact(visual, path if splashing else {}, delta)


func _trim_hose_flow(flow: GeometryInstance3D, first: float, last: float) -> void:
	var start := maxf(0.0, first)
	flow.visible = last - start > 0.006
	if flow.visible:
		var water := flow.material_override as ShaderMaterial
		water.set_shader_parameter("flow_first_age", start)
		water.set_shader_parameter("flow_last_age", last)


func _free_hose_visuals() -> void:
	for released in _released_hose_streams:
		_recycle_released_hose_visual(released)
	_released_hose_streams.clear()
	for visual in _released_hose_visual_pool:
		for effect in ["jet", "mist", "droplets", "splash", "foam"]:
			visual[effect].queue_free()
	_released_hose_visual_pool.clear()
	for visual in _hose_visuals.values():
		visual["jet"].queue_free()
		visual["mist"].queue_free()
		visual["droplets"].queue_free()
		for segment in visual["line"]:
			segment.queue_free()
		visual["splash"].queue_free()
		visual["foam"].queue_free()
	_hose_visuals.clear()
	for slot in _hose_stands:
		var stand: Dictionary = _hose_stands[slot]
		if is_instance_valid(stand["nozzle"]):
			stand["nozzle"].show()
	for nozzle in _hose_nozzles.values():
		if is_instance_valid(nozzle):
			nozzle.hide()
	for shooter: Shooter in _shooters.values():
		shooter.hose_was_open = false
		shooter.hose_flow_age = 0.0
		shooter.hose_brace = 0.0
		shooter.hose_kick_pitch = 0.0
		shooter.hose_kick_pending = 0.0
		shooter.hose_rumble_time = 0.0


func _hose_rumble(shooter: Shooter) -> float:
	if not shooter.hose_was_open:
		return 0.0
	var time := shooter.hose_rumble_time
	return deg_to_rad(HOSE_RUMBLE_DEGREES) * (sin(time * 47.0) * 0.6 + sin(time * 31.0 + 1.7) * 0.4)


func _advance_hose_presentation(delta: float) -> void:
	for shooter: Shooter in _shooters.values():
		if not is_instance_valid(shooter.player) or shooter.aim_pivot == null:
			continue
		var open := _hose_slot_of(shooter.peer_id) >= 0
		if open and not shooter.hose_was_open:
			if not _is_authority():
				shooter.hose_path_frame = -1
				shooter.hose_path = {}
			shooter.hose_kick_pending = deg_to_rad(HOSE_KICK_DEGREES)
			_play_combat_warning(shooter.player.global_position, 220.0, 0.4, HOSE_OPEN_SOUND)
		elif not open and shooter.hose_was_open:
			_play_combat_warning(shooter.player.global_position, 220.0, 0.15, HOSE_CLOSE_SOUND)
		shooter.hose_was_open = open
		shooter.hose_rumble_time = shooter.hose_rumble_time + delta if open else 0.0
		shooter.hose_brace = lerpf(shooter.hose_brace, 1.0 if open else 0.0,
			1.0 - exp(-delta * 6.0))
		if shooter.hose_kick_pending > 0.0:
			var arriving := minf(deg_to_rad(HOSE_KICK_DEGREES) * delta / HOSE_KICK_ATTACK,
				shooter.hose_kick_pending)
			shooter.hose_kick_pitch += arriving
			shooter.hose_kick_pending -= arriving
		shooter.hose_kick_pitch *= exp(-delta / HOSE_KICK_SETTLE)


func _update_hose_visuals(delta: float) -> void:
	var cinematic := is_cinematic_active()
	for shooter: Shooter in _shooters.values():
		if not is_instance_valid(shooter.player) or not is_instance_valid(shooter.aim_pivot):
			continue
		var open := _hose_slot_of(shooter.peer_id) >= 0
		var camera_view := shooter == _local and _first_person and not cinematic
		var nozzle: Node3D = _hose_nozzles.get(shooter.peer_id)
		if open:
			nozzle = _hose_nozzle_for(shooter, camera_view)
		if not is_instance_valid(nozzle):
			continue
		nozzle.visible = open and shooter.player.state == MayoPlayer.State.NORMAL
		if open:
			if camera_view:
				nozzle.transform = Transform3D(Basis(Vector3.RIGHT, shooter.hose_kick_pitch * 0.4), HOSE_HOLD)
			else:
				var aim := _hose_nozzle_aim(shooter)
				var eye := shooter.player.render_position() + Vector3.UP * player_eye_offset(shooter)
				nozzle.global_transform = Transform3D(aim, eye + aim * HOSE_HOLD)
	var ready := _hose_ready()
	var wait := _hose_wait_seconds() if _horde_spawned and not ready else 0
	var authority := _is_authority()
	var tick := Engine.get_physics_frames()
	for slot in hose_count():
		var visual: Dictionary = _hose_visuals.get(slot, {})
		var peer := int(_hose_users.get(slot, -1))
		var shooter: Shooter = _shooters.get(peer)
		if not authority and not cinematic and visual.has("flow_path") and visual.get("flow_peer") != peer:
			_begin_hose_release(visual.flow_peer, visual.flow_path, visual.flow_tip)
			visual.erase("flow_path")
		var stand: Dictionary = _hose_stands.get(slot, {})
		if not stand.is_empty() and is_instance_valid(stand["nozzle"]):
			stand["nozzle"].visible = shooter == null
			if stand.get("paint") != null:
				stand["paint"].collision_layer = CORPSE_LAYER if shooter == null else 0
			var label: Label3D = stand["label"]
			var text := "소화전 · 호스" if plaza_briefing_active() else L10n.t("발전기를 켜세요")
			if ready:
				text = "사용 중" if shooter != null else "호스 사용 가능"
			elif wait > 0:
				text = L10n.t("급수 준비 · %d초") % wait
			if label.text != text:
				label.text = text
				label.modulate = Color("8bdff4") if ready else Color("ddd6ba")
		if shooter == null or not is_instance_valid(shooter.player):
			if not visual.is_empty():
				visual.erase("wash_tick")
				if visual.erase("flow_origin"):
					visual["jet"].hide()
					visual["mist"].hide()
					visual["droplets"].hide()
				if visual.erase("line_start"):
					for segment in visual["line"]:
						segment.hide()
				_update_hose_impact(visual, {}, delta)
				_update_hose_water_sound(visual, Vector3.ZERO, {}, delta)
			continue
		if visual.is_empty():
			visual = _make_hose_slot_visual()
			_hose_visuals[slot] = visual
		var nozzle: Node3D = _hose_nozzles.get(shooter.peer_id)
		if not is_instance_valid(nozzle):
			continue
		var path := shooter.hose_path
		# Reuse the host's collision sweep. A guest traces each remote jet at
		# most once per simulation tick, while the hands can update every draw.
		if path.is_empty() or (not authority and not cinematic and shooter.hose_path_frame != tick):
			path = _hose_path(shooter, shooter.hose_flow_age)
		if not authority and not cinematic and visual.get("wash_tick", -1) != tick:
			visual["wash_tick"] = tick
			_wash_hose_debris(path)
		var endpoint: Vector3 = path.points[-1]
		var tip := _hose_nozzle_marker(nozzle, "Tip").global_position
		var shown_tip: Vector3 = visual.get("flow_tip", Vector3.INF)
		visual["flow_peer"] = peer
		visual["flow_path"] = path
		# TIME animates each material while the simulated path stays still.
		var tip_offset: Vector3 = tip - path.origin
		if path.origin != visual.get("flow_origin") or path.velocity != visual.get("flow_velocity") \
				or path.duration != visual.get("flow_duration") or endpoint != visual.get("flow_endpoint"):
			_place_hose_flow(visual["jet"], path, 0.0, tip_offset)
			_place_hose_flow(visual["mist"], path, _hose_mist_start_time, tip_offset)
			_place_hose_flow(visual["droplets"], path, _hose_mist_start_time, tip_offset)
			visual["flow_origin"] = path.origin
			visual["flow_velocity"] = path.velocity
			visual["flow_duration"] = path.duration
			visual["flow_endpoint"] = endpoint
			visual["flow_tip"] = tip
		elif tip.distance_squared_to(shown_tip) > 0.0005 ** 2:
			# A camera-only recoil update moves the mouth in the shader. Keep the
			# cached trajectory, mesh transform and bounds from the physics tick.
			if visual.jet.visible:
				_update_hose_flow_tip(visual.jet, tip_offset, 1.0)
			if visual.mist.visible:
				var mist_weight := 1.0 - _hose_mist_start_time / float(path.duration)
				_update_hose_flow_tip(visual.mist, tip_offset, mist_weight)
				_update_hose_flow_tip(visual.droplets, tip_offset, mist_weight)
			visual["flow_tip"] = tip
		_update_hose_impact(visual, path, delta)
		_update_hose_water_sound(visual, tip, path, delta)
		# The line: a quadratic curve from the reel to the back of the nozzle,
		# hanging by whatever length is not paid out, held off the ground.
		if stand.is_empty() or not is_instance_valid(stand["anchor"]):
			continue
		var start: Vector3 = stand["anchor"].global_position
		var finish := _hose_nozzle_marker(nozzle, "Rear").global_position
		var previous_finish: Vector3 = visual.get("line_finish", Vector3.INF)
		if start == visual.get("line_start") \
				and finish.distance_squared_to(previous_finish) < HOSE_LINE_UPDATE_DISTANCE ** 2:
			continue
		visual["line_start"] = start
		visual["line_finish"] = finish
		# The office's hose is carried through doorways and around corners, where
		# a line drawn straight back to the reel would cut through the walls: it
		# is only drawn while the reel is close enough to be in the same room.
		if practice_range and start.distance_to(finish) > HOSE_TETHER * 2.0:
			for segment in visual["line"]:
				segment.hide()
			continue
		var slack := clampf(HOSE_TETHER - start.distance_to(finish), 0.4, 3.0)
		var control := (start + finish) * 0.5 - Vector3.UP * slack * 0.7
		control.y = maxf(control.y, HOSE_GROUND_Y - 0.6)
		var line_points := PackedVector3Array()
		for index in 9:
			var t := float(index) / 8.0
			var at := start.lerp(control, t).lerp(control.lerp(finish, t), t)
			at.y = maxf(at.y, HOSE_GROUND_Y + 0.08)
			line_points.append(at)
		_lay_segments(visual["line"], line_points, visual["rubber"])
	_update_released_hose_visuals(delta)


func _escape_shove(shooter: Shooter) -> void:
	if not _stage_input_enabled or not stage_mode or map_kind != MapKind.TOMATINA:
		return
	var now := Time.get_ticks_msec()
	if now < int(_escape_shove_times.get(shooter.peer_id, 0)):
		return
	_escape_shove_times[shooter.peer_id] = now + ESCAPE_SHOVE_COOLDOWN_MS
	var origin := shooter.player.global_position
	var forward := -Basis(Vector3.UP, shooter.aim_yaw).z
	var candidates: Array[MayoEnemy] = []
	for enemy in _enemies:
		if enemy.grade != MayoEnemy.Grade.MINION or enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL \
				or not enemy.is_alive():
			continue
		var gap := enemy.global_position - origin
		if absf(gap.y) > 1.8:
			continue
		gap.y = 0.0
		if gap.length() <= 2.3 + enemy.radius and forward.dot(gap.normalized()) >= 0.35 \
				and enemy._has_clear_shot(shooter.player, enemy.global_position + Vector3.UP * 0.3):
			candidates.append(enemy)
	candidates.sort_custom(func(a: MayoEnemy, b: MayoEnemy) -> bool:
		return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
	var pushed := PackedInt32Array()
	for index in mini(3, candidates.size()):
		var enemy := candidates[index]
		var right := forward.cross(Vector3.UP)
		var side := signf(right.dot(enemy.global_position - origin))
		var direction := (forward + right * side * 0.8).normalized()
		enemy.push_for_escape(shooter.player, direction)
		pushed.append(_enemy_index(enemy))
	if not pushed.is_empty() and is_instance_valid(_net) and _net.is_online():
		_net.broadcast_shove_clearance(shooter.peer_id, pushed)
	show_combat_warning(origin, Vector3.ZERO, 0.12, ESCAPE_SHOVE_CUE)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(origin, Vector3.ZERO, 0.12, ESCAPE_SHOVE_CUE)


func apply_shove_clearance(peer: int, indices: PackedInt32Array) -> void:
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null:
		return
	for index in indices:
		var enemy := enemy_at(index)
		if enemy != null and enemy.is_alive():
			enemy.open_escape_clearance(shooter.player)


func _on_special_warning(enemy: MayoEnemy, direction: Vector3, duration: float) -> void:
	if is_instance_valid(play_support):
		play_support.prioritize_sound(duration + 0.3)
	var cue := 3
	if enemy is PressKing:
		if enemy.act == PressKing.Act.ROAR:
			cue = PRESS_KING_ROAR_CUE
		elif not direction.is_zero_approx():
			cue = PRESS_KING_CHARGE_CUE
	elif enemy.kind == MayoEnemy.EnemyKind.BOWLING_TOMATO:
		cue = 4
	elif enemy.kind == MayoEnemy.EnemyKind.CAPRESE_CRAWLER:
		cue = 5
	elif enemy.kind == MayoEnemy.EnemyKind.KETCHUP_SPITTER:
		cue = 6
	show_combat_warning(enemy.global_position, direction, duration, cue)
	if is_instance_valid(_net) and _net.is_online():
		_net.broadcast_combat_warning(enemy.global_position, direction, duration, cue)


func show_combat_warning(at: Vector3, direction: Vector3, duration: float, cue: int) -> void:
	if cue in [3, 4, 5, 6] and is_instance_valid(_stage_music):
		_stage_music.street_combat(at, true)
	if cue >= TexasFairEncounters.WARN:
		if is_instance_valid(_texas_encounters):
			_texas_encounters.show_cue(at, direction, duration, cue)
		return
	if cue == HOSE_PARRY_CUE or cue == HOSE_CUT_CUE:
		var stopped := cue == HOSE_PARRY_CUE
		var burst := _make_hose_splash()
		burst.global_position = at
		burst.one_shot = true
		burst.explosiveness = 0.92
		burst.amount = 74 if stopped else 32
		burst.show()
		burst.restart()
		get_tree().create_timer(1.1).timeout.connect(burst.queue_free)
		_play_combat_warning(at, 190.0 if stopped else 310.0, duration, SHOVE_SOUND if stopped else CHEESE_SNAG_SOUND)
		if is_instance_valid(_health_hud) and _local != null and _local.player.global_position.distance_squared_to(at) <= 24.0 ** 2:
			_health_hud.notify_action("돌진 차단!" if stopped else "치즈 줄을 끊었어요", Color("83e2ff"))
		return
	if cue == RESCUE_CHIME:
		if is_instance_valid(play_support):
			play_support.play_chime(play_support.Chime.RESCUE)
		return
	if cue == TomatinaSpawner.STIR_CUE:
		if is_instance_valid(_spawner):
			_spawner.show_stir(at, duration)
		return
	if cue in [TomatinaTruckRescue.NOTICE_CUE, TomatinaTruckRescue.CLEARED_CUE,
			TomatinaTruckRescue.OPEN_CUE, TomatinaTruckRescue.TRAP_CUE]:
		if is_instance_valid(_truck_rescue):
			_truck_rescue.receive(cue, at)
		return
	if cue in [TomatinaRubbleGate.NOTICE_CUE, TomatinaRubbleGate.CRACK_CUE,
			TomatinaRubbleGate.REINFORCE_CUE, TomatinaRubbleGate.DONE_CUE]:
		if is_instance_valid(_rubble_gate):
			_rubble_gate.receive(cue, duration)
		return
	if cue in [TomatinaLostItems.ASK_CUE, TomatinaLostItems.PICK_CUE, TomatinaLostItems.RETURN_CUE,
			TomatinaLostItems.DROP_CUE]:
		if is_instance_valid(_lost_items):
			_lost_items.receive(cue, duration, at)
		return
	if cue == BREAKOUT_RATTLE_CUE or cue == BREAKOUT_BREACH_CUE:
		for breakout in _street_breakouts:
			if at.distance_squared_to(breakout.global_position) > 0.01:
				continue
			var truck := TomatinaMap.is_truck_ambush(breakout.tag)
			if cue == BREAKOUT_RATTLE_CUE and not breakout.opened:
				breakout.rattle(duration)
				_play_combat_warning(at, 200.0 if truck else 225.0, duration, BREAKOUT_RATTLE_SOUND)
			elif cue == BREAKOUT_BREACH_CUE and not breakout.played_break:
				if not breakout.opened:
					breakout.set_open(true)
				breakout.burst(direction)
				if is_instance_valid(play_support):
					play_support.prioritize_sound(0.55)
				_play_combat_warning(at, 205.0 if truck else 230.0, duration, BREAKOUT_BREACH_SOUND)
			break
		return
	if cue == TRUCK_ARRIVAL_CUE:
		if is_instance_valid(_truck_arrival):
			_truck_arrival.start(at)
		return
	if cue == TRUCK_ESCAPE_CUE:
		if is_instance_valid(_truck_arrival):
			_truck_arrival.start_escape()
		return
	if map_kind == MapKind.TOMATINA and cue in [0, 1, HOSE_COUNTERATTACK_CUE, PRESS_KING_RISE_CUE]:
		if cue == HOSE_COUNTERATTACK_CUE:
			_flank_at = at
			_flank_left = 3.5
		elif cue == 1:
			_approach_at = at
			_approach_left = 3.5
		if not muted:
			_play_combat_warning(at, 220.0, duration, _tomatina_warning_sound(cue))
		if cue == PRESS_KING_RISE_CUE:
			if is_instance_valid(_boss_entrance):
				_boss_entrance.start(at)
		return
	if cue == PRESS_KING_ROAR_CUE:
		_play_combat_warning(at, 220.0, duration, PRESS_KING_ROAR_SOUND)
		return
	if cue == PRESS_KING_LOB_CUE or cue == PRESS_KING_LOB_EXTRA_CUE:
		if cue == PRESS_KING_LOB_CUE:
			_play_combat_warning(at, 220.0, duration, BOSS_LOB_SOUND)
		var warning := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = PressKing.LOB_DAMAGE_RADIUS - 0.18
		ring.outer_radius = PressKing.LOB_DAMAGE_RADIUS
		var tint := StandardMaterial3D.new()
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.albedo_color = Color("a9ffff")
		warning.mesh = ring
		warning.material_override = tint
		warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warning.scale.y = 0.22
		add_child(warning)
		warning.global_position = at + Vector3.UP * 0.035
		get_tree().create_timer(duration).timeout.connect(warning.queue_free)
		return
	var charge := cue == PRESS_KING_CHARGE_CUE
	var gain_db := LOUD_COMBAT_SFX_GAIN_DB if cue == ESCAPE_SHOVE_CUE else 0.0
	if cue == 4:
		gain_db -= 5.0
	var cue_sound := _cue_sound(cue, duration)
	if cue == 6:
		# Compressing air and valve opening, ending just before the spray.
		_play_combat_warning(at, 131.0, duration, SPITTER_PRESSURE_SOUND, 0.0)
		get_tree().create_timer(0.33).timeout.connect(_spitter_release.bind(at))
	elif cue_sound != null:
		_play_combat_warning(at, 220.0, duration, cue_sound, gain_db)
	else:
		var pitch: float = 170.0 if charge else [180.0, 230.0, 110.0, 150.0, 310.0, 420.0, 500.0][cue]
		_play_combat_warning(at, pitch, duration, null, gain_db)
	if direction.is_zero_approx() or (cue == 3 and duration < 0.15):
		return
	var length: float = 22.0 if charge else [0.0, 0.0, 0.0, 13.0, 15.0, 5.0, 10.0][cue]
	if length <= 0.0:
		return
	var marker := MeshInstance3D.new()
	var width := 3.64 if charge else (1.9 if cue == 4 else (1.45 if cue == 3 else 0.48))
	if map_kind == MapKind.TOMATINA and _floor.terrain_height.is_valid():
		marker.mesh = _tomatina_ground_warning(at, direction, length, width)
	else:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, 0.035, length)
		marker.mesh = mesh
		marker.position = Vector3(at.x, 0.07, at.z) + direction * length * 0.5
		marker.rotation.y = atan2(-direction.x, -direction.z)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("fff1ac") if cue == 5 else Color("ff823f")
	if cue == 6:
		material.albedo_color = Color("9be5ff")
	marker.material_override = material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	get_tree().create_timer(duration).timeout.connect(marker.queue_free)


func _tomatina_ground_warning(at: Vector3, direction: Vector3, length: float, width: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := Vector3.UP.cross(direction) * (width * 0.5)
	var strips := ceili(length)
	for index in range(strips + 1):
		var centre := at + direction * (length * float(index) / strips)
		for edge in [centre - across, centre + across]:
			var vertex: Vector3 = edge
			if _floor.terrain_height.is_valid():
				vertex.y = float(_floor.terrain_height.call(vertex))
			vertex.y += 0.08
			surface.add_vertex(vertex)
	for index in strips:
		var edge := index * 2
		for vertex in [edge, edge + 1, edge + 2, edge + 1, edge + 3, edge + 2]:
			surface.add_index(vertex)
	return surface.commit()


## 토마티나 광장의 큰 신호들: 발전기가 돌기 시작한다(0), 무리가 몰려온다(1, 호스 반격 8),
## 보스가 다가온다(9).
func _spitter_release(at: Vector3) -> void:
	_play_combat_warning(at, 154.0, 0.18, AIR_PUFF_SOUNDS[1], -2.0)


func _tomatina_warning_sound(cue: int) -> AudioStreamWAV:
	match cue:
		0:
			return GENERATOR_START_SOUND
		PRESS_KING_RISE_CUE:
			return BOSS_RISE_SOUND
		_:
			return HORDE_WAVE_SOUND


## 공격 준비 신호(`show_combat_warning`의 마지막 표)의 소리. 없으면 예전 신호음을 쓴다.
## 3은 토마토 덩치의 돌진 준비(0.55초)와 프레스 킹의 내려찍기 준비(1.27초)가 같이 쓴다.
func _cue_sound(cue: int, duration: float) -> AudioStream:
	if cue == PRESS_KING_CHARGE_CUE:
		return BOSS_CHARGE_SOUND
	match cue:
		0:
			return GENERATOR_START_SOUND
		1:
			return HORDE_WAVE_SOUND
		ESCAPE_SHOVE_CUE:
			return SHOVE_SOUND
		3:
			return BOSS_SLAM_WINDUP_SOUND if duration > 1.0 else BRUTE_WINDUP_SOUND
		4:
			return BOWLER_WINDUP_SOUND
		5:
			return CREATURE_WINDUP_SOUND
	return null


func _play_combat_warning(at: Vector3, pitch: float, duration: float,
		sound: AudioStream = null, gain_db := 0.0) -> void:
	if muted:
		return
	if _warning_sound == null:
		_warning_sound = _placeholder_tone(220.0, 0.50)
	var voice := AudioStreamPlayer3D.new()
	voice.bus = "SFX"
	voice.stream = sound if sound != null else _warning_sound
	voice.pitch_scale = pitch / 220.0
	voice.max_distance = 48.0
	voice.volume_db = -9.0 + gain_db
	add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()
	# 예전 신호음만 경고 길이에 맞춰 끊는다. 사건마다 만든 소리는 제 길이대로 끝까지 울린다
	# (중간에 끊으면 딱 소리가 난다).
	if sound == null and duration <= 0.15:
		get_tree().create_timer(duration).timeout.connect(voice.queue_free)


func _try_cast_cheese_thread(index: int, enemy: MayoEnemy, delta: float) -> void:
	enemy.cheese_cast_left = maxf(0.0, enemy.cheese_cast_left - delta)
	if enemy.cheese_cast_left > 0.0 or not enemy.is_alive() or _cheese_threads.has(index):
		return
	var target := enemy._visible_target
	if not is_instance_valid(target) or target.state != MayoPlayer.State.NORMAL:
		return
	var gap := target.global_position - enemy.global_position
	var flat := Vector3(gap.x, 0.0, gap.z)
	if flat.length_squared() < 2.5 ** 2 or flat.length_squared() > CHEESE_THROW_RANGE ** 2:
		return
	if not _tomatina_static_hit(enemy.global_position, target.global_position).is_empty():
		return
	if is_instance_valid(play_support) and not play_support.request_special(enemy, target):
		return
	var heading := flat.normalized()
	var side := heading.cross(Vector3.UP)
	var retreat := target.global_position
	retreat.y = TomatinaMap.ground_height(retreat) + CheeseThread.HEIGHT
	for distance in [3.4, -2.8]:
		var centre := retreat + heading * float(distance)
		centre.y = TomatinaMap.ground_height(centre) + CheeseThread.HEIGHT
		if not _nav.is_walkable(StreetMap.cell_at(centre)):
			continue
		if not _tomatina_static_hit(retreat, centre).is_empty():
			continue
		var from := _cheese_anchor(centre, -side)
		var to := _cheese_anchor(centre, side)
		from.y = TomatinaMap.ground_height(from) + CheeseThread.HEIGHT
		to.y = TomatinaMap.ground_height(to) + CheeseThread.HEIGHT
		if not _tomatina_static_hit(from, to).is_empty():
			continue
		if from.distance_squared_to(to) < 4.0 ** 2:
			continue
		_add_cheese_thread(index, from, to)
		enemy.cheese_cast_left = 8.0 if party_size() == 1 else 6.5
		_play_combat_warning(centre, 220.0, CheeseThread.WINDUP, CHEESE_CAST_SOUND)
		return
	enemy.cheese_cast_left = 0.4


func _cheese_anchor(centre: Vector3, direction: Vector3) -> Vector3:
	var limit := centre + direction * CHEESE_ANCHOR_REACH
	var hit := _tomatina_static_hit(centre, limit)
	return limit if hit.is_empty() else (hit.position as Vector3) - direction * 0.06


func _add_cheese_thread(index: int, from: Vector3, to: Vector3) -> CheeseThread:
	var thread := CheeseThread.new()
	add_child(thread)
	thread.caster = enemy_at(index)
	if is_instance_valid(thread.caster):
		thread.caster.show_cheese_cast(CheeseThread.WINDUP)
	thread.configure(from, to)
	_cheese_threads[index] = thread
	return thread


func _remove_cheese_thread(index: int) -> void:
	var thread: CheeseThread = _cheese_threads[index]
	_cheese_threads.erase(index)
	for peer_id: int in thread.tripped:
		if _cheese_snag_sources.get(peer_id, -1) != index:
			continue
		_cheese_snag_sources.erase(peer_id)
		var shooter: Shooter = _shooters.get(peer_id)
		if shooter != null:
			shooter.player.cheese_snag_left = 0.0
	thread.hide()
	thread.queue_free()


func _advance_cheese_threads(delta: float) -> void:
	if _cheese_threads.is_empty() and _cheese_snag_sources.is_empty():
		return
	for peer in _cheese_snag_sources.keys():
		var caught: Shooter = _shooters.get(peer)
		if caught == null or caught.player.cheese_snag_left <= 0.0:
			_cheese_snag_sources.erase(peer)
	for index: int in _cheese_threads.keys():
		var thread: CheeseThread = _cheese_threads[index]
		var caster := enemy_at(index)
		if caster == null or not caster.is_alive() or thread.left <= delta:
			_remove_cheese_thread(index)
			continue
		var was_armed := thread.armed()
		thread.left -= delta
		if not was_armed:
			continue
		for shooter: Shooter in _shooters.values():
			if not thread.tripped.has(shooter.peer_id) and thread.snagged(shooter.player):
				thread.tripped[shooter.peer_id] = true
				_cheese_snag_sources[shooter.peer_id] = index
				shooter.player.cheese_snag_left = 0.75
				_play_combat_warning(shooter.player.global_position, 220.0, 0.14, CHEESE_SNAG_SOUND)


func _cut_cheese_by_stream(from: Vector3, to: Vector3) -> void:
	if _cheese_threads.is_empty():
		return
	for index: int in _cheese_threads.keys():
		var thread: CheeseThread = _cheese_threads[index]
		if thread.hit_by_stream(from, to):
			_remove_cheese_thread(index)


func _cut_cheese_by_blast(at: Vector3, radius: float) -> void:
	if _cheese_threads.is_empty():
		return
	for index: int in _cheese_threads.keys():
		var thread: CheeseThread = _cheese_threads[index]
		var nearest := Geometry3D.get_closest_point_to_segment(at, thread.from, thread.to)
		if at.distance_squared_to(nearest) <= radius * radius and _tomatina_static_hit(at, nearest).is_empty():
			_remove_cheese_thread(index)


func cheese_thread_state() -> PackedFloat32Array:
	var data := PackedFloat32Array()
	for index: int in _cheese_threads:
		var thread: CheeseThread = _cheese_threads[index]
		data.append_array(PackedFloat32Array([index, thread.from.x, thread.from.y, thread.from.z,
			thread.to.x, thread.to.y, thread.to.z, thread.left]))
	return data


func apply_cheese_thread_state(data: PackedFloat32Array) -> void:
	if _cheese_threads.is_empty() and data.is_empty():
		return
	if data.size() % 8 != 0:
		return
	var seen := {}
	for at in range(0, data.size(), 8):
		var index := int(data[at])
		var from := Vector3(data[at + 1], data[at + 2], data[at + 3])
		var to := Vector3(data[at + 4], data[at + 5], data[at + 6])
		var thread: CheeseThread = _cheese_threads.get(index)
		if thread != null and (not thread.from.is_equal_approx(from) or not thread.to.is_equal_approx(to)):
			_remove_cheese_thread(index)
			thread = null
		if thread == null:
			thread = _add_cheese_thread(index, from, to)
			_play_combat_warning((from + to) * 0.5, 220.0, CheeseThread.WINDUP, CHEESE_CAST_SOUND)
		thread.left = data[at + 7]
		seen[index] = true
	for index: int in _cheese_threads.keys():
		if not seen.has(index):
			_remove_cheese_thread(index)




func _append_tomatina_pair(data: PackedFloat64Array, tag: float, value: float) -> void:
	data.append(tag)
	data.append(value)


func tomatina_status() -> PackedFloat64Array:
	var data := PackedFloat64Array()
	if map_kind != MapKind.TOMATINA:
		return data
	data.append(_finale_elapsed if _horde_spawned else -1.0)
	if is_instance_valid(_truck_arrival):
		_append_tomatina_pair(data, TRUCK_ARRIVAL_TAG, -1.0 if not _truck_arrival.played else (100.0 if _truck_arrival.arrived else _truck_arrival.elapsed))
	var broken_covers := 0
	for index in _street_breakouts.size():
		if _street_breakouts[index].opened:
			broken_covers |= 1 << index
	if broken_covers != 0:
		_append_tomatina_pair(data, BREAKOUT_TAG, broken_covers)
	_append_tomatina_pair(data, FINALE_CHECKPOINT_TAG, _tomatina_checkpoint)
	_append_tomatina_pair(data, REFUGE_HEAL_TAG, _tomatina_healed_room)
	_append_tomatina_pair(data, HOSE_PENDING_TAG, _hose_wave_pending)
	_append_tomatina_pair(data, PLAZA_PENDING_TAG, _horde_pending)
	# The warning RPC plays audio once. A later state packet can restore the
	# remaining marker without replaying a cue or restarting its countdown.
	if _approach_left > 0 and _approach_at.is_finite():
		_append_tomatina_pair(data, PLAZA_ENTRY_X, _approach_at.x)
		_append_tomatina_pair(data, PLAZA_ENTRY_Z, _approach_at.z)
		_append_tomatina_pair(data, PLAZA_ENTRY_LEFT, _approach_left)
	if _flank_left > 0 and _flank_at.is_finite():
		_append_tomatina_pair(data, PLAZA_FLANK_X, _flank_at.x)
		_append_tomatina_pair(data, PLAZA_FLANK_Z, _flank_at.z)
		_append_tomatina_pair(data, PLAZA_FLANK_LEFT, _flank_left)
	if is_instance_valid(_tomatina_sectors):
		_append_tomatina_pair(data, TOMATINA_SECTOR_TAG, _tomatina_sectors.committed_ticket * 16 + _tomatina_sectors.active_sector)
	if not _refuge_doors.is_empty():
		var open_doors := 0
		for index in _refuge_doors.size():
			if _refuge_doors[index].opened:
				open_doors |= 1 << index
		_append_tomatina_pair(data, REFUGE_DOOR_TAG, open_doors)
	if is_instance_valid(_refuge_survivors):
		_append_tomatina_pair(data, REFUGE_GIFT_TAG, _refuge_survivors.claimed_rooms)
	if is_instance_valid(_rubble_gate) and _rubble_gate.state != TomatinaRubbleGate.State.WAITING:
		_append_tomatina_pair(data, RUBBLE_GATE_TAG, 10 + _rubble_gate.hits_taken())
	if is_instance_valid(_lost_items) and _lost_items.status_value() != 0:
		_append_tomatina_pair(data, LOST_ITEMS_TAG, _lost_items.status_value())
		for lying in _lost_items.drop_status():
			_append_tomatina_pair(data, LOST_DROP_TAG, lying)
	if is_instance_valid(_press_king):
		_append_tomatina_pair(data, PRESS_KING_WASH_TAG, _press_king.wash_progress())
		if _press_king.wash_progress() > 0.0:
			var contact := _press_king.wash_origin
			_append_tomatina_pair(data, WASH_HIT_X, contact.x)
			_append_tomatina_pair(data, WASH_HIT_Y, contact.y)
			_append_tomatina_pair(data, WASH_HIT_Z, contact.z)
	if _finale_elapsed >= FINALE_DURATION and not is_instance_valid(_press_king):
		data.append(FINALE_COUNT_TAG)
		data.append(_finale_remaining)
		if _last_guard.is_finite():
			_append_tomatina_pair(data, GUARD_X_TAG, _last_guard.x)
			_append_tomatina_pair(data, GUARD_Z_TAG, _last_guard.z)
	for peer in _loot_attempts:
		data.append(SEARCH_TAG)
		data.append(float((int(peer) << 16) | int(_loot_attempts[peer].body)))
	# Open hoses ride in the same pair list, told apart by a negative first
	# entry: -(slot + 1), then the peer holding it.
	for slot in _hose_users:
		data.append(-(int(slot) + 1))
		data.append(_hose_users[slot])
	# Rescues under way, below -1000 so a hose slot can never be mistaken for
	# one: -(1000 + rescuer), then the downed peer in the thousands and the
	# time left on the hold in the units, as thousandths of a second. The HUD
	# on both players is drawn off this, and the server alone runs the hold.
	for rescuer in _rescue_attempts:
		var attempt: Dictionary = _rescue_attempts[rescuer]
		data.append(-(1000 + int(rescuer)))
		data.append(float(int(attempt.peer)) * 1000.0
			+ floor(clampf(float(attempt.left) / TOMATINA_RESCUE_TIME, 0.0, 0.999) * 999.0))
	return data


func apply_generator_clock(elapsed: float) -> void:
	_horde_spawned = elapsed >= 0.0
	if is_instance_valid(_siren_label):
		_siren_label.visible = true
		_siren_label.text = "발전기 · 가동 중" if _horde_spawned else "발전기"
	_finale_elapsed = maxf(0.0, elapsed)


func apply_tomatina_status(data: PackedFloat64Array, include_generator := true) -> void:
	if data.is_empty():
		return
	if include_generator:
		apply_generator_clock(data[0])
		_hose_users.clear()
	_rescue_attempts.clear()
	_finale_remaining = 0
	_last_guard = Vector3.INF
	_remote_searchers.clear()
	for at in range(1, data.size() - 1, 2):
		if data[at] >= PLAZA_ENTRY_X and data[at] <= PLAZA_FLANK_LEFT:
			match int(data[at]):
				PLAZA_ENTRY_X: _approach_at = Vector3(data[at + 1], 0.0, 0.0)
				PLAZA_ENTRY_Z: _approach_at.z = data[at + 1]
				PLAZA_ENTRY_LEFT: _approach_left = data[at + 1]
				PLAZA_FLANK_X: _flank_at = Vector3(data[at + 1], 0.0, 0.0)
				PLAZA_FLANK_Z: _flank_at.z = data[at + 1]
				PLAZA_FLANK_LEFT: _flank_left = data[at + 1]
			continue
		if data[at] == SEARCH_TAG:
			var search := int(data[at + 1])
			_remote_searchers[search & 65535] = search >> 16
			continue
		if data[at] == GUARD_X_TAG:
			_last_guard = Vector3(data[at + 1], 0, 0)
			continue
		if data[at] == GUARD_Z_TAG:
			_last_guard.z = data[at + 1]
			continue
		if data[at] == TRUCK_ARRIVAL_TAG:
			if is_instance_valid(_truck_arrival):
				if data[at+1] < 0.0:
					if _truck_arrival.played: _truck_arrival.reset_intro()
				elif data[at+1] >= 99.0:
					_truck_arrival.restore_arrival()
				elif not _truck_arrival.played:
					_truck_arrival.start(_truck_arrival.final_at)
					_truck_arrival.elapsed = data[at+1]
			continue
		if data[at] == BREAKOUT_TAG:
			var broken_covers := int(data[at + 1])
			for index in _street_breakouts.size():
				if (broken_covers & (1 << index)) != 0 and not _street_breakouts[index].opened:
					_street_breakouts[index].set_open(true)
			continue
		if data[at] == FINALE_CHECKPOINT_TAG:
			_tomatina_checkpoint = int(data[at + 1])
			continue
		if data[at] == REFUGE_HEAL_TAG:
			_tomatina_healed_room = int(data[at + 1])
			continue
		if data[at] == TOMATINA_SECTOR_TAG:
			if is_instance_valid(_tomatina_sectors):
				var packed := int(data[at + 1])
				_tomatina_sectors.apply_snapshot(packed >> 4, packed & 15)
			continue
		if data[at] == REFUGE_DOOR_TAG:
			var open_doors := int(data[at + 1])
			for index in _refuge_doors.size():
				var door := _refuge_doors[index]
				door.authoritative = _is_authority()
				door.set_open((open_doors & (1 << index)) != 0)
			continue
		if data[at] == REFUGE_GIFT_TAG:
			if is_instance_valid(_refuge_survivors):
				_refuge_survivors.claimed_rooms |= int(data[at + 1])
			continue
		if data[at] == RUBBLE_GATE_TAG:
			if is_instance_valid(_rubble_gate):
				_rubble_gate.restore(true, int(data[at + 1]) - 10)
			continue
		if data[at] == LOST_ITEMS_TAG:
			if is_instance_valid(_lost_items):
				_lost_items.restore(int(data[at + 1]))
			continue
		if data[at] == LOST_DROP_TAG:
			if is_instance_valid(_lost_items):
				_lost_items.restore_drop(data[at + 1])
			continue
		if data[at] == PLAZA_PENDING_TAG:
			_horde_pending = int(data[at + 1])
			continue
		if data[at] == HOSE_PENDING_TAG:
			_hose_wave_pending = int(data[at + 1])
			continue
		if data[at] >= WASH_HIT_X and data[at] <= WASH_HIT_Z:
			if is_instance_valid(_press_king):
				_press_king.wash_origin[int(data[at]) - WASH_HIT_X] = data[at + 1]
			continue
		if data[at] == PRESS_KING_WASH_TAG:
			if is_instance_valid(_press_king):
				_press_king.apply_wash_progress(data[at + 1])
			continue
		if data[at] == FINALE_COUNT_TAG:
			_finale_remaining = int(data[at + 1])
			continue
		if data[at] <= -1000.0:
			var packed := data[at + 1]
			_rescue_attempts[-int(data[at]) - 1000] = {
				"peer": int(floor(packed / 1000.0)),
				"left": fmod(packed, 1000.0) / 999.0 * TOMATINA_RESCUE_TIME,
				"health": 0.0,
			}
			continue
		if data[at] < 0.0:
			if include_generator:
				_hose_users[-int(data[at]) - 1] = int(data[at + 1])
	_update_stage_objective()


# Live ownership travels with flow age so a delayed objective cannot undo a grab.
func apply_jet_holders(holders: Dictionary) -> void:
	_hose_users.assign(holders)
	# A close and reopen can arrive between two render ticks. Retain the last emitted jet.
	if not _is_authority() and not is_cinematic_active():
		for slot in _hose_visuals:
			var previous: Dictionary = _hose_visuals[slot]
			if previous.has("flow_path") and previous.get("flow_peer") != _hose_users.get(slot, -1):
				_begin_hose_release(previous.flow_peer, previous.flow_path, previous.flow_tip)
				previous.erase("flow_path")


func receive_refuge_reaction(survivor_id: int) -> void:
	if is_instance_valid(_refuge_survivors):
		_refuge_survivors.queue_reaction(survivor_id)


func receive_refuge_gift(survivor_id: int, count: int) -> void:
	if not is_instance_valid(_refuge_survivors) or survivor_id < 0 \
			or survivor_id >= _refuge_survivors.people.size() or count < 10 or count > 30:
		return
	_sauce_parts.note_burst(_refuge_survivors.people[survivor_id].talk_point())
	_refuge_survivors.show_gift(survivor_id, count)


## Send the entire fair, in authored order, before guests can interact.
## The active district only contains a filtered view of these dictionaries.
func fair_refill_offers() -> PackedByteArray:
	var offers := PackedByteArray()
	if is_instance_valid(_texas_fair):
		for station in _texas_fair.refill_stations:
			if not station.get("choice", false):
				offers.append(station.sauce)
	return offers


func apply_fair_refill_offers(offers: PackedByteArray) -> void:
	if not is_instance_valid(_texas_fair) or offers.size() != fair_refill_offers().size():
		return
	for sauce in offers:
		if not can_select_refill_sauce(sauce):
			return
	var index := 0
	for station in _texas_fair.refill_stations:
		if not station.get("choice", false):
			station.sauce = offers[index]
			index += 1


func _refresh_fair_stations() -> void:
	_refill_stations.clear()
	for station in _texas_fair.refill_stations:
		var sector: int = station.get("sector", FairSectors.at_position(station.position))
		if not stream_texas_fair_sectors or sector == _texas_fair.active_sector:
			_refill_stations.append(station)


func _attach_fair_guests() -> void:
	var shapes: Dictionary[Mesh, ConcavePolygonShape3D] = {}
	for view: MeshInstance3D in _texas_fair.art.find_children("FairGuest_*", "MeshInstance3D", true, false):
		var slot := String(view.name).get_slice("_", 1).to_int() - 1
		var index := _fair_guest_wall_start + slot
		var body := _victims.add_fair_guest(view, shapes, slot)
		_walls[index] = body
		_wall_indices[body.get_instance_id()] = index
		for face in FACES_PER_WALL:
			var address := index * FACES_PER_WALL + face + 1
			if _fair_guest_paint.has(address):
				body.restore_cells(face, _fair_guest_paint[address])
				_fair_guest_paint.erase(address)


func _detach_fair_guests() -> void:
	for slot in _texas_fair.guest_slots:
		var index := _fair_guest_wall_start + slot
		var body := _walls[index]
		if not is_instance_valid(body):
			continue
		for face in FACES_PER_WALL:
			if body.painted_face_cell_count(face) > 0:
				_fair_guest_paint[index * FACES_PER_WALL + face + 1] = body.snapshot_cells(face)
		_wall_indices.erase(body.get_instance_id())
		_walls[index] = null
	_victims.unload_fair_bodies()


func _request_fair_sector(peer: int, sector: int) -> void:
	if not _is_authority() or not _stage_input_enabled or not stream_texas_fair_sectors \
			or not is_instance_valid(_texas_fair) or _fair_pending_sector >= 0:
		return
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null or shooter.player.state != MayoPlayer.State.NORMAL \
			or _texas_fair.sector_door_near(shooter.player.global_position) != sector or sector < 0:
		return
	if sector == 4 and _texas_fair.missions != TexasFair.ALL_MISSIONS:
		return
	_prune_fair_door_votes()
	if _fair_door_votes.get(peer, -1) != sector:
		_fair_door_votes[peer] = sector
		_net.broadcast_fair_door_votes(_fair_sector_ticket, _fair_door_votes)
	for teammate: Shooter in _shooters.values():
		if teammate.player.state != MayoPlayer.State.DEAD \
				and _fair_door_votes.get(teammate.peer_id, -1) != sector:
			return
	_begin_fair_sector(sector)


func _begin_fair_sector(sector: int) -> void:
	_fair_sector_ready.clear()
	var ticket := _fair_sector_ticket + 1
	_net.broadcast_fair_sector_begin(ticket, sector)
	receive_fair_sector_begin(ticket, sector)


func _prune_fair_door_votes() -> void:
	var previous_size := _fair_door_votes.size()
	for peer in _fair_door_votes.keys():
		var shooter: Shooter = _shooters.get(peer)
		if shooter == null or shooter.player.state != MayoPlayer.State.NORMAL \
				or (_fair_door_votes[peer] == 4 and _texas_fair.missions != TexasFair.ALL_MISSIONS) \
				or _texas_fair.sector_door_near(shooter.player.global_position) != _fair_door_votes[peer]:
			_fair_door_votes.erase(peer)
	if _fair_door_votes.size() != previous_size:
		_net.broadcast_fair_door_votes(_fair_sector_ticket, _fair_door_votes)


func receive_fair_door_votes(ticket: int, votes: Dictionary) -> void:
	if ticket == _fair_sector_ticket and _fair_pending_sector < 0:
		_fair_door_votes.assign(votes)


func receive_fair_sector_begin(ticket: int, sector: int) -> void:
	if is_instance_valid(_tomatina_sectors):
		_tomatina_sectors.receive_begin(ticket, sector)
		return
	if not stream_texas_fair_sectors or not is_instance_valid(_texas_fair) \
			or ticket <= _fair_sector_ticket or sector < 0 or sector >= FairSectors.NAMES.size():
		return
	_fair_sector_ticket = ticket
	_fair_door_votes.clear()
	_fair_pending_sector = sector
	set_gameplay_input_enabled(false)
	fair_missions_changed.emit()
	if DisplayServer.get_name() != "headless":
		var layer := CanvasLayer.new()
		layer.layer = 90
		add_child(layer)
		_fair_sector_cover = ColorRect.new()
		_fair_sector_cover.color = Color.BLACK
		_fair_sector_cover.modulate.a = 0.0
		_fair_sector_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fair_sector_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_fair_sector_cover)
		var fade := create_tween()
		fade.tween_property(_fair_sector_cover, "modulate:a", 1.0, .22)
		await fade.finished
	await get_tree().process_frame
	var packed := await _texas_fair.prepare_sector(sector)
	if _fair_pending_sector != sector or ticket != _fair_sector_ticket:
		return
	_fair_sector_scene = packed
	if _is_authority():
		note_fair_sector_ready(_local.peer_id, ticket, packed != null)
		var deadline := Time.get_ticks_msec() + 30000
		while _fair_pending_sector == sector and ticket == _fair_sector_ticket:
			if _fair_sector_result(ticket, Time.get_ticks_msec() >= deadline):
				break
			await get_tree().process_frame
	else:
		_net.report_fair_sector_ready(ticket, packed != null)


func note_fair_sector_ready(peer: int, ticket: int, loaded: bool) -> void:
	if is_instance_valid(_tomatina_sectors):
		_tomatina_sectors.note_ready(peer, ticket, loaded)
		return
	if _is_authority() and ticket == _fair_sector_ticket and _fair_pending_sector >= 0 and _shooters.has(peer):
		_fair_sector_ready[peer] = loaded


func _fair_sector_result(ticket: int, timed_out: bool) -> bool:
	var success := not timed_out
	var waiting := false
	for peer: int in _shooters:
		if _fair_sector_ready.has(peer):
			success = success and _fair_sector_ready[peer]
		else:
			waiting = true
	if success and waiting:
		return false
	if _fair_debug_reset_on_return >= 0:
		if success:
			_commit_fair_state(_texas_fair.debug_mission_state(_fair_debug_reset_on_return, false))
		_fair_debug_reset_on_return = -1
	_net.broadcast_fair_sector_finish(ticket, success)
	receive_fair_sector_finish(ticket, success)
	return true


func receive_fair_sector_finish(ticket: int, loaded: bool) -> void:
	if is_instance_valid(_tomatina_sectors):
		_tomatina_sectors.receive_finish(ticket, loaded)
		return
	if ticket != _fair_sector_ticket or _fair_pending_sector < 0:
		return
	var target := _fair_pending_sector
	if loaded and _fair_sector_scene != null:
		var previous := _texas_fair.active_sector
		_detach_fair_guests()
		_texas_fair.change_sector(target, _fair_sector_scene)
		_attach_fair_guests()
		_refresh_fair_stations()
		_texas_encounters.refresh_sector()
		for shooter: Shooter in _shooters.values():
			var player := shooter.player
			# Discard pending corrections and movement from the previous district.
			player.teleport_to(FairSectors.arrival(target, previous, shooter.spawn_slot))
			var inward := FairSectors.inside(target, previous)
			shooter.aim_yaw = atan2(-inward.x, -inward.z)
			shooter.aim_pitch = 0.0
			player.rotation.y = shooter.aim_yaw
		_update_camera()
		_update_stage_objective()
	_fair_sector_scene = null
	if is_instance_valid(_fair_sector_cover):
		var fade := create_tween()
		fade.tween_property(_fair_sector_cover, "modulate:a", 0.0, .24)
		await fade.finished
		_fair_sector_cover.get_parent().queue_free()
		_fair_sector_cover = null
	_fair_pending_sector = -1
	set_gameplay_input_enabled(true)
	if loaded and is_instance_valid(_texas_fair):
		_texas_fair.objectives.arrived()
	fair_missions_changed.emit()


func texas_fair_state() -> Vector3i:
	if not is_instance_valid(_texas_fair):
		return Vector3i.ZERO
	return _texas_fair.progress_state()


func apply_texas_fair_state(state: Vector3i, restoring := false) -> void:
	if is_instance_valid(_texas_fair):
		var reports := _texas_fair.missions
		var pending := _texas_fair.pending_mission
		var previous := _texas_fair.objectives.bits
		_texas_fair.apply_state(state.x, state.y, state.z)
		_texas_fair.objectives.play_change(self, previous, pending, restoring or reports != _texas_fair.missions)
		if _fair_board != null and _fair_board.visible:
			_fair_board.refresh()
		_update_stage_objective()
		if reports != _texas_fair.missions:
			fair_missions_changed.emit()


func _perform_texas_fair_action(peer: int, target: int) -> void:
	if not _is_authority() or not _stage_input_enabled or _stage_clear_emitted \
			or not is_instance_valid(_texas_fair):
		return
	var shooter: Shooter = _shooters.get(peer)
	if shooter == null or shooter.player.state != MayoPlayer.State.NORMAL:
		return
	var objectives := _texas_fair.objectives
	if target >= TexasFair.TARGETS.size():
		if objectives.near_action(shooter.player.global_position) != target:
			return
	elif not _texas_fair.target_available(target) or not objectives.can_use(target):
		return
	if not objectives.in_reach(target, shooter.player.global_position):
		return
	var at := objectives.action_point(target, shooter.player.global_position)
	if not _fair_unobstructed(shooter, at):
		return
	if target >= TexasFair.EXTRACTION:
		objectives.interact(self, target, peer)
		return
	var state := texas_fair_state()
	if target < TexasFair.MISSION_COUNT:
		state = TexasFair.Objectives.snapshot(_texas_fair.missions, target, _texas_fair.searched, objectives.bits,
			objectives.stock)
	else:
		# The kitchen tins are reusable. Only stadium concessions are shared loot.
		var sauce := int([2, 0, 1, 0][target - 3])
		if shooter.sauce >= 0.999 and shooter.sauce_kind == STATION_SAUCES[sauce]:
			return
		apply_refill(peer, sauce)
		if _net.is_online():
			_net.broadcast_refill(peer, sauce)
		if target == TexasFair.HUB_SUPPLY:
			return
		state.y |= 1 << (target - 3)
	_commit_fair_state(state)


func _use_fair_shelter(shooter: Shooter, kind: String, id: int) -> void:
	if not is_instance_valid(_texas_fair) or _stage_clear_emitted or _fair_pending_sector >= 0 \
			or shooter.player.state != MayoPlayer.State.NORMAL or shooter.player.health <= 0.:
		return
	if kind == "fair_stew":
		# Health travels in the normal player snapshot. No refill or shared
		# objective event, even when a report is pending.
		if id == 0 and shooter.player.health < shooter.player.max_health and _fair_stew_in_reach(shooter):
			shooter.player.heal_to_full()
		return
	if id < 0 or id != _texas_fair.pending_mission or not _fair_team_in_shelter() \
			or not _texas_fair.board_in_reach(shooter.player.global_position):
		return
	var board := _texas_fair._refuge_interior.to_global(TexasFair.FAIR_REFUGE.BOARD_CENTER)
	if not _fair_unobstructed(shooter, board):
		return
	_commit_fair_state(TexasFair.Objectives.snapshot(_texas_fair.missions | (1 << id), -1,
		_texas_fair.searched, _texas_fair.objectives.bits, _texas_fair.objectives.stock))


func _commit_fair_state(state: Vector3i) -> void:
	apply_texas_fair_state(state)
	if _net.is_online():
		_net.broadcast_texas_fair_state(state)


func perform_context_action(peer: int, kind: String, target_id: int) -> void:
	if kind == "debug_refuge":
		debug_skip_to_refuge(peer, target_id)
		return
	if kind == "debug_fair_on" or kind == "debug_fair_off":
		debug_set_texas_mission(peer, target_id, kind == "debug_fair_on")
		return
	if kind == "fair_sector":
		_request_fair_sector(peer, target_id)
		return
	if kind == "texas_fair":
		_perform_texas_fair_action(peer, target_id)
		return
	if not _is_authority() or not _shooters.has(peer):
		return
	if kind == "loot_cancel" or kind == "loot_finish":
		var attempt: Dictionary = _loot_attempts.get(peer, {})
		if not attempt.is_empty() and int(attempt.body) == target_id:
			if kind == "loot_cancel":
				_loot_attempts.erase(peer)
			else:
				attempt.finished = true
		return
	if not _stage_input_enabled or is_cinematic_active():
		return
	var shooter: Shooter = _shooters[peer]
	if kind == "fair_stew" or kind == "fair_report":
		_use_fair_shelter(shooter, kind, target_id)
		return
	if kind == "loot":
		if map_kind == MapKind.TOMATINA and searching_peer(target_id) != 0:
			return
		if not _loot_attempts.has(peer) and not _rescue_attempts.has(peer):
			var hold := _new_loot_hold(shooter, target_id)
			if _loot_hold_valid(shooter, hold):
				_loot_attempts[peer] = hold
		return
	if kind == "floor_item" and not is_instance_valid(play_support):
		# 텍사스 축제: 방장이 아는 조준 각도는 늦을 수 있어 손 닿는 거리와 가림만 본다.
		if shooter.player.state == MayoPlayer.State.NORMAL and is_instance_valid(_floor_items) \
				and _floor_items.in_reach(shooter.player.global_position).has(target_id) \
				and _floor_item_visible(shooter, target_id, false):
			_pick_floor_item(shooter, target_id)
		return
	if kind == "pickup" and is_instance_valid(_texas_fair):
		if shooter.player.state == MayoPlayer.State.NORMAL and target_id >= 0 and target_id < 1000000 \
				and _healing_tomatoes.has(target_id) \
				and _fair_pickup_visible(shooter, _healing_tomatoes[target_id].node.global_position, false):
			_pick_healing_tomato(shooter, target_id)
		return
	if not is_instance_valid(play_support):
		return
	if kind == "lost_return":
		if not is_instance_valid(_refuge_survivors) or not is_instance_valid(_lost_items) \
				or not _lost_items.wants_return(target_id, peer) or shooter.player.state != MayoPlayer.State.NORMAL:
			return
		var lost_owner := _refuge_survivors.people[target_id]
		var owner_at := lost_owner.talk_point()
		if not lost_owner.in_reach(shooter.player.global_position) \
				or not _tomatina_static_hit(player_eye_position(shooter), owner_at).is_empty():
			return
		_sauce_parts.grant_coins(_lost_items.hand_over(peer), owner_at)
		return
	if kind == "survivor":
		if not is_instance_valid(_refuge_survivors) or not _refuge_survivors.offers_gift(target_id) \
				or shooter.player.state != MayoPlayer.State.NORMAL:
			return
		var survivor := _refuge_survivors.people[target_id]
		var at := survivor.talk_point()
		# The client selects in the view it pressed E in. Validate reach and cover
		# here, since the server may still have the previous mouse angle.
		if not survivor.in_reach(shooter.player.global_position) \
				or not _tomatina_static_hit(player_eye_position(shooter), at).is_empty():
			return
		var gift := _refuge_survivors.claim_gift(target_id)
		_sauce_parts.grant_coins(gift, at, peer)
		if shooter == _local:
			receive_refuge_gift(target_id, gift)
		else:
			_net.send_refuge_gift(peer, target_id, gift)
		return
	var valid := false
	for candidate in play_support.context_candidates(shooter):
		if candidate.kind == kind and int(candidate.id) == target_id:
			valid = true
			break
	if not valid:
		return
	match kind:
		"van_rescue":
			if is_instance_valid(_truck_rescue):
				_truck_rescue.open(target_id)
		"ambush_truck":
			_spring_ambush_truck(target_id, shooter.player)
		"lost_item":
			if is_instance_valid(_lost_items):
				_lost_items.pick(target_id, peer)
		"floor_item":
			_pick_floor_item(shooter, target_id)
		"rescue":
			if not _rescue_attempts.has(peer):
				_rescue_attempts[peer] = {"peer": target_id, "left": TOMATINA_RESCUE_TIME,
					"health": shooter.player.health, "position": shooter.player.global_position}
		"truck":
			_try_truck_exit(shooter)
		"generator":
			_start_finale(shooter.player)
		"hose":
			_toggle_fire_hose(shooter)
		"refuge_door":
			if is_instance_valid(_tomatina_sectors):
				_tomatina_sectors.use_door(target_id, shooter.player)
			else:
				_refuge_doors[target_id].try_toggle()
		"shower":
			_apply_refuge_shower(peer, target_id)
			_pending_splats.append_array(PackedInt32Array([SPLAT_BODY_WASH, peer, target_id, 0]))
		"refill":
			refill_for(peer, STATION_SAUCE_HERE)
		"range_sauce":
			refill_for(peer, target_id)
		"range_part":
			buy_or_equip_sauce_part(peer, target_id)
		"range_tomato", "crate_tomato":
			var loose := kind == "crate_tomato"
			if not loose and not practice_range:
				return
			var tomato_slots := item_slots(peer)
			var free_slot := tomato_slots.find(0, 1)
			if free_slot < 0:
				return
			var at := PracticeRange.TOMATO_SPOT
			if loose:
				var source := _refill_stations[target_id]
				at = source.position
				_consume_tomatina_supply_drop(source)
			_record_motion_event(peer, 1, at)
			if not _held_tomatoes.has(peer) or not is_instance_valid(_held_tomatoes[peer]):
				_held_tomatoes[peer] = _make_healing_tomato(at)
			tomato_slots[free_slot] = 1
			_item_selected[peer] = free_slot
			_play_item_pickup(peer)
			shooter.firing = false
			shooter.fire_hold = 0.0
		"pickup":
			_pick_healing_tomato(shooter, target_id)


func _pick_healing_tomato(shooter: Shooter, target_id: int) -> void:
	if not _healing_tomatoes.has(target_id):
		return
	var peer := shooter.peer_id
	var slots := item_slots(peer)
	var empty := slots.find(0, 1)
	if empty < 0:
		return
	var node: MeshInstance3D = _healing_tomatoes[target_id].node
	_record_motion_event(peer, 1, node.global_position)
	if _held_tomatoes.has(peer):
		node.queue_free()
	else:
		set_tomatina_tomato_pickup_visual(node, false)
		_held_tomatoes[peer] = node
	slots[empty] = 1
	_item_selected[peer] = empty
	_healing_tomatoes.erase(target_id)
	_play_item_pickup(peer)
	shooter.firing = false
	shooter.fire_hold = 0.0


func _cancel_local_tomato_charge() -> void:
	if _local != null and _tomato_charge_started.has(_local.peer_id):
		_request_tomato_action(CANCEL_TOMATO_CHARGE_ACTION)


func _request_tomato_action(action: int) -> void:
	if not _is_authority() and _local != null:
		if action == 3:
			if not _tomato_charge_started.has(_local.peer_id):
				_tomato_charge_started[_local.peer_id] = Time.get_ticks_msec()
		elif action == 1 or action == 2 or action == 4 or action == 5 or action == CANCEL_TOMATO_CHARGE_ACTION or action >= 10:
			_tomato_charge_started.erase(_local.peer_id)
	if _is_authority():
		tomato_action(_local.peer_id, action)
	elif is_instance_valid(_net):
		_net.request_tomato_action(action)


func _empty_handed(peer: int) -> bool:
	if _hose_slot_of(peer) >= 0:
		return false
	var slot := selected_item_slot(peer)
	return item_slots(peer)[slot] == 0 if slot > 0 else not has_sauce_bottle(peer)


func _can_jab(shooter: Shooter) -> bool:
	var motion = shooter.procedural_motion
	return shooter.player.state == MayoPlayer.State.NORMAL and shooter.player.wipe_timer <= 0.0 \
		and _empty_handed(shooter.peer_id) and _item_throw_time.get(shooter.peer_id, 0.0) <= 0.0 \
		and (not is_instance_valid(motion) or (motion.reach_left <= 0.0 and motion.eat_left <= 0.0))


func _advance_jab(shooter: Shooter, delta: float, authoritative: bool) -> void:
	var jab := shooter.jab
	if jab.age >= Jab.DURATION:
		return
	jab.age = minf(jab.age + delta, Jab.DURATION)
	if not _stage_input_enabled or is_cinematic_active() or not _can_jab(shooter):
		jab.cancelled = true
	if jab.cancelled or jab.resolved or jab.age < Jab.CONTACT or not authoritative:
		return
	jab.resolved = true
	var eye := player_eye_position(shooter)
	var aim := _aim_basis(shooter)
	var query := PhysicsRayQueryParameters3D.create(eye, eye, GAMEPLAY_RAY_MASK)
	query.exclude = sauce_self_exclusions(shooter)
	query.collide_with_areas = true
	# Centre first. A small margin around the reticle also catches rounded capsules.
	for offset in [Vector3.ZERO, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.UP]:
		query.to = eye + aim * (Vector3.FORWARD * Jab.REACH + offset * 0.18)
		var hit := cast_sauce_ray(get_world_3d().direct_space_state, query)
		if hit.is_empty():
			continue
		if hit.collider is MayoPlayer:
			var other := hit.collider as MayoPlayer
			if not embedded or other == _local.player:
				other.knock_down_from(shooter.player.global_position)
			return
		if _can_be_jabbed(hit.collider as MayoEnemy):
			if not embedded or shooter == _local:
				_jab_enemy(shooter, hit.collider, hit.position)
			return
		break
	if not embedded or shooter == _local:
		var close := _jab_body_ahead(shooter)
		if close != null:
			_jab_enemy(shooter, close, close.global_position)


func _can_be_jabbed(enemy: MayoEnemy) -> bool:
	return enemy != null and enemy.is_alive() and not enemy.vanished and not enemy.hidden_in_breakout \
		and enemy.kind != MayoEnemy.EnemyKind.TOMATO_BALL


## 눈에서 뻗은 선이 놓치는, 바로 앞에 선 적. 토마토는 눈보다 1.4 m 넘게 낮아서 붙어 서 있어도 짧은 선이
## 그 위로 지나갔다: 캐릭터 1~3은 어떤 각도로도 맞히지 못했다. 몸 앞을 발치에서 눈높이까지 훑어 가장
## 가까운 적을 고른다. 보스는 눈높이에 몸이 있고 맞은 자리를 따지므로 선으로만 맞힌다.
func _jab_body_ahead(shooter: Shooter) -> MayoEnemy:
	if effective_aim_pitch(shooter) > Jab.CLOSE_PITCH_LIMIT:
		return null
	var origin := shooter.player.global_position
	var feet := origin.y - MayoPlayer.CAPSULE_HEIGHT * 0.5
	var eye := player_eye_position(shooter).y
	var depth := MayoPlayer.CAPSULE_RADIUS * float(PLAYER_CHARACTER_SIZE_MULTIPLIERS[shooter.character_index]) \
		+ Jab.CLOSE_GAP
	var facing := Basis(Vector3.UP, shooter.aim_yaw + shooter.stream_recoil_yaw)
	var space := BoxShape3D.new()
	space.size = Vector3(Jab.CLOSE_WIDTH, eye - feet + 0.2, depth)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = space
	query.transform = Transform3D(facing, Vector3(origin.x, (eye + feet - 0.2) * 0.5, origin.z)
		+ facing * Vector3.FORWARD * depth * 0.5)
	query.collision_mask = 1
	query.exclude = sauce_self_exclusions(shooter)
	var nearest: MayoEnemy
	var nearest_gap := INF
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var enemy := hit.collider as MayoEnemy
		if not _can_be_jabbed(enemy) or enemy is PressKing:
			continue
		var at := enemy.global_position
		var gap := Vector2(at.x - origin.x, at.z - origin.z).length() - enemy.radius
		if gap < nearest_gap and _tomatina_static_hit(Vector3(origin.x, at.y, origin.z), at).is_empty():
			nearest = enemy
			nearest_gap = gap
	return nearest


func _jab_enemy(shooter: Shooter, enemy: MayoEnemy, at: Vector3) -> void:
	if not enemy.is_alive() or enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL:
		return
	_credit_hit(enemy, shooter)
	var before := enemy._flinch_crossed
	if enemy is PressKing:
		enemy.take_aimed_sauce_hit(at, Jab.DAMAGE)
	else:
		enemy.take_sauce_hit(shooter.player.global_position, Jab.DAMAGE)
		enemy.take_blast(shooter.player.global_position, Jab.KNOCKBACK_SPEED)
	_confirm_server_contact(shooter)
	if not enemy.is_alive():
		_broadcast_enemy_shake(enemy, kill_shake_degrees, kill_shake_seconds, 2)
		_finish_tomato_kill(enemy, shooter)
	elif enemy._flinch_crossed > before:
		_broadcast_enemy_shake(enemy, flinch_shake_degrees, flinch_shake_seconds, 1)


func tomato_action(peer: int, action: int) -> void:
	if not _is_authority() or not _shooters.has(peer):
		return
	if action == CANCEL_TOMATO_CHARGE_ACTION:
		_tomato_charge_started.erase(peer)
		return
	if not _stage_input_enabled or is_cinematic_active():
		return
	var shooter: Shooter = _shooters[peer]
	var player := shooter.player
	if action == 7 and map_kind == MapKind.TOMATINA and player.state == MayoPlayer.State.DEAD and player.state_time() >= 5.0:
		player.finish_respawn(_tomatina_respawn_position(shooter.spawn_slot))
		_clear_respawn_visor(shooter)
		return
	if player.state != MayoPlayer.State.NORMAL:
		_tomato_charge_started.erase(peer)
		return
	if action == JAB_ACTION:
		if shooter.jab.age >= Jab.DURATION and _can_jab(shooter):
			shooter.jab.start(shooter.jab.serial + 1)
			_record_motion_event(peer, Jab.MOTION_LEFT + shooter.jab.arm(), player.global_position)
		return
	if action == ESCAPE_SHOVE_ACTION:
		_escape_shove(shooter)
		return
	if action == 0 and map_kind == MapKind.TOMATINA:
		if _start_tomatina_rescue(shooter):
			return
		if _try_truck_exit(shooter):
			return
		if not _horde_spawned and TomatinaMap.in_rect(_siren_zone, player.global_position):
			_start_finale(player)
			return
		if _hose_slot_of(peer) >= 0 or (_hose_ready() and _hose_slot(player.global_position) >= 0):
			_toggle_fire_hose(shooter)
			return
		var room := _refuge_shower_in_reach(player.global_position)
		if room >= 0:
			_apply_refuge_shower(peer, room)
			_pending_splats.append_array(PackedInt32Array([SPLAT_BODY_WASH, peer, room, 0]))
			return
	var slots := item_slots(peer)
	# Resolve wheel steps against the latest authoritative slot, even when
	# several reliable requests arrive before the next state update.
	if action == 4 or action == 5:
		var step := -1 if action == 4 else 1
		action = 10 + posmod(selected_item_slot(peer) + step, 5)
	if action >= 10 and action <= 14:
		_tomato_charge_started.erase(peer)
		_item_selected[peer] = action - 10
		shooter.firing = false
		shooter.fire_hold = 0.0
		return
	if action == PUT_DOWN_ITEM_ACTION:
		var held_slot := selected_item_slot(peer)
		if held_slot > 0 and LuxuryItems.is_item(int(slots[held_slot])) and is_instance_valid(_floor_items):
			var forward := -_aim_basis(shooter).z
			forward.y = 0.0
			var spot := _clear_spot(player, forward.normalized() * 0.9 if forward.length_squared() > 0.0001 else Vector3.ZERO)
			_floor_items.drop(int(slots[held_slot]), spot, [player.get_rid()])
			slots[held_slot] = 0
			_record_motion_event(peer, 4, spot)
		return
	if action == 0:
		if is_instance_valid(_texas_fair):
			var target := _fair_tomato_target(shooter)
			if target >= 0:
				_pick_healing_tomato(shooter, target)
			return
		if slots.find(0, 1) < 0:
			return
		var nearest := -1
		var distance := 2.5 * 2.5
		for id in _healing_tomatoes:
			var gap: float = player.global_position.distance_squared_to(_healing_tomatoes[id].node.global_position)
			if gap < distance:
				var at: Vector3 = _healing_tomatoes[id].node.global_position
				var query := PhysicsRayQueryParameters3D.create(
					player.global_position + Vector3.UP * 0.6, at, 1)
				query.exclude = [player.get_rid()]
				var hit := get_world_3d().direct_space_state.intersect_ray(query)
				if not hit.is_empty() and hit.position.distance_to(at) > 0.5:
					continue
				distance = gap
				nearest = id
		if nearest >= 0:
			_pick_healing_tomato(shooter, nearest)
		return
	if not _held_tomatoes.has(peer) or selected_item_slot(peer) == 0 or slots[selected_item_slot(peer)] != 1:
		return
	if action == 3:
		if not _tomato_charge_started.has(peer):
			_tomato_charge_started[peer] = Time.get_ticks_msec()
		return
	if action == 2:
		_tomato_charge_started.erase(peer)
		if player.health >= player.max_health:
			return
		_record_motion_event(peer, 3, player.global_position)
		if is_instance_valid(shooter.procedural_motion):
			shooter.procedural_motion.eat_left = 0.48
		player.health = minf(player.max_health, player.health + healing_tomato_amount)
		slots[selected_item_slot(peer)] = 0
	elif action == 1 and _tomato_charge_started.has(peer):
		var charge := tomato_charge_fraction(peer)
		# 놓는 순간의 힘으로 발사 위치를 계산한다.
		var throw_from := thrown_tomato_origin(shooter)
		_tomato_charge_started.erase(peer)
		var direction := -_aim_basis(shooter).z
		var node := _make_healing_tomato(throw_from)
		node.hide()
		slots[selected_item_slot(peer)] = 0
		_item_throw_time[peer] = 0.3
		shooter.throwing_drink = false
		_record_motion_event(peer, 2, player.global_position)
		# Lock aim and power on input. Flight starts when the wrist comes forward.
		_thrown_tomatoes[_next_thrown_tomato] = {"node":node,"velocity":direction * lerpf(8.0, 25.0, charge) + Vector3.UP * lerpf(1.0, 3.0, charge),"owner":peer,"age":-TOMATO_HAND_RELEASE}
		_next_thrown_tomato += 1


func _advance_thrown_tomatoes(delta: float) -> void:
	for id in _thrown_tomatoes.keys():
		var entry: Dictionary = _thrown_tomatoes[id]
		if entry.has("ground_hit"):
			entry.fuse -= delta
			if entry.fuse <= 0.00001:
				_explode_thrown_tomato(entry.ground_hit, _shooters.get(entry.owner))
				entry.node.queue_free()
				_thrown_tomatoes.erase(id)
			continue
		entry.age += delta
		if entry.age < 0.0:
			continue
		entry.node.show()
		if entry.age > THROWN_TOMATO_MAX_FLIGHT:
			entry.node.queue_free()
			_thrown_tomatoes.erase(id)
			continue
		var start: Vector3 = entry.node.global_position
		var flight_step := minf(delta, entry.age)
		entry.velocity += Vector3.DOWN * 9.8 * flight_step
		var end: Vector3 = start + entry.velocity * flight_step
		var query := PhysicsRayQueryParameters3D.create(start, end, GAMEPLAY_RAY_MASK)
		if _shooters.has(entry.owner):
			query.exclude = [_shooters[entry.owner].player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var thrower: Shooter = _shooters.get(entry.owner)
		if not hit.is_empty() and hit.collider is MayoPlayer and _stains_players_here(thrower):
			var stains_from := _pending_splats.size()
			var victim := hit.collider as MayoPlayer
			_record_body_splat(victim, hit.position, hit.normal, ContaminationGrid.KIND_KETCHUP)
			if victim.visor != null:
				for i in 12:
					_record_visor_splat(victim, victim.visor.to_global(Vector3(
						_healing_rng.randf_range(-0.5,0.5), _healing_rng.randf_range(-0.4,0.4), -1)), ContaminationGrid.KIND_KETCHUP)
			_share_player_stains(stains_from, thrower)
		if hit.is_empty():
			entry.node.global_position = end
			continue
		# **It goes off where it lands, at once** -- floor, wall or body. The
		# throw is the whole warning.
		var point: Vector3 = hit.position
		_explode_thrown_tomato(point + (hit.normal as Vector3) * 0.05, _shooters.get(entry.owner))
		entry.node.queue_free()
		_thrown_tomatoes.erase(id)


func _tomato_blast_reaches(at: Vector3, body: PhysicsBody3D) -> bool:
	return _tomatina_static_hit(at + Vector3.UP * 0.12, body.global_position).is_empty()


func _tomatina_static_hit(from: Vector3, to: Vector3, layer_mask := 1) -> Dictionary:
	if from.is_equal_approx(to):
		return {}
	_tomatina_static_ray.from = from
	_tomatina_static_ray.to = to
	_tomatina_static_ray.collision_mask = layer_mask
	_tomatina_static_ray.exclude = []
	return _static_body_on_ray(get_world_3d().direct_space_state, _tomatina_static_ray)


func _static_body_on_ray(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		include_corpses := false) -> Dictionary:
	while true:
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.collider is StaticBody3D:
			return hit
		if include_corpses:
			var enemy := hit.collider as MayoEnemy
			if enemy != null and not enemy.is_alive():
				return hit
		var ignored := query.exclude
		ignored.append(hit.rid)
		query.exclude = ignored
	return {}


func _explode_thrown_tomato(at: Vector3, owner: Shooter) -> void:
	var radius := thrown_tomato_splash_radius
	show_tomato_blast(at, radius)
	_cut_cheese_by_blast(at + Vector3.UP * 0.12, radius)
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tomato_blast(at, radius)
	_spit_puddle(at, radius)
	_splash_enemies(at, radius, thrown_tomato_damage, owner, null, true)
	# Friend or foe: whoever is standing in it, the thrower's own party included.
	var stains_from := _pending_splats.size()
	_blast_players(at, radius, thrown_tomato_player_damage, 0.0,
		ContaminationGrid.KIND_KETCHUP if _stains_players_here(owner) else -1)
	_share_player_stains(stains_from, owner)


## 박격포의 착탄: 던진 토마토처럼 터진다 -- 같은 번쩍임과 흔들림, 아군도 가리지 않는다.
## 반경은 토마토의 `MORTAR_RADIUS_SHARE`배, 피해는 얼마나 채워 쐈는가(`charge`)에 따라
## `SauceParts.mortar_damage`다. 폭발과 자국에는 발사할 때의 소스가 쓰인다. 방장만 부른다.
func _explode_lob_cap(at: Vector3, owner: Shooter, sauce: int, charge := 1.0) -> void:
	var radius := thrown_tomato_splash_radius * SauceParts.MORTAR_RADIUS_SHARE
	var damage := SauceParts.mortar_damage(charge)
	show_tomato_blast(at, radius, sauce)
	_cut_cheese_by_blast(at, radius)
	if is_instance_valid(_net) and _net.is_online() and _net.is_server():
		_net.broadcast_tomato_blast(at, radius, sauce)
	_splash_enemies(at, radius, damage, owner, null, true, sauce)
	var stains_from := _pending_splats.size()
	_blast_players(at, radius, thrown_tomato_player_damage * damage / maxf(thrown_tomato_damage, 0.001),
		0.0, sauce if _stains_players_here(owner) else -1)
	_share_player_stains(stains_from, owner)
	for index in 12:
		var angle := TAU * float(index) / 12.0
		var foot := Vector3(at.x, 0.14, at.z) + Vector3(cos(angle), 0.0, sin(angle)) \
			* radius * (0.35 if index % 2 == 0 else 0.75)
		if _tomatina_static_hit(at, foot).is_empty():
			_record_floor_splat(owner, owner.burst_index, foot, sauce)


var _blast_marker_pool: Array[MeshInstance3D] = []
const BLAST_EFFECT_POOL_LIMIT := 12
var _blast_effects: Array[Node3D] = []
var _blast_hits: Array[Node3D] = []
var _blast_material: StandardMaterial3D
var _blast_sphere: SphereMesh
var _blast_hit_sphere: SphereMesh
var _blast_ring: TorusMesh


func _prepare_tomatina_blast_effects() -> void:
	if _blast_material != null:
		return
	_blast_material = StandardMaterial3D.new()
	_blast_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blast_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blast_material.albedo_color = Color(1.0, 0.36, 0.08, 0.82)
	_blast_sphere = SphereMesh.new()
	_blast_sphere.radial_segments = 12
	_blast_sphere.rings = 6
	_blast_hit_sphere = SphereMesh.new()
	_blast_hit_sphere.radial_segments = 10
	_blast_hit_sphere.rings = 5
	_blast_ring = TorusMesh.new()
	_blast_ring.inner_radius = 0.92
	_blast_ring.outer_radius = 1.0
	_blast_ring.rings = 32
	_blast_ring.ring_segments = 5
	_tomato_blast_sound = TOMATO_BLAST_SOUND
	if _warning_sound == null:
		_warning_sound = _placeholder_tone(220.0, 0.50)
	for _index in 4:
		_blast_effects.append(_make_blast_effect())
		_blast_hits.append(_make_blast_hit())


func _blast_mesh(mesh: Mesh, tint: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = tint
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual


func _make_blast_hit() -> MeshInstance3D:
	var flash := _blast_mesh(_blast_hit_sphere, _blast_material.duplicate())
	flash.name = "BlastHitFlash"
	flash.hide()
	add_child(flash)
	return flash


func _make_blast_effect() -> Node3D:
	var effect := Node3D.new()
	effect.name = "TomatoBlast"
	var tint := _blast_material.duplicate()
	effect.add_child(_blast_mesh(_blast_sphere, tint))
	var shock := _blast_mesh(_blast_ring, tint)
	shock.position.y = 0.08
	effect.add_child(shock)
	effect.hide()
	add_child(effect)
	return effect


func _release_blast_effect(effect: Node3D, pool: Array[Node3D]) -> void:
	effect.hide()
	if pool.size() < BLAST_EFFECT_POOL_LIMIT:
		pool.append(effect)
	else:
		effect.queue_free()


func _pulse_blast_radius(at: Vector3, radius: float, duration: float, color: Color) -> void:
	var marker: MeshInstance3D
	if _blast_marker_pool.is_empty():
		marker = MeshInstance3D.new()
		marker.name = "TomatoFuseWarning"
		marker.mesh = TorusMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		marker.material_override = material
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.scale.y = 0.25
		add_child(marker)
	else:
		marker = _blast_marker_pool.pop_back()
	var ring := marker.mesh as TorusMesh
	ring.rings = 40
	ring.ring_segments = 6
	ring.inner_radius = radius - 0.12
	ring.outer_radius = radius
	var tint := marker.material_override as StandardMaterial3D
	tint.albedo_color = color
	marker.global_position = at + Vector3.UP * 0.04
	marker.show()
	var pulse := create_tween()
	for index in 3:
		pulse.tween_property(tint, "albedo_color:a", 0.22, duration / 6.0)
		pulse.tween_property(tint, "albedo_color:a", 1.0, duration / 6.0)
	pulse.tween_callback(func():
		if _blast_marker_pool.size() < 12:
			marker.hide()
			_blast_marker_pool.append(marker)
		else:
			marker.queue_free())


func show_tomato_blast(at: Vector3, radius: float, sauce := -1) -> void:
	_shake_from_blast(at, radius)
	_blast_fragments(at, radius, sauce)
	if sauce < 0:
		_leave_debris(at, 0.48, TomatoVisuals.TOMATO)
	_prepare_tomatina_blast_effects()
	if not muted:
		# Sauce-colored blasts are mortar impacts, including their remote replay.
		var gain_db := 8.0 + (LOUD_COMBAT_SFX_GAIN_DB if sauce >= 0 else 0.0)
		_play_contact_accent(_tomato_blast_sound, at, _feel_rng.randf_range(0.94, 1.06), gain_db)
	var effect: Node3D = _blast_effects.pop_back() if not _blast_effects.is_empty() else _make_blast_effect()
	var flash := effect.get_child(0) as MeshInstance3D
	var shock := effect.get_child(1) as MeshInstance3D
	var tint := flash.material_override as StandardMaterial3D
	var color := SAUCE_TINTS[sauce] if sauce >= 0 else _blast_material.albedo_color
	tint.albedo_color = Color(color, 0.82)
	flash.scale = Vector3.ONE
	shock.scale = Vector3(0.3, 0.35, 0.3)
	effect.global_position = at
	effect.show()
	var fade := create_tween().set_parallel()
	fade.tween_property(flash, "scale", Vector3.ONE * minf(radius * 0.62, 3.1), 0.18)
	fade.tween_property(shock, "scale", Vector3(radius, 0.35, radius), 0.24)
	fade.tween_property(tint, "albedo_color:a", 0.0, 0.24)
	fade.chain().tween_callback(_release_blast_effect.bind(effect, _blast_effects))


var _item_slots: Dictionary = {}
var _item_selected: Dictionary = {}
var _item_throw_time: Dictionary = {}


func item_slots(peer: int) -> Array:
	if not _item_slots.has(peer):
		_item_slots[peer] = [2,0,0,0,0]
	return _item_slots[peer]


func _play_item_pickup(peer: int) -> void:
	if _local != null and peer == _local.peer_id and not muted:
		_item_pickup_audio.play()


## 팀 전원의 지닌물건에 지금 담겨 있는 토마토 수(1번 칸은 병이라 세지 않는다).
## 축제를 마칠 때 사무실로 가져가는 양이다 -- `FestivalRewards.settle`.
## 2~5번 칸 중 첫 빈칸에 넣는다. 빈칸이 없거나 그런 사람이 없으면 false.
func put_in_free_slot(peer: int, code: int) -> bool:
	if not _shooters.has(peer):
		return false
	var slots := item_slots(peer)
	var free := slots.find(0, 1)
	if free < 0:
		return false
	slots[free] = code
	_play_item_pickup(peer)
	return true


## 방장: 시체를 수색해 나온 물건(`TomatinaVictims.loot`, 이네스의 지갑). 찾은 사람의 빈칸에
## 넣고, 칸이 꽉 찼으면 시체 옆 바닥, 찾은 사람 쪽에 둔다. 손에 쥐여 주지는 않는다: 싸우던
## 손이 소스통을 놓으면 안 된다.
func give_found_item(peer: int, kind: int, at: Vector3) -> void:
	if put_in_free_slot(peer, kind):
		_send_body_search_result(peer, kind)
		return
	var beside := at
	var exclude: Array[RID] = []
	if _shooters.has(peer):
		var finder: MayoPlayer = _shooters[peer].player
		var toward := finder.global_position - at
		toward.y = 0.0
		if toward.length_squared() > 0.0001:
			beside += toward.normalized() * minf(1.0, toward.length())
		exclude.push_back(finder.get_rid())
	if is_instance_valid(_floor_items):
		_floor_items.drop(kind, beside, exclude)
	_send_body_search_result(peer, -kind)


## 방장: 바닥의 물건을 줍는다. 빈칸에 들어가고, 이것도 손에 쥐여 주지는 않는다.
func _pick_floor_item(shooter: Shooter, id: int) -> void:
	if not is_instance_valid(_floor_items) or _floor_items.kind_of(id) == 0:
		return
	var peer := shooter.peer_id
	if item_slots(peer).find(0, 1) < 0:
		return
	var at := _floor_items.position_of(id)
	var facing: Basis = _floor_items.items[id].view.global_basis.orthonormalized()
	var kind := _floor_items.take(id)
	put_in_free_slot(peer, kind)
	_record_motion_event(peer, kind, at)
	if is_instance_valid(shooter.procedural_motion):
		shooter.procedural_motion.pickup_basis = facing


## `player` 앞 `offset` 자리. 벽 너머면 벽 앞으로 당긴다: 물건을 놓을 바닥을 찾기 전에 쓴다.
func _clear_spot(player: MayoPlayer, offset: Vector3) -> Vector3:
	var origin := player.global_position
	if offset.length_squared() < 0.0001:
		return origin
	var query := PhysicsRayQueryParameters3D.create(origin, origin + offset, 1)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return origin + offset
	return origin + offset.normalized() * maxf(0.0, origin.distance_to(hit.position) - 0.35)


## 방장: 쓰러진 사람의 2~5번 칸을 그 자리에 쏟는다. 토마토는 주울 수 있는 토마토로, 물건은
## `FloorItems`로, 서로 겹치지 않게 둘레에 벌려 놓는다.
func _drop_carried_items(shooter: Shooter) -> void:
	var peer := shooter.peer_id
	var player := shooter.player
	var slots := item_slots(peer)
	var spilled := 0
	for slot in range(1, slots.size()):
		var code := int(slots[slot])
		if code == 0:
			continue
		var angle := 0.6 + TAU * float(spilled) / float(slots.size() - 1)
		var spot := _clear_spot(player, Vector3(cos(angle), 0.0, sin(angle)) * 0.9)
		if code == 1:
			_drop_floor_tomato(spot, player)
		elif LuxuryItems.is_item(code) and is_instance_valid(_floor_items):
			_floor_items.drop(code, spot, [player.get_rid()])
		slots[slot] = 0
		spilled += 1
	_tomato_charge_started.erase(peer)


## 쓰러진 사람이 떨군 토마토의 id. 적의 번호(적이 떨군 토마토)와 던진 토마토 사이에 둔다.
const DROPPED_TOMATO_ID_START := 500000
var _next_dropped_tomato := DROPPED_TOMATO_ID_START


## 적이 떨군 토마토처럼 줍고, 오래 두면 사라진다.
func _drop_floor_tomato(at: Vector3, player: MayoPlayer) -> void:
	at = pickup_ground(at, 0.6, [player.get_rid()])
	at.y += TOMATINA_TOMATO_HEIGHT * 0.5 if grounded_tomatina_pickups() else 0.4
	var tomato := _make_healing_tomato(at)
	set_tomatina_tomato_pickup_visual(tomato, true)
	while _healing_tomatoes.has(_next_dropped_tomato):
		_next_dropped_tomato += 1
	_healing_tomatoes[_next_dropped_tomato] = {"node": tomato, "age": 0.0}
	_next_dropped_tomato += 1


func _ensure_floor_items() -> void:
	if is_instance_valid(_floor_items):
		return
	_floor_items = FloorItems.new()
	_floor_items.name = "FloorItems"
	_floor_items.world = self
	add_child(_floor_items)


func floor_item_state() -> PackedFloat64Array:
	return _floor_items.state() if is_instance_valid(_floor_items) else PackedFloat64Array()


func apply_floor_item_state(data: PackedFloat64Array) -> void:
	if not _is_authority() and is_instance_valid(_floor_items):
		_floor_items.apply_state(data)
		# 이네스의 물건을 내려놓거나 다시 주우면 임무 카드의 개수가 바뀐다.
		_update_stage_objective()


## 축제를 마칠 때 팀이 가지고 나가는 물건(`FestivalRewards.settle`): 남아 있는 모두의 2~5번 칸에
## 든 명품과 이네스 물건. 바닥에 놓인 것은 두고 간다.
func carried_item_codes() -> Array:
	var codes: Array = []
	for shooter: Shooter in _shooters.values():
		var slots := item_slots(shooter.peer_id)
		for slot in range(1, slots.size()):
			if LuxuryItems.is_item(int(slots[slot])):
				codes.push_back(int(slots[slot]))
	return codes


## 이네스의 물건 셋을 모두 돌려주었다(도전과제 "정직한 배달부").
func ines_all_returned() -> bool:
	return is_instance_valid(_lost_items) and _lost_items.is_enabled() \
		and _lost_items.returned == TomatinaLostItems.ALL


func local_holds_item() -> bool:
	if _local == null:
		return false
	var slot := selected_item_slot(_local.peer_id)
	return slot > 0 and LuxuryItems.is_item(int(item_slots(_local.peer_id)[slot]))


func local_drink() -> int:
	if not embedded or _local == null or _hose_slot_of(_local.peer_id) >= 0:
		return 0
	var code := int(item_slots(_local.peer_id)[selected_item_slot(_local.peer_id)])
	return code if Drink.is_drink(code) else 0


func play_drink_action(id: int, slot: int, value: int, action: int) -> void:
	var shooter: Shooter = _shooters[id]
	shooter.drink_raise = Drink.RAISE_TIME if action == Drink.Action.BUY else 0.0
	if action == Drink.Action.SIP:
		# Keep the model in the hand through the final sip, even though the
		# confirmed inventory entry is already empty.
		_drink_sips[id] = {"slot": slot if id == 1 else 1, "code": value, "left": Drink.SIP_TIME}
	else:
		_drink_sips.erase(id)
		if action == Drink.Action.THROW:
			_item_throw_time[id] = .3
			shooter.throwing_drink = true


func _drink_pose(shooter: Shooter, in_view: bool) -> Transform3D:
	var pose := _item_drawn_in_hand(shooter, 0.0, 1.0) if in_view else \
		_display_shift(shooter) * _body_hold(shooter, 0.0, 1.0)
	var sip: Dictionary = _drink_sips.get(shooter.peer_id, {})
	var lift := 0.0
	if not sip.is_empty():
		var p := 1.0 - float(sip.left) / Drink.SIP_TIME
		lift = smoothstep(0.0, .40, p) * (1.0 - smoothstep(.62, 1.0, p))
	if in_view:
		pose.origin = _camera.to_global(Vector3(.46,-.299,-.98).lerp(Vector3(.113,-.263,-.61), lift))
	elif lift > 0.0 and is_instance_valid(shooter.procedural_motion):
		var motion = shooter.procedural_motion
		var skeleton: Skeleton3D = motion.get_skeleton()
		if is_instance_valid(skeleton) and motion.bones.has("Oral"):
			var lip := skeleton.to_global(skeleton.get_bone_global_pose(motion.bones.Oral).origin)
			pose.origin = pose.origin.lerp(lip + pose.basis * Vector3(.05,-.095,-.29), lift)
	if shooter.drink_raise > 0.0:
		# Lift the purchase from below and settle it in the palm. Keep the
		# mirror/third-person hand within reach of the character's shoulder.
		var p := 1.0 - shooter.drink_raise / Drink.RAISE_TIME
		var low := 1.0 - smoothstep(0.0, .82, p)
		var settle := sin(PI * smoothstep(.47, 1.0, p))
		pose.origin += pose.basis * Vector3(-.14 * low, .034 * settle - (.61 if in_view else .28) * low, -.13 * low)
		pose.basis *= Basis(Vector3.BACK, .28 * low - .05 * settle)
	pose.basis *= Basis(Vector3.RIGHT, lerpf(.04, 1.08 if in_view else 1.29, lift)) * Basis(Vector3.UP, -.26)
	return pose


## 왼손이 내밀고 있는 것: 물건 칸을 고르고 있으면 그 물건의 모형, 아니면 토마토.
func held_object(peer: int) -> Node3D:
	var view = _held_item_views.get(peer)
	if is_instance_valid(view) and view.visible:
		return view
	if item_slots(peer)[selected_item_slot(peer)] != 1:
		return null
	var held = _held_tomatoes.get(peer)
	if not is_instance_valid(held) and _healing_tomatoes.has(-peer):
		held = _healing_tomatoes[-peer].node
	return held if is_instance_valid(held) and held.visible else null


## 물건 칸을 고르고 있는 동안 손에 든 물건의 모형. 토마토를 드는 자리에 든다.
var _held_item_views: Dictionary = {}


func _update_held_item_view(peer: int, shooter: Shooter) -> void:
	if shooter.drink_raise > 0.0:
		shooter.drink_raise = maxf(0.0, shooter.drink_raise - get_process_delta_time())
	var slot := selected_item_slot(peer)
	var code := int(item_slots(peer)[slot]) if slot > 0 else 0
	var view = _held_item_views.get(peer)
	if _drink_sips.has(peer):
		var sip: Dictionary = _drink_sips[peer]
		sip.left -= get_process_delta_time()
		if sip.left <= 0.0 or slot != sip.slot or (code != 0 and not Drink.is_drink(code)):
			_drink_sips.erase(peer)
		else:
			code = sip.code
	var drink := embedded and Drink.is_drink(code)
	var remaining := 0
	if drink:
		remaining = Drink.sips(code) - (1 if _drink_sips.has(peer) else 0)
		code = Drink.code(Drink.flavor(code))
	if (not drink and not LuxuryItems.is_item(code)) or shooter.player.state == MayoPlayer.State.DEAD \
			or (drink and _hose_slot_of(peer) >= 0):
		if is_instance_valid(view):
			view.hide()
		return
	if not is_instance_valid(view) or int(view.get_meta("kind", 0)) != code:
		if is_instance_valid(view):
			view.queue_free()
		view = Drink.model(Drink.flavor(code)) if drink else LuxuryItemViews.build(code)
		view.set_meta("kind", code)
		add_child(view)
		_held_item_views[peer] = view
	if drink:
		Drink.set_remaining(view, remaining)
	view.show()
	(view as Node3D).global_transform = _drink_pose(shooter, _holds_in_view(shooter)) if drink else \
		_item_drawn_in_hand(shooter, 0.0, .8)


## The same target drives the visible item and the hand solver. Keep it
## outside the belly even on the short, broad avatar and at steep aim angles.
func _item_in_hand(shooter: Shooter, draw: float, size: float, tomato := false) -> Transform3D:
	if _holds_in_view(shooter):
		var factor := viewmodel_scale if map_kind == MapKind.TOMATINA else 1.0
		var at := held_tomato_offset(0.0)
		if tomato:
			at = at.bezier_interpolate(Vector3(.52,.04,-.91), Vector3(.57,.27,-.40),
				Vector3(.46,.17,.18), draw)
		return _camera.global_transform * Transform3D(Basis.from_scale(Vector3.ONE * size * factor), at)
	return _body_hold(shooter, draw, size, tomato)


## 1인칭인 내가 든 것은 몸이 아니라 눈앞(카메라)에 든다.
func _holds_in_view(shooter: Shooter) -> bool:
	return shooter.is_local and _first_person and is_instance_valid(_camera)


## 손에 든 것을 그릴 자리. 몸은 물리 틱 사이를 보간해서 그리고(`MayoPlayer`의 보간) 손은 그 몸에 붙어
## 그려진다. 든 것을 물리의 자리에 그리면 걷는 동안 손보다 한 틱만큼 앞서 떠 보였다(걸을 때 약 9 cm).
## 그래서 몸과 같은 만큼 옮겨 그린다. 손을 푸는 쪽은 물리의 자리를 쓴다(`body_hold_point`).
func _item_drawn_in_hand(shooter: Shooter, draw: float, size: float, tomato := false) -> Transform3D:
	if _holds_in_view(shooter):
		return _item_in_hand(shooter, draw, size, tomato)
	return _display_shift(shooter) * _body_hold(shooter, draw, size, tomato)


## 몸이 그려지는 자리에서 물리의 자리까지. 보간을 쓰지 않으면 그대로(항등)다.
func _display_shift(shooter: Shooter) -> Transform3D:
	if shooter == null or not is_instance_valid(shooter.player) or not shooter.player.is_inside_tree():
		return Transform3D.IDENTITY
	return shooter.player.get_global_transform_interpolated() * shooter.player.global_transform.affine_inverse()


## 몸의 손이 든 것을 잡을 물리의 자리: 그려진 자리(`_item_drawn_in_hand`)에서 보간 몫을 뺀다.
func body_hold_point(shooter: Shooter, drawn: Vector3) -> Vector3:
	return _display_shift(shooter).affine_inverse() * drawn


## 몸이 든 것. 사무실에서 1인칭인 내 몸은 거울에만 비치는 사본(`_mirror_items`)을 든다.
func held_object_on_body(peer: int) -> Node3D:
	# During release the mirror still draws the fruit, but the wrist drives it.
	if item_slots(peer)[selected_item_slot(peer)] == 0 and not _drink_sips.has(peer):
		return null
	var copy = _mirror_items.get(peer)
	if is_instance_valid(copy) and copy.visible:
		return copy
	return held_object(peer)


## 사무실에서 1인칭인 내가 든 것의 사본. 1인칭으로 든 것은 눈앞에 들려 있어서, 거울에 비치면 머리 높이에
## 떠 있고 거울 속 내 손도 그것을 잡으러 올라갔다(2026-12-13). 눈앞의 것은 1인칭 팔의 층에 두어 거울이
## 보지 않게 하고(`OfficeMirror`가 그 층을 뺀다), 거울에는 이 사본을 몸의 손에 들려 보인다.
var _mirror_items: Dictionary = {}


func _update_mirror_item(peer: int, shooter: Shooter) -> void:
	if not embedded:
		return
	var source := held_object(peer)
	var swinging := false
	if source == null:
		var fruit := _held_tomatoes.get(peer) as Node3D
		if fruit == null and _healing_tomatoes.has(-peer):
			fruit = _healing_tomatoes[-peer].node
		if is_instance_valid(fruit) and fruit.visible:
			source = fruit
			swinging = true
	var copy = _mirror_items.get(peer)
	var wanted := embedded and is_instance_valid(source) and _holds_in_view(shooter)
	if is_instance_valid(source):
		_set_item_layers(source, OfficeMirror.VIEWMODEL_MASK if wanted else 1)
	if not wanted:
		if is_instance_valid(copy):
			copy.hide()
		return
	if not is_instance_valid(copy) or int(copy.get_meta(&"source", 0)) != source.get_instance_id():
		if is_instance_valid(copy):
			copy.queue_free()
		copy = source.duplicate()
		copy.set_meta(&"source", source.get_instance_id())
		add_child(copy)
		_set_item_layers(copy, OfficeMirror.AVATAR_MASK)
		_mirror_items[peer] = copy
	copy.show()
	if source.has_meta(&"drink"):
		copy.global_transform = _drink_pose(shooter, false)
		return
	var view = _held_item_views.get(peer)
	var tomato: bool = not (is_instance_valid(view) and view == source)
	copy.global_transform = _display_shift(shooter) * _body_hold(shooter,
		smoothstep(0.0, .50, tomato_charge_fraction(peer)) if tomato else 0.0, .55 if tomato else .8, tomato)
	if swinging:
		copy.global_position = _swinging_tomato_position(shooter, .30 - float(_item_throw_time[peer]))


func _swinging_tomato_position(shooter: Shooter, elapsed: float) -> Vector3:
	var wrist: Vector3 = shooter.procedural_motion.pitch_wrist(elapsed, false)
	return _display_shift(shooter) * shooter.player_visual.to_global(wrist + Vector3(.23,.14,.20))


func _set_item_layers(item: Node3D, layers: int) -> void:
	if item is VisualInstance3D and (item as VisualInstance3D).layers != layers:
		(item as VisualInstance3D).layers = layers
	for child in item.find_children("*", "VisualInstance3D", true, false):
		if (child as VisualInstance3D).layers != layers:
			(child as VisualInstance3D).layers = layers


## 몸의 손에 든 자리(3인칭). 물리의 자리다.
func _body_hold(shooter: Shooter, draw: float, size: float, tomato := false) -> Transform3D:
	var model := shooter.player_visual
	var depth := float([.57,.46,.62,.79][shooter.character_index])
	var hold := Vector3(-.43, 1.09, depth + .28)
	if tomato:
		# Sweep outside the oversized head before folding behind the shoulder.
		hold = hold.bezier_interpolate(Vector3(-1.22,1.25,depth+.32),
			Vector3(-1.19,2.12,.14), Vector3(-1.03,1.78,-.48), draw)
	hold.y += clampf(shooter.aim_pitch, -.65, .65) * .18
	return Transform3D(_aim_basis(shooter).scaled(Vector3.ONE * size * model.scale.x), model.to_global(hold))


func carried_tomato_count() -> int:
	var total := 0
	for shooter: Shooter in _shooters.values():
		var slots := item_slots(shooter.peer_id)
		for slot in range(1, slots.size()):
			if int(slots[slot]) == 1:
				total += 1
	return total


## 축제를 마칠 때 팀 공용 지갑에 남은 현금(달러). `FestivalRewards.settle`에 들어간다.
## 지갑은 하나다: 얻을 때도 쓸 때도 전원의 `coins`가 같이 움직이므로 누구의 것을 읽어도 같다.
func leftover_coin_count() -> int:
	for shooter: Shooter in _shooters.values():
		return maxi(shooter.coins, 0)
	return 0


func selected_item_slot(peer: int) -> int:
	return int(_item_selected.get(peer,0))

func inventory_state() -> PackedInt32Array:
	var out := PackedInt32Array()
	for peer in _shooters:
		out.append(peer)
		out.append(selected_item_slot(peer))
		for value in item_slots(peer):
			out.append(value)
	return out

func apply_inventory_state(data: PackedInt32Array) -> void:
	if data.size() % 7 != 0 or _is_authority():
		return
	for i in range(0,data.size(),7):
		var peer := data[i]
		var slots := [data[i+2],data[i+3],data[i+4],data[i+5],data[i+6]]
		# Guests hear confirmed additions only, never the initial sync or a slot change.
		if _local != null and peer == _local.peer_id and _item_selected.has(peer):
			var previous := item_slots(peer)
			for slot in range(1, slots.size()):
				if previous[slot] == 0 and (slots[slot] == 1 or LuxuryItems.is_item(slots[slot])):
					_play_item_pickup(peer)
		_item_selected[peer] = data[i+1]
		_item_slots[peer] = slots

## Keeps the fitted part on the character's own bottle: built on its muzzle
## socket, rebuilt when the part or the character changes, and turned to the
## aim every frame, since the socket's own axes are whatever the rig gave it.
func _update_character_part_tip(shooter: Shooter) -> void:
	var anchor: Node3D = shooter.character_muzzle if is_instance_valid(shooter.character_muzzle) else null
	var wanted := shooter.sauce_part if anchor != null else SauceParts.Part.STANDARD
	var tip_valid := is_instance_valid(shooter.character_part_tip)
	if wanted != shooter.character_part_shown or (tip_valid and shooter.character_part_tip.get_parent() != anchor) \
			or (not tip_valid and wanted != SauceParts.Part.STANDARD):
		if tip_valid:
			shooter.character_part_tip.queue_free()
		shooter.character_part_tip = null
		shooter.character_part_shown = wanted
		if wanted != SauceParts.Part.STANDARD:
			shooter.character_part_tip = SauceParts.build_tip(wanted, anchor, Vector3.ZERO)
			# The fitting is built after the avatar's render layers were set.
			_set_embedded_mirror_layer(shooter, shooter.character_part_tip)
	if is_instance_valid(shooter.character_part_tip):
		var forward := _world_nozzle_forward(shooter)
		var up := _aim_basis(shooter).y
		shooter.character_part_tip.global_basis = Basis.looking_at(forward, up if absf(forward.dot(up)) < 0.99 else _aim_basis(shooter).x)


func _update_item_views() -> void:
	for peer in _shooters:
		var shooter = _shooters[peer]
		if shooter.part_shown != shooter.sauce_part:
			if is_instance_valid(shooter.part_tip):
				shooter.part_tip.queue_free()
			shooter.part_shown = shooter.sauce_part
			if shooter.sauce_part != SauceParts.Part.STANDARD:
				# The viewmodel muzzle, not `muzzle`: on everyone but the owner
				# `muzzle` is the character's bone socket, whose position means
				# nothing in the first-person bottle's space.
				shooter.part_tip = SauceParts.build_tip(shooter.sauce_part,
					shooter.weapon_sway, shooter.viewmodel_muzzle.position)
				if embedded:
					_set_item_layers(shooter.part_tip, OfficeMirror.VIEWMODEL_MASK)
		_update_character_part_tip(shooter)
		_update_held_item_view(peer, shooter)
		var selected := selected_item_slot(peer)
		var alive: bool = shooter.player.state != MayoPlayer.State.DEAD
		var equipped: bool = alive and selected > 0 and item_slots(peer)[selected] == 1
		var bottle_on: bool = alive and selected == 0 and _hose_slot_of(peer) < 0 and has_sauce_bottle(peer)
		if is_instance_valid(shooter.character_bottle_origin):
			shooter.character_bottle_origin.visible = bottle_on
			shooter.character_muzzle.visible = bottle_on
		# A hand on the hose is not a hand on the bottle: the nozzle viewmodel
		# stands in for it while the hose is held -- see `_update_hose_visuals`.
		if (selected != 0 or _hose_slot_of(peer) >= 0) and is_instance_valid(shooter.weapon):
			shooter.weapon.hide()
		elif is_instance_valid(shooter.weapon):
			shooter.weapon.visible = shooter.is_local and _first_person \
				and shooter.player.state != MayoPlayer.State.DEAD \
				and (_tutorial == null or _tutorial.has_bottle(peer))
		var node: MeshInstance3D = _held_tomatoes.get(peer)
		if node == null and _healing_tomatoes.has(-peer):
			node = _healing_tomatoes[-peer].node
		var throw_left: float = maxf(0.0, float(_item_throw_time.get(peer,0.0)) - get_process_delta_time())
		_item_throw_time[peer] = throw_left
		if throw_left <= 0.0:
			shooter.throwing_drink = false
		if node == null:
			continue
		var elapsed := .30 - throw_left
		var swinging: bool = alive and not shooter.throwing_drink and selected > 0 and item_slots(peer)[selected] == 0 \
			and elapsed < TOMATO_HAND_RELEASE and is_instance_valid(shooter.procedural_motion)
		node.visible = equipped or swinging
		if swinging:
			node.global_transform = _item_in_hand(shooter, 1.0, .55, true)
			if _holds_in_view(shooter):
				var wrist: Vector3 = shooter.procedural_motion.pitch_wrist(elapsed, true)
				node.global_position = _camera.to_global(wrist + Vector3(-.12,.12,-.15))
			else:
				node.global_position = _swinging_tomato_position(shooter, elapsed)
		if equipped:
			var draw := smoothstep(0.0, .50, tomato_charge_fraction(peer))
			node.global_transform = _item_drawn_in_hand(shooter, draw, .55, true)
			var motion = shooter.procedural_motion
			if is_instance_valid(motion) and motion.reach_left>0 and motion.reach_kind==1:
				node.global_transform = motion.tomato_pose(node.global_transform)
	for peer in _shooters:
		_update_mirror_item(peer, _shooters[peer])


const TOMATO_HAND_RELEASE := .085
const TOMATO_CHARGE_SECONDS := 1.2
var _tomato_charge_started: Dictionary = {}

func tomato_charge_fraction(peer: int) -> float:
	if _embedded_charge.has(peer):
		return _embedded_charge[peer]
	if not _is_authority() and _shooters.has(peer):
		var motion = _shooters[peer].procedural_motion
		if is_instance_valid(motion):
			return motion.remote_charge
	if not _shooters.has(peer) or _shooters[peer].player.state != MayoPlayer.State.NORMAL:
		_tomato_charge_started.erase(peer)
		return 0.0
	if not _tomato_charge_started.has(peer):
		return 0.0
	return clampf((Time.get_ticks_msec() - float(_tomato_charge_started[peer])) / (TOMATO_CHARGE_SECONDS * 1000.0), 0.0, 1.0)


# Persistent event serials survive lost state packets; clients play each once.
var _motion_events: Dictionary = {}
var _motion_seen: Dictionary = {}
func _record_motion_event(peer: int, kind: int, at: Vector3) -> void:
	# 1 tomato, 2 throw, 3 eat, 4 put down, 5/6 jabs, 10+ stowed floor item.
	if kind==1 or kind==4 or LuxuryItems.is_item(kind):
		var actor: Shooter = _shooters.get(peer)
		if actor != null and is_instance_valid(actor.procedural_motion):
			actor.procedural_motion.reach_for(at,kind)
	var old: Dictionary = _motion_events.get(peer, {})
	_motion_events[peer] = {"serial": int(old.get("serial", 0)) + 1, "kind": kind, "at": at, "time": Time.get_ticks_msec()}

func player_motion_state() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for peer in _shooters:
		var event: Dictionary = _motion_events.get(peer, {})
		var at: Vector3 = event.get("at", Vector3.ZERO)
		var age := minf(0.48, (Time.get_ticks_msec() - int(event.get("time", 0))) / 1000.0)
		out.append_array(PackedFloat64Array([peer, event.get("serial", 0), event.get("kind", 0), at.x, at.y, at.z, age, tomato_charge_fraction(peer)]))
	return out

func apply_player_motion_state(data: PackedFloat64Array) -> void:
	if _is_authority() or data.size() % 8 != 0:
		return
	for offset in range(0, data.size(), 8):
		var peer := int(data[offset])
		var serial := int(data[offset + 1])
		var shooter: Shooter = _shooters.get(peer)
		if shooter == null:
			continue
		var motion = shooter.procedural_motion
		if is_instance_valid(motion):
			motion.remote_charge = clampf(data[offset + 7], 0.0, 1.0)
		if serial <= int(_motion_seen.get(peer, 0)):
			continue
		_motion_seen[peer] = serial
		var remaining := maxf(0.0, 0.48 - data[offset + 6])
		if remaining <= 0.0 or not is_instance_valid(motion):
			continue
		var kind := int(data[offset + 2])
		match kind:
			Jab.MOTION_LEFT, Jab.MOTION_RIGHT:
				shooter.jab.start(1 + kind - Jab.MOTION_LEFT, data[offset + 6])
			2: _item_throw_time[peer] = maxf(0.0, 0.30 - data[offset + 6])
			3: motion.eat_left = remaining
			_:
				if kind==1 or kind==4 or LuxuryItems.is_item(kind):
					motion.reach_for(Vector3(data[offset+3], data[offset+4], data[offset+5]),kind)
					motion.reach_left = remaining


func first_person_hands_visible(shooter: Shooter) -> bool:
	return shooter == _local and _first_person and shooter.player.state != MayoPlayer.State.DEAD \
		and not is_cinematic_active()


## The camera's bottle and arms have their own presentation transform.
## The character's authored socket supplies the simulated muzzle.
func first_person_visual_transform(shooter: Shooter) -> Transform3D:
	var visual := shooter.weapon.transform
	visual = _viewmodel_inertia.pose * visual
	if is_instance_valid(_viewmodel_animation):
		visual = _viewmodel_animation.pose * visual
	if shooter == _local and _fair_board_lower > 0.:
		visual.origin.y -= .285 * smoothstep(0., 1., _fair_board_lower)
	visual.basis = visual.basis.scaled_local(Vector3.ONE * viewmodel_scale * 0.94)
	if shooter.spray:
		visual = shooter.spray.rebound(visual,bottle_length,camera_motion_scale)
	# Keep the grip intact through a slip or knockdown. The replicated tilt
	# reverses as the player stands, so no separate recovery timer is needed.
	if shooter.player.state != MayoPlayer.State.NORMAL:
		var drop := smoothstep(0., 1., shooter.player.fall_tilt()) * camera_motion_scale
		var sway := shooter.player.stumble_wobble() * camera_motion_scale
		var roll := .19 * drop * shooter.player.fall_direction + .09 * sway
		visual.origin += Vector3(.039 * drop - .026 * sway, -.121 * drop, .035 * drop)
		visual.basis = Basis.from_euler(Vector3(-.17 * drop, 0., roll)) * visual.basis
	return visual


func _sync_camera_viewmodel() -> void:
	if not is_instance_valid(_camera):
		return
	for shooter: Shooter in _shooters.values():
		if not is_instance_valid(shooter.weapon_sway):
			continue
		var local_view := shooter == _local
		if local_view:
			if not is_instance_valid(shooter.camera_viewmodel):
				var holder := Node3D.new()
				holder.name = "CameraBottleVisual"
				holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				_camera.add_child(holder)
				shooter.camera_viewmodel = holder
			if shooter.weapon_sway.get_parent() != shooter.camera_viewmodel:
				shooter.weapon_sway.reparent(shooter.camera_viewmodel, false)
			shooter.camera_viewmodel.transform = first_person_visual_transform(shooter)
			shooter.camera_viewmodel.visible = first_person_hands_visible(shooter) \
				and shooter.weapon.visible and _hose_slot_of(shooter.peer_id) < 0
			if is_instance_valid(shooter.first_person_arms):
				if shooter.first_person_arms.get_parent() != _camera:
					shooter.first_person_arms.reparent(_camera, false)
				var hose_nozzle: Node3D = _hose_nozzles.get(shooter.peer_id)
				if not is_instance_valid(hose_nozzle) or not hose_nozzle.visible or hose_nozzle.get_parent() != _camera:
					hose_nozzle = null
				shooter.first_person_arms.refresh_pose(hose_nozzle)
		else:
			if shooter.weapon_sway.get_parent() != shooter.weapon:
				shooter.weapon_sway.reparent(shooter.weapon, false)
			if is_instance_valid(shooter.camera_viewmodel):
				shooter.camera_viewmodel.hide()
			if is_instance_valid(shooter.first_person_arms):
				if shooter.first_person_arms.get_parent() == _camera:
					shooter.first_person_arms.reparent(shooter.aim_pivot, false)
				shooter.first_person_arms.hide()


func _try_truck_exit(shooter: Shooter) -> bool:
	if not is_instance_valid(_press_king) or _press_king.is_alive():
		return false
	if not is_instance_valid(_truck_arrival) or not _truck_arrival.in_reach(shooter.player):
		return false
	if not TomatinaMap.in_rect(_fire_truck_zone,shooter.player.global_position):
		return false
	# Consume E in the exit zone even when waiting; do not also take a hose/item.
	if not _is_authority() or not _stage_input_enabled or _press_king.act_time < 1.9:
		return true
	if shooter.player.state != MayoPlayer.State.NORMAL or not _party_at_fire_truck():
		return true
	if not _truck_exit_requested:
		_truck_exit_requested = true
		_truck_arrival.start_escape()
		if is_instance_valid(_net) and _net.is_online():
			_net.broadcast_tomatina_escape()
	return true


func show_truck_results() -> void:
	_truck_results_ready = true
	if _is_authority():
		_check_stage_clear()


func cinematic_kind() -> StringName:
	if tomatina_intro_active():
		return &"intro"
	if is_instance_valid(_truck_arrival):
		if _truck_arrival.escape_active and not _truck_arrival.escape_finished:
			return &"escape"
		if _truck_arrival.active:
			return &"truck"
	if is_instance_valid(_boss_entrance) and _boss_entrance.active:
		return &"boss"
	if plaza_briefing_active():
		return &"plaza"
	if tomatina_supply_intro_active():
		return &"supply"
	return &""


func cinematic_pages() -> Label:
	if plaza_briefing_active():
		return _tomatina_sectors.briefing.advance
	if tomatina_supply_intro_active():
		return _tomatina_supply_intro._advance
	return null


func skip_cinematic(film: StringName) -> void:
	if film == &"" or cinematic_kind() != film:
		return
	if _local != null:
		_local.player.wait_for_jump_release()
	match film:
		&"intro": skip_stage_intro()
		&"supply": finish_tomatina_supply_intro()
		&"plaza": _tomatina_sectors.briefing.stop()
		&"boss":
			if _is_authority() and _press_king_rise_at != Vector3.INF:
				_press_king_rise_left = 0.
				_advance_press_king_spawn(0.)
			_boss_entrance.present(_boss_entrance.DURATION)
			_boss_entrance.finish()
		&"truck": _truck_arrival.restore_arrival()
		&"escape": _truck_arrival._finish_escape()


func is_cinematic_active() -> bool:
	return plaza_briefing_active() or tomatina_intro_active() \
		or tomatina_supply_intro_active() \
		or (is_instance_valid(_boss_entrance) and _boss_entrance.active) \
		or (is_instance_valid(_truck_arrival) \
			and (_truck_arrival.active or _truck_arrival.escape_active))


func _clear_tomatina_sector_effects() -> void:
	_pending_tomato_debris.clear()
	for debris in _debris:
		debris.queue_free()
	_debris.clear()
	_splash_ripples.clear()
	for spit in _spits:
		spit.mesh.queue_free()
	_spits.clear()
	for thread in _cheese_threads.values():
		thread.queue_free()
	_cheese_threads.clear()
	for slot in _hose_users.keys():
		_close_fire_hose(slot, _shooters.get(int(_hose_users[slot])))
	_free_hose_visuals()
