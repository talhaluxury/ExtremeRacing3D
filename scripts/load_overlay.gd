class_name LoadOverlay
extends CanvasLayer
## Full-screen loading screen that stays on top while the race scene builds.
## The race reports each real stage (vehicle, environment, track, opponents)
## with LoadOverlay.report(text, 0..1); the bar only moves when work is done.

static var instance: LoadOverlay = null

const TIPS := [
    "Hold the drift button in a corner to build nitro.",
    "Brake early before sharp corners. Smooth lines are faster.",
    "Perfect start: press GAS just as the lights say GO.",
    "Upgrade tires and handling in the Garage for better grip.",
    "Rain makes the road slippery. Lift off the gas in corners.",
    "Finish career events in the top places to unlock new tracks.",
    "Collect the daily reward every day for bonus coins.",
]

var _bar: ProgressBar
var _task: Label
var _pct: Label
var _target: float = 0.0
var _shown: float = 0.0
var _closing: bool = false


static func begin(tree: SceneTree) -> void:
    if instance != null and is_instance_valid(instance):
        return
    var o := LoadOverlay.new()
    instance = o
    tree.root.add_child.call_deferred(o)


static func report(text: String, fraction: float) -> void:
    if instance != null and is_instance_valid(instance):
        instance._set_stage(text, fraction)


static func finish() -> void:
    if instance != null and is_instance_valid(instance):
        instance._close()


func _set_stage(text: String, fraction: float) -> void:
    if _task != null:
        _task.text = text.to_upper() + "..."
    _target = maxf(_target, clampf(fraction, 0.0, 1.0))


func _ready() -> void:
    layer = 100
    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_STOP
    root.theme = UITheme.get_theme()
    add_child(root)
    var bg := ColorRect.new()
    bg.color = UITheme.BG
    bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.add_child(bg)
    var photo := _add_photo_bg(root)
    if not photo:
        _add_asphalt_bg(root)
        UITheme.backdrop(root)
        var car_art := CarArt.new()
        car_art.set_anchors_preset(Control.PRESET_FULL_RECT)
        car_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
        root.add_child(car_art)

    var track_name: String = GameManager.TRACK_NAMES[GameManager.track_index]
    var car_name := str(GameManager.get_car_data()["name"]).to_upper()
    var mode_names := ["QUICK RACE", "TIME TRIAL", "FREE DRIVE"]
    var mode_name: String = mode_names[GameManager.mode]

    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
        margin.add_theme_constant_override(side, 40)
    root.add_child(margin)
    var page := VBoxContainer.new()
    margin.add_child(page)
    Logo.make(page, 0.7)

    var mid := VBoxContainer.new()
    mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
    mid.alignment = BoxContainer.ALIGNMENT_CENTER
    mid.add_theme_constant_override("separation", 6)
    page.add_child(mid)
    var l1 := Label.new()
    l1.text = mode_name
    l1.add_theme_font_size_override("font_size", 24)
    l1.add_theme_color_override("font_color", UITheme.ACCENT)
    mid.add_child(l1)
    var l2 := Label.new()
    l2.text = track_name
    l2.add_theme_font_size_override("font_size", 72)
    mid.add_child(l2)
    var l3 := Label.new()
    l3.text = car_name
    l3.add_theme_font_size_override("font_size", 30)
    l3.add_theme_color_override("font_color", UITheme.TEXT_DIM)
    mid.add_child(l3)

    var tip := Label.new()
    tip.text = "TIP:  " + str(TIPS[randi() % TIPS.size()])
    tip.add_theme_font_size_override("font_size", 20)
    tip.add_theme_color_override("font_color", UITheme.TEXT_DIM)
    page.add_child(tip)
    var row := HBoxContainer.new()
    page.add_child(row)
    _task = Label.new()
    _task.text = "INITIALIZING..."
    _task.add_theme_font_size_override("font_size", 20)
    _task.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(_task)
    _pct = Label.new()
    _pct.text = "0%"
    _pct.add_theme_font_size_override("font_size", 20)
    row.add_child(_pct)
    _bar = ProgressBar.new()
    _bar.custom_minimum_size = Vector2(0, 16)
    _bar.show_percentage = false
    _bar.max_value = 100.0
    page.add_child(_bar)


func _process(delta: float) -> void:
    _shown = lerpf(_shown, _target, minf(delta * 8.0, 1.0))
    if _bar != null:
        _bar.value = _shown * 100.0
        _pct.text = "%d%%" % roundi(_shown * 100.0)


func _close() -> void:
    if _closing:
        return
    _closing = true
    _target = 1.0
    _task.text = "READY"
    await get_tree().create_timer(0.35).timeout
    var root := get_child(0) as Control
    var tw := create_tween()
    tw.tween_property(root, "modulate:a", 0.0, 0.4)
    await tw.finished
    if instance == self:
        instance = null
    queue_free()


## Dark asphalt photo behind the loading screen (if the texture is installed).
func _add_asphalt_bg(root: Control) -> void:
    var path := TexLib.DIR + "asphalt/color.jpg"
    if ResourceLoader.exists(path):
        var tex := load(path) as Texture2D
        if tex != null:
            var tr := TextureRect.new()
            tr.texture = tex
            tr.stretch_mode = TextureRect.STRETCH_TILE
            tr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
            tr.set_anchors_preset(Control.PRESET_FULL_RECT)
            tr.modulate = Color(0.32, 0.32, 0.36, 1.0)
            tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
            root.add_child(tr)
    var shade := TextureRect.new()
    var g := Gradient.new()
    g.colors = PackedColorArray([Color(0.02, 0.02, 0.03, 0.92), Color(0.02, 0.02, 0.03, 0.35), Color(0.02, 0.02, 0.03, 0.9)])
    g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill_from = Vector2(0, 0)
    gt.fill_to = Vector2(1, 0.15)
    shade.texture = gt
    shade.stretch_mode = TextureRect.STRETCH_SCALE
    shade.set_anchors_preset(Control.PRESET_FULL_RECT)
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(shade)


## Drawn sports-car side silhouette with a red under-glow (right side of the screen).
class CarArt extends Control:
    const BODY := [
        Vector2(0.00, 0.64), Vector2(0.02, 0.54), Vector2(0.12, 0.49), Vector2(0.26, 0.45),
        Vector2(0.36, 0.30), Vector2(0.50, 0.19), Vector2(0.66, 0.18), Vector2(0.76, 0.30),
        Vector2(0.90, 0.40), Vector2(0.98, 0.50), Vector2(1.00, 0.64), Vector2(0.94, 0.70),
        Vector2(0.06, 0.70),
    ]

    func _draw() -> void:
        var w := minf(size.x * 0.62, 1100.0)
        var h := w * 0.42
        var o := Vector2(size.x - w - size.x * 0.04, size.y * 0.5 - h * 0.45)
        draw_set_transform(o, 0.0, Vector2.ONE)
        for k in 6:
            var a := 0.07 - 0.01 * float(k)
            draw_rect(Rect2(w * (0.04 + 0.02 * k), h * 0.70, w * (0.92 - 0.04 * k), h * 0.06), Color(0.9, 0.08, 0.1, maxf(a, 0.01)))
        var pts := PackedVector2Array()
        for p: Vector2 in BODY:
            pts.append(Vector2(p.x * w, p.y * h))
        draw_colored_polygon(pts, Color(0.07, 0.07, 0.09, 0.96))
        draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.86, 0.07, 0.10, 0.9), 3.0, true)
        draw_line(Vector2(0.30 * w, 0.46 * h), Vector2(0.80 * w, 0.46 * h), Color(1, 1, 1, 0.25), 2.0)
        for wx: float in [0.22, 0.79]:
            var c := Vector2(wx * w, 0.68 * h)
            draw_circle(c, 0.10 * w * 0.55 + 2.0, Color(0.02, 0.02, 0.03))
            draw_arc(c, 0.10 * w * 0.5, 0.0, TAU, 32, Color(0.75, 0.75, 0.8, 0.9), 3.0, true)
            draw_circle(c, 0.10 * w * 0.18, Color(0.86, 0.07, 0.10))


## Full-screen car photo (assets/ui/loading_bg.jpg) with a dark fade on the left
## so the text stays readable. Returns false if the file is missing.
func _add_photo_bg(root: Control) -> bool:
    var path := "res://assets/ui/loading_bg.jpg"
    if not ResourceLoader.exists(path):
        return false
    var tex := load(path) as Texture2D
    if tex == null:
        return false
    var tr := TextureRect.new()
    tr.texture = tex
    tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
    tr.set_anchors_preset(Control.PRESET_FULL_RECT)
    tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(tr)
    var g := Gradient.new()
    g.colors = PackedColorArray([Color(0, 0, 0, 0.88), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.55)])
    g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill_from = Vector2(0, 0)
    gt.fill_to = Vector2(1, 0.25)
    var shade := TextureRect.new()
    shade.texture = gt
    shade.stretch_mode = TextureRect.STRETCH_SCALE
    shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    shade.set_anchors_preset(Control.PRESET_FULL_RECT)
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(shade)
    return true
