extends Node

signal coins_changed(new_coins: int)
signal inventory_changed()
signal stats_changed()
signal pets_changed()
signal night_mode_changed(is_night: bool)
signal audio_settings_changed()
signal friends_changed()
signal cloud_save_applied()

const DEFAULT_SAVE_PATH: String = "user://homestead_save.json"
const MAX_FRIENDS: int = 8
const FRIEND_CODE_CHARS: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ONE_TIME_COUPONS: Dictionary = {
	"RICI5": {"coins": 5, "label": "Rici5"},
}

var save_path: String = DEFAULT_SAVE_PATH
var INFINITE_COINS_TEST_MODE: bool = false
var coins: int = 3
var redeemed_coupons: Array[String] = []
var streak_days: int = 1
var last_study_date: String = ""
var total_study_minutes: int = 0
var inventory: Dictionary = {}
var placed_objects: Array = []
var adopted_pets: Array[String] = []
var pet_levels: Dictionary = {} # pet_id -> int
var highest_house_level: int = 1
var is_night: bool = false
var sound_enabled: bool = true
var ambience_mode: String = "nature" # "nature", "rain", "fireplace", "off"
var notify_enabled: bool = true
var friend_code: String = ""
var edit_token: String = ""
var display_name: String = ""
var show_own_nameplate: bool = true
var cloud_revision: int = 0
var friend_codes: Array[String] = []
var friend_cache: Dictionary = {} # friend_code -> plot dict
var next_uid: int = 2
var active_timer: Dictionary = {
	"running": false,
	"end_unix": 0.0,
	"duration_sec": 0,
	"reward_coins": 1,
}
var pending_celebration: Dictionary = {
	"pending": false,
	"reward_coins": 0,
	"minutes": 0,
}


func _ready() -> void:
	load_game()


func _init_default_state() -> void:
	INFINITE_COINS_TEST_MODE = false
	coins = 3
	redeemed_coupons = []
	streak_days = 1
	last_study_date = ""
	total_study_minutes = 0
	inventory = {}
	adopted_pets = []
	pet_levels = {}
	highest_house_level = 1
	is_night = false
	sound_enabled = true
	ambience_mode = "nature"
	notify_enabled = true
	show_own_nameplate = true
	cloud_revision = 0
	placed_objects = [
		{
			"uid": 1,
			"item_id": "cottage_lv1",
			"gx": 6,
			"gz": 5,
			"rot": 0,
		},
	]
	next_uid = 2
	active_timer = {
		"running": false,
		"end_unix": 0.0,
		"duration_sec": 0,
		"reward_coins": 1,
	}
	pending_celebration = {
		"pending": false,
		"reward_coins": 0,
		"minutes": 0,
	}


func load_game(custom_path: String = "") -> void:
	if not custom_path.is_empty():
		save_path = custom_path
	if not FileAccess.file_exists(save_path):
		_init_default_state()
		_ensure_social_identity()
		save_game()
		_emit_all()
		return

	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		_init_default_state()
		_emit_all()
		return

	var raw_text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_init_default_state()
		_emit_all()
		return

	var d: Dictionary = parsed as Dictionary
	INFINITE_COINS_TEST_MODE = bool(d.get("test_mode_unlocked", false))
	var raw_coins: int = int(d.get("coins", 3))
	if not INFINITE_COINS_TEST_MODE and raw_coins >= 999000:
		coins = 3
	else:
		coins = max(0, raw_coins)
	redeemed_coupons = []
	var raw_rc: Variant = d.get("redeemed_coupons", [])
	if typeof(raw_rc) == TYPE_ARRAY:
		for rc_var: Variant in (raw_rc as Array):
			var rcs: String = str(rc_var).strip_edges().to_upper()
			if not rcs.is_empty() and not redeemed_coupons.has(rcs):
				redeemed_coupons.append(rcs)
	streak_days = int(d.get("streak_days", 1))
	last_study_date = str(d.get("last_study_date", ""))
	total_study_minutes = int(d.get("total_study_minutes", 0))
	highest_house_level = max(1, int(d.get("highest_house_level", 1)))
	is_night = bool(d.get("is_night", false))
	sound_enabled = bool(d.get("sound_enabled", true))
	var raw_amb: String = str(d.get("ambience_mode", "nature"))
	if raw_amb in ["nature", "rain", "fireplace", "off"]:
		ambience_mode = raw_amb
	else:
		ambience_mode = "nature"
	notify_enabled = bool(d.get("notify_enabled", true))
	friend_code = str(d.get("friend_code", "")).strip_edges().to_upper()
	edit_token = str(d.get("edit_token", "")).strip_edges()
	display_name = str(d.get("display_name", "")).strip_edges()
	show_own_nameplate = bool(d.get("show_own_nameplate", true))
	cloud_revision = max(0, int(d.get("cloud_revision", 0)))
	friend_codes = []
	var raw_fc: Variant = d.get("friend_codes", [])
	if typeof(raw_fc) == TYPE_ARRAY:
		for c_var: Variant in (raw_fc as Array):
			var cs: String = str(c_var).strip_edges().to_upper()
			if cs.length() >= 4 and cs != friend_code and not friend_codes.has(cs) and friend_codes.size() < MAX_FRIENDS:
				friend_codes.append(cs)
	friend_cache = {}
	var raw_fcache: Variant = d.get("friend_cache", {})
	if typeof(raw_fcache) == TYPE_DICTIONARY:
		var fcd: Dictionary = raw_fcache as Dictionary
		for fk: Variant in fcd.keys():
			var fks: String = str(fk).strip_edges().to_upper()
			if friend_codes.has(fks) and typeof(fcd[fk]) == TYPE_DICTIONARY:
				friend_cache[fks] = fcd[fk] as Dictionary
	next_uid = int(d.get("next_uid", 2))
	_ensure_social_identity()

	inventory = {}
	var raw_inv: Variant = d.get("inventory", {})
	if typeof(raw_inv) == TYPE_DICTIONARY:
		var inv_dict: Dictionary = raw_inv as Dictionary
		for k: Variant in inv_dict.keys():
			var count: int = int(inv_dict[k])
			if count > 0:
				inventory[str(k)] = count

	placed_objects = []
	var raw_placed: Variant = d.get("placed_objects", [])
	if typeof(raw_placed) == TYPE_ARRAY:
		var arr: Array = raw_placed as Array
		for entry: Variant in arr:
			if typeof(entry) == TYPE_DICTIONARY:
				var ed: Dictionary = entry as Dictionary
				var item_id: String = str(ed.get("item_id", ""))
				if ItemCatalog.has_item(item_id):
					var uid: int = int(ed.get("uid", next_uid))
					if uid >= next_uid:
						next_uid = uid + 1
					var entry_out: Dictionary = {
						"uid": uid,
						"item_id": item_id,
						"gx": int(ed.get("gx", 0)),
						"gz": int(ed.get("gz", 0)),
						"rot": posmod(int(ed.get("rot", 0)), 4),
					}
					if ed.has("prime_color"):
						entry_out["prime_color"] = str(ed["prime_color"])
					if ed.has("parked_garage_uid"):
						entry_out["parked_garage_uid"] = int(ed["parked_garage_uid"])
					if ed.has("park_mode"):
						entry_out["park_mode"] = str(ed["park_mode"])
					if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
						var inh: Dictionary = ed["inhabitant"] as Dictionary
						var inh_pid: String = str(inh.get("pet_id", ""))
						if ItemCatalog.has_pet(inh_pid):
							var inh_max: int = ItemCatalog.get_pet_max_level(inh_pid)
							entry_out["inhabitant"] = {
								"pet_id": inh_pid,
								"level": clampi(int(inh.get("level", 1)), 1, inh_max),
							}
					placed_objects.append(entry_out)
					if item_id.begins_with("cottage_"):
						var ci: Dictionary = ItemCatalog.get_item(item_id)
						highest_house_level = max(highest_house_level, int(ci.get("level", 1)))

	adopted_pets = []
	var raw_pets: Variant = d.get("adopted_pets", [])
	if typeof(raw_pets) == TYPE_ARRAY:
		for p_var: Variant in (raw_pets as Array):
			var pid: String = str(p_var)
			if ItemCatalog.has_pet(pid) and not adopted_pets.has(pid):
				adopted_pets.append(pid)

	pet_levels = {}
	var raw_pet_levels: Variant = d.get("pet_levels", {})
	if typeof(raw_pet_levels) == TYPE_DICTIONARY:
		var pld: Dictionary = raw_pet_levels as Dictionary
		for pk: Variant in pld.keys():
			var pid_k: String = str(pk)
			if ItemCatalog.has_pet(pid_k):
				var max_l: int = ItemCatalog.get_pet_max_level(pid_k)
				pet_levels[pid_k] = clampi(int(pld[pk]), 1, max_l)

	# Legacy migration: move global pet_snail into first unoccupied garden_bed_lv1!
	if adopted_pets.has("pet_snail"):
		adopted_pets.erase("pet_snail")
		var mig_lvl: int = clampi(int(pet_levels.get("pet_snail", 1)), 1, ItemCatalog.get_pet_max_level("pet_snail"))
		for po_var: Variant in placed_objects:
			if typeof(po_var) != TYPE_DICTIONARY:
				continue
			var po: Dictionary = po_var as Dictionary
			if str(po.get("item_id", "")) == "garden_bed_lv1" and not po.has("inhabitant"):
				po["inhabitant"] = {"pet_id": "pet_snail", "level": mig_lvl}
				break

	# Legacy migration: move global adopted dogs into unoccupied dog houses (leaving overflow safely in adopted_pets)
	for dog_id: String in ["pet_dog_corgi", "pet_dog_shiba", "pet_dog_spotted"]:
		if not adopted_pets.has(dog_id):
			continue
		for po_var2: Variant in placed_objects:
			if typeof(po_var2) != TYPE_DICTIONARY:
				continue
			var po2: Dictionary = po_var2 as Dictionary
			if ItemCatalog.is_dog_house(str(po2.get("item_id", ""))) and not po2.has("inhabitant"):
				po2["inhabitant"] = {"pet_id": dog_id, "level": 1}
				adopted_pets.erase(dog_id)
				break

	var raw_timer: Variant = d.get("active_timer", {})
	if typeof(raw_timer) == TYPE_DICTIONARY:
		var td: Dictionary = raw_timer as Dictionary
		active_timer = {
			"running": bool(td.get("running", false)),
			"end_unix": float(td.get("end_unix", 0.0)),
			"duration_sec": int(td.get("duration_sec", 0)),
			"reward_coins": int(td.get("reward_coins", 1)),
		}
	else:
		active_timer = {
			"running": false,
			"end_unix": 0.0,
			"duration_sec": 0,
			"reward_coins": 1,
		}

	var raw_cel: Variant = d.get("pending_celebration", {})
	if typeof(raw_cel) == TYPE_DICTIONARY:
		var cd: Dictionary = raw_cel as Dictionary
		pending_celebration = {
			"pending": bool(cd.get("pending", false)),
			"reward_coins": max(0, int(cd.get("reward_coins", 0))),
			"minutes": max(0, int(cd.get("minutes", 0))),
		}
	else:
		pending_celebration = {
			"pending": false,
			"reward_coins": 0,
			"minutes": 0,
		}

	_emit_all()


func save_game() -> void:
	var data: Dictionary = {
		"coins": coins,
		"redeemed_coupons": redeemed_coupons,
		"test_mode_unlocked": INFINITE_COINS_TEST_MODE,
		"streak_days": streak_days,
		"last_study_date": last_study_date,
		"total_study_minutes": total_study_minutes,
		"inventory": inventory,
		"placed_objects": placed_objects,
		"adopted_pets": adopted_pets,
		"pet_levels": pet_levels,
		"highest_house_level": highest_house_level,
		"is_night": is_night,
		"sound_enabled": sound_enabled,
		"ambience_mode": ambience_mode,
		"notify_enabled": notify_enabled,
		"friend_code": friend_code,
		"edit_token": edit_token,
		"display_name": display_name,
		"show_own_nameplate": show_own_nameplate,
		"cloud_revision": cloud_revision,
		"friend_codes": friend_codes,
		"friend_cache": friend_cache,
		"next_uid": next_uid,
		"active_timer": active_timer,
		"pending_celebration": pending_celebration,
	}
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))
		file.close()


func reset_save() -> void:
	var keep_coupons: Array[String] = redeemed_coupons.duplicate()
	var keep_code: String = friend_code
	var keep_tok: String = edit_token
	var keep_name: String = display_name
	var keep_show_tag: bool = show_own_nameplate
	var keep_rev: int = cloud_revision
	var keep_friends: Array[String] = friend_codes.duplicate()
	var keep_cache: Dictionary = friend_cache.duplicate(true)
	_init_default_state()
	redeemed_coupons = keep_coupons
	friend_code = keep_code
	edit_token = keep_tok
	display_name = keep_name
	show_own_nameplate = keep_show_tag
	cloud_revision = keep_rev
	friend_codes = keep_friends
	friend_cache = keep_cache
	_ensure_social_identity()
	save_game()
	_emit_all()


func _ensure_social_identity() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	if friend_code.length() < 4:
		var out: String = ""
		for _i: int in range(6):
			out += FRIEND_CODE_CHARS[rng.randi_range(0, FRIEND_CODE_CHARS.length() - 1)]
		friend_code = out
	if edit_token.length() < 16:
		var tok: String = ""
		var pool: String = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
		for _i: int in range(28):
			tok += pool[rng.randi_range(0, pool.length() - 1)]
		edit_token = tok


func set_display_name(nm: String) -> void:
	var clean: String = nm.strip_edges()
	if clean.length() > 24:
		clean = clean.substr(0, 24)
	display_name = clean
	save_game()
	friends_changed.emit()


func set_show_own_nameplate(show_tag: bool) -> void:
	if show_own_nameplate == show_tag:
		return
	show_own_nameplate = show_tag
	save_game()
	friends_changed.emit()


func export_cloud_save_dict() -> Dictionary:
	return {
		"coins": coins,
		"redeemed_coupons": redeemed_coupons.duplicate(),
		"test_mode_unlocked": INFINITE_COINS_TEST_MODE,
		"streak_days": streak_days,
		"last_study_date": last_study_date,
		"total_study_minutes": total_study_minutes,
		"inventory": inventory.duplicate(true),
		"placed_objects": placed_objects.duplicate(true),
		"adopted_pets": adopted_pets.duplicate(),
		"pet_levels": pet_levels.duplicate(true),
		"highest_house_level": highest_house_level,
		"is_night": is_night,
		"sound_enabled": sound_enabled,
		"ambience_mode": ambience_mode,
		"notify_enabled": notify_enabled,
		"display_name": display_name,
		"show_own_nameplate": show_own_nameplate,
		"friend_codes": friend_codes.duplicate(),
		"next_uid": next_uid,
		"active_timer": active_timer.duplicate(true),
		"pending_celebration": pending_celebration.duplicate(true),
	}


func apply_cloud_save(new_code: String, new_token: String, plot: Dictionary, save_data: Dictionary, new_revision: int) -> void:
	var has_save: bool = not save_data.is_empty()
	var src: Dictionary = save_data if has_save else plot
	var same_account: bool = (new_code.strip_edges().to_upper() == friend_code)
	var prev_coupons: Array[String] = redeemed_coupons.duplicate()
	if not same_account:
		friend_cache = {}

	friend_code = new_code.strip_edges().to_upper()
	edit_token = new_token.strip_edges()
	cloud_revision = max(0, new_revision)

	display_name = str(src.get("display_name", plot.get("display_name", display_name))).strip_edges()
	if display_name.length() > 24:
		display_name = display_name.substr(0, 24)
	if has_save:
		INFINITE_COINS_TEST_MODE = bool(src.get("test_mode_unlocked", INFINITE_COINS_TEST_MODE))
		coins = max(0, int(src.get("coins", coins)))
		if same_account:
			redeemed_coupons = prev_coupons
		else:
			redeemed_coupons = []
		var raw_rc: Variant = src.get("redeemed_coupons", [])
		if typeof(raw_rc) == TYPE_ARRAY:
			for rc_var: Variant in (raw_rc as Array):
				var rcs: String = str(rc_var).strip_edges().to_upper()
				if not rcs.is_empty() and not redeemed_coupons.has(rcs):
					redeemed_coupons.append(rcs)
		last_study_date = str(src.get("last_study_date", ""))
		is_night = bool(src.get("is_night", is_night))
		sound_enabled = bool(src.get("sound_enabled", sound_enabled))
		var raw_amb: String = str(src.get("ambience_mode", ambience_mode))
		ambience_mode = raw_amb if raw_amb in ["nature", "rain", "fireplace", "off"] else "nature"
		notify_enabled = bool(src.get("notify_enabled", notify_enabled))
		show_own_nameplate = bool(src.get("show_own_nameplate", show_own_nameplate))
		var raw_inv: Variant = src.get("inventory", {})
		inventory = {}
		if typeof(raw_inv) == TYPE_DICTIONARY:
			for k: Variant in (raw_inv as Dictionary).keys():
				var cnt: int = int((raw_inv as Dictionary)[k])
				if cnt > 0 and ItemCatalog.has_item(str(k)):
					inventory[str(k)] = cnt
		var raw_fc: Variant = src.get("friend_codes", friend_codes)
		if typeof(raw_fc) == TYPE_ARRAY:
			friend_codes = []
			for c_var: Variant in (raw_fc as Array):
				var cs: String = str(c_var).strip_edges().to_upper()
				if cs.length() >= 4 and cs != friend_code and not friend_codes.has(cs) and friend_codes.size() < MAX_FRIENDS:
					friend_codes.append(cs)
		var raw_timer: Variant = src.get("active_timer", {})
		if typeof(raw_timer) == TYPE_DICTIONARY:
			var td: Dictionary = raw_timer as Dictionary
			active_timer = {
				"running": bool(td.get("running", false)),
				"end_unix": float(td.get("end_unix", 0.0)),
				"duration_sec": int(td.get("duration_sec", 0)),
				"reward_coins": int(td.get("reward_coins", 1)),
			}
		var raw_cel: Variant = src.get("pending_celebration", {})
		if typeof(raw_cel) == TYPE_DICTIONARY:
			var cd: Dictionary = raw_cel as Dictionary
			pending_celebration = {
				"pending": bool(cd.get("pending", false)),
				"reward_coins": max(0, int(cd.get("reward_coins", 0))),
				"minutes": max(0, int(cd.get("minutes", 0))),
			}

	streak_days = max(1, int(src.get("streak_days", plot.get("streak_days", 1))))
	total_study_minutes = max(int(src.get("total_study_minutes", 0)), int(plot.get("total_study_minutes", 0)))
	highest_house_level = max(1, int(src.get("highest_house_level", 1)))
	next_uid = max(2, int(src.get("next_uid", 2)))

	placed_objects = []
	var raw_placed: Variant = src.get("placed_objects", [])
	if typeof(raw_placed) != TYPE_ARRAY or (raw_placed as Array).is_empty():
		raw_placed = plot.get("placed_objects", [])
	if typeof(raw_placed) == TYPE_ARRAY:
		for entry: Variant in (raw_placed as Array):
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var ed: Dictionary = entry as Dictionary
			var item_id: String = str(ed.get("item_id", ""))
			if not ItemCatalog.has_item(item_id):
				continue
			var uid: int = int(ed.get("uid", next_uid))
			if uid >= next_uid:
				next_uid = uid + 1
			var entry_out: Dictionary = {
				"uid": uid,
				"item_id": item_id,
				"gx": int(ed.get("gx", 0)),
				"gz": int(ed.get("gz", 0)),
				"rot": posmod(int(ed.get("rot", 0)), 4),
			}
			if ed.has("prime_color"):
				entry_out["prime_color"] = str(ed["prime_color"])
			if ed.has("parked_garage_uid"):
				entry_out["parked_garage_uid"] = int(ed["parked_garage_uid"])
			if ed.has("park_mode"):
				entry_out["park_mode"] = str(ed["park_mode"])
			if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
				var inh: Dictionary = ed["inhabitant"] as Dictionary
				var inh_pid: String = str(inh.get("pet_id", ""))
				if ItemCatalog.has_pet(inh_pid):
					entry_out["inhabitant"] = {
						"pet_id": inh_pid,
						"level": clampi(int(inh.get("level", 1)), 1, ItemCatalog.get_pet_max_level(inh_pid)),
					}
			placed_objects.append(entry_out)
			if item_id.begins_with("cottage_"):
				var ci: Dictionary = ItemCatalog.get_item(item_id)
				highest_house_level = max(highest_house_level, int(ci.get("level", 1)))

	if placed_objects.is_empty():
		placed_objects = [{"uid": 1, "item_id": "cottage_lv1", "gx": 6, "gz": 5, "rot": 0}]

	adopted_pets = []
	var raw_pets: Variant = src.get("adopted_pets", plot.get("adopted_pets", []))
	if typeof(raw_pets) == TYPE_ARRAY:
		for p_var: Variant in (raw_pets as Array):
			var pid: String = str(p_var)
			if ItemCatalog.has_pet(pid) and not adopted_pets.has(pid):
				adopted_pets.append(pid)

	pet_levels = {}
	var raw_pl: Variant = src.get("pet_levels", plot.get("pet_levels", {}))
	if typeof(raw_pl) == TYPE_DICTIONARY:
		for pk: Variant in (raw_pl as Dictionary).keys():
			var pid_k: String = str(pk)
			if ItemCatalog.has_pet(pid_k):
				pet_levels[pid_k] = clampi(int((raw_pl as Dictionary)[pk]), 1, ItemCatalog.get_pet_max_level(pid_k))

	save_game()
	_emit_all()
	cloud_save_applied.emit()


func add_friend_code(code: String, plot_data: Dictionary = {}) -> bool:
	var clean: String = code.strip_edges().to_upper()
	if clean.length() < 4 or clean == friend_code or friend_codes.size() >= MAX_FRIENDS:
		return false
	if not friend_codes.has(clean):
		friend_codes.append(clean)
	if not plot_data.is_empty():
		friend_cache[clean] = plot_data
	save_game()
	friends_changed.emit()
	return true


func remove_friend_code(code: String) -> void:
	var clean: String = code.strip_edges().to_upper()
	friend_codes.erase(clean)
	friend_cache.erase(clean)
	save_game()
	friends_changed.emit()


func update_friend_cache(code: String, plot_data: Dictionary, persist: bool = true) -> void:
	var clean: String = code.strip_edges().to_upper()
	if clean.is_empty():
		return
	friend_cache[clean] = plot_data
	if persist:
		save_game()


func get_coins_display() -> String:
	return "INF" if INFINITE_COINS_TEST_MODE else str(coins)


func add_coins(amount: int) -> void:
	coins = max(0, coins + amount)
	save_game()
	coins_changed.emit(coins)


func spend_coins(amount: int) -> bool:
	if INFINITE_COINS_TEST_MODE:
		coins_changed.emit(coins)
		return true
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	save_game()
	coins_changed.emit(coins)
	return true


func redeem_coupon(code: String) -> Dictionary:
	var clean: String = code.strip_edges().to_upper()
	if clean == "FAEBE":
		INFINITE_COINS_TEST_MODE = true
		save_game()
		coins_changed.emit(coins)
		stats_changed.emit()
		return {"ok": true, "msg": "Code FAEBE active! Infinite coins & 5s demo timer unlocked."}
	if ONE_TIME_COUPONS.has(clean):
		if redeemed_coupons.has(clean):
			return {"ok": false, "msg": "Code already redeemed."}
		var info: Dictionary = ONE_TIME_COUPONS[clean] as Dictionary
		var bonus: int = int(info.get("coins", 0))
		var lbl: String = str(info.get("label", clean))
		redeemed_coupons.append(clean)
		coins += bonus
		save_game()
		coins_changed.emit(coins)
		stats_changed.emit()
		return {"ok": true, "msg": "Code %s redeemed! +%d coins added." % [lbl, bonus]}
	return {"ok": false, "msg": "Invalid coupon code."}


func disable_test_mode() -> void:
	INFINITE_COINS_TEST_MODE = false
	if coins >= 999000:
		coins = 3
	save_game()
	coins_changed.emit(coins)
	stats_changed.emit()


func add_inventory(item_id: String, qty: int) -> void:
	if qty <= 0:
		return
	inventory[item_id] = get_inventory_count(item_id) + qty
	save_game()
	inventory_changed.emit()


func consume_inventory(item_id: String) -> bool:
	var count: int = get_inventory_count(item_id)
	if count <= 0:
		return false
	if count == 1:
		inventory.erase(item_id)
	else:
		inventory[item_id] = count - 1
	save_game()
	inventory_changed.emit()
	return true


func get_inventory_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func get_total_bag_count() -> int:
	var total: int = 0
	for k: Variant in inventory.keys():
		total += int(inventory[k])
	return total


func allocate_uid() -> int:
	var uid: int = next_uid
	next_uid += 1
	return uid


func buy_item_bundle(item_id: String) -> bool:
	if not ItemCatalog.has_item(item_id):
		return false
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var req_lv: int = int(info.get("requires_house_lv", 0))
	if req_lv > 0 and get_max_house_level() < req_lv:
		return false
	if bool(info.get("requires_garage", false)) and not has_any_garage():
		return false
	var cost: int = int(info.get("cost", 1))
	var bundle: int = int(info.get("bundle", 1))
	if not INFINITE_COINS_TEST_MODE:
		if coins < cost:
			return false
		coins -= cost
	inventory[item_id] = get_inventory_count(item_id) + bundle
	save_game()
	coins_changed.emit(coins)
	inventory_changed.emit()
	return true


func has_pet(pet_id: String) -> bool:
	return adopted_pets.has(pet_id)


func can_unlock_pet(pet_id: String) -> bool:
	if not ItemCatalog.has_pet(pet_id):
		return false
	var info: Dictionary = ItemCatalog.get_pet(pet_id)
	var req_lv: int = int(info.get("requires_house_lv", 0))
	if req_lv > 0 and get_max_house_level() < req_lv:
		return false
	if bool(info.get("requires_dog_house", false)) and not has_any_dog_house():
		return false
	if bool(info.get("requires_garden_bed", false)) and not has_placed_item("garden_bed_lv1"):
		return false
	if bool(info.get("requires_pond", false)) and not has_placed_item("cozy_pond"):
		return false
	if bool(info.get("requires_flower", false)) and not has_placed_item("flower_patch"):
		return false
	if bool(info.get("requires_rabbit_cage", false)) and not has_placed_item("rabbit_cage"):
		return false
	return true


func has_any_dog_house() -> bool:
	for entry: Variant in placed_objects:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if ItemCatalog.is_dog_house(str((entry as Dictionary).get("item_id", ""))):
			return true
	return false


func count_habitats(host_item_id: String) -> Dictionary:
	var total: int = 0
	var occupied: int = 0
	var empty_uid: int = -1
	for entry: Variant in placed_objects:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = entry as Dictionary
		if ItemCatalog.matches_habitat_host(str(ed.get("item_id", "")), host_item_id):
			total += 1
			if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
				occupied += 1
			elif empty_uid < 0:
				empty_uid = int(ed.get("uid", -1))
	return {"total": total, "occupied": occupied, "empty_uid": empty_uid}


func get_pet_level(pet_id: String) -> int:
	if not ItemCatalog.has_pet(pet_id):
		return 1
	var max_l: int = ItemCatalog.get_pet_max_level(pet_id)
	return clampi(int(pet_levels.get(pet_id, 1)), 1, max_l)


func set_pet_level(pet_id: String, lvl: int) -> void:
	if not ItemCatalog.has_pet(pet_id):
		return
	var max_l: int = ItemCatalog.get_pet_max_level(pet_id)
	pet_levels[pet_id] = clampi(lvl, 1, max_l)
	save_game()
	pets_changed.emit()


func adopt_pet(pet_id: String) -> bool:
	if not can_unlock_pet(pet_id) or has_pet(pet_id):
		return false
	var info: Dictionary = ItemCatalog.get_pet(pet_id)
	var cost: int = int(info.get("cost", 1))
	if not spend_coins(cost):
		return false
	adopted_pets.append(pet_id)
	save_game()
	pets_changed.emit()
	return true


func get_max_house_level() -> int:
	var best: int = highest_house_level
	for entry: Variant in placed_objects:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var item_id: String = str((entry as Dictionary).get("item_id", ""))
		if item_id.begins_with("cottage_"):
			var info: Dictionary = ItemCatalog.get_item(item_id)
			best = max(best, int(info.get("level", 1)))
	return best


func note_house_level(lvl: int) -> void:
	if lvl > highest_house_level:
		highest_house_level = lvl
		save_game()


func has_placed_item(item_id: String) -> bool:
	for entry: Variant in placed_objects:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str((entry as Dictionary).get("item_id", "")) == item_id:
			return true
	return false


func has_any_garage() -> bool:
	for entry: Variant in placed_objects:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if ItemCatalog.is_garage(str((entry as Dictionary).get("item_id", ""))):
			return true
	return false


func set_night_mode(night: bool) -> void:
	is_night = night
	save_game()
	night_mode_changed.emit(is_night)


func record_study_session(minutes: int, reward_coins: int) -> void:
	total_study_minutes += max(0, minutes)
	var today: String = Time.get_date_string_from_system()
	if last_study_date.is_empty():
		streak_days = 1
		last_study_date = today
	elif last_study_date != today:
		streak_days += 1
		last_study_date = today
	coins += max(0, reward_coins)
	active_timer = {
		"running": false,
		"end_unix": 0.0,
		"duration_sec": 0,
		"reward_coins": 1,
	}
	pending_celebration = {
		"pending": true,
		"reward_coins": max(0, reward_coins),
		"minutes": max(1, minutes),
	}
	save_game()
	coins_changed.emit(coins)
	stats_changed.emit()


func sync_study_minutes_floor(server_mins: int) -> void:
	if server_mins > total_study_minutes:
		total_study_minutes = server_mins
		save_game()
		stats_changed.emit()


func clear_pending_celebration() -> void:
	pending_celebration = {
		"pending": false,
		"reward_coins": 0,
		"minutes": 0,
	}
	save_game()


func set_active_timer(running: bool, end_unix: float, duration_sec: int, reward_coins: int) -> void:
	active_timer = {
		"running": running,
		"end_unix": end_unix,
		"duration_sec": duration_sec,
		"reward_coins": reward_coins,
	}
	save_game()


func set_sound_enabled(enabled: bool) -> void:
	if sound_enabled == enabled:
		return
	sound_enabled = enabled
	save_game()
	audio_settings_changed.emit()


func set_ambience_mode(mode: String) -> void:
	var clean: String = mode if mode in ["nature", "rain", "fireplace", "off"] else "nature"
	if ambience_mode == clean:
		return
	ambience_mode = clean
	save_game()
	audio_settings_changed.emit()


func set_notify_enabled(enabled: bool) -> void:
	if notify_enabled == enabled:
		return
	notify_enabled = enabled
	save_game()
	audio_settings_changed.emit()


func _emit_all() -> void:
	coins_changed.emit(coins)
	inventory_changed.emit()
	stats_changed.emit()
	pets_changed.emit()
	night_mode_changed.emit(is_night)
	audio_settings_changed.emit()
	friends_changed.emit()
