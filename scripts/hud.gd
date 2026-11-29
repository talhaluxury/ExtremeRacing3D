class_name RaceHud
extends CanvasLayer
## Racing HUD: position/lap/time panel, nitro bar, digital speedometer with gear, countdown message, drift score.

var _speed: Label
var _unit: Label
var _gear: Label
var _speed_bar: ProgressBar
var _pos: Label
var _lap: Label
var _time: Label
var _best: Label
var _nitro_bar: ProgressBar
var _nitro_label: Label
var _dmg_bar: ProgressBar
var _dmg_label: Label
var _drift: Label
var _drift_total: Label
var _msg: Label
var _msg_left: float = 0.0
var _last_msg: String = ""
var _last_nitro_active: bool = false


func _ready() -> void:
    layer = 5
    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.theme = UITheme.get_theme()
    add_child(root)

    # top left: position, lap, times on a glass panel
    var info := PanelContainer.new()
    info.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(info)
    _place(info, 0.0, 0.0, 18.0, 14.0, 250.0, 200.0)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 0)
    col.mouse_filter = Control.MOUSE_FILTER_IGNORE
    info.add_child(col)
    _pos = _label(col, 54, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
    _lap = _label(col, 24, HORIZONTAL_ALIGNMENT_LEFT, UITheme.TEXT)
    _time = _label(col, 24, HORIZONTAL_ALIGNMENT_LEFT, UITheme.TEXT)
    _best = _label(col, 20, HORIZONTAL_ALIGNMENT_LEFT, UITheme.TEXT_DIM)

    # top centre: nitro
    _nitro_bar = ProgressBar.new()
    _nitro_bar.show_percentage = false
    _nitro_bar.max_value = 1.0
    _nitro_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(_nitro_bar)
    _place(_nitro_bar, 0.5, 0.0, -190.0, 18.0, 190.0, 34.0)
    _nitro_label = _label(root, 18, HORIZONTAL_ALIGNMENT_CENTER, UITheme.TEXT_DIM)
    _place(_nitro_label, 0.5, 0.0, -190.0, 36.0, 190.0, 60.0)
    _nitro_label.text = "NITRO"
    _dmg_bar = ProgressBar.new()
    _dmg_bar.show_percentage = false
    _dmg_bar.max_value = 1.0
    _dmg_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(_dmg_bar)
    _place(_dmg_bar, 0.5, 0.0, -90.0, 66.0, 90.0, 76.0)
    _dmg_label = _label(root, 16, HORIZONTAL_ALIGNMENT_CENTER, UITheme.TEXT_DIM)
    _place(_dmg_label, 0.5, 0.0, -90.0, 78.0, 90.0, 98.0)
    _dmg_label.text = "DAMAGE 0%"

    # bottom centre: digital speedometer
    var meter := PanelContainer.new()
    meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(meter)
    _place(meter, 0.5, 1.0, -170.0, -190.0, 170.0, -18.0)
    var mcol := VBoxContainer.new()
    mcol.add_theme_constant_override("separation", 0)
    mcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
    meter.add_child(mcol)
    var top := HBoxContainer.new()
    top.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top.alignment = BoxContainer.ALIGNMENT_CENTER
    top.add_theme_constant_override("separation", 14)
    mcol.add_child(top)
    _speed = _label(top, 92, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
    _speed.custom_minimum_size = Vector2(190, 0)
    _speed.text = "0"
    var side := VBoxContainer.new()
    side.alignment = BoxContainer.ALIGNMENT_CENTER
    side.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top.add_child(side)
    _unit = _label(side, 22, HORIZONTAL_ALIGNMENT_LEFT, UITheme.TEXT_DIM)
    _unit.text = "KM/H"
    _gear = _label(side, 40, HORIZONTAL_ALIGNMENT_LEFT, UITheme.ACCENT)
    _gear.text = "N"
    _speed_bar = ProgressBar.new()
    _speed_bar.show_percentage = false
    _speed_bar.max_value = 1.0
    _speed_bar.custom_minimum_size = Vector2(0, 12)
    _speed_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    mcol.add_child(_speed_bar)

    # centre message (countdown, GO, wrong way)
    _msg = _label(root, 140, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
    _place(_msg, 0.5, 0.5, -400.0, -190.0, 400.0, 10.0)
    _msg.pivot_offset = Vector2(400.0, 100.0)

    _drift = _label(root, 40, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
    _place(_drift, 0.5, 0.0, -250.0, 66.0, 250.0, 116.0)
    _drift_total = _label(root, 22, HORIZONTAL_ALIGNMENT_CENTER, UITheme.TEXT_DIM)
    _place(_drift_total, 0.5, 0.0, -250.0, 116.0, 250.0, 146.0)
    _drift_total.text = "DRIFT SCORE 0"


func set_speed(kmh: float) -> void:
    _speed.text = str(int(round(kmh)))
    _speed_bar.value = clampf(kmh / 320.0, 0.0, 1.0)
    var g := "N"
    if kmh > 3.0:
        g = str(clampi(int(kmh / 55.0) + 1, 1, 6))
    _gear.text = g


func set_race_info(pos: int, total: int, lap: int, laps: int, current: float, best: float) -> void:
    _pos.text = ("%d / %d" % [pos, total]) if total > 1 else "SOLO"
    _lap.text = ("LAP  %d / %d" % [lap, laps]) if laps > 0 else ("LAP  %d" % lap)
    _time.text = "TIME  " + format_time(current)
    _best.text = "BEST  " + format_time(best)


func show_message(text: String, duration: float = 0.0) -> void:
    _msg.text = text
    _msg_left = duration
    if text != "" and text != _last_msg:
        _msg.scale = Vector2(1.7, 1.7)
        _msg.modulate.a = 0.0
        var tw := create_tween().set_parallel(true)
        tw.tween_property(_msg, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
        tw.tween_property(_msg, "modulate:a", 1.0, 0.15)
    _last_msg = text


func _process(delta: float) -> void:
    if _msg_left > 0.0:
        _msg_left -= delta
        if _msg_left <= 0.0:
            _msg.text = ""


func set_damage(d: float) -> void:
    _dmg_bar.value = clampf(d, 0.0, 1.0)
    _dmg_label.text = "DAMAGE %d%%" % roundi(d * 100.0)
    _dmg_label.add_theme_color_override("font_color", UITheme.ACCENT if d > 0.6 else UITheme.TEXT_DIM)


func set_nitro(ratio: float, active: bool) -> void:
    _nitro_bar.value = clampf(ratio, 0.0, 1.0)
    if active != _last_nitro_active:
        _last_nitro_active = active
        _nitro_label.text = "NITRO ACTIVE" if active else "NITRO"
        _nitro_label.add_theme_color_override("font_color", Color.WHITE if active else UITheme.TEXT_DIM)
        _nitro_bar.modulate = Color(1.6, 1.3, 1.3) if active else Color.WHITE


func update_drift(d: DriftSystem) -> void:
    if d.drifting:
        _drift.text = "DRIFT x%d   %d" % [int(d.multiplier), int(d.current_points)]
    elif d.since_bank < 2.0 and d.last_bank > 0.0:
        _drift.text = "+%d" % int(d.last_bank)
    else:
        _drift.text = ""
    _drift_total.text = "DRIFT SCORE %d" % int(d.total_score)


static func format_time(t: float) -> String:
    if t < 0.0:
        return "--:--.-"
    var m := int(t / 60.0)
    var sec := t - float(m) * 60.0
    return "%d:%04.1f" % [m, sec]


func _label(parent: Control, font_size: int, align: HorizontalAlignment, color: Color) -> Label:
    var l := Label.new()
    l.horizontal_alignment = align
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.add_theme_font_size_override("font_size", font_size)
    l.add_theme_color_override("font_color", color)
    l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
    l.add_theme_constant_override("outline_size", 6)
    parent.add_child(l)
    return l


func _place(c: Control, ax: float, ay: float, l: float, t: float, r: float, b: float) -> void:
    c.anchor_left = ax
    c.anchor_right = ax
    c.anchor_top = ay
    c.anchor_bottom = ay
    c.offset_left = l
    c.offset_top = t
    c.offset_right = r
    c.offset_bottom = b
