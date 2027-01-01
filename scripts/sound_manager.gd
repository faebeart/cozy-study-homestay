extends Node

const SFX_POOL_SIZE: int = 8
const SFX_NAMES: Array[String] = [
	"ui_tap",
	"ui_close",
	"wheel_tick",
	"shop_open",
	"buy_item",
	"place_pop",
	"rotate_click",
	"store_whoosh",
	"upgrade_chime",
	"paint_brush",
	"timer_start",
	"celebration_fanfare",
	"coin_ping",
	"error_soft",
	"day_night_chime",
	"pet_cat",
	"pet_dog",
	"pet_water",
	"pet_cute",
]

const AMB_NAMES: Array[String] = [
	"amb_day",
	"amb_night",
	"amb_rain",
	"amb_fireplace",
]

const AMB_VOLUME_DB: Dictionary = {
	"amb_day": -16.5,
	"amb_night": -16.5,
	"amb_rain": -15.0,
	"amb_fireplace": -14.5,
}

var _sfx_streams: Dictionary = {}
var _amb_streams: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0

var _amb_a: AudioStreamPlayer = null
var _amb_b: AudioStreamPlayer = null
var _active_amb_is_a: bool = true
var _current_amb_key: String = ""
var _amb_fade_tw: Tween = null
var _duck_tw: Tween = null
var _duck_db: float = 0.0
var _user_unlocked: bool = true


func _ready() -> void:
	_user_unlocked = not OS.has_feature("web")

	for _i: int in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_pool.append(p)

	_amb_a = AudioStreamPlayer.new()
	_amb_a.bus = "Master"
	_amb_a.volume_db = -80.0
	add_child(_amb_a)

	_amb_b = AudioStreamPlayer.new()
	_amb_b.bus = "Master"
	_amb_b.volume_db = -80.0
	add_child(_amb_b)

	# Preload only ui_tap so startup is instant; all other sounds & ambience load lazily on first use.
	_get_sfx_stream("ui_tap")

	SaveManager.night_mode_changed.connect(_on_audio_context_changed_bool)
	SaveManager.audio_settings_changed.connect(sync_ambience)
	call_deferred("sync_ambience")


func _input(event: InputEvent) -> void:
	if _user_unlocked:
		return
	var unlocked_now: bool = false
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		unlocked_now = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		unlocked_now = true
	elif event is InputEventKey and (event as InputEventKey).pressed:
		unlocked_now = true
	if unlocked_now:
		_user_unlocked = true
		sync_ambience()


func _on_audio_context_changed_bool(_val: bool) -> void:
	sync_ambience()


func _get_desired_amb_key() -> String:
	if not SaveManager.sound_enabled or not _user_unlocked:
		return ""
	match SaveManager.ambience_mode:
		"rain":
			return "amb_rain"
		"fireplace":
			return "amb_fireplace"
		"off":
			return ""
		_:
			return "amb_night" if SaveManager.is_night else "amb_day"


func _get_sfx_stream(sfx_name: String) -> AudioStream:
	if _sfx_streams.has(sfx_name):
		return _sfx_streams[sfx_name] as AudioStream
	var path: String = "res://assets/audio/%s.wav" % sfx_name
	var res: Resource = ResourceLoader.load(path)
	if res is AudioStream:
		_sfx_streams[sfx_name] = res
		return res as AudioStream
	return null


func _get_amb_stream(a_name: String) -> AudioStream:
	if _amb_streams.has(a_name):
		return _amb_streams[a_name] as AudioStream
	var a_path: String = "res://assets/audio/%s.wav" % a_name
	var a_res: Resource = ResourceLoader.load(a_path)
	if a_res is AudioStream:
		if a_res is AudioStreamWAV:
			var wav: AudioStreamWAV = a_res as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		_amb_streams[a_name] = a_res
		return a_res as AudioStream
	return null


func sync_ambience() -> void:
	var desired: String = _get_desired_amb_key()
	if desired == _current_amb_key:
		# Keep volume consistent if duck finished or settings re-emitted
		if not desired.is_empty():
			var cur_p: AudioStreamPlayer = _amb_a if _active_amb_is_a else _amb_b
			if not cur_p.playing:
				cur_p.play()
			if _amb_fade_tw == null or not _amb_fade_tw.is_running():
				cur_p.volume_db = float(AMB_VOLUME_DB.get(desired, -16.0)) + _duck_db
		return

	_current_amb_key = desired
	if _amb_fade_tw != null and _amb_fade_tw.is_valid():
		_amb_fade_tw.kill()
	_amb_fade_tw = create_tween().set_parallel(true)

	var outgoing: AudioStreamPlayer = _amb_a if _active_amb_is_a else _amb_b
	var incoming: AudioStreamPlayer = _amb_b if _active_amb_is_a else _amb_a

	if outgoing.playing:
		_amb_fade_tw.tween_property(outgoing, "volume_db", -60.0, 0.75)
		_amb_fade_tw.chain().tween_callback(func() -> void:
			if outgoing != (_amb_a if _active_amb_is_a else _amb_b):
				outgoing.stop()
		)

	if desired.is_empty():
		return
	var amb_stream: AudioStream = _get_amb_stream(desired)
	if amb_stream == null:
		return

	_active_amb_is_a = not _active_amb_is_a
	incoming.stream = amb_stream
	incoming.volume_db = -55.0
	incoming.play()
	var target_db: float = float(AMB_VOLUME_DB.get(desired, -16.0)) + _duck_db
	_amb_fade_tw.tween_property(incoming, "volume_db", target_db, 0.85)


func _duck_ambience(duck_amount_db: float = -8.0, hold_sec: float = 1.8) -> void:
	if _current_amb_key.is_empty():
		return
	var active_p: AudioStreamPlayer = _amb_a if _active_amb_is_a else _amb_b
	if not active_p.playing:
		return
	var base_db: float = float(AMB_VOLUME_DB.get(_current_amb_key, -16.0))
	if _duck_tw != null and _duck_tw.is_valid():
		_duck_tw.kill()
	_duck_db = duck_amount_db
	_duck_tw = create_tween()
	_duck_tw.tween_property(active_p, "volume_db", base_db + duck_amount_db, 0.14)
	_duck_tw.tween_interval(hold_sec)
	_duck_tw.tween_callback(func() -> void: _duck_db = 0.0)
	_duck_tw.tween_property(active_p, "volume_db", base_db, 0.65)


func play_sfx(sfx_name: String, pitch_jitter: float = 0.05, volume_db: float = -6.0, pitch_override: float = -1.0) -> void:
	if not SaveManager.sound_enabled or not _user_unlocked:
		return
	if _sfx_pool.is_empty():
		return
	var stream: AudioStream = _get_sfx_stream(sfx_name)
	if stream == null:
		return
	var player: AudioStreamPlayer = _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	player.stream = stream
	player.volume_db = volume_db
	if pitch_override > 0.0:
		player.pitch_scale = pitch_override
	elif pitch_jitter > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	else:
		player.pitch_scale = 1.0
	player.play()


func play_ui_tap() -> void:
	play_sfx("ui_tap", 0.05, -11.0)


func play_ui_close() -> void:
	play_sfx("ui_close", 0.04, -10.5)


func play_wheel_tick() -> void:
	play_sfx("wheel_tick", 0.04, -14.0)


func play_shop_open() -> void:
	play_sfx("shop_open", 0.03, -9.0)


func play_buy() -> void:
	play_sfx("buy_item", 0.03, -7.0)


func play_place() -> void:
	play_sfx("place_pop", 0.06, -6.5)


func play_rotate() -> void:
	play_sfx("rotate_click", 0.06, -9.5)


func play_store() -> void:
	play_sfx("store_whoosh", 0.04, -8.5)


func play_upgrade() -> void:
	play_sfx("upgrade_chime", 0.02, -6.5)


func play_paint() -> void:
	play_sfx("paint_brush", 0.05, -8.5)


func play_timer_start() -> void:
	play_sfx("timer_start", 0.015, -7.5)


func play_celebration() -> void:
	_duck_ambience(-8.0, 1.8)
	play_sfx("celebration_fanfare", 0.0, -5.5)


func play_coin_ping(pitch: float = 1.0) -> void:
	play_sfx("coin_ping", 0.0, -8.5, clampf(pitch, 0.75, 1.5))


func play_error() -> void:
	play_sfx("error_soft", 0.03, -9.5)


func play_day_night(to_night: bool) -> void:
	play_sfx("day_night_chime", 0.0, -8.5, 0.90 if to_night else 1.08)


func play_pet_sound(pet_id: String) -> void:
	if pet_id.begins_with("pet_cat"):
		play_sfx("pet_cat", 0.06, -8.0)
	elif pet_id.begins_with("pet_dog"):
		play_sfx("pet_dog", 0.06, -8.0)
	elif pet_id.begins_with("pet_fish"):
		play_sfx("pet_water", 0.07, -8.0)
	else:
		play_sfx("pet_cute", 0.07, -8.5)
