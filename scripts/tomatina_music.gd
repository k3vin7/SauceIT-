extends AudioStreamPlayer
## Exactly one audible source. Fade out -> stop/swap -> fade in, never crossfade.
var world
const TRACK := "res://assets/audio/music/tomatina_main.mp3"
const BOSS_TRACK := "res://assets/audio/music/tomatina_boss_mischievous.ogg"
const PATIO := "res://assets/audio/music/tomatina_patio.ogg"
const SIEGE := "res://assets/audio/music/tomatina_siege.ogg"
const ESCAPE := "res://assets/audio/music/tomatina_escape.ogg"
var inside_seconds := 0.0
const MIX_DB := -22.0
const BOSS_MIX_DB := -19.0
var tracks: Array[AudioStream] = []
var current_mode := 0
var music_gain := 0.0
var retired := false
var priority_duck := false
var battle_intensity := 0.0
var street_left := 0.0
var special_left := 0.0

func street_combat(at: Vector3, special: bool) -> void:
	if current_mode != 0 or retired or not is_instance_valid(world) or world._local == null:
		return
	if world._local.player.global_position.distance_squared_to(at) > 22.0 * 22.0:
		return
	street_left = 7.0
	if special:
		special_left = 3.5


func _ready() -> void:
	name = "TomatinaFestivalMusic"
	# Scope ownership to a viewport: separate network-test worlds remain independent.
	for other in get_tree().get_nodes_in_group("stage_bgm"):
		if other != self and other.get_viewport() == get_viewport():
			other.retire()
	add_to_group("stage_bgm")
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus < 0:
		AudioServer.add_bus()
		music_bus = AudioServer.bus_count-1
		AudioServer.set_bus_name(music_bus,"Music")
		AudioServer.set_bus_send(music_bus,"Master")
	bus = "Music"
	for path: String in [TRACK, BOSS_TRACK, PATIO, SIEGE, ESCAPE]:
		var track: AudioStream
		if ResourceLoader.exists(path):
			track = load(path) as AudioStream
		elif path.ends_with(".ogg"):
			track = AudioStreamOggVorbis.load_from_file(path)
		if track == null:
			push_error("Stage music could not load: "+path)
			return
		track = track.duplicate() as AudioStream
		track.set("loop", true)
		tracks.append(track)
	stream = tracks[0]
	volume_db = -80.0
	play()

func _process(delta: float) -> void:
	if retired or tracks.size() != 5:
		return
	street_left = maxf(0.0, street_left - delta)
	special_left = maxf(0.0, special_left - delta)
	var has_world := is_instance_valid(world)
	var entrance = world._boss_entrance if has_world else null
	var truck_arrival = world._truck_arrival if has_world else null
	var entering: bool = is_instance_valid(entrance) and entrance.active
	var truck_cinematic: bool = is_instance_valid(truck_arrival) and truck_arrival.active
	var battle: bool = has_world and is_instance_valid(world._press_king) and world._press_king.is_alive()
	var desired := 1 if (entering or battle) and not truck_cinematic else 0
	if has_world and desired == 0 and not truck_cinematic:
		if is_instance_valid(truck_arrival) and truck_arrival.escape_active:
			desired = 4
		elif world._horde_spawned and not is_instance_valid(world._press_king):
			desired = 3
		elif world._local != null and not world.is_cinematic_active() and not world._horde_spawned:
			var room := TomatinaMap.safe_room_at(StreetMap.cell_at(world._local.player.global_position))
			inside_seconds = inside_seconds + delta if room >= 0 and room <= world._tomatina_checkpoint else 0.0
			if inside_seconds >= 0.65:
				desired = 2
		else:
			inside_seconds = 0.0
	if desired != current_mode:
		music_gain = move_toward(music_gain,0.0,delta/0.25)
		if music_gain <= 0.0:
			stop()
			current_mode = desired
			battle_intensity = 0.0
			pitch_scale = 1.0
			stream = tracks[current_mode]
			var start_at := 0.0
			if current_mode == 1:
				var combat_start := (stream as AudioStreamOggVorbis).loop_offset
				start_at = combat_start
				if entering:
					# Land on the first combat downbeat when the player regains control.
					var remaining: float = entrance.DURATION - entrance.elapsed
					start_at = clampf(combat_start - remaining, 0.0, combat_start)
			play(start_at)
	else:
		music_gain = move_toward(music_gain,1.0,delta/0.45)
	var target := BOSS_MIX_DB if current_mode == 1 else MIX_DB
	# Keep the current phrase and loop position. Ease up a semitone at each
	# escalation, leaving the entrance downbeat and the truck music at unity.
	if current_mode == 1 and battle and not entering and not truck_cinematic:
		var life: float = world._press_king.health_fraction()
		var intensity := 2.0 if life <= 0.22 else (1.0 if life <= 0.50 else 0.0)
		battle_intensity = move_toward(battle_intensity, intensity, delta * 0.8)
		pitch_scale = pow(2.0, battle_intensity / 12.0)
		target += 0.85 * battle_intensity
	elif current_mode == 3 and has_world:
		var pressure := clampf(world._finale_elapsed / 30.0, 0.0, 1.0)
		pitch_scale = 1.0 + 0.065 * pressure
		target += pressure * 2.4
	elif current_mode == 0:
		var pace := 1.0
		if street_left > 0.0 and not entering and not truck_cinematic and has_world and world._input_enabled:
			pace = 1.12246 if special_left > 0.0 else 1.05946
		pitch_scale = move_toward(pitch_scale, pace, delta * 0.07)
	elif current_mode == 2:
		target -= 2.0
	if priority_duck:
		target -= 7.0
	if entering or truck_cinematic:
		target -= 8.0
	elif is_instance_valid(world) and world.tomatina_intro_active():
		target -= world._tomatina_intro.music_duck()
	elif is_instance_valid(world) and not world._input_enabled:
		target -= 5.0
	volume_db = target+linear_to_db(maxf(music_gain,0.0001))

func retire() -> void:
	retired = true
	stop()
	set_process(false)

func _exit_tree() -> void:
	stop()
