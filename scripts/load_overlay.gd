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
    UITheme.backdrop(root)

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
