extends Node

signal tick(remaining_sec: int, total_sec: int)
signal session_started(duration_sec: int, reward_coins: int)
signal session_completed(reward_coins: int, minutes: int)
signal session_cancelled()

var _running: bool = false
var _end_unix: float = 0.0
var _duration_sec: int = 0
var _reward_coins: int = 0
var _last_emitted_sec: int = -1


static func calculate_reward_coins(minutes: int) -> int:
	return int(floor(float(max(0, minutes)) / 20.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		if _running:
			_check_progress()


func restore_from_save() -> void:
	var td: Dictionary = SaveManager.active_timer
	if bool(td.get("running", false)):
		_running = true
		_end_unix = float(td.get("end_unix", 0.0))
		_duration_sec = int(td.get("duration_sec", 0))
		_reward_coins = max(0, int(td.get("reward_coins", 0)))
		_last_emitted_sec = -1
		_check_progress()
		if _running and SaveManager.notify_enabled:
			_web_schedule_notification()


func _process(_delta: float) -> void:
	if _running:
		_check_progress()


func start_session(duration_sec: int, reward_coins: int) -> void:
	if duration_sec <= 0:
		return
	_running = true
	_duration_sec = duration_sec
	_reward_coins = max(0, reward_coins)
	_end_unix = Time.get_unix_time_from_system() + float(duration_sec)
	_last_emitted_sec = duration_sec
	SaveManager.set_active_timer(true, _end_unix, _duration_sec, _reward_coins)
	if SaveManager.notify_enabled:
		_web_schedule_notification()
	session_started.emit(_duration_sec, _reward_coins)
	tick.emit(_duration_sec, _duration_sec)


func cancel_session() -> void:
	if not _running:
		return
	_running = false
	_end_unix = 0.0
	_duration_sec = 0
	_reward_coins = 0
	_last_emitted_sec = -1
	SaveManager.set_active_timer(false, 0.0, 0, 0)
	_web_cancel_notification()
	session_cancelled.emit()


func is_running() -> bool:
	return _running


func get_total_sec() -> int:
	return _duration_sec


func get_reward_coins() -> int:
	return _reward_coins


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
		_reward_coins = 0
		_last_emitted_sec = -1
		SaveManager.record_study_session(mins, reward)
		if SaveManager.notify_enabled:
			_web_fire_notification(mins, reward)
		session_completed.emit(reward, mins)
		return
	if rem != _last_emitted_sec:
		_last_emitted_sec = rem
		tick.emit(rem, _duration_sec)


static func request_web_notification_permission() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.CozyNotify && window.CozyNotify.requestPermission()")


static func get_web_notification_status() -> String:
	if not OS.has_feature("web"):
		return "desktop"
	var res: Variant = JavaScriptBridge.eval("window.CozyNotify ? window.CozyNotify.getStatus() : 'unsupported'")
	return str(res) if res != null else "unsupported"


static func clear_web_notification_title() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.CozyNotify && window.CozyNotify.clearTitle()")


func _web_schedule_notification() -> void:
	if not OS.has_feature("web"):
		return
	var mins: int = max(1, int(round(float(_duration_sec) / 60.0)))
	JavaScriptBridge.eval("window.CozyNotify && window.CozyNotify.schedule(%f, %d, %d)" % [_end_unix, mins, _reward_coins])


func _web_fire_notification(mins: int, reward: int) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.CozyNotify && window.CozyNotify.fireNow(%d, %d)" % [mins, reward])


func _web_cancel_notification() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.CozyNotify && window.CozyNotify.cancel()")


static func format_time(sec: int) -> String:
	var s: int = max(0, sec)
	if s >= 3600:
		var hrs: int = floori(float(s) / 3600.0)
		var rem_m: int = floori(float(s % 3600) / 60.0)
		var rem_s: int = s % 60
		return "%d:%02d:%02d" % [hrs, rem_m, rem_s]
	var mins: int = floori(float(s) / 60.0)
	var rem_s2: int = s % 60
	return "%02d:%02d" % [mins, rem_s2]
