extends SceneTree

var _failures: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		print("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Study Homestead Feature Verification ===")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var catalog: Node = root.get_node_or_null("ItemCatalog")
	_check(save_mgr != null and catalog != null, "Autoloads ready")

	var test_save: String = "user://verify_features_save.json"
	save_mgr.load_game(test_save)
	save_mgr.reset_save()

	# 1. Garden (nature) category contains tree_swing_lv1 and garden_bed_lv1
	var nature_items: Array[String] = catalog.get_items_by_category("nature")
	_check(nature_items.has("tree_swing_lv1"), "tree_swing_lv1 moved to Garden (nature)")
	_check(nature_items.has("garden_bed_lv1"), "garden_bed_lv1 moved to Garden (nature)")
	var bldg_items: Array[String] = catalog.get_items_by_category("buildings")
	_check(not bldg_items.has("tree_swing_lv1") and not bldg_items.has("garden_bed_lv1"), "Removed swing & bed from House tab")

	# 2. All models (31) & thumbnails (20) load cleanly
	var mpaths: Array[String] = catalog.get_all_model_paths()
	_check(mpaths.size() == 31, "Catalog references 31 unique GLBs (got %d)" % mpaths.size())
	var ok_m: int = 0
	for p: String in mpaths:
		var ps: PackedScene = catalog.load_model_scene(p)
		if ps != null:
			var inst: Node = ps.instantiate()
			if _has_mesh(inst): ok_m += 1
			inst.free()
	_check(ok_m == 31, "All 31 GLBs instantiate valid meshes (%d/31)" % ok_m)

	var tpaths: Array[String] = catalog.get_all_thumb_paths()
	_check(tpaths.size() == 20, "Catalog lists 20 thumbnails (got %d)" % tpaths.size())
	var ok_t: int = 0
	for tp: String in tpaths:
		var res: Resource = ResourceLoader.load(tp)
		if res is Texture2D and (res as Texture2D).get_width() == 256:
			ok_t += 1
	_check(ok_t == 20, "All 20 thumbnails load at 256x256 (%d/20)" % ok_t)

	# 3. Main scene + world
	var main_node: Node = (ResourceLoader.load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main_node)
	await process_frame
	await process_frame

	var world: Node3D = main_node.get_node("HomesteadWorld") as Node3D

	# 4. Auto-connecting stone paths do NOT connect to adjacent fences!
	save_mgr.add_inventory("path_stepping_stones", 3)
	save_mgr.add_inventory("fence", 1)
	var p1: int = world.place_item_direct_for_test("path_stepping_stones", 2, 2)
	var p2: int = world.place_item_direct_for_test("path_stepping_stones", 3, 2)
	var p3: int = world.place_item_direct_for_test("path_stepping_stones", 3, 3)
	var f1: int = world.place_item_direct_for_test("fence", 2, 3)
	_check(p1 > 0 and p2 > 0 and p3 > 0 and f1 > 0, "Placed connected paths + adjacent fence")
	var path_mask: int = world._compute_group_mask(3, 2, "path", -1)
	_check(path_mask == (catalog.DIR_W | catalog.DIR_S), "Path corner at (3,2) mask is W|S (got %d)" % path_mask)
	var p1_mask: int = world._compute_group_mask(2, 2, "path", -1)
	_check(p1_mask == catalog.DIR_E, "Path at (2,2) ignores adjacent fence at (2,3) (mask=%d)" % p1_mask)
	_check(world.is_cell_walkable(2, 2), "Stone path tile is walkable for pets")
	_check(not world.is_cell_walkable(2, 3), "Fence tile blocks pet walking")

	# 5. Night mode toggles lights & fireflies cleanly
	world.set_night_mode(true, true)
	await process_frame
	_check(world._fireflies_root.visible, "Fireflies become visible in Night Mode")
	_check(world._night_lights.size() >= 1, "Cottage attached warm night OmniLight3D (%d)" % world._night_lights.size())
	_check(world._night_lights[0].visible and world._night_lights[0].light_energy > 1.0, "Night OmniLight3D turns ON")
	world.set_night_mode(false, true)
	await process_frame
	_check(not world._fireflies_root.visible, "Fireflies hide in Day Mode")

	# 6. Unlock chain: Lv.1 blocks cat & dog_house -> Lv.2 unlocks cat & dog_house -> placing dog_house unlocks 3 dogs!
	_check(not save_mgr.can_unlock_pet("pet_cat"), "House Lv.1 blocks Cozy Cat")
	_check(not save_mgr.buy_item_bundle("dog_house"), "House Lv.1 blocks buying Dog House")

	world.select_object(1)
	var up: Dictionary = world.upgrade_selected()
	_check(bool(up.get("ok", false)) and save_mgr.get_max_house_level() == 2, "Upgraded Cottage to Lv.2")
	_check(save_mgr.can_unlock_pet("pet_cat"), "House Lv.2 unlocks Cozy Cat!")
	_check(not save_mgr.can_unlock_pet("pet_dog_corgi"), "Dogs stay locked before Dog House is placed")

	_check(save_mgr.buy_item_bundle("dog_house"), "House Lv.2 allows buying Dog House")
	var dh_uid: int = world.place_item_direct_for_test("dog_house", 5, 8)
	_check(dh_uid > 0, "Placed Dog House at (5,8)")
	_check(save_mgr.can_unlock_pet("pet_dog_corgi") and save_mgr.can_unlock_pet("pet_dog_shiba") and save_mgr.can_unlock_pet("pet_dog_spotted"), "Dog House unlocks all 3 dog breeds!")

	# 7. Adopt Cat + all 3 Dogs, verify articulated joints & states (WALK, IDLE, SIT, LAY_DOWN)
	var adopted_ok: int = 0
	for pid: String in catalog.PET_ORDER:
		if save_mgr.adopt_pet(pid):
			var actor: Node3D = world.spawn_pet(pid)
			if actor != null:
				var joints: Array[String] = actor.get_joint_names()
				if joints.size() == 7:
					adopted_ok += 1
				else:
					_check(false, "%s missing joints: %s" % [pid, str(joints)])
				# Test all 4 states execute without errors
				actor.force_state_for_test(actor.State.WALK)
				actor._process(0.1)
				actor.force_state_for_test(actor.State.IDLE)
				actor._process(0.1)
				actor.force_state_for_test(actor.State.SIT)
				actor._process(0.1)
				actor.force_state_for_test(actor.State.LAY_DOWN)
				actor._process(0.1)
				actor.trigger_happy_hop()
				actor._process(0.05)
	_check(adopted_ok == 4, "Adopted & animated all 4 pets with 7 articulated joints each (%d/4)" % adopted_ok)

	# 8. Persistence round-trip keeps night mode & adopted pets
	save_mgr.set_night_mode(true)
	save_mgr.load_game(test_save)
	_check(save_mgr.is_night == true, "Night mode persists across reload")
	_check(save_mgr.adopted_pets.size() == 4, "All 4 adopted pets persist across reload")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save))

	if _failures.is_empty():
		print("=== ALL FEATURE CHECKS PASSED ===")
		main_node.queue_free()
		quit(0)
	else:
		print("=== FAILED (%d issues) ===" % _failures.size())
		main_node.queue_free()
		quit(1)


func _has_mesh(node: Node) -> bool:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return true
	for c: Node in node.get_children():
		if _has_mesh(c):
			return true
	return false
