extends Node

signal sync_completed(ok: bool, msg: String)
signal friends_refreshed(ok: bool)
signal friend_lookup_result(ok: bool, code: String, msg: String)
signal device_link_result(ok: bool, msg: String)
signal cloud_state_pulled(updated: bool)

const SUPABASE_URL: String = "https://mjijmsxwbwwrttesevtc.supabase.co"
const SUPABASE_PUBLISHABLE_KEY: String = "sb_publishable_DcD_fmfu6Hhsea3fg771gg_XQMwRjIF"
const PUSH_DEBOUNCE_SEC: float = 2.5

var last_sync_status: String = "Not synced yet"
var is_syncing: bool = false

var _http_push: HTTPRequest = null
var _http_save_state: HTTPRequest = null
var _http_pull_state: HTTPRequest = null
var _http_link_device: HTTPRequest = null
var _http_friends: HTTPRequest = null
var _http_lookup: HTTPRequest = null
var _debounce_timer: Timer = null
var _push_busy: bool = false
var _push_queued: bool = false
var _save_state_busy: bool = false
var _pull_busy: bool = false
var _link_busy: bool = false
var _pull_requested_code: String = ""
var _push_after_initial_pull: bool = false
var _pending_link_code: String = ""
var _pending_link_token: String = ""
var _suppress_push_until_ms: int = 0
var _last_pull_ms: int = 0
var _friends_busy: bool = false
var _lookup_busy: bool = false
var _lookup_code: String = ""


func _ready() -> void:
	_http_push = HTTPRequest.new()
	_http_push.timeout = 12.0
	_http_push.accept_gzip = false
	add_child(_http_push)
	_http_push.request_completed.connect(_on_push_completed)

	_http_save_state = HTTPRequest.new()
	_http_save_state.timeout = 12.0
	_http_save_state.accept_gzip = false
	add_child(_http_save_state)
	_http_save_state.request_completed.connect(_on_save_state_completed)

	_http_pull_state = HTTPRequest.new()
	_http_pull_state.timeout = 12.0
	_http_pull_state.accept_gzip = false
	add_child(_http_pull_state)
	_http_pull_state.request_completed.connect(_on_pull_state_completed)

	_http_link_device = HTTPRequest.new()
	_http_link_device.timeout = 15.0
	_http_link_device.accept_gzip = false
	add_child(_http_link_device)
	_http_link_device.request_completed.connect(_on_link_device_completed)

	_http_friends = HTTPRequest.new()
	_http_friends.timeout = 12.0
	_http_friends.accept_gzip = false
	add_child(_http_friends)
	_http_friends.request_completed.connect(_on_friends_completed)

	_http_lookup = HTTPRequest.new()
	_http_lookup.timeout = 12.0
	_http_lookup.accept_gzip = false
	add_child(_http_lookup)
	_http_lookup.request_completed.connect(_on_lookup_completed)

	_debounce_timer = Timer.new()
	_debounce_timer.one_shot = true
	_debounce_timer.wait_time = PUSH_DEBOUNCE_SEC
	add_child(_debounce_timer)
	_debounce_timer.timeout.connect(push_now)

	SaveManager.stats_changed.connect(schedule_push)
	SaveManager.pets_changed.connect(schedule_push)
	SaveManager.coins_changed.connect(func(_c: int) -> void: schedule_push())
	SaveManager.inventory_changed.connect(schedule_push)

	# Initial background pull-then-push shortly after startup (avoid blocking boot!)
	var init_t: Timer = Timer.new()
	init_t.one_shot = true
	init_t.wait_time = 1.2
	add_child(init_t)
	init_t.timeout.connect(func() -> void:
		pull_my_state(true)
		init_t.queue_free()
	)
	init_t.start()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		if Time.get_ticks_msec() - _last_pull_ms > 8000:
			pull_my_state(false)


func _headers(include_json_content_type: bool = false) -> PackedStringArray:
	var arr: PackedStringArray = PackedStringArray([
		"apikey: " + SUPABASE_PUBLISHABLE_KEY,
		"Authorization: Bearer " + SUPABASE_PUBLISHABLE_KEY,
	])
	if include_json_content_type:
		arr.append("Content-Type: application/json")
	if not OS.has_feature("web"):
		arr.append("Accept-Encoding: identity")
	return arr


func schedule_push() -> void:
	if Time.get_ticks_msec() < _suppress_push_until_ms:
		return
	if _debounce_timer != null:
		_debounce_timer.start(PUSH_DEBOUNCE_SEC)


func push_now() -> void:
	if SaveManager.friend_code.is_empty() or SaveManager.edit_token.is_empty():
		return
	if _push_busy:
		_push_queued = true
		return
	_push_busy = true
	is_syncing = true
	last_sync_status = "Syncing…"

	var safe_name: String = SaveManager.display_name.strip_edges()
	if safe_name.is_empty():
		safe_name = "My Homestead"
	if safe_name.length() > 24:
		safe_name = safe_name.substr(0, 24)

	var body_dict: Dictionary = {
		"p_friend_code": SaveManager.friend_code,
		"p_edit_token": SaveManager.edit_token,
		"p_display_name": safe_name,
		"p_streak_days": max(0, SaveManager.streak_days),
		"p_total_study_minutes": max(0, SaveManager.total_study_minutes),
		"p_placed_objects": SaveManager.placed_objects,
		"p_adopted_pets": SaveManager.adopted_pets,
		"p_pet_levels": SaveManager.pet_levels,
	}
	var url: String = SUPABASE_URL + "/rest/v1/rpc/upsert_homestead"
	var err: Error = _http_push.request(url, _headers(true), HTTPClient.METHOD_POST, JSON.stringify(body_dict))
	if err != OK:
		_push_busy = false
		is_syncing = false
		last_sync_status = "Offline"
		sync_completed.emit(false, last_sync_status)


func _on_push_completed(result: int, response_code: int, _headers_out: PackedStringArray, body: PackedByteArray) -> void:
	_push_busy = false
	is_syncing = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY and (parsed as Dictionary).has("total_study_minutes"):
			SaveManager.sync_study_minutes_floor(int((parsed as Dictionary)["total_study_minutes"]))
		last_sync_status = "Synced"
		sync_completed.emit(true, last_sync_status)
		_push_device_state()
	else:
		var err_txt: String = body.get_string_from_utf8()
		if err_txt.length() > 60:
			err_txt = err_txt.substr(0, 60)
		last_sync_status = "Sync error (%d/%d)" % [result, response_code]
		sync_completed.emit(false, last_sync_status)

	if _push_queued:
		_push_queued = false
		schedule_push()


func _push_device_state() -> void:
	if _save_state_busy or SaveManager.friend_code.is_empty() or SaveManager.edit_token.is_empty():
		return
	_save_state_busy = true
	var body_dict: Dictionary = {
		"p_friend_code": SaveManager.friend_code,
		"p_edit_token": SaveManager.edit_token,
		"p_save_data": SaveManager.export_cloud_save_dict(),
		"p_expected_revision": SaveManager.cloud_revision,
	}
	var url: String = SUPABASE_URL + "/rest/v1/rpc/save_device_state"
	var err: Error = _http_save_state.request(url, _headers(true), HTTPClient.METHOD_POST, JSON.stringify(body_dict))
	if err != OK:
		_save_state_busy = false


func _on_save_state_completed(result: int, response_code: int, _headers_out: PackedStringArray, body: PackedByteArray) -> void:
	_save_state_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var resp: Dictionary = parsed as Dictionary
	if bool(resp.get("ok", false)):
		var new_rev: int = int(resp.get("revision", SaveManager.cloud_revision))
		if new_rev > SaveManager.cloud_revision:
			SaveManager.cloud_revision = new_rev
			SaveManager.save_game()
	elif bool(resp.get("conflict", false)):
		pull_my_state(false)


func pull_my_state(push_if_up_to_date: bool = false) -> void:
	if _link_busy:
		return
	if SaveManager.friend_code.is_empty() or SaveManager.edit_token.is_empty():
		if push_if_up_to_date:
			fetch_all_friends()
		return
	if _pull_busy:
		return
	_pull_busy = true
	_pull_requested_code = SaveManager.friend_code
	_push_after_initial_pull = push_if_up_to_date
	_last_pull_ms = Time.get_ticks_msec()
	var body_dict: Dictionary = {
		"p_friend_code": SaveManager.friend_code,
		"p_edit_token": SaveManager.edit_token,
	}
	var url: String = SUPABASE_URL + "/rest/v1/rpc/pull_device_state"
	var err: Error = _http_pull_state.request(url, _headers(true), HTTPClient.METHOD_POST, JSON.stringify(body_dict))
	if err != OK:
		_pull_busy = false
		if _push_after_initial_pull:
			_push_after_initial_pull = false
			push_now()
			fetch_all_friends()


func link_device_from_string(raw_key: String) -> void:
	var s: String = raw_key.strip_edges()
	if s.to_upper().begins_with("COZYLINK:"):
		s = s.substr(9)
	var parts: PackedStringArray = s.split(":")
	if parts.size() != 2:
		device_link_result.emit(false, "Invalid link key format.")
		return
	var code: String = parts[0].strip_edges().to_upper()
	var tok: String = parts[1].strip_edges()
	if code.length() < 4 or code.length() > 12 or tok.length() < 16:
		device_link_result.emit(false, "Invalid link key.")
		return
	if _link_busy:
		device_link_result.emit(false, "Already linking — please wait…")
		return
	if _debounce_timer != null:
		_debounce_timer.stop()
	_suppress_push_until_ms = Time.get_ticks_msec() + 5000
	if _pull_busy and _http_pull_state != null:
		_http_pull_state.cancel_request()
		_pull_busy = false
		_push_after_initial_pull = false
	_link_busy = true
	_pending_link_code = code
	_pending_link_token = tok
	_last_pull_ms = Time.get_ticks_msec()
	var body_dict: Dictionary = {
		"p_friend_code": code,
		"p_edit_token": tok,
	}
	var url: String = SUPABASE_URL + "/rest/v1/rpc/pull_device_state"
	var err: Error = _http_link_device.request(url, _headers(true), HTTPClient.METHOD_POST, JSON.stringify(body_dict))
	if err != OK:
		_link_busy = false
		device_link_result.emit(false, "Could not connect to server.")


func _on_link_device_completed(result: int, response_code: int, _headers_out: PackedStringArray, body: PackedByteArray) -> void:
	_link_busy = false
	var link_code: String = _pending_link_code
	var link_tok: String = _pending_link_token
	_pending_link_code = ""
	_pending_link_token = ""

	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		device_link_result.emit(false, "Connection error (%d/%d). Try again!" % [result, response_code])
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		device_link_result.emit(false, "Invalid server response.")
		return

	var resp: Dictionary = parsed as Dictionary
	var ok: bool = bool(resp.get("ok", false))
	if not ok:
		device_link_result.emit(false, str(resp.get("error", "Invalid device link key.")))
		return

	var remote_rev: int = int(resp.get("revision", 0))
	var plot: Dictionary = {}
	if typeof(resp.get("plot")) == TYPE_DICTIONARY:
		plot = resp.get("plot") as Dictionary
	var save_data: Dictionary = {}
	if typeof(resp.get("save_data")) == TYPE_DICTIONARY:
		save_data = resp.get("save_data") as Dictionary

	_suppress_push_until_ms = Time.get_ticks_msec() + 5000
	_last_pull_ms = Time.get_ticks_msec()
	SaveManager.apply_cloud_save(link_code, link_tok, plot, save_data, remote_rev)
	last_sync_status = "Linked & synced"
	sync_completed.emit(true, last_sync_status)
	fetch_all_friends()
	var nm: String = SaveManager.display_name if not SaveManager.display_name.is_empty() else link_code
	var obj_cnt: int = SaveManager.placed_objects.size()
	device_link_result.emit(true, "Linked to %s! (%d items loaded)" % [nm, obj_cnt])


func _on_pull_state_completed(result: int, response_code: int, _headers_out: PackedStringArray, body: PackedByteArray) -> void:
	_pull_busy = false
	var req_code: String = _pull_requested_code
	_pull_requested_code = ""
	var do_push_after: bool = _push_after_initial_pull
	_push_after_initial_pull = false

	if _link_busy or req_code != SaveManager.friend_code:
		return

	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		cloud_state_pulled.emit(false)
		if do_push_after:
			push_now()
			fetch_all_friends()
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		if do_push_after:
			push_now()
			fetch_all_friends()
		return

	var resp: Dictionary = parsed as Dictionary
	var resp_code: String = str(resp.get("friend_code", "")).strip_edges().to_upper()
	if not resp_code.is_empty() and resp_code != SaveManager.friend_code:
		return

	var ok: bool = bool(resp.get("ok", false))
	var remote_rev: int = int(resp.get("revision", 0))
	var plot: Dictionary = {}
	if typeof(resp.get("plot")) == TYPE_DICTIONARY:
		plot = resp.get("plot") as Dictionary
	var save_data: Dictionary = {}
	if typeof(resp.get("save_data")) == TYPE_DICTIONARY:
		save_data = resp.get("save_data") as Dictionary

	if ok and remote_rev > SaveManager.cloud_revision and (not save_data.is_empty() or not plot.is_empty()):
		_suppress_push_until_ms = Time.get_ticks_msec() + 3000
		SaveManager.apply_cloud_save(SaveManager.friend_code, SaveManager.edit_token, plot, save_data, remote_rev)
		last_sync_status = "Synced from cloud"
		sync_completed.emit(true, last_sync_status)
		fetch_all_friends()
		cloud_state_pulled.emit(true)
	else:
		cloud_state_pulled.emit(false)
		if do_push_after:
			push_now()
			fetch_all_friends()


func fetch_all_friends() -> void:
	if SaveManager.friend_codes.is_empty():
		friends_refreshed.emit(true)
		return
	if _friends_busy:
		return
	_friends_busy = true
	var code_list: String = ",".join(SaveManager.friend_codes)
	var url: String = "%s/rest/v1/homestead_plots?friend_code=in.(%s)&select=friend_code,display_name,streak_days,total_study_minutes,placed_objects,adopted_pets,pet_levels,updated_at" % [
		SUPABASE_URL,
		code_list.uri_encode(),
	]
	var err: Error = _http_friends.request(url, _headers(false), HTTPClient.METHOD_GET)
	if err != OK:
		_friends_busy = false
		friends_refreshed.emit(false)


func _on_friends_completed(result: int, response_code: int, _headers_out: PackedStringArray, body: PackedByteArray) -> void:
	_friends_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		friends_refreshed.emit(false)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_ARRAY:
		friends_refreshed.emit(false)
		return
	var updated_any: bool = false
	for row_var: Variant in (parsed as Array):
		if typeof(row_var) == TYPE_DICTIONARY:
			var row: Dictionary = row_var as Dictionary
			var code: String = str(row.get("friend_code", "")).strip_edges().to_upper()
			if not code.is_empty():
				SaveManager.update_friend_cache(code, row, false)
				updated_any = true
	if updated_any:
		SaveManager.save_game()
	friends_refreshed.emit(true)


func add_friend_by_code(raw_code: String) -> void:
	var code: String = raw_code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if code.length() < 4 or code.length() > 12:
		friend_lookup_result.emit(false, code, "Enter a valid friend code (e.g. K7M4P2).")
		return
	if code == SaveManager.friend_code:
		friend_lookup_result.emit(false, code, "That's your own homestead code!")
		return
	if SaveManager.friend_codes.has(code):
		friend_lookup_result.emit(false, code, "Already in your neighborhood!")
		return
	if SaveManager.friend_codes.size() >= SaveManager.MAX_FRIENDS:
		friend_lookup_result.emit(false, code, "Neighborhood full (max %d friends)." % SaveManager.MAX_FRIENDS)
		return
	if _lookup_busy:
		friend_lookup_result.emit(false, code, "Still checking previous code…")
		return
	_lookup_busy = true
	_lookup_code = code
	var url: String = "%s/rest/v1/homestead_plots?friend_code=eq.%s&select=friend_code,display_name,streak_days,total_study_minutes,placed_objects,adopted_pets,pet_levels,updated_at" % [
		SUPABASE_URL,
		code.uri_encode(),
	]
	var err: Error = _http_lookup.request(url, _headers(false), HTTPClient.METHOD_GET)
	if err != OK:
		_lookup_busy = false
		friend_lookup_result.emit(false, code, "Could not connect. Try again!")


func _on_lookup_completed(result: int, response_code: int, _headers_out: PackedStringArray, body: PackedByteArray) -> void:
	_lookup_busy = false
	var code: String = _lookup_code
	_lookup_code = ""
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		friend_lookup_result.emit(false, code, "Connection error (%d/%d). Try again!" % [result, response_code])
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_ARRAY or (parsed as Array).is_empty():
		friend_lookup_result.emit(false, code, "No homestead found for code %s." % code)
		return
	var row: Dictionary = (parsed as Array)[0] as Dictionary
	var actual_code: String = str(row.get("friend_code", code)).strip_edges().to_upper()
	var nm: String = str(row.get("display_name", actual_code))
	SaveManager.add_friend_code(actual_code, row)
	friend_lookup_result.emit(true, actual_code, "Added %s to your neighborhood!" % nm)
