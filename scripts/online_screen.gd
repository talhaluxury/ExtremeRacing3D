extends Control
## Online lobby: connect to the server, create a room or join one with its code,
## get ready, and (host) pick the track and laps and start the race.

const MAX_WAIT := 80.0

var _status: Label
var _connect_box: VBoxContainer
var _room_box: VBoxContainer
var _url_edit: LineEdit
var _name_edit: LineEdit
var _code_edit: LineEdit
var _room_title: Label
var _players_label: Label
var _setup_label: Label
var _host_row: HBoxContainer
var _ready_btn: Button
var _start_btn: Button
var _pending: Callable = Callable()
var _going_to_race: bool = false
var _login_row: HBoxContainer
var _login_btn: Button
var _login_label: Label
var _name_title: Label
var _http_start: HTTPRequest
var _http_poll: HTTPRequest
var _login_code: String = ""
var _login_wait: float = 0.0
var _poll_timer: float = 0.0


func _ready() -> void:
    var box := UiKit.screen(self, "ONLINE")
    box.add_theme_constant_override("separation", 8)
    theme = UITheme.get_theme()
    _status = UiKit.label(box, "", 24, UITheme.TEXT_DIM)
    _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _build_connect(box)
    _build_room(box)
    NetManager.connected.connect(_on_connected)
    NetManager.closed.connect(_on_closed)
    NetManager.message.connect(_on_message)
    _refresh()


func _exit_tree() -> void:
    if not _going_to_race and NetManager.room_code != "":
        NetManager.leave_room()
    if NetManager.connected.is_connected(_on_connected):
        NetManager.connected.disconnect(_on_connected)
        NetManager.closed.disconnect(_on_closed)
        NetManager.message.disconnect(_on_message)


func _process(delta: float) -> void:
    if _login_code != "":
        _login_wait += delta
        _poll_timer += delta
        if _poll_timer >= 2.0 and _http_poll.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
            _poll_timer = 0.0
            _http_poll.request(NetManager.http_base() + "/auth/poll?c=" + _login_code)
        if _login_wait > 600.0:
            _login_code = ""
            _status.text = "LOGIN TIMED OUT. Press SIGN IN again."
    if NetManager.connecting:
        var s := NetManager.connecting_seconds()
        _status.text = "CONNECTING...  %ds   (a sleeping server can take about a minute)" % int(s)
        if s > MAX_WAIT:
            NetManager.disconnect_from_server()
            _pending = Callable()
            _status.text = "COULD NOT CONNECT.  Check the server address and your internet."


# ------------------------------------------------------------------- build

func _build_connect(box: VBoxContainer) -> void:
    _connect_box = VBoxContainer.new()
    _connect_box.add_theme_constant_override("separation", 8)
    box.add_child(_connect_box)
    UiKit.label(_connect_box, "SERVER ADDRESS", 22, UITheme.TEXT_DIM)
    _url_edit = LineEdit.new()
    _url_edit.text = NetManager.url
    _url_edit.custom_minimum_size = Vector2(0, 52)
    _url_edit.add_theme_font_size_override("font_size", 24)
    _connect_box.add_child(_url_edit)
    _login_row = HBoxContainer.new()
    _login_row.add_theme_constant_override("separation", 12)
    _connect_box.add_child(_login_row)
    _login_btn = UiKit.button(_login_row, "G   SIGN IN WITH GOOGLE", _on_google, 520, 64, 28)
    _login_btn.theme_type_variation = &"PrimaryButton"
    _login_label = UiKit.label(_login_row, "", 26, UITheme.ACCENT_2)
    _http_start = HTTPRequest.new()
    add_child(_http_start)
    _http_start.request_completed.connect(_on_login_started)
    _http_poll = HTTPRequest.new()
    add_child(_http_poll)
    _http_poll.request_completed.connect(_on_login_polled)
    _name_title = UiKit.label(_connect_box, "YOUR NAME  (guest)", 22, UITheme.TEXT_DIM)
    _name_edit = LineEdit.new()
    _name_edit.text = NetManager.player_name
    _name_edit.max_length = 12
    _name_edit.custom_minimum_size = Vector2(0, 52)
    _name_edit.add_theme_font_size_override("font_size", 26)
    _connect_box.add_child(_name_edit)
    var car := GameManager.get_car_data()
    UiKit.label(_connect_box, "YOUR CAR:  " + str(car["name"]).to_upper(), 24, UITheme.ACCENT_2)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 12)
    _connect_box.add_child(row)
    UiKit.button(row, "CREATE ROOM", _on_create, 360, 60, 28)
    _code_edit = LineEdit.new()
    _code_edit.placeholder_text = "ROOM CODE"
    _code_edit.max_length = 4
    _code_edit.custom_minimum_size = Vector2(200, 60)
    _code_edit.add_theme_font_size_override("font_size", 30)
    _code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
    row.add_child(_code_edit)
    UiKit.button(row, "JOIN ROOM", _on_join, 300, 60, 28)


func _build_room(box: VBoxContainer) -> void:
    _room_box = VBoxContainer.new()
    _room_box.add_theme_constant_override("separation", 8)
    box.add_child(_room_box)
    _room_title = UiKit.label(_room_box, "", 46, UITheme.ACCENT)
    UiKit.label(_room_box, "Tell your friends this code. They press JOIN ROOM and type it.", 20, UITheme.TEXT_DIM)
    _players_label = UiKit.label(_room_box, "", 26)
    _setup_label = UiKit.label(_room_box, "", 26, UITheme.ACCENT_2)
    _host_row = HBoxContainer.new()
    _host_row.add_theme_constant_override("separation", 10)
    _room_box.add_child(_host_row)
    UiKit.button(_host_row, "< TRACK", func() -> void: _change_setup(-1, 0), 200, 54, 24)
    UiKit.button(_host_row, "TRACK >", func() -> void: _change_setup(1, 0), 200, 54, 24)
    UiKit.button(_host_row, "- LAP", func() -> void: _change_setup(0, -1), 160, 54, 24)
    UiKit.button(_host_row, "+ LAP", func() -> void: _change_setup(0, 1), 160, 54, 24)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 12)
    _room_box.add_child(row)
    _ready_btn = UiKit.button(row, "READY", _on_ready, 300, 62, 28)
    _start_btn = UiKit.button(row, "START RACE", _on_start, 380, 62, 30)
    _start_btn.theme_type_variation = &"PrimaryButton"
    UiKit.button(row, "LEAVE ROOM", _on_leave, 300, 62, 26)


# ----------------------------------------------------------------- actions

func _profile() -> Dictionary:
    var car := GameManager.get_car_data()
    var c: Color = car["color"]
    return {"name": _name_edit.text.strip_edges(), "car": str(car["id"]), "col": [c.r, c.g, c.b]}


func _save_inputs() -> void:
    NetManager.url = _url_edit.text.strip_edges()
    NetManager.player_name = _name_edit.text.strip_edges()
    NetManager.save_settings()


func _with_connection(action: Callable) -> void:
    _save_inputs()
    if NetManager.is_open:
        action.call()
        return
    _pending = action
    NetManager.connect_to_server()
    _status.text = "CONNECTING..."


func _on_create() -> void:
    _with_connection(func() -> void:
        var m := _profile()
        m["t"] = "create"
        NetManager.send_msg(m))


func _on_join() -> void:
    var code := _code_edit.text.strip_edges().to_upper()
    if code.length() < 4:
        _status.text = "TYPE THE 4-LETTER ROOM CODE FIRST."
        return
    _with_connection(func() -> void:
        var m := _profile()
        m["t"] = "join"
        m["code"] = code
        NetManager.send_msg(m))


func _on_ready() -> void:
    var me := NetManager.player_info(NetManager.my_id)
    NetManager.send_msg({"t": "ready", "v": not bool(me.get("ready", false))})


func _on_start() -> void:
    NetManager.send_msg({"t": "start"})


func _on_leave() -> void:
    NetManager.leave_room()
    _refresh()


func _change_setup(dt: int, dl: int) -> void:
    var tr := posmod(NetManager.track + dt, TrackData.count())
    var lp := clampi(NetManager.laps + dl, 1, 30)
    NetManager.send_msg({"t": "setup", "track": tr, "laps": lp})


# ---------------------------------------------------------------- network

func _on_connected() -> void:
    _status.text = "CONNECTED."
    if _pending.is_valid():
        var a := _pending
        _pending = Callable()
        a.call()


func _on_closed() -> void:
    _pending = Callable()
    _status.text = "DISCONNECTED FROM SERVER."
    _refresh()


func _on_message(d: Dictionary) -> void:
    match str(d.get("t", "")):
        "room":
            _status.text = ""
            _refresh()
        "err":
            _status.text = str(d.get("msg", "ERROR"))
        "left":
            _refresh()
        "load":
            _go_to_race()


func _go_to_race() -> void:
    _going_to_race = true
    GameManager.track_index = NetManager.track
    GameManager.laps = NetManager.laps
    GameManager.mode = GameManager.MODE_QUICK
    GameManager.career_event = -1
    GameManager.start_race(true)


func _refresh_login() -> void:
    var signed := NetManager.token != ""
    _login_btn.text = "LOG OUT" if signed else "G   SIGN IN WITH GOOGLE"
    _login_btn.custom_minimum_size.x = 260 if signed else 520
    _login_label.text = ("SIGNED IN:  " + NetManager.google_name.to_upper()) if signed else ""
    _name_edit.visible = not signed
    _name_title.visible = not signed


func _on_google() -> void:
    if NetManager.token != "":
        NetManager.logout()
        if NetManager.is_open:
            NetManager.disconnect_from_server()   # drop the signed-in connection
        _refresh_login()
        return
    _save_inputs()
    _status.text = "CONTACTING SERVER...  (a sleeping server can take about a minute)"
    _http_start.cancel_request()
    _http_start.timeout = 90.0
    _http_start.request(NetManager.http_base() + "/auth/start", [], HTTPClient.METHOD_POST)


func _on_login_started(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
    var d: Variant = JSON.parse_string(body.get_string_from_utf8())
    if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not (d is Dictionary):
        _status.text = "COULD NOT REACH THE SERVER. Check the address and internet."
        return
    if not bool(d.get("enabled", false)):
        _status.text = "THIS SERVER HAS NO GOOGLE LOGIN SET UP. You can play as a guest."
        return
    _login_code = str(d["code"])
    _login_wait = 0.0
    _poll_timer = 0.0
    _status.text = "Sign in with Google in the browser, then come back to the game."
    OS.shell_open(NetManager.http_base() + "/login?c=" + _login_code)


func _on_login_polled(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
    if _login_code == "" or result != HTTPRequest.RESULT_SUCCESS or code != 200:
        return
    var d: Variant = JSON.parse_string(body.get_string_from_utf8())
    if not (d is Dictionary):
        return
    if bool(d.get("expired", false)):
        _login_code = ""
        _status.text = "LOGIN LINK EXPIRED. Press SIGN IN again."
        return
    if bool(d.get("ok", false)):
        _login_code = ""
        NetManager.token = str(d["token"])
        NetManager.google_name = str(d.get("name", ""))
        NetManager.save_settings()
        if NetManager.is_open:
            NetManager.disconnect_from_server()   # reconnect so the server sees the login
        _status.text = "SIGNED IN AS " + NetManager.google_name.to_upper()
        _refresh_login()


func _refresh() -> void:
    _refresh_login()
    var in_room := NetManager.room_code != ""
    _connect_box.visible = not in_room
    _room_box.visible = in_room
    if not in_room:
        return
    _room_title.text = "ROOM  " + NetManager.room_code
    var lines := PackedStringArray()
    var n := 1
    for p: Dictionary in NetManager.players:
        var tag := ""
        if int(p["id"]) == NetManager.host_id:
            tag = "   [HOST]"
        elif bool(p["ready"]):
            tag = "   [READY]"
        else:
            tag = "   [NOT READY]"
        var mine := "  (YOU)" if int(p["id"]) == NetManager.my_id else ""
        var cname := str(p["car"]).replace("_", " ").to_upper()
        lines.append("%d.  %s%s   -   %s%s" % [n, str(p["name"]), mine, cname, tag])
        n += 1
    _players_label.text = "\n".join(lines)
    _setup_label.text = "TRACK:  %s      LAPS:  %d" % [TrackData.track_name(NetManager.track), NetManager.laps]
    var host := NetManager.is_host()
    _host_row.visible = host
    _start_btn.visible = host
    _ready_btn.visible = not host
    var me := NetManager.player_info(NetManager.my_id)
    _ready_btn.text = "NOT READY" if bool(me.get("ready", false)) else "READY"
