extends Node

signal sync_completed(ok: bool, msg: String)
signal friends_refreshed(ok: bool)
signal friend_lookup_result(ok: bool, code: String, msg: String)

const SUPABASE_URL: String = "https://mjijmsxwbwwrttesevtc.supabase.co"
const SUPABASE_PUBLISHABLE_KEY: String = "sb_publishable_DcD_fmfu6Hhsea3fg771gg_XQMwRjIF"
const PUSH_DEBOUNCE_SEC: float = 2.5

var last_sync_status: String = "Not synced yet"
var is_syncing: bool = false

var _http_push: HTTPRequest = null
var _http_friends: HTTPRequest = null
var _http_lookup: HTTPRequest = null
var _debounce_timer: Timer = null
var _push_busy: bool = false
var _push_queued: bool = false
var _friends_busy: bool = false
var _lookup_busy: bool = false
var _lookup_code: String = ""


func _ready() -> void:
	_http_push = HTTPRequest.new()
	_http_push.timeout = 12.0
	_http_push.accept_gzip = false
	add_child(_http_push)
	_http_push.request_completed.connect(_on_push_completed)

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

	# Initial background sync shortly after startup (avoid blocking boot!)
	var init_t: Timer = Timer.new()
	init_t.one_shot = true
	init_t.wait_time = 1.6
	add_child(init_t)
	init_t.timeout.connect(func() -> void:
		push_now()
		fetch_all_friends()
		init_t.queue_free()
	)
	init_t.start()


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
	else:
		var err_txt: String = body.get_string_from_utf8()
		if err_txt.length() > 60:
			err_txt = err_txt.substr(0, 60)
		last_sync_status = "Sync error (%d/%d)" % [result, response_code]
		sync_completed.emit(false, last_sync_status)

	if _push_queued:
		_push_queued = false
		schedule_push()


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
