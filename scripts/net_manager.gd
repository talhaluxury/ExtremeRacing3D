extends Node
## Online connection (autoload). One WebSocket to the room server; keeps the
## room/lobby state so the lobby screen and the race both see the same data.

signal connected
signal closed
signal message(msg: Dictionary)

const CFG_PATH := "user://online.cfg"
const DEFAULT_URL := "wss://extreme-racing-server.onrender.com"

var url: String = DEFAULT_URL
var player_name: String = "PLAYER"
var token: String = ""            # Google login session (from the server)
var google_name: String = ""
var login_needed: bool = false    # set by the server's hello
var is_open: bool = false
var connecting: bool = false
var my_id: int = -1
var room_code: String = ""
var host_id: int = -1
var players: Array = []          # [{id, name, car, col, ready}]
var track: int = 0
var laps: int = 3
var phase: String = "lobby"
var race_order: Array = []        # player ids in grid order (from the "load" message)

var _ws: WebSocketPeer = null
var _connect_time: float = 0.0


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    var cfg := ConfigFile.new()
    if cfg.load(CFG_PATH) == OK:
        url = str(cfg.get_value("online", "url", DEFAULT_URL))
        player_name = str(cfg.get_value("online", "name", "PLAYER"))
        token = str(cfg.get_value("online", "token", ""))
        google_name = str(cfg.get_value("online", "gname", ""))


func save_settings() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("online", "url", url)
    cfg.set_value("online", "name", player_name)
    cfg.set_value("online", "token", token)
    cfg.set_value("online", "gname", google_name)
    cfg.save(CFG_PATH)


## http(s) address of the same server (used for the Google login pages).
func http_base() -> String:
    var u := url.strip_edges().rstrip("/")
    if u.begins_with("wss://"):
        return "https://" + u.substr(6)
    if u.begins_with("ws://"):
        return "http://" + u.substr(5)
    return u


func logout() -> void:
    token = ""
    google_name = ""
    save_settings()


func connect_to_server() -> void:
    disconnect_from_server()
    _ws = WebSocketPeer.new()
    var err := _ws.connect_to_url(url)
    if err != OK:
        _ws = null
        closed.emit()
        return
    connecting = true
    _connect_time = 0.0


func disconnect_from_server() -> void:
    if _ws != null:
        _ws.close()
    _ws = null
    is_open = false
    connecting = false
    _clear_room()


func connecting_seconds() -> float:
    return _connect_time


func send_msg(d: Dictionary) -> void:
    if _ws != null and is_open:
        _ws.send_text(JSON.stringify(d))


func leave_room() -> void:
    send_msg({"t": "leave"})
    _clear_room()


func is_host() -> bool:
    return my_id == host_id


func player_info(id: int) -> Dictionary:
    for p: Dictionary in players:
        if int(p["id"]) == id:
            return p
    return {}


func _clear_room() -> void:
    room_code = ""
    host_id = -1
    players = []
    phase = "lobby"
    race_order = []


func _process(delta: float) -> void:
    if _ws == null:
        return
    _ws.poll()
    var st := _ws.get_ready_state()
    if connecting:
        _connect_time += delta
    if st == WebSocketPeer.STATE_OPEN:
        if not is_open:
            is_open = true
            connecting = false
            if token != "":
                send_msg({"t": "auth", "token": token})   # first message, before anything else
            connected.emit()
        while _ws.get_available_packet_count() > 0:
            var text := _ws.get_packet().get_string_from_utf8()
            var parsed: Variant = JSON.parse_string(text)
            if parsed is Dictionary:
                _handle(parsed)
                message.emit(parsed)
    elif st == WebSocketPeer.STATE_CLOSED:
        _ws = null
        is_open = false
        connecting = false
        _clear_room()
        closed.emit()


func _handle(d: Dictionary) -> void:
    match str(d.get("t", "")):
        "hello":
            my_id = int(d["id"])
            login_needed = bool(d.get("login", false))
        "authed":
            google_name = str(d.get("name", google_name))
        "badauth":
            token = ""
            google_name = ""
            save_settings()
        "room":
            room_code = str(d["code"])
            host_id = int(d["host"])
            players = d["players"]
            track = int(d["track"])
            laps = int(d["laps"])
            phase = str(d["phase"])
        "load":
            track = int(d["track"])
            laps = int(d["laps"])
            race_order = d["order"]
            phase = "loading"
        "left":
            var id := int(d["id"])
            for i in players.size():
                if int(players[i]["id"]) == id:
                    players.remove_at(i)
                    break
