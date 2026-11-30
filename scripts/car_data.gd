class_name CarData
extends RefCounted
## Car definitions, ordered by tier (cheap -> expensive). The first car is free.
## To use a downloaded 3D model, put the .glb file in assets/cars/ with the
## file name given in "glb". If the file exists the game uses it instead of the
## built-in procedural body. Adjust glb_scale / glb_rotation_y / glb_offset so
## the model faces -Z (forward) and sits on the ground. glb_has_wheels: "auto"
## (default) looks for wheel parts in the model, true = model has its own
## wheels, false = keep the game's built-in wheels (model without tyres).
## "shape" tunes the procedural body (cabin size/position, wing, intakes...).
## "price" is in coins. Tune the economy here.

const MAX_LEVEL := 5
const UPGRADES := [
    {"key": "engine", "name": "ENGINE"},
    {"key": "tires", "name": "TIRES"},
    {"key": "nitro", "name": "NITRO"},
    {"key": "handling", "name": "HANDLING"},
]
const UPGRADE_COSTS := [300, 600, 1000, 1500, 2200]

const PAINTS = [
    {"name": "Crimson", "color": Color(0.82, 0.06, 0.07)},
    {"name": "Midnight Blue", "color": Color(0.04, 0.10, 0.45)},
    {"name": "Pearl White", "color": Color(0.93, 0.93, 0.95)},
    {"name": "Obsidian", "color": Color(0.02, 0.02, 0.03)},
    {"name": "Solar Orange", "color": Color(0.95, 0.42, 0.04)},
    {"name": "Lime", "color": Color(0.35, 0.85, 0.08)},
    {"name": "Violet", "color": Color(0.42, 0.10, 0.70)},
    {"name": "Gunmetal", "color": Color(0.25, 0.27, 0.30)},
    {"name": "Gold", "color": Color(0.85, 0.65, 0.12)},
    {"name": "Cyan", "color": Color(0.05, 0.70, 0.85)},
]

const WHEELS = [
    {"name": "Silver", "color": Color(0.85, 0.85, 0.9)},
    {"name": "Black", "color": Color(0.06, 0.06, 0.07)},
    {"name": "Gold", "color": Color(0.9, 0.7, 0.15)},
    {"name": "Red", "color": Color(0.85, 0.08, 0.08)},
    {"name": "Blue", "color": Color(0.1, 0.35, 0.95)},
    {"name": "Bronze", "color": Color(0.6, 0.35, 0.15)},
]

const ALL_CARS = [
    {
        "id": "sports_coupe", "name": "Sports Coupe", "price": 0,
        "glb": "res://assets/cars/sports_coupe.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.82, 0.06, 0.07),
        "mass": 1250.0, "accel": 9.5, "max_speed": 62.0, "grip": 24.0, "brake": 22.0,
        "length": 4.4, "width": 1.85, "spoiler": false,
        "shape": {"cab_len": 0.40, "cab_h": 0.40, "cab_z": 0.06},
    },
    {
        "id": "muscle_car", "name": "Muscle Car", "price": 1500,
        "glb": "res://assets/cars/muscle_car.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": false,
        "color": Color(0.05, 0.2, 0.75),
        "mass": 1650.0, "accel": 10.5, "max_speed": 70.0, "grip": 22.0, "brake": 21.0,
        "length": 4.8, "width": 1.95, "spoiler": false,
        "shape": {"cab_len": 0.34, "cab_h": 0.42, "cab_z": 0.12, "scoop": true, "fend_f": 0.26, "fend_r": 0.22},
    },
    {
        "id": "luxury_sedan", "name": "Luxury Sports Sedan", "price": 2500,
        "glb": "res://assets/cars/luxury_sedan.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.25, 0.27, 0.30),
        "mass": 1700.0, "accel": 10.0, "max_speed": 68.0, "grip": 25.0, "brake": 23.0,
        "length": 4.9, "width": 1.90, "spoiler": false,
        "shape": {"cab_len": 0.54, "cab_h": 0.44, "cab_z": 0.05, "cab_w": 0.86},
    },
    {
        "id": "supercar", "name": "Supercar", "price": 4000,
        "glb": "res://assets/cars/supercar.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.95, 0.6, 0.05),
        "mass": 1350.0, "accel": 12.0, "max_speed": 78.0, "grip": 28.0, "brake": 26.0,
        "length": 4.5, "width": 1.98, "spoiler": true,
        "shape": {"cab_len": 0.30, "cab_h": 0.32, "cab_z": 0.10, "intakes": true, "fend_f": 0.14, "fend_r": 0.28, "wing": 1},
    },
    {
        "id": "grand_tourer", "name": "Premium Grand Tourer", "price": 6000,
        "glb": "res://assets/cars/grand_tourer.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.85, 0.65, 0.12),
        "mass": 1600.0, "accel": 11.0, "max_speed": 74.0, "grip": 26.0, "brake": 24.0,
        "length": 4.7, "width": 1.95, "spoiler": false,
        "shape": {"cab_len": 0.44, "cab_h": 0.38, "cab_z": 0.10, "fend_f": 0.24, "fend_r": 0.20},
    },
    {
        "id": "electric", "name": "Electric Performance", "price": 8000,
        "glb": "res://assets/cars/electric.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.05, 0.70, 0.85),
        "mass": 1800.0, "accel": 13.5, "max_speed": 76.0, "grip": 27.0, "brake": 25.0,
        "length": 4.8, "width": 1.95, "spoiler": false,
        "shape": {"cab_len": 0.48, "cab_h": 0.40, "cab_z": 0.02, "cab_w": 0.88, "lightbar": true, "no_exhaust": true},
    },
    {
        "id": "racing_supercar", "name": "Racing Supercar", "price": 12000,
        "glb": "res://assets/cars/racing_supercar.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.42, 0.10, 0.70),
        "mass": 1200.0, "accel": 13.0, "max_speed": 84.0, "grip": 31.0, "brake": 29.0,
        "length": 4.5, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.28, "cab_h": 0.30, "cab_z": 0.12, "intakes": true, "fend_f": 0.12, "fend_r": 0.28, "wing": 2},
    },
    {
        "id": "hypercar", "name": "Hypercar", "price": 18000,
        "glb": "res://assets/cars/hypercar.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.93, 0.93, 0.95),
        "mass": 1300.0, "accel": 14.5, "max_speed": 92.0, "grip": 33.0, "brake": 31.0,
        "length": 4.6, "width": 2.02, "spoiler": true,
        "shape": {"cab_len": 0.26, "cab_h": 0.28, "cab_z": 0.14, "intakes": true, "fins": true, "fend_f": 0.10, "fend_r": 0.30, "wing": 2},
    },
    {
        "id": "jaguar_xj13", "name": "Jaguar XJ13", "price": 3000, "optional": true,
        "glb": "res://assets/cars/jaguar_xj13.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.05, 0.35, 0.15),
        "mass": 1100.0, "accel": 9.5, "max_speed": 66.0, "grip": 24.0, "brake": 22.0,
        "length": 4.3, "width": 1.8, "spoiler": false,
        "shape": {"cab_len": 0.44, "cab_h": 0.38, "cab_z": 0.10, "fend_f": 0.24, "fend_r": 0.20},
    },
    {
        "id": "mercedes_benz", "name": "Mercedes-Benz", "price": 3500, "optional": true,
        "glb": "res://assets/cars/mercedes_benz.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.7, 0.7, 0.72),
        "mass": 1500.0, "accel": 10.0, "max_speed": 70.0, "grip": 25.0, "brake": 23.0,
        "length": 4.7, "width": 1.9, "spoiler": false,
        "shape": {"cab_len": 0.54, "cab_h": 0.44, "cab_z": 0.05, "cab_w": 0.86},
    },
    {
        "id": "jeep_wrangler", "name": "Jeep Wrangler", "price": 2000, "optional": true,
        "glb": "res://assets/cars/jeep_wrangler.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.2, 0.45, 0.2),
        "mass": 1900.0, "accel": 9.0, "max_speed": 58.0, "grip": 26.0, "brake": 22.0,
        "length": 4.3, "width": 1.9, "spoiler": false,
        "shape": {"cab_len": 0.34, "cab_h": 0.42, "cab_z": 0.12, "scoop": true, "fend_f": 0.26, "fend_r": 0.22},
    },
    {
        "id": "audi_r8", "name": "Audi R8", "price": 9000, "optional": true,
        "glb": "res://assets/cars/audi_r8.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.75, 0.05, 0.05),
        "mass": 1450.0, "accel": 12.0, "max_speed": 80.0, "grip": 29.0, "brake": 27.0,
        "length": 4.45, "width": 1.95, "spoiler": true,
        "shape": {"cab_len": 0.30, "cab_h": 0.32, "cab_z": 0.10, "intakes": true, "fend_f": 0.14, "fend_r": 0.28, "wing": 1},
    },
    {
        "id": "audi_r8_v10", "name": "Audi R8 V10", "price": 9500, "optional": true,
        "glb": "res://assets/cars/audi_r8_v10.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.1, 0.1, 0.12),
        "mass": 1500.0, "accel": 12.0, "max_speed": 81.0, "grip": 29.0, "brake": 27.0,
        "length": 4.45, "width": 1.95, "spoiler": true,
        "shape": {"cab_len": 0.30, "cab_h": 0.32, "cab_z": 0.10, "intakes": true, "fend_f": 0.14, "fend_r": 0.28, "wing": 1},
    },
    {
        "id": "audi_r8_lms_gt3", "name": "Audi R8 LMS GT3", "price": 14000, "optional": true,
        "glb": "res://assets/cars/audi_r8_lms_gt3.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.9, 0.9, 0.92),
        "mass": 1250.0, "accel": 13.0, "max_speed": 86.0, "grip": 32.0, "brake": 30.0,
        "length": 4.6, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.28, "cab_h": 0.30, "cab_z": 0.12, "intakes": true, "fend_f": 0.12, "fend_r": 0.28, "wing": 2},
    },
    {
        "id": "audi_r8_lms_evo", "name": "Audi R8 LMS Evo", "price": 15000, "optional": true,
        "glb": "res://assets/cars/audi_r8_lms_evo.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.85, 0.1, 0.1),
        "mass": 1250.0, "accel": 13.2, "max_speed": 87.0, "grip": 32.5, "brake": 30.0,
        "length": 4.6, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.28, "cab_h": 0.30, "cab_z": 0.12, "intakes": true, "fend_f": 0.12, "fend_r": 0.28, "wing": 2},
    },
    {
        "id": "audi_a8", "name": "Audi A8", "price": 3500, "optional": true,
        "glb": "res://assets/cars/audi_a8.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.15, 0.15, 0.18),
        "mass": 1900.0, "accel": 9.5, "max_speed": 66.0, "grip": 24.0, "brake": 23.0,
        "length": 5.1, "width": 1.95, "spoiler": false,
        "shape": {"cab_len": 0.54, "cab_h": 0.44, "cab_z": 0.05, "cab_w": 0.86},
    },
    {
        "id": "mclaren_p1", "name": "McLaren P1", "price": 20000, "optional": true,
        "glb": "res://assets/cars/mclaren_p1.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.95, 0.4, 0.02),
        "mass": 1400.0, "accel": 14.5, "max_speed": 92.0, "grip": 33.0, "brake": 31.0,
        "length": 4.6, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.26, "cab_h": 0.28, "cab_z": 0.14, "intakes": true, "fins": true, "fend_f": 0.10, "fend_r": 0.30, "wing": 2},
    },
    {
        "id": "bugatti_tourbillon", "name": "Bugatti Tourbillon", "price": 24000, "optional": true,
        "glb": "res://assets/cars/bugatti_tourbillon.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.05, 0.12, 0.45),
        "mass": 1500.0, "accel": 15.0, "max_speed": 96.0, "grip": 34.0, "brake": 32.0,
        "length": 4.75, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.26, "cab_h": 0.28, "cab_z": 0.14, "intakes": true, "fins": true, "fend_f": 0.10, "fend_r": 0.30, "wing": 2},
    },
    {
        "id": "nilu_27", "name": "Nilu 27 Concept", "price": 16000, "optional": true,
        "glb": "res://assets/cars/nilu_27.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.85, 0.85, 0.9),
        "mass": 1250.0, "accel": 13.5, "max_speed": 88.0, "grip": 32.0, "brake": 30.0,
        "length": 4.5, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.28, "cab_h": 0.30, "cab_z": 0.12, "intakes": true, "fend_f": 0.12, "fend_r": 0.28, "wing": 2},
    },
    {
        "id": "audi_f1_rebel", "name": "Audi F1 Rebel", "price": 22000, "optional": true,
        "glb": "res://assets/cars/audi_f1_rebel.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.8, 0.05, 0.05),
        "mass": 800.0, "accel": 15.0, "max_speed": 98.0, "grip": 38.0, "brake": 34.0,
        "length": 5.0, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.28, "cab_h": 0.30, "cab_z": 0.12, "intakes": true, "fend_f": 0.12, "fend_r": 0.28, "wing": 2},
    },
    {
        "id": "audi_f1_2026", "name": "Audi F1 2026", "price": 23000, "optional": true,
        "glb": "res://assets/cars/audi_f1_2026.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.85, 0.85, 0.88),
        "mass": 800.0, "accel": 15.2, "max_speed": 99.0, "grip": 38.0, "brake": 34.0,
        "length": 5.0, "width": 2.0, "spoiler": true,
        "shape": {"cab_len": 0.28, "cab_h": 0.30, "cab_z": 0.12, "intakes": true, "fend_f": 0.12, "fend_r": 0.28, "wing": 2},
    },
    {
        "id": "auburn_851", "name": "Auburn 851 Speedster", "price": 2500, "optional": true,
        "glb": "res://assets/cars/auburn_851.glb", "glb_scale": 1.0, "glb_rotation_y": 0.0,
        "glb_offset": Vector3(0, 0, 0), "glb_has_wheels": "auto",
        "color": Color(0.6, 0.1, 0.1),
        "mass": 1500.0, "accel": 8.5, "max_speed": 60.0, "grip": 22.0, "brake": 20.0,
        "length": 4.8, "width": 1.85, "spoiler": false,
        "shape": {"cab_len": 0.44, "cab_h": 0.38, "cab_z": 0.10, "fend_f": 0.24, "fend_r": 0.20},
    },
]


## The cars in the game: the 8 built-in ones, plus every "optional" car whose
## model file exists in assets/cars (so a car only appears once you added its model).
static var CARS: Array = _available_cars()


static func _available_cars() -> Array:
    # Only cars with a real 3D model are shown (no blocky built-in bodies).
    var out: Array = []
    for d: Dictionary in ALL_CARS:
        if model_path(d) != "":
            out.append(d)
    if out.is_empty():   # no models at all: keep one built-in car so the game still runs
        out.append(ALL_CARS[0])
    out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["price"]) < int(y["price"]))
    var first: Dictionary = out[0].duplicate()
    first["price"] = 0   # the cheapest available car is the free starter
    out[0] = first
    return out


## Model file for a car: its "glb" path, else assets/cars/<id>/scene.gltf (zipped
## Sketchfab download), scene.glb or <id>.gltf. "" when there is none.
static func model_path(d: Dictionary) -> String:
    var cands: Array[String] = []
    var p := str(d.get("glb", ""))
    if p != "":
        cands.append(p)
    var id := str(d["id"])
    for c: String in ["res://assets/cars/%s/scene.gltf", "res://assets/cars/%s/scene.glb", "res://assets/cars/%s.gltf"]:
        cands.append(c % id)
    for c: String in cands:
        if ResourceLoader.exists(c):
            return c
    return ""


static func name_of(id: String) -> String:
    for d: Dictionary in ALL_CARS:
        if d["id"] == id:
            return str(d["name"]).to_upper()
    return id.to_upper()


static func index_of(id: String) -> int:
    for i in CARS.size():
        if CARS[i]["id"] == id:
            return i
    return -1


static func upgrade_cost(level: int) -> int:
    return UPGRADE_COSTS[clampi(level, 0, UPGRADE_COSTS.size() - 1)]
