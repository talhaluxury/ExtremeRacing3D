package com.talha.racingserver.engine

import org.json.JSONArray
import org.json.JSONObject
import java.util.Random

/** A connection the engine can talk to. Implementations must not block. */
interface Conn {
    /** Queue a text frame. Returns false if it was dropped. */
    fun send(text: String): Boolean
    fun close()
}

class Player(val id: Int, val conn: Conn) {
    var name = "PLAYER"
    var car = ""
    var col = doubleArrayOf(0.8, 0.1, 0.1)
    var ready = false
    var room: Room? = null
    var lastSeen = 0L
    var windowStart = 0L
    var windowCount = 0
}

class Room(val code: String, var hostId: Int) {
    val players = LinkedHashMap<Int, Player>()
    var track = 0
    var laps = 3
    var phase = "lobby"          // lobby | loading | racing
    val loaded = HashSet<Int>()
    val returned = HashSet<Int>()
    var loadDeadline = 0L
    var lastStateAt = 0L
}

data class RoomSummary(val code: String, val phase: String, val track: Int, val laps: Int, val players: List<String>)
data class EngineStats(val rooms: List<RoomSummary>, val connections: Int, val playersInRooms: Int)

/**
 * Port of server/server.js (the Node reference server). Same message types:
 * hello, create, join, ready, setup, start, load, loaded, begin, s, end, leave, room, left, err.
 * Google login (auth/authed/badauth) is intentionally not implemented: this is a private
 * friends-only server and the game works without it when the server's hello says login=false.
 *
 * All entry points are synchronized on one lock. Conn.send must never block.
 */
class RoomEngine(
    private val maxPlayers: Int = 4,
    private val clock: () -> Long = { System.currentTimeMillis() },
    private val log: (String) -> Unit = {},
) {
    companion object {
        const val LOAD_TIMEOUT_MS = 45_000L
        const val DEAD_AFTER_MS = 45_000L
        const val RACE_SILENCE_MS = 90_000L
        const val MAX_MESSAGE_CHARS = 2048
        const val MAX_MSGS_PER_SECOND = 200
        private const val LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        private val NAME_BAD = Regex("[^\\w \\-.]")
        private val CTRL = Regex("[\\u0000-\\u001F\\u007F]")
    }

    private val lock = Any()
    private val rooms = HashMap<String, Room>()
    private val players = HashMap<Int, Player>()
    private var nextId = 1
    private val rnd = Random()

    /** Called (outside nothing special; keep it cheap) whenever rooms/players change. */
    @Volatile var onChange: (() -> Unit)? = null

    // ------------------------------------------------------------------ entry points

    fun onConnect(conn: Conn): Player = synchronized(lock) {
        val p = Player(nextId++, conn)
        p.lastSeen = clock()
        players[p.id] = p
        conn.send(JSONObject().put("t", "hello").put("id", p.id).put("login", false).toString())
        notifyChange()
        p
    }

    fun onDisconnect(p: Player) = synchronized(lock) {
        leaveRoom(p)
        players.remove(p.id)
        notifyChange()
    }

    /** Any pong or traffic counts as life. */
    fun touch(p: Player) { p.lastSeen = clock() }

    fun onMessage(p: Player, text: String) = synchronized(lock) {
        val now = clock()
        p.lastSeen = now
        if (now - p.windowStart >= 1000) { p.windowStart = now; p.windowCount = 0 }
        if (++p.windowCount > MAX_MSGS_PER_SECOND) {
            log("player ${p.id} flooding, closing")
            p.conn.close()
            return@synchronized
        }
        if (text.length > MAX_MESSAGE_CHARS) return@synchronized
        val m = try { JSONObject(text) } catch (e: Exception) { return@synchronized }
        val t = m.optString("t", "")
        val room = p.room
        when (t) {
            "create" -> {
                leaveRoom(p)
                setProfile(p, m)
                val r = Room(newCode(), p.id)
                rooms[r.code] = r
                p.room = r; p.ready = false
                r.players[p.id] = p
                send(p, roomMsg(r))
                log("room ${r.code} created by ${p.name}")
            }
            "join" -> {
                val code = (if (m.isNull("code")) "" else m.optString("code", "")).uppercase().trim()
                val r = rooms[code]
                if (r == null) { sendErr(p, "ROOM NOT FOUND"); return@synchronized }
                if (r === p.room) return@synchronized
                if (r.phase != "lobby") { sendErr(p, "RACE ALREADY STARTED"); return@synchronized }
                if (r.players.size >= maxPlayers) { sendErr(p, "ROOM IS FULL"); return@synchronized }
                leaveRoom(p)
                setProfile(p, m)
                p.room = r; p.ready = false
                r.players[p.id] = p
                broadcast(r, roomMsg(r))
                log("${p.name} joined ${r.code} (${r.players.size}/$maxPlayers)")
            }
            "ready" -> if (room != null && room.phase == "lobby") {
                p.ready = m.optBoolean("v", false)
                broadcast(room, roomMsg(room))
            }
            "setup" -> if (room != null && room.hostId == p.id && room.phase == "lobby") {
                room.track = m.optInt("track", 0).coerceIn(0, 20)
                room.laps = m.optInt("laps", 3).coerceIn(1, 30)
                broadcast(room, roomMsg(room))
            }
            "start" -> if (room != null && room.hostId == p.id && room.phase == "lobby") {
                for (q in room.players.values) {
                    if (q.id != p.id && !q.ready) { sendErr(p, "WAIT: ${q.name} IS NOT READY"); return@synchronized }
                }
                room.phase = "loading"
                room.loaded.clear()
                room.loadDeadline = now + LOAD_TIMEOUT_MS
                val order = JSONArray(); room.players.keys.forEach { order.put(it) }
                broadcast(room, JSONObject().put("t", "load").put("track", room.track).put("laps", room.laps).put("order", order))
                log("room ${room.code} loading")
            }
            "loaded" -> if (room != null && room.phase == "loading") {
                room.loaded.add(p.id); maybeBegin(room)
            }
            "s" -> { if (room != null && room.phase == "racing") relayState(p, room, m, now); return@synchronized }   // hot path: no UI notification
            "end" -> if (room != null && room.phase == "racing") {
                room.returned.add(p.id); maybeBackToLobby(room)
            }
            "leave" -> leaveRoom(p)
            else -> { /* unknown types are ignored */ }
        }
        notifyChange()
    }

    /** Call every few seconds: load timeouts, silent races, dead connections. */
    fun tick() = synchronized(lock) {
        val now = clock()
        for (r in rooms.values.toList()) {
            if (r.phase == "loading" && now > r.loadDeadline) beginRace(r)
            if (r.phase == "racing" && now - r.lastStateAt > RACE_SILENCE_MS) {
                log("room ${r.code} silent, back to lobby")
                backToLobby(r)
            }
        }
        for (p in players.values.toList()) {
            if (now - p.lastSeen > DEAD_AFTER_MS) {
                log("player ${p.id} timed out")
                leaveRoom(p)
                players.remove(p.id)
                p.conn.close()
            }
        }
        notifyChange()
    }

    /** Close everybody (server stopping). */
    fun closeAll() = synchronized(lock) {
        for (p in players.values.toList()) { leaveRoom(p); p.conn.close() }
        players.clear(); rooms.clear()
        notifyChange()
    }

    fun stats(): EngineStats = synchronized(lock) {
        EngineStats(
            rooms.values.map { r ->
                RoomSummary(r.code, r.phase, r.track, r.laps, r.players.values.map { it.name })
            },
            players.size,
            rooms.values.sumOf { it.players.size },
        )
    }

    fun connectionCount(): Int = synchronized(lock) { players.size }

    // ------------------------------------------------------------------ internals

    private fun notifyChange() { onChange?.invoke() }

    private fun newCode(): String {
        while (true) {
            val sb = StringBuilder()
            repeat(4) { sb.append(LETTERS[rnd.nextInt(LETTERS.length)]) }
            val s = sb.toString()
            if (!rooms.containsKey(s)) return s
        }
    }

    private fun send(p: Player, o: JSONObject) { p.conn.send(o.toString()) }
    private fun sendErr(p: Player, msg: String) = send(p, JSONObject().put("t", "err").put("msg", msg))

    private fun broadcast(room: Room, o: JSONObject, exceptId: Int = -1) {
        val text = o.toString()
        for (q in room.players.values) if (q.id != exceptId) q.conn.send(text)
    }

    private fun roomMsg(room: Room): JSONObject {
        val arr = JSONArray()
        for (p in room.players.values) {
            arr.put(JSONObject().put("id", p.id).put("name", p.name).put("car", p.car)
                .put("col", JSONArray().put(p.col[0]).put(p.col[1]).put(p.col[2])).put("ready", p.ready))
        }
        return JSONObject().put("t", "room").put("code", room.code).put("host", room.hostId)
            .put("track", room.track).put("laps", room.laps).put("phase", room.phase).put("players", arr)
    }

    private fun setProfile(p: Player, m: JSONObject) {
        val raw = if (m.isNull("name")) "PLAYER" else m.optString("name", "PLAYER")
        p.name = NAME_BAD.replace(raw, "").trim().take(12).ifEmpty { "PLAYER" }
        val car = if (m.isNull("car")) "" else m.optString("car", "")
        p.car = CTRL.replace(car, "").take(40)
        val col = m.optJSONArray("col")
        p.col = if (col != null && col.length() == 3) {
            DoubleArray(3) { i ->
                val v = col.optDouble(i, 0.0)
                (if (v.isNaN()) 0.0 else v).coerceIn(0.0, 1.0)
            }
        } else doubleArrayOf(0.8, 0.1, 0.1)
    }

    private fun numArray(src: JSONObject, key: String, n: Int): JSONArray? {
        val a = src.optJSONArray(key) ?: return null
        if (a.length() != n) return null
        val out = JSONArray()
        for (i in 0 until n) {
            val v = a.optDouble(i, Double.NaN)
            if (v.isNaN() || v.isInfinite() || Math.abs(v) > 1.0e6) return null
            out.put(v)
        }
        return out
    }

    private fun relayState(p: Player, room: Room, m: JSONObject, now: Long) {
        val pos = numArray(m, "p", 3) ?: return
        val rot = numArray(m, "q", 4) ?: return
        val vel = numArray(m, "v", 3) ?: return
        val st = m.optDouble("st", 0.0).let { if (it.isNaN() || it.isInfinite()) 0.0 else it.coerceIn(-10.0, 10.0) }
        room.lastStateAt = now
        broadcast(room, JSONObject().put("t", "s").put("id", p.id).put("p", pos).put("q", rot).put("v", vel).put("st", st), p.id)
    }

    private fun leaveRoom(p: Player) {
        val room = p.room ?: return
        p.room = null
        p.ready = false
        room.players.remove(p.id)
        room.loaded.remove(p.id)
        room.returned.remove(p.id)
        if (room.players.isEmpty()) {
            rooms.remove(room.code)
            log("room ${room.code} closed")
            return
        }
        if (room.hostId == p.id) room.hostId = room.players.keys.first()
        broadcast(room, JSONObject().put("t", "left").put("id", p.id))
        broadcast(room, roomMsg(room))
        if (room.phase == "loading") maybeBegin(room)
        if (room.phase == "racing") maybeBackToLobby(room)
    }

    private fun maybeBegin(room: Room) {
        if (room.phase != "loading") return
        for (id in room.players.keys) if (!room.loaded.contains(id)) return
        beginRace(room)
    }

    private fun beginRace(room: Room) {
        room.phase = "racing"
        room.returned.clear()
        room.lastStateAt = clock()
        broadcast(room, JSONObject().put("t", "begin"))
        log("room ${room.code} racing")
    }

    private fun maybeBackToLobby(room: Room) {
        for (id in room.players.keys) if (!room.returned.contains(id)) return
        backToLobby(room)
    }

    private fun backToLobby(room: Room) {
        room.phase = "lobby"
        for (q in room.players.values) q.ready = false
        broadcast(room, roomMsg(room))
    }
}
