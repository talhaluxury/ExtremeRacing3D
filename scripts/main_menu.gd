extends Control
## Main menu: a turning 3D car in the background, race setup on the left,
## garage / career / settings on the right.

const MODES := ["QUICK RACE", "TIME TRIAL", "FREE DRIVE"]
const DIFFS := ["EASY", "NORMAL", "HARD"]
const LAP_OPTIONS := [3, 5, 8, 10, 15]

var _track_btn: Button
var _diff_btn: Button
var _laps_btn: Button
var _coins: Label
var _rain_btn: Button
var _car_name: Label
var _car_info: Label
var _stage: Showroom
var _shown_car: int = -1
var _level: Label
var _mode_info: Label
var _sheet: Control
var _sheet_title: Label
var _bars: Dictionary = {}


func _ready() -> void:
    AudioManager.play_music("menu")
    GameManager.career_event = -1
    set_anchors_preset(Control.PRESET_FULL_RECT)

    # 3D showroom behind everything
    var svc := SubViewportContainer.new()
    svc.stretch = true
    svc.set_anchors_preset(Control.PRESET_FULL_RECT)
    svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(svc)
    var sv := SubViewport.new()
    sv.own_world_3d = true
    sv.msaa_3d = Viewport.MSAA_2X if GameManager.graphics_quality > 0 else Viewport.MSAA_DISABLED
    sv.handle_input_locally = false
    svc.add_child(sv)
    _stage = Showroom.new()
    sv.add_child(_stage)

    # soft dark fades at the left, right and bottom keep the text readable
    _edge_fade(Vector2(0, 0), Vector2(1, 0), 0.0, 0.0, 0.0, 0.34, 0.9)
    _edge_fade(Vector2(0, 0), Vector2(1, 0), 0.66, 1.0, 0.0, 0.0, 0.0, true)
    _edge_fade_bottom()

    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
        margin.add_theme_constant_override(side, 28)
    add_child(margin)
    var page := VBoxContainer.new()
    page.add_theme_constant_override("separation", 10)
    margin.add_child(page)

    # top bar: logo + level (left), coins + log (right)
    var top := HBoxContainer.new()
    top.add_theme_constant_override("separation", 12)
    page.add_child(top)
    Logo.make(top, 0.55)
    var lvl := PanelContainer.new()
    lvl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    top.add_child(lvl)
    _level = Label.new()
    _level.add_theme_font_size_override("font_size", 22)
    lvl.add_child(_level)
    var sp := Control.new()
    sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    top.add_child(sp)
    var chip := PanelContainer.new()
    chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    top.add_child(chip)
    _coins = Label.new()
    _coins.add_theme_font_size_override("font_size", 24)
    chip.add_child(_coins)
    var log_btn := Button.new()
    log_btn.text = "LOG"
    log_btn.custom_minimum_size = Vector2(80, 50)
    log_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    log_btn.add_theme_font_size_override("font_size", 18)
    log_btn.pressed.connect(_show_log)
    top.add_child(log_btn)

    # middle: left menu, empty centre (the car), right menu
    var body := HBoxContainer.new()
    body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    page.add_child(body)
    var left := VBoxContainer.new()
    left.custom_minimum_size = Vector2(300, 0)
    left.add_theme_constant_override("separation", 10)
    body.add_child(left)
    _menu_button(left, "CAREER", _open_career)
    _menu_button(left, "QUICK RACE", _open_quick)
    _menu_button(left, "TIME TRIAL", _open_trial)
    _menu_button(left, "FREE DRIVE", _open_free)
    _menu_button(left, "ONLINE", _open_online)
    var mid := Control.new()
    mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
    body.add_child(mid)
    var right := VBoxContainer.new()
    right.custom_minimum_size = Vector2(300, 0)
    right.add_theme_constant_override("separation", 10)
    body.add_child(right)
    _menu_button(right, "GARAGE", _open_garage)
    _menu_button(right, "PROFILE", _open_profile)
    var daily := SaveManager.daily_reward_available()
    var rewards := _menu_button(right, "REWARDS" + ("  (NEW)" if daily else ""), _open_rewards)
    if daily:
        rewards.add_theme_color_override("font_color", UITheme.GOOD)
    _menu_button(right, "SETTINGS", _open_settings)

    # bottom: car name + stats (left), RACE (right)
    var bottom := HBoxContainer.new()
    bottom.add_theme_constant_override("separation", 16)
    page.add_child(bottom)
    var info := VBoxContainer.new()
    info.add_theme_constant_override("separation", 4)
    info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bottom.add_child(info)
    var name_row := HBoxContainer.new()
    name_row.add_theme_constant_override("separation", 10)
    info.add_child(name_row)
    var prev := Button.new()
    prev.text = "<"
    prev.custom_minimum_size = Vector2(56, 56)
    prev.pressed.connect(_prev_car)
    name_row.add_child(prev)
    _car_name = Label.new()
    _car_name.add_theme_font_size_override("font_size", 44)
    _car_name.add_theme_color_override("font_color", Color.WHITE)
    _car_name.add_theme_constant_override("outline_size", 8)
    _car_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
    name_row.add_child(_car_name)
    var nxt := Button.new()
    nxt.text = ">"
    nxt.custom_minimum_size = Vector2(56, 56)
    nxt.pressed.connect(_cycle_car)
    name_row.add_child(nxt)
    var bars := HBoxContainer.new()
    bars.add_theme_constant_override("separation", 18)
    info.add_child(bars)
    for key: String in ["speed", "accel", "grip"]:
        var col := VBoxContainer.new()
        col.add_theme_constant_override("separation", 2)
        bars.add_child(col)
        var lab := Label.new()
        lab.text = key.to_upper()
        lab.add_theme_font_size_override("font_size", 15)
        lab.add_theme_color_override("font_color", UITheme.TEXT_DIM)
        col.add_child(lab)
        var pb := ProgressBar.new()
        pb.custom_minimum_size = Vector2(170, 12)
        pb.show_percentage = false
        pb.max_value = 1.0
        col.add_child(pb)
        _bars[key] = pb
    var race_col := VBoxContainer.new()
    race_col.alignment = BoxContainer.ALIGNMENT_END
    bottom.add_child(race_col)
    _mode_info = Label.new()
    _mode_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _mode_info.add_theme_font_size_override("font_size", 18)
    _mode_info.add_theme_color_override("font_color", UITheme.TEXT_DIM)
    race_col.add_child(_mode_info)
    var race := Button.new()
    race.theme_type_variation = "PrimaryButton"
    race.text = "RACE"
    race.custom_minimum_size = Vector2(420, 84)
    race.add_theme_font_size_override("font_size", 44)
    race.pressed.connect(_start)
    race_col.add_child(race)

    _build_setup_sheet()
    _refresh()
    modulate.a = 0.0
    create_tween().tween_property(self, "modulate:a", 1.0, 0.4)


func _edge_fade(from: Vector2, to: Vector2, a0: float, a1: float, _unused: float, right_edge: float, alpha: float, flip: bool = false) -> void:
    var g := Gradient.new()
    if flip:
        g.set_color(0, Color(0.01, 0.01, 0.015, 0.0))
        g.set_color(1, Color(0.01, 0.01, 0.015, 0.8))
    else:
        g.set_color(0, Color(0.01, 0.01, 0.015, alpha))
        g.set_color(1, Color(0.01, 0.01, 0.015, 0.0))
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill_from = from
    gt.fill_to = to
    var tr := TextureRect.new()
    tr.texture = gt
    tr.stretch_mode = TextureRect.STRETCH_SCALE
    tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
    tr.set_anchors_preset(Control.PRESET_FULL_RECT)
    tr.anchor_left = a0
    tr.anchor_right = a1 if flip else right_edge
    add_child(tr)


func _edge_fade_bottom() -> void:
    var g := Gradient.new()
    g.set_color(0, Color(0.01, 0.01, 0.015, 0.0))
    g.set_color(1, Color(0.01, 0.01, 0.015, 0.85))
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill_from = Vector2(0, 0)
    gt.fill_to = Vector2(0, 1)
    var tr := TextureRect.new()
    tr.texture = gt
    tr.stretch_mode = TextureRect.STRETCH_SCALE
    tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
    tr.set_anchors_preset(Control.PRESET_FULL_RECT)
    tr.anchor_top = 0.72
    add_child(tr)


func _menu_button(parent: Control, text: String, handler: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(300, 66)
    b.add_theme_font_size_override("font_size", 28)
    b.pressed.connect(handler)
    parent.add_child(b)
    return b


## Pop-up with track, AI level, laps and weather. Opened by QUICK RACE and
## TIME TRIAL; its START button begins the race.
func _build_setup_sheet() -> void:
    _sheet = Control.new()
    _sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
    _sheet.visible = false
    add_child(_sheet)
    var dim := ColorRect.new()
    dim.color = Color(0, 0, 0, 0.6)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    _sheet.add_child(dim)
    var center := CenterContainer.new()
    center.set_anchors_preset(Control.PRESET_FULL_RECT)
    _sheet.add_child(center)
    var card := PanelContainer.new()
    card.custom_minimum_size = Vector2(560, 0)
    center.add_child(card)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 10)
    card.add_child(box)
    _sheet_title = Label.new()
    _sheet_title.add_theme_font_size_override("font_size", 34)
    box.add_child(_sheet_title)
    _track_btn = _row(box, _cycle_track)
    _diff_btn = _row(box, _cycle_diff)
    _laps_btn = _row(box, _cycle_laps)
    _rain_btn = _row(box, _toggle_rain)
    var go := Button.new()
    go.theme_type_variation = "PrimaryButton"
    go.text = "START RACE"
    go.custom_minimum_size = Vector2(0, 76)
    go.add_theme_font_size_override("font_size", 36)
    go.pressed.connect(_start)
    box.add_child(go)
    var close := Button.new()
    close.text = "CLOSE"
    close.custom_minimum_size = Vector2(0, 56)
    close.pressed.connect(func() -> void: _sheet.visible = false)
    box.add_child(close)


func _row(parent: Control, handler: Callable) -> Button:
    var b := Button.new()
    b.custom_minimum_size = Vector2(0, 58)
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    b.add_theme_font_size_override("font_size", 25)
    b.pressed.connect(handler)
    parent.add_child(b)
    return b


func _refresh() -> void:
    var gm := GameManager
    _track_btn.text = "TRACK        " + gm.TRACK_NAMES[gm.track_index]
    _diff_btn.text = "AI LEVEL     " + DIFFS[gm.difficulty]
    _laps_btn.text = "LAPS           " + str(gm.laps)
    _diff_btn.disabled = gm.mode != gm.MODE_QUICK
    _laps_btn.disabled = gm.mode == gm.MODE_FREE
    _rain_btn.text = "WEATHER    " + ("RAIN" if gm.rain else "CLEAR")
    _sheet_title.text = MODES[gm.mode]
    _coins.text = "  COINS  %d  " % SaveManager.coins
    _level.text = "  LEVEL  %d  " % SaveManager.player_level()
    var cd := gm.get_car_data()
    _car_name.text = str(cd["name"]).to_upper()
    var cars_max := {"speed": 105.0, "accel": 17.0, "grip": 38.0}
    var vals := {"speed": float(cd["max_speed"]) * 1.5, "accel": float(cd["accel"]), "grip": float(cd["grip"])}
    for key: String in _bars.keys():
        var pb: ProgressBar = _bars[key]
        pb.value = clampf(float(vals[key]) / float(cars_max[key]), 0.0, 1.0)
    _mode_info.text = "%s  |  %s" % [MODES[gm.mode], gm.TRACK_NAMES[gm.track_index]]
    if _shown_car != gm.selected_car:
        _shown_car = gm.selected_car
        _stage.show_car(gm.selected_car)


func _open_sheet(mode: int) -> void:
    GameManager.mode = mode
    _refresh()
    _sheet.visible = true


func _open_quick() -> void:
    _open_sheet(GameManager.MODE_QUICK)


func _open_trial() -> void:
    _open_sheet(GameManager.MODE_TRIAL)


func _open_free() -> void:
    GameManager.mode = GameManager.MODE_FREE
    _start()


func _prev_car() -> void:
    var n := CarData.CARS.size()
    for step in range(1, n + 1):
        var i := (GameManager.selected_car - step + n * 2) % n
        if SaveManager.is_owned(str(CarData.CARS[i]["id"])):
            GameManager.select_car(i)
            break
    _refresh()


func _cycle_track() -> void:
    GameManager.track_index = GameManager.next_unlocked_track(GameManager.track_index)
    _refresh()


func _cycle_car() -> void:
    GameManager.select_car(GameManager.next_owned_car())
    _refresh()


func _cycle_diff() -> void:
    GameManager.difficulty = (GameManager.difficulty + 1) % DIFFS.size()
    _refresh()


func _cycle_laps() -> void:
    var i := LAP_OPTIONS.find(GameManager.laps)
    GameManager.laps = LAP_OPTIONS[(i + 1) % LAP_OPTIONS.size()]
    _refresh()


func _start() -> void:
    GameManager.career_event = -1
    if not SaveManager.is_track_unlocked(GameManager.track_index):
        GameManager.track_index = 0
    GameManager.start_race()


func _open_career() -> void:
    get_tree().change_scene_to_file("res://scenes/career.tscn")


func _open_settings() -> void:
    get_tree().change_scene_to_file("res://scenes/settings.tscn")


func _open_online() -> void:
    get_tree().change_scene_to_file("res://scenes/online.tscn")


func _open_profile() -> void:
    get_tree().change_scene_to_file("res://scenes/profile.tscn")


func _open_rewards() -> void:
    get_tree().change_scene_to_file("res://scenes/rewards.tscn")


func _open_garage() -> void:
    get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _toggle_rain() -> void:
    GameManager.set_rain(not GameManager.rain)
    _refresh()


func _show_log() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 50
    add_child(layer)
    var dim := ColorRect.new()
    dim.color = Color(0, 0, 0, 0.92)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    layer.add_child(dim)
    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
        margin.add_theme_constant_override(side, 20)
    margin.theme = UITheme.get_theme()
    layer.add_child(margin)
    var box := VBoxContainer.new()
    margin.add_child(box)
    var lines := ErrorLog.recent(20)
    var l := Label.new()
    l.text = "\n".join(lines) if not lines.is_empty() else "No errors in the log."
    l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
    l.size_flags_vertical = Control.SIZE_EXPAND_FILL
    l.add_theme_font_size_override("font_size", 17)
    box.add_child(l)
    var close := Button.new()
    close.text = "CLOSE"
    close.custom_minimum_size = Vector2(0, 60)
    close.pressed.connect(layer.queue_free)
    box.add_child(close)
