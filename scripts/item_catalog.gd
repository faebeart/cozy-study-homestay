extends Node

const DIR_N: int = 1 # -Z
const DIR_E: int = 2 # +X
const DIR_S: int = 4 # +Z
const DIR_W: int = 8 # -X

const CATEGORY_ORDER: Array[String] = ["all", "buildings", "nature", "decor", "pets", "cars"]
const ITEM_ORDER: Array[String] = [
	"cottage_lv1",
	"shed_lv1",
	"tree_house",
	"tree_swing_lv1",
	"garden_bed_lv1",
	"tree_pine_cute",
	"tree_apple_cute",
	"flower_patch",
	"potted_plant_cluster",
	"fence",
	"path_stepping_stones",
	"garden_bench",
	"lantern_post",
	"cozy_pond",
	"campfire_tent",
	"dog_house",
	"rabbit_cage",
	"garage_lv1",
	"car_basic",
	"car_pickup",
	"car_tractor",
]

const PET_ORDER: Array[String] = [
	"pet_cat",
	"pet_cat_tuxedo",
	"pet_cat_calico",
	"pet_dog_corgi",
	"pet_dog_shiba",
	"pet_dog_spotted",
	"pet_snail",
	"pet_fish",
	"pet_rabbit_white",
	"pet_rabbit_lop",
]

const HOUSE_PRIME_COLOR_ORDER: Array[String] = [
	"terracotta",
	"sage",
	"sky",
	"lavender",
	"blush",
	"honey",
]

const HOUSE_PRIME_COLORS: Dictionary = {
	"terracotta": {
		"name": "Autumn Clay",
		"color": Color("#B8664B"),
		"roof": Color("#B8664B"),
		"trim": Color("#779276"),
		"door": Color("#9E7352"),
	},
	"sage": {
		"name": "Forest Moss",
		"color": Color("#6B8568"),
		"roof": Color("#6B8568"),
		"trim": Color("#8E9B7D"),
		"door": Color("#7E6048"),
	},
	"sky": {
		"name": "Nordic Slate",
		"color": Color("#5C788E"),
		"roof": Color("#5C788E"),
		"trim": Color("#7A93A6"),
		"door": Color("#6E5A4B"),
	},
	"lavender": {
		"name": "Dusty Heather",
		"color": Color("#7E6B8A"),
		"roof": Color("#7E6B8A"),
		"trim": Color("#9888A3"),
		"door": Color("#785A4A"),
	},
	"blush": {
		"name": "Cottage Rose",
		"color": Color("#A8656E"),
		"roof": Color("#A8656E"),
		"trim": Color("#BA8A8E"),
		"door": Color("#8A6050"),
	},
	"honey": {
		"name": "Warm Ochre",
		"color": Color("#B38B4D"),
		"roof": Color("#B38B4D"),
		"trim": Color("#9E956C"),
		"door": Color("#7D5B3E"),
	},
}

const ITEMS: Dictionary = {
	"cottage_lv1": {
		"name": "Cozy Cottage",
		"category": "buildings",
		"level": 1,
		"shop_visible": true,
		"upgrade_to": "cottage_lv2",
		"upgrade_cost": 4,
		"thumb": "res://assets/icons/cottage_lv1.png",
		"accent": Color("#D96B43"),
		"size": Vector2i(3, 3),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/cottage_lv1.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Upgrades to Lv.2 & Lv.3",
	},
	"cottage_lv2": {
		"name": "Dormer Cottage",
		"category": "buildings",
		"level": 2,
		"shop_visible": false,
		"upgrade_to": "cottage_lv3",
		"upgrade_cost": 5,
		"downgrade_to": "cottage_lv1",
		"thumb": "res://assets/icons/cottage_lv2.png",
		"accent": Color("#D96B43"),
		"size": Vector2i(3, 3),
		"cost": 7,
		"bundle": 1,
		"model": "res://assets/models/cottage_lv2.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Unlocks Cat & Dog House!",
	},
	"cottage_lv3": {
		"name": "Storybook Manor",
		"category": "buildings",
		"level": 3,
		"shop_visible": false,
		"downgrade_to": "cottage_lv2",
		"thumb": "res://assets/icons/cottage_lv3.png",
		"accent": Color("#7FA67B"),
		"size": Vector2i(3, 3),
		"cost": 12,
		"bundle": 1,
		"model": "res://assets/models/cottage_lv3.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Two-story manor with turret",
	},
	"shed_lv1": {
		"name": "Garden Shed",
		"category": "buildings",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/shed_lv1.png",
		"accent": Color("#7FA67B"),
		"size": Vector2i(2, 2),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/shed_lv1.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Rustic tool shed",
	},
	"tree_house": {
		"name": "Treehouse",
		"category": "buildings",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/tree_house.png",
		"accent": Color("#74B857"),
		"size": Vector2i(2, 2),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/tree_house.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Cozy oak treehouse · glows at night!",
	},
	"tree_swing_lv1": {
		"name": "Oak Tree Swing",
		"category": "nature",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/tree_swing_lv1.png",
		"accent": Color("#68A84F"),
		"size": Vector2i(2, 2),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/tree_swing_lv1.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Gently swaying swing",
	},
	"garden_bed_lv1": {
		"name": "Garden Bed",
		"category": "nature",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/garden_bed_lv1.png",
		"accent": Color("#9C6644"),
		"size": Vector2i(2, 1),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/garden_bed_lv1.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Raised planter · hosts a snail!",
	},
	"tree_pine_cute": {
		"name": "Pine Tree",
		"category": "nature",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/tree_pine_cute.png",
		"accent": Color("#386641"),
		"size": Vector2i(1, 1),
		"cost": 2,
		"bundle": 1,
		"model": "res://assets/models/tree_pine_cute.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Tiny evergreen pine",
	},
	"tree_apple_cute": {
		"name": "Apple Tree",
		"category": "nature",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/tree_apple_cute.png",
		"accent": Color("#E05A6D"),
		"size": Vector2i(1, 1),
		"cost": 2,
		"bundle": 1,
		"model": "res://assets/models/tree_apple_cute.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Sweet orchard tree",
	},
	"flower_patch": {
		"name": "Flower Patch",
		"category": "nature",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/flower_patch.png",
		"accent": Color("#F7A8B8"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 3,
		"model": "res://assets/models/flower_patch.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "3× per coin!",
	},
	"potted_plant_cluster": {
		"name": "Potted Plants",
		"category": "nature",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/potted_plant_cluster.png",
		"accent": Color("#D4734E"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 2,
		"model": "res://assets/models/potted_plant_cluster.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "2× per coin!",
	},
	"fence": {
		"name": "Picket Fences",
		"category": "decor",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/fence.png",
		"accent": Color("#B8A99A"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 5,
		"model": "res://assets/models/fence_straight.glb",
		"rotatable": false,
		"auto_connect": true,
		"auto_connect_group": "fence",
		"desc": "5× per coin! Auto-joins",
	},
	"path_stepping_stones": {
		"name": "Stone Path",
		"category": "decor",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/path_stepping_stones.png",
		"accent": Color("#9AA5B1"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 5,
		"model": "res://assets/models/path_straight.glb",
		"rotatable": false,
		"auto_connect": true,
		"auto_connect_group": "path",
		"desc": "5× per coin! Auto-joins",
	},
	"garden_bench": {
		"name": "Garden Bench",
		"category": "decor",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/garden_bench.png",
		"accent": Color("#C68B59"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/garden_bench.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Cozy rest spot",
	},
	"lantern_post": {
		"name": "Lantern Post",
		"category": "decor",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/lantern_post.png",
		"accent": Color("#F2C14E"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/lantern_post.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Glows warmly at night",
	},
	"cozy_pond": {
		"name": "Cozy Pond",
		"category": "decor",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/cozy_pond.png",
		"accent": Color("#5BC0BE"),
		"size": Vector2i(2, 2),
		"cost": 2,
		"bundle": 1,
		"model": "res://assets/models/cozy_pond.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Lotus pond · hosts a fish!",
	},
	"campfire_tent": {
		"name": "Campfire & Tent",
		"category": "decor",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/campfire_tent.png",
		"accent": Color("#E07A4F"),
		"size": Vector2i(2, 2),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/campfire_tent.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Warm flickering fire & cozy tent!",
	},
	"dog_house": {
		"name": "Dog House",
		"category": "pets",
		"level": 1,
		"shop_visible": true,
		"requires_house_lv": 2,
		"upgrade_to": "dog_house_lv2",
		"upgrade_cost": 4,
		"thumb": "res://assets/icons/dog_house.png",
		"accent": Color("#C68B59"),
		"size": Vector2i(1, 1),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/dog_house.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Hosts 1 dog! Upgrades Lv.2 & Lv.3",
	},
	"dog_house_lv2": {
		"name": "Modern Dog House",
		"category": "pets",
		"level": 2,
		"shop_visible": false,
		"upgrade_to": "dog_house_lv3",
		"upgrade_cost": 5,
		"downgrade_to": "dog_house",
		"thumb": "res://assets/icons/dog_house_lv2.png",
		"accent": Color("#9AA5B1"),
		"size": Vector2i(1, 1),
		"cost": 5,
		"bundle": 1,
		"model": "res://assets/models/dog_house_lv2.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Sleek modern dog house",
	},
	"dog_house_lv3": {
		"name": "Dog Castle",
		"category": "pets",
		"level": 3,
		"shop_visible": false,
		"downgrade_to": "dog_house_lv2",
		"thumb": "res://assets/icons/dog_house_lv3.png",
		"accent": Color("#C45B47"),
		"size": Vector2i(1, 1),
		"cost": 10,
		"bundle": 1,
		"model": "res://assets/models/dog_house_lv3.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Royal mini castle for your pup!",
	},
	"rabbit_cage": {
		"name": "Rabbit Cage",
		"category": "pets",
		"level": 1,
		"shop_visible": true,
		"thumb": "res://assets/icons/rabbit_cage.png",
		"accent": Color("#8E9B7D"),
		"size": Vector2i(2, 2),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/rabbit_cage.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Unlocks 2 cute rabbits!",
	},
	"garage_lv1": {
		"name": "Unterstand",
		"category": "cars",
		"level": 1,
		"shop_visible": true,
		"upgrade_to": "garage_lv2",
		"upgrade_cost": 4,
		"thumb": "res://assets/icons/garage_lv1.png",
		"accent": Color("#C68B59"),
		"size": Vector2i(2, 2),
		"cost": 1,
		"bundle": 1,
		"model": "res://assets/models/garage_lv1.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Unlocks 3 cute vehicles!",
	},
	"garage_lv2": {
		"name": "Simple Garage",
		"category": "cars",
		"level": 2,
		"shop_visible": false,
		"upgrade_to": "garage_lv3",
		"upgrade_cost": 5,
		"downgrade_to": "garage_lv1",
		"thumb": "res://assets/icons/garage_lv2.png",
		"accent": Color("#D96B43"),
		"size": Vector2i(2, 2),
		"cost": 5,
		"bundle": 1,
		"model": "res://assets/models/garage_lv2.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Cozy enclosed garage",
	},
	"garage_lv3": {
		"name": "Greenhouse Garage",
		"category": "cars",
		"level": 3,
		"shop_visible": false,
		"downgrade_to": "garage_lv2",
		"thumb": "res://assets/icons/garage_lv3.png",
		"accent": Color("#7FA67B"),
		"size": Vector2i(2, 2),
		"cost": 10,
		"bundle": 1,
		"model": "res://assets/models/garage_lv3.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Garden roof & glowing skylight!",
	},
	"car_basic": {
		"name": "Cozy Car",
		"category": "cars",
		"level": 1,
		"shop_visible": true,
		"is_vehicle": true,
		"requires_garage": true,
		"thumb": "res://assets/icons/car_basic.png",
		"accent": Color("#5BC0BE"),
		"size": Vector2i(1, 2),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/car_basic.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Parks halfway in garage!",
	},
	"car_pickup": {
		"name": "Farm Pickup",
		"category": "cars",
		"level": 1,
		"shop_visible": true,
		"is_vehicle": true,
		"requires_garage": true,
		"thumb": "res://assets/icons/car_pickup.png",
		"accent": Color("#D96B43"),
		"size": Vector2i(1, 2),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/car_pickup.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Truck bed with veggies!",
	},
	"car_tractor": {
		"name": "Garden Tractor",
		"category": "cars",
		"level": 1,
		"shop_visible": true,
		"is_vehicle": true,
		"requires_garage": true,
		"thumb": "res://assets/icons/car_tractor.png",
		"accent": Color("#74B857"),
		"size": Vector2i(1, 2),
		"cost": 3,
		"bundle": 1,
		"model": "res://assets/models/car_tractor.glb",
		"rotatable": true,
		"auto_connect": false,
		"desc": "Big rear tractor wheels!",
	},
}

const PETS: Dictionary = {
	"pet_cat": {
		"name": "Ginger Cat",
		"kind": "cat",
		"cost": 3,
		"requires_house_lv": 2,
		"requires_dog_house": false,
		"accent": Color("#F48C06"),
		"model": "res://assets/models/pet_cat.glb",
		"thumb": "res://assets/icons/pet_cat.png",
		"desc": "Roams & naps near home",
		"sound": "Meow!",
	},
	"pet_cat_tuxedo": {
		"name": "Tuxedo Cat",
		"kind": "cat",
		"cost": 3,
		"requires_house_lv": 2,
		"requires_dog_house": false,
		"accent": Color("#3D405B"),
		"model": "res://assets/models/pet_cat_tuxedo.glb",
		"thumb": "res://assets/icons/pet_cat_tuxedo.png",
		"desc": "Sleek white-mitten cat",
		"sound": "Purr!",
	},
	"pet_cat_calico": {
		"name": "Calico Cat",
		"kind": "cat",
		"cost": 3,
		"requires_house_lv": 2,
		"requires_dog_house": false,
		"accent": Color("#C68B59"),
		"model": "res://assets/models/pet_cat_calico.glb",
		"thumb": "res://assets/icons/pet_cat_calico.png",
		"desc": "Sweet tri-color kitty",
		"sound": "Mew!",
	},
	"pet_dog_corgi": {
		"name": "Sunny Corgi",
		"kind": "dog",
		"cost": 3,
		"requires_house_lv": 2,
		"requires_dog_house": true,
		"per_habitat": "dog_house",
		"accent": Color("#DDA15E"),
		"model": "res://assets/models/pet_dog_corgi.glb",
		"thumb": "res://assets/icons/pet_dog_corgi.png",
		"desc": "Chunky loaf · 1 per Dog House",
		"sound": "Woof!",
	},
	"pet_dog_shiba": {
		"name": "Cream Shiba",
		"kind": "dog",
		"cost": 3,
		"requires_house_lv": 2,
		"requires_dog_house": true,
		"per_habitat": "dog_house",
		"accent": Color("#E6CCB2"),
		"model": "res://assets/models/pet_dog_shiba.glb",
		"thumb": "res://assets/icons/pet_dog_shiba.png",
		"desc": "Curled-tail · 1 per Dog House",
		"sound": "Arf!",
	},
	"pet_dog_spotted": {
		"name": "Patch Puppy",
		"kind": "dog",
		"cost": 3,
		"requires_house_lv": 2,
		"requires_dog_house": true,
		"per_habitat": "dog_house",
		"accent": Color("#9C6644"),
		"model": "res://assets/models/pet_dog_spotted.glb",
		"thumb": "res://assets/icons/pet_dog_spotted.png",
		"desc": "Spotted pup · 1 per Dog House",
		"sound": "Yip!",
	},
	"pet_snail": {
		"name": "Garden Snail",
		"kind": "snail",
		"cost": 3,
		"requires_house_lv": 0,
		"requires_garden_bed": true,
		"per_habitat": "garden_bed_lv1",
		"accent": Color("#B8664B"),
		"model": "res://assets/models/pet_snail.glb",
		"thumb": "res://assets/icons/pet_snail.png",
		"desc": "1 per Garden Bed (tap bed!)",
		"sound": "Munch!",
		"levels": {
			1: {
				"name": "Garden Snail",
				"model": "res://assets/models/pet_snail.glb",
				"thumb": "res://assets/icons/pet_snail.png",
				"upgrade_cost": 4,
				"desc": "Lives in Garden Bed!",
				"sound": "Munch!",
			},
			2: {
				"name": "Blossom Snail",
				"model": "res://assets/models/pet_snail_lv2.glb",
				"thumb": "res://assets/icons/pet_snail_lv2.png",
				"upgrade_cost": 5,
				"desc": "Blossom crown in Garden Bed!",
				"sound": "Bloom!",
			},
			3: {
				"name": "Unicorn Snail",
				"model": "res://assets/models/pet_snail_lv3.glb",
				"thumb": "res://assets/icons/pet_snail_lv3.png",
				"desc": "Magical glowing unicorn snail!",
				"sound": "Sparkle!",
			},
		},
	},
	"pet_fish": {
		"name": "Pond Goldfish",
		"kind": "fish",
		"cost": 3,
		"requires_house_lv": 0,
		"requires_pond": true,
		"per_habitat": "cozy_pond",
		"accent": Color("#5BC0BE"),
		"model": "res://assets/models/pet_fish.glb",
		"thumb": "res://assets/icons/pet_fish.png",
		"desc": "1 per Cozy Pond (tap pond!)",
		"sound": "Blub!",
		"levels": {
			1: {
				"name": "Pond Goldfish",
				"model": "res://assets/models/pet_fish.glb",
				"thumb": "res://assets/icons/pet_fish.png",
				"upgrade_cost": 4,
				"swim_y": 0.064,
				"orbit_r": 0.40,
				"desc": "Swims in Cozy Pond!",
				"sound": "Blub!",
			},
			2: {
				"name": "Giant Koi",
				"model": "res://assets/models/pet_fish_lv2.glb",
				"thumb": "res://assets/icons/pet_fish_lv2.png",
				"upgrade_cost": 5,
				"swim_y": 0.058,
				"orbit_r": 0.37,
				"desc": "Big fancy spotted koi!",
				"sound": "Splash!",
			},
			3: {
				"name": "Cozy Shark",
				"model": "res://assets/models/pet_fish_lv3.glb",
				"thumb": "res://assets/icons/pet_fish_lv3.png",
				"swim_y": 0.052,
				"orbit_r": 0.33,
				"desc": "Mini shark boss of the pond!",
				"sound": "Chomp!",
			},
		},
	},
	"pet_rabbit_white": {
		"name": "Snowy Bunny",
		"kind": "rabbit",
		"cost": 3,
		"requires_house_lv": 0,
		"requires_rabbit_cage": true,
		"accent": Color("#E6CCB2"),
		"model": "res://assets/models/pet_rabbit_white.glb",
		"thumb": "res://assets/icons/pet_rabbit_white.png",
		"desc": "Hops in Rabbit Cage!",
		"sound": "*sniff*",
	},
	"pet_rabbit_lop": {
		"name": "Cinnamon Lop",
		"kind": "rabbit",
		"cost": 3,
		"requires_house_lv": 0,
		"requires_rabbit_cage": true,
		"accent": Color("#B07246"),
		"model": "res://assets/models/pet_rabbit_lop.glb",
		"thumb": "res://assets/icons/pet_rabbit_lop.png",
		"desc": "Floppy-eared cage bunny!",
		"sound": "*hop!*",
	},
}

const FENCE_MODELS: Dictionary = {
	"single": "res://assets/models/fence_post.glb",
	"end": "res://assets/models/fence_end.glb",
	"straight": "res://assets/models/fence_straight.glb",
	"corner": "res://assets/models/fence_corner.glb",
	"t": "res://assets/models/fence_t.glb",
	"cross": "res://assets/models/fence_cross.glb",
}

const PATH_MODELS: Dictionary = {
	"single": "res://assets/models/path_single.glb",
	"end": "res://assets/models/path_end.glb",
	"straight": "res://assets/models/path_straight.glb",
	"corner": "res://assets/models/path_corner.glb",
	"t": "res://assets/models/path_t.glb",
	"cross": "res://assets/models/path_cross.glb",
}

var _scene_cache: Dictionary = {}
var _thumb_cache: Dictionary = {}


func has_item(item_id: String) -> bool:
	return ITEMS.has(item_id)


func has_pet(pet_id: String) -> bool:
	return PETS.has(pet_id)


func get_item(item_id: String) -> Dictionary:
	if ITEMS.has(item_id):
		return ITEMS[item_id] as Dictionary
	return {}


func get_pet(pet_id: String) -> Dictionary:
	if PETS.has(pet_id):
		return PETS[pet_id] as Dictionary
	return {}


func get_items_by_category(category: String) -> Array[String]:
	var result: Array[String] = []
	for item_id: String in ITEM_ORDER:
		var info: Dictionary = ITEMS[item_id] as Dictionary
		if not bool(info.get("shop_visible", true)):
			continue
		if category == "all":
			result.append(item_id)
		elif str(info.get("category", "")) == category:
			result.append(item_id)
	return result


func get_all_item_ids() -> Array[String]:
	var ids: Array[String] = []
	for k: Variant in ITEMS.keys():
		ids.append(str(k))
	return ids


func get_all_thumb_paths() -> Array[String]:
	var paths: Array[String] = []
	for k: Variant in ITEMS.keys():
		var info: Dictionary = ITEMS[k] as Dictionary
		var tp: String = str(info.get("thumb", ""))
		if not tp.is_empty() and not paths.has(tp):
			paths.append(tp)
	for pk: Variant in PETS.keys():
		var pinfo: Dictionary = PETS[pk] as Dictionary
		var ptp: String = str(pinfo.get("thumb", ""))
		if not ptp.is_empty() and not paths.has(ptp):
			paths.append(ptp)
		if pinfo.has("levels"):
			var lvls: Dictionary = pinfo["levels"] as Dictionary
			for lk: Variant in lvls.keys():
				var ltp: String = str((lvls[lk] as Dictionary).get("thumb", ""))
				if not ltp.is_empty() and not paths.has(ltp):
					paths.append(ltp)
	return paths


func is_dog_house(item_id: String) -> bool:
	return item_id == "dog_house" or item_id.begins_with("dog_house_")


func is_color_editable(item_id: String) -> bool:
	return item_id.begins_with("cottage_") or item_id.begins_with("shed_") or is_garage(item_id) or is_dog_house(item_id)


func get_default_prime_color(item_id: String) -> String:
	if item_id.begins_with("shed_"):
		return "sage"
	if item_id == "dog_house_lv2":
		return "sky"
	return "terracotta"


func get_prime_color_mode(item_id: String) -> int:
	if item_id.begins_with("cottage_"):
		return 0
	if item_id.begins_with("shed_"):
		return 2
	if item_id == "dog_house_lv2":
		return 3
	return 1


func matches_habitat_host(item_id: String, host_key: String) -> bool:
	if host_key == "dog_house":
		return is_dog_house(item_id)
	return item_id == host_key


func is_habitat_pet(pet_id: String) -> bool:
	var info: Dictionary = get_pet(pet_id)
	return not str(info.get("per_habitat", "")).is_empty()


func get_habitat_pets_for_item(item_id: String) -> Array[String]:
	if item_id == "garden_bed_lv1":
		return ["pet_snail"]
	if item_id == "cozy_pond":
		return ["pet_fish"]
	if is_dog_house(item_id):
		return ["pet_dog_corgi", "pet_dog_shiba", "pet_dog_spotted"]
	return []


func get_habitat_pet_for_item(item_id: String) -> String:
	var list: Array[String] = get_habitat_pets_for_item(item_id)
	if list.is_empty():
		return ""
	return list[0]


func is_pet_allowed_in_host(pet_id: String, item_id: String) -> bool:
	return get_habitat_pets_for_item(item_id).has(pet_id)


func get_pet_max_level(pet_id: String) -> int:
	if not PETS.has(pet_id):
		return 1
	var info: Dictionary = PETS[pet_id] as Dictionary
	if not info.has("levels"):
		return 1
	var lvls: Dictionary = info["levels"] as Dictionary
	var best: int = 1
	for lk: Variant in lvls.keys():
		best = max(best, int(lk))
	return best


func get_pet_level_info(pet_id: String, level: int = 1) -> Dictionary:
	var info: Dictionary = get_pet(pet_id)
	if info.is_empty():
		return {}
	if info.has("levels"):
		var lvls: Dictionary = info["levels"] as Dictionary
		if lvls.has(level):
			return lvls[level] as Dictionary
		if lvls.has(1):
			return lvls[1] as Dictionary
	return {
		"name": str(info.get("name", pet_id)),
		"model": str(info.get("model", "")),
		"thumb": str(info.get("thumb", "")),
		"desc": str(info.get("desc", "")),
		"sound": str(info.get("sound", "")),
	}


func load_pet_thumb(pet_id: String, level: int = 1) -> Texture2D:
	var cache_key: String = "%s_lv%d" % [pet_id, level]
	if _thumb_cache.has(cache_key):
		return _thumb_cache[cache_key] as Texture2D
	var linfo: Dictionary = get_pet_level_info(pet_id, level)
	var tp: String = str(linfo.get("thumb", ""))
	if tp.is_empty():
		return load_item_thumb(pet_id)
	var res: Resource = ResourceLoader.load(tp)
	if res is Texture2D:
		_thumb_cache[cache_key] = res
		return res as Texture2D
	push_error("Failed to load pet thumbnail: " + tp)
	return null


func load_item_thumb(id: String) -> Texture2D:
	if _thumb_cache.has(id):
		return _thumb_cache[id] as Texture2D
	var tp: String = ""
	if ITEMS.has(id):
		tp = str((ITEMS[id] as Dictionary).get("thumb", ""))
	elif PETS.has(id):
		tp = str((PETS[id] as Dictionary).get("thumb", ""))
	if tp.is_empty():
		return null
	var res: Resource = ResourceLoader.load(tp)
	if res is Texture2D:
		_thumb_cache[id] = res
		return res as Texture2D
	push_error("Failed to load thumbnail: " + tp)
	return null


func get_rotated_size(item_id: String, rot_steps: int) -> Vector2i:
	var info: Dictionary = get_item(item_id)
	var base: Vector2i = info.get("size", Vector2i(1, 1)) as Vector2i
	if posmod(rot_steps, 2) == 1:
		return Vector2i(base.y, base.x)
	return base


func is_garage(item_id: String) -> bool:
	return item_id.begins_with("garage_")


func is_vehicle(item_id: String) -> bool:
	var info: Dictionary = get_item(item_id)
	return bool(info.get("is_vehicle", false))


func is_rabbit_cage(item_id: String) -> bool:
	return item_id == "rabbit_cage"


func is_auto_connect(item_id: String) -> bool:
	var info: Dictionary = get_item(item_id)
	return bool(info.get("auto_connect", false))


func get_auto_connect_group(item_id: String) -> String:
	var info: Dictionary = get_item(item_id)
	if not bool(info.get("auto_connect", false)):
		return ""
	return str(info.get("auto_connect_group", "fence"))


func get_auto_connect_variant(group: String, mask: int) -> Dictionary:
	var m: int = mask & 15
	var variant: String = "single"
	var rot_steps: int = 0
	match m:
		0:
			variant = "single"
			rot_steps = 0
		1:
			variant = "end"
			rot_steps = 0
		2:
			variant = "end"
			rot_steps = 1
		4:
			variant = "end"
			rot_steps = 2
		8:
			variant = "end"
			rot_steps = 3
		5:
			variant = "straight"
			rot_steps = 0
		10:
			variant = "straight"
			rot_steps = 1
		3:
			variant = "corner"
			rot_steps = 0
		6:
			variant = "corner"
			rot_steps = 1
		12:
			variant = "corner"
			rot_steps = 2
		9:
			variant = "corner"
			rot_steps = 3
		11:
			variant = "t"
			rot_steps = 0
		7:
			variant = "t"
			rot_steps = 1
		14:
			variant = "t"
			rot_steps = 2
		13:
			variant = "t"
			rot_steps = 3
		15:
			variant = "cross"
			rot_steps = 0
	var table: Dictionary = PATH_MODELS if group == "path" else FENCE_MODELS
	return {
		"variant": variant,
		"rot_steps": rot_steps,
		"rot_y": float(rot_steps) * (-PI * 0.5),
		"model": str(table[variant]),
	}


func get_fence_variant(mask: int) -> Dictionary:
	return get_auto_connect_variant("fence", mask)


func get_all_model_paths() -> Array[String]:
	var paths: Array[String] = []
	for k: Variant in ITEMS.keys():
		var info: Dictionary = ITEMS[k] as Dictionary
		var p: String = str(info.get("model", ""))
		if not p.is_empty() and not paths.has(p):
			paths.append(p)
	for pk: Variant in PETS.keys():
		var pinfo: Dictionary = PETS[pk] as Dictionary
		var pp: String = str(pinfo.get("model", ""))
		if not pp.is_empty() and not paths.has(pp):
			paths.append(pp)
		if pinfo.has("levels"):
			var lvls: Dictionary = pinfo["levels"] as Dictionary
			for lk: Variant in lvls.keys():
				var lmp: String = str((lvls[lk] as Dictionary).get("model", ""))
				if not lmp.is_empty() and not paths.has(lmp):
					paths.append(lmp)
	for key: Variant in FENCE_MODELS.keys():
		var fp: String = str(FENCE_MODELS[key])
		if not paths.has(fp):
			paths.append(fp)
	for key: Variant in PATH_MODELS.keys():
		var pp2: String = str(PATH_MODELS[key])
		if not paths.has(pp2):
			paths.append(pp2)
	return paths


func load_model_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	var res: Resource = ResourceLoader.load(path)
	if res is PackedScene:
		_scene_cache[path] = res
		return res as PackedScene
	push_error("Failed to load model scene: " + path)
	return null
