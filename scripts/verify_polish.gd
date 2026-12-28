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
	print("=== Study Homestead Polish Verification ===")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var catalog: Node = root.get_node_or_null("ItemCatalog")
	_check(save_mgr != null and catalog != null, "Autoloads ready")

	var test_save: String = "user://verify_polish_save.json"
	save_mgr.load_game(test_save)
	save_mgr.reset_save()

	# 1. All 33 GLBs & 22 256x256 thumbnails load
	var mpaths: Array[String] = catalog.get_all_model_paths()
	_check(mpaths.size() == 33, "Catalog references 33 unique GLBs (got %d)" % mpaths.size())
	var ok_m: int = 0
	for p: String in mpaths:
		var ps: PackedScene = catalog.load_model_scene(p)
		if ps != null:
			var inst: Node = ps.instantiate()
			if _has_mesh(inst): ok_m += 1
			inst.free()
	_check(ok_m == 33, "All 33 GLBs instantiate valid meshes (%d/33)" % ok_m)

	var tpaths: Array[String] = catalog.get_all_thumb_paths()
	_check(tpaths.size() == 22, "Catalog lists 22 thumbnails (got %d)" % tpaths.size())
	var ok_t: int = 0
	for tp: String in tpaths:
		var res: Resource = ResourceLoader.load(tp)
		if res is Texture2D and (res as Texture2D).get_width() == 256:
			ok_t += 1
	_check(ok_t == 22, "All 22 thumbnails load at 256x256 (%d/22)" % ok_t)

	# 2. All 6 pets (3 cats + 3 dogs) have 7 articulated joints
	var main_node: Node = (ResourceLoader.load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main_node)
	await process_frame
	await process_frame
	var world: Node3D = main_node.get_node("HomesteadWorld") as Node3D

	# Upgrade cottage to Lv.2 & place dog_house to unlock all 6 pets
	world.select_object(1)
	var u2: Dictionary = world.upgrade_selected()
	_check(bool(u2.get("ok", false)) and int(u2.get("level", 0)) == 2, "Upgraded Cottage to Lv.2")
	_check(save_mgr.highest_house_level == 2, "highest_house_level recorded as 2")

	save_mgr.buy_item_bundle("dog_house")
	var dh: int = world.place_item_direct_for_test("dog_house", 5, 8)
	_check(dh > 0, "Placed Dog House")

	var pet_ok: int = 0
	for pid: String in catalog.PET_ORDER:
		_check(save_mgr.adopt_pet(pid), "Adopted " + pid)
		var actor: Node3D = world.spawn_pet(pid, true)
		if actor != null and actor.get_joint_names().size() == 7:
			actor._process(0.15)
			pet_ok += 1
	_check(pet_ok == 6, "All 6 pets (3 cats + 3 dogs) spawned with 7 joints & twirl (%d/6)" % pet_ok)

	# 3. Walkability & BFS pathfinding around hard fence wall, THROUGH path & flowers!
	save_mgr.add_inventory("fence", 5)
	save_mgr.add_inventory("path_stepping_stones", 2)
	save_mgr.add_inventory("flower_patch", 2)
	# Wall of fences at x=2, z=1..3
	world.place_item_direct_for_test("fence", 2, 1)
	world.place_item_direct_for_test("fence", 2, 2)
	world.place_item_direct_for_test("fence", 2, 3)
	# Walkable path & flower tiles
	world.place_item_direct_for_test("path_stepping_stones", 1, 2)
	world.place_item_direct_for_test("flower_patch", 3, 2)

	_check(not world.is_cell_walkable(2, 2), "Fence tile blocks pets")
	_check(world.is_cell_walkable(1, 2), "Stone path tile is walkable")
	_check(world.is_cell_walkable(3, 2), "Flower patch tile is walkable")
	_check(not world.is_cell_walkable(6, 5), "Cottage tile blocks pets")

	var start_wp: Vector3 = world.grid_to_world(1, 2, Vector2i(1, 1))
	var goal_wp: Vector3 = world.grid_to_world(3, 2, Vector2i(1, 1))
	var path: Array[Vector3] = world.find_walk_path(start_wp, goal_wp)
	_check(not path.is_empty(), "BFS found detour around fence wall (steps=%d)" % path.size())
	var hit_solid: bool = false
	for wp: Vector3 in path:
		var c: Vector2i = world.world_to_grid_raw(wp)
		if not world.is_cell_walkable(c.x, c.y):
			hit_solid = true
	_check(not hit_solid, "BFS path contains ZERO solid/hard tiles!")

	# 4. House Prime Color + Upgrade + Downgrade + Unlock Retention!
	world.select_object(1)
	_check(world.set_selected_prime_color("sky"), "Painted house prime color to Sky Blue")
	_check(world.get_selected_prime_color() == "sky", "Prime color reads back as sky")
	var u3: Dictionary = world.upgrade_selected()
	_check(bool(u3.get("ok", false)) and int(u3.get("level", 0)) == 3, "Upgraded Lv.2 -> Lv.3")
	_check(world.get_selected_prime_color() == "sky", "Prime color preserved after upgrade")

	var d2: Dictionary = world.downgrade_selected()
	_check(bool(d2.get("ok", false)) and int(d2.get("level", 0)) == 2, "Downgraded Lv.3 -> Lv.2")
	var d1: Dictionary = world.downgrade_selected()
	_check(bool(d1.get("ok", false)) and int(d1.get("level", 0)) == 1, "Downgraded Lv.2 -> Lv.1")
	_check(world.get_selected_prime_color() == "sky", "Prime color preserved after downgrade")
	_check(save_mgr.get_max_house_level() == 3, "Downgrading keeps highest_house_level=3 so pets stay unlocked!")

	# 5. Puff VFX spawns cleanly
	world.spawn_puff_effect(Vector3(0, 0, 0), 1.0, true)
	await process_frame

	# 6. Persistence round-trip
	save_mgr.save_game()
	save_mgr.load_game(test_save)
	var saved_house: Dictionary = save_mgr.placed_objects[0] as Dictionary
	_check(str(saved_house.get("item_id", "")) == "cottage_lv1", "Reloaded house stays downgraded Lv.1")
	_check(str(saved_house.get("prime_color", "")) == "sky", "Reloaded house keeps prime_color=sky")
	_check(save_mgr.highest_house_level == 3, "Reloaded highest_house_level=3")
	_check(save_mgr.adopted_pets.size() == 6, "Reloaded all 6 adopted pets")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save))

	if _failures.is_empty():
		print("=== ALL POLISH CHECKS PASSED ===")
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
