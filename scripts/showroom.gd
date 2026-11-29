class_name Showroom
extends Node3D
## Dark studio showroom: round graphite room, glossy floor, soft-box
## reflections on the paint, key light with shadows. The main menu uses the
## whole class (static car, slowly moving camera). The garage only calls
## build_stage() and brings its own car and camera.

var _car: CarController
var _cam: Camera3D
var _t: float = 0.0
var _base_az: float = PI + 0.62


## Equirect "studio" picture with bright soft-box rectangles, used as the sky so
## the car paint and glass reflect them.
static func _studio_sky() -> PanoramaSkyMaterial:
    var w := 512
    var h := 256
    var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
    for y in h:
        var v := float(y) / float(h - 1)
        var base := lerpf(0.05, 0.10, minf(v * 2.0, 1.0)) if v < 0.5 else lerpf(0.10, 0.015, (v - 0.5) * 2.0)
        for x in w:
            img.set_pixel(x, y, Color(base, base, base * 1.05, 1.0))
    # [u0, u1, v0, v1, brightness]
    var boxes := [
        [0.10, 0.40, 0.10, 0.22, 1.0],
        [0.60, 0.90, 0.10, 0.22, 1.0],
        [0.00, 0.06, 0.25, 0.60, 0.9],
        [0.30, 0.36, 0.25, 0.60, 0.8],
        [0.55, 0.61, 0.25, 0.60, 0.8],
        [0.80, 0.86, 0.25, 0.60, 0.9],
        [0.40, 0.55, 0.04, 0.09, 1.0],
    ]
    for b: Array in boxes:
        var br: float = b[4]
        for y in range(int(float(b[2]) * float(h)), int(float(b[3]) * float(h))):
            for x in range(int(float(b[0]) * float(w)), int(float(b[1]) * float(w))):
                img.set_pixel(x, y, Color(br, br, br * 1.02, 1.0))
    var m := PanoramaSkyMaterial.new()
    m.panorama = ImageTexture.create_from_image(img)
    m.energy_multiplier = 1.6
    return m


static func build_stage(parent: Node3D) -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.015, 0.015, 0.02)
    var sky := Sky.new()
    sky.sky_material = _studio_sky()
    env.sky = sky
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.45
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.05
    env.fog_enabled = true
    env.fog_light_color = Color(0.03, 0.03, 0.04)
    env.fog_density = 0.012
    var we := WorldEnvironment.new()
    we.environment = env
    parent.add_child(we)

    # round room wall (inside face visible)
    var wall := MeshInstance3D.new()
    var wm := CylinderMesh.new()
    wm.top_radius = 15.0
    wm.bottom_radius = 15.0
    wm.height = 9.0
    wm.radial_segments = 48
    wm.cap_top = false
    wm.cap_bottom = false
    wall.mesh = wm
    var wmat := StandardMaterial3D.new()
    wmat.albedo_color = Color(0.13, 0.13, 0.15)
    wmat.roughness = 0.9
    wmat.cull_mode = BaseMaterial3D.CULL_FRONT
    wall.material_override = wmat
    wall.position = Vector3(0, 4.4, 0)
    parent.add_child(wall)

    # vertical light strips on the wall: they glow and reflect in the floor
    var strip_mat := StandardMaterial3D.new()
    strip_mat.albedo_color = Color(1, 1, 1)
    strip_mat.emission_enabled = true
    strip_mat.emission = Color(1, 1, 1)
    strip_mat.emission_energy_multiplier = 1.6
    strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    for i in 10:
        var a := float(i) / 10.0 * TAU
        var strip := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(0.25, 6.0, 0.1)
        strip.mesh = bm
        strip.material_override = strip_mat
        strip.position = Vector3(sin(a) * 14.6, 3.2, cos(a) * 14.6)
        strip.rotation.y = a
        parent.add_child(strip)

    # glossy floor
    var floor_mi := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 15.0
    cyl.bottom_radius = 15.0
    cyl.height = 0.1
    cyl.radial_segments = 48
    floor_mi.mesh = cyl
    var fm := StandardMaterial3D.new()
    fm.albedo_color = Color(0.17, 0.17, 0.19)
    fm.metallic = 0.35
    fm.roughness = 0.38
    floor_mi.material_override = fm
    floor_mi.position = Vector3(0, -0.05, 0)
    parent.add_child(floor_mi)

    # soft contact shadow so the car sits on the floor
    var sg := Gradient.new()
    sg.set_color(0, Color(0, 0, 0, 0.75))
    sg.set_color(1, Color(0, 0, 0, 0.0))
    var st := GradientTexture2D.new()
    st.gradient = sg
    st.fill = GradientTexture2D.FILL_RADIAL
    st.fill_from = Vector2(0.5, 0.5)
    st.fill_to = Vector2(1.0, 0.5)
    var blob := MeshInstance3D.new()
    var qm := QuadMesh.new()
    qm.size = Vector2(3.4, 6.6)
    qm.orientation = PlaneMesh.FACE_Y
    blob.mesh = qm
    var bm2 := StandardMaterial3D.new()
    bm2.albedo_texture = st
    bm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    bm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    blob.material_override = bm2
    blob.position = Vector3(0, 0.03, 0)
    parent.add_child(blob)

    # reflections of the room on floor and paint
    var probe := ReflectionProbe.new()
    probe.size = Vector3(30, 9, 30)
    probe.position = Vector3(0, 3.0, 0)
    probe.update_mode = ReflectionProbe.UPDATE_ONCE
    probe.interior = true
    probe.intensity = 1.0
    parent.add_child(probe)

    # key light with shadows + cool and warm rims
    var key := SpotLight3D.new()
    key.look_at_from_position(Vector3(3.0, 7.5, -3.5), Vector3(0, 0.4, 0), Vector3.UP)
    key.light_energy = 9.0
    key.spot_range = 24.0
    key.spot_angle = 38.0
    key.shadow_enabled = GameManager.graphics_quality > 0
    parent.add_child(key)
    var cool := OmniLight3D.new()
    cool.position = Vector3(-5.5, 2.4, 3.5)
    cool.light_color = Color(0.75, 0.82, 1.0)
    cool.light_energy = 3.0
    cool.omni_range = 14.0
    parent.add_child(cool)
    var warm := OmniLight3D.new()
    warm.position = Vector3(5.5, 1.6, 3.0)
    warm.light_color = Color(1.0, 0.8, 0.65)
    warm.light_energy = 2.0
    warm.omni_range = 14.0
    parent.add_child(warm)


func _ready() -> void:
    build_stage(self)
    _cam = Camera3D.new()
    _cam.fov = 30.0
    add_child(_cam)
    _move_cam()
    show_car(GameManager.selected_car)


func show_car(index: int) -> void:
    if _car != null:
        _car.queue_free()
    _car = CarController.new()
    _car.setup(GameManager.tuned_data(index))
    _car.freeze = true
    _car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
    _car.gravity_scale = 0.0
    _car.locked = true
    add_child(_car)
    _car.position = Vector3(0, 0.05, 0)
    _car.rotation.y = 0.0


func _move_cam() -> void:
    var az := _base_az + sin(_t * 0.13) * 0.85
    var r := 7.4 + sin(_t * 0.09) * 0.5
    var h := 1.25 + sin(_t * 0.17) * 0.25
    _cam.look_at_from_position(Vector3(sin(az) * r, h, cos(az) * r), Vector3(0, 0.6, 0), Vector3.UP)


func _process(delta: float) -> void:
    _t += delta
    _move_cam()
