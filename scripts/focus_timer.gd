extends Node

signal tick(remaining_sec: int, total_sec: int)
signal session_started(duration_sec: int, reward_coins: int)
signal session_completed(reward_coins: int, minutes: int)
signal session_cancelled()

var _running: bool = false
var _end_unix: float = 0.0
var _duration_sec: int = 0
var _reward_coins: int = 1
var _last_emitted_sec: int = -1


func _ready() -> void:
	restore_from_save()


func restore_from_save() -> void:
	var td: Dictionary = SaveManager.active_timer
	if bool(td.get("running", false)):
		_running = true
		_end_unix = float(td.get("end_unix", 0.0))
		_duration_sec = int(td.get("duration_sec", 0))
		_reward_coins = int(td.get("reward_coins", 1))
		_last_emitted_sec = -1
		_check_progress()


func _process(_delta: float) -> void:
	if _running:
		_check_progress()


func start_session(duration_sec: int, reward_coins: int) -> void:
	if duration_sec <= 0:
		return
	_running = true
	_duration_sec = duration_sec
	_reward_coins = max(1, reward_coins)
	_end_unix = Time.get_unix_time_from_system() + float(duration_sec)
	_last_emitted_sec = duration_sec
	SaveManager.set_active_timer(true, _end_unix, _duration_sec, _reward_coins)
	session_started.emit(_duration_sec, _reward_coins)
	tick.emit(_duration_sec, _duration_sec)


func cancel_session() -> void:
	if not _running:
		return
	_running = false
	_end_unix = 0.0
	_duration_sec = 0
	_last_emitted_sec = -1
	SaveManager.set_active_timer(false, 0.0, 0, 1)
	session_cancelled.emit()


func is_running() -> bool:
	return _running


func get_remaining_sec() -> int:
	if not _running:
		return 0
	var rem: float = _end_unix - Time.get_unix_time_from_system()
	return max(0, int(ceil(rem)))


func force_complete_for_test() -> void:
	if not _running:
		return
	_end_unix = Time.get_unix_time_from_system() - 1.0
	_check_progress()


func _check_progress() -> void:
	var rem: int = get_remaining_sec()
	if rem <= 0:
		var reward: int = _reward_coins
		var mins: int = max(1, int(round(float(_duration_sec) / 60.0)))
		_running = false
		_end_unix = 0.0
		_duration_sec = 0
		_last_emitted_sec = -1
		SaveManager.record_study_session(mins, reward)
		session_completed.emit(reward, mins)
		return
	if rem != _last_emitted_sec:
		_last_emitted_sec = rem
		tick.emit(rem, _duration_sec)


static func format_time(sec: int) -> String:
	var s: int = max(0, sec)
	var mins: int = floori(float(s) / 60.0)
	var rem_s: int = s % 60
	return "%02d:%02d" % [mins, rem_s]
