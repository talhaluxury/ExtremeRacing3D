package com.talha.racingserver.engine

import fi.iki.elonen.NanoHTTPD
import fi.iki.elonen.NanoWSD
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

/**
 * HTTP + WebSocket front end for [RoomEngine], built on NanoHTTPD/NanoWSD (pure Java, no native code).
 * Exposed HTTP surface: GET /health only. Everything else is 404.
 * WebSocket upgrades are accepted on any path (the game connects to "/").
 */
class RacingServer(
    port: Int,
    val engine: RoomEngine,
    private val maxConnections: Int = 24,
    private val log: (String) -> Unit = {},
) : NanoWSD(port) {

    companion object {
        const val MAX_PER_IP = 8
        const val NEW_CONN_WINDOW_MS = 10_000L
        const val NEW_CONN_PER_WINDOW = 20
        private const val TICK_SECONDS = 5L
        private const val PING_EVERY_TICKS = 3
    }

    private val sockets = ConcurrentHashMap<Ws, Boolean>()
    private val perIp = ConcurrentHashMap<String, Int>()
    private val recent = ConcurrentHashMap<String, ArrayDeque<Long>>()
    private var scheduler: ScheduledExecutorService? = null
    private var tickCount = 0

    // ------------------------------------------------------------------ lifecycle

    /** Starts listening. Throws IOException if the port is taken. */
    fun begin() {
        start(0, true)   // 0 = no socket read timeout; dead peers are removed by our ping/pong heartbeat
        val s = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "racing-heartbeat").apply { isDaemon = true } }
        scheduler = s
        s.scheduleWithFixedDelay({
            try {
                engine.tick()
                tickCount++
                if (tickCount % PING_EVERY_TICKS == 0) {
                    for (ws in sockets.keys) try { ws.ping(ByteArray(0)) } catch (e: IOException) { /* writer will notice */ }
                }
            } catch (e: Exception) { log("heartbeat error: ${e.message}") }
        }, TICK_SECONDS, TICK_SECONDS, TimeUnit.SECONDS)
    }

    /** Stop accepting, close every game connection, release threads. */
    fun shutdown() {
        scheduler?.shutdownNow(); scheduler = null
        try { stop() } catch (e: Exception) { /* already stopped */ }   // refuses new connections first
        engine.closeAll()
        for (ws in sockets.keys) ws.conn.close()
        sockets.clear(); perIp.clear(); recent.clear()
    }

    // ------------------------------------------------------------------ HTTP

    override fun serve(session: NanoHTTPD.IHTTPSession): NanoHTTPD.Response {
        val upgrade = session.headers["upgrade"]
        if (upgrade != null && upgrade.equals("websocket", ignoreCase = true)) {
            val ip = clientIp(session)
            if (!admit(ip)) return tooMany()
            return super.serve(session)   // NanoWSD does the handshake and calls openWebSocket
        }
        if (session.method == NanoHTTPD.Method.GET && session.uri == "/health") {
            val st = engine.stats()
            val body = JSONObject().put("ok", true).put("server", "talha-racing-server")
                .put("connections", st.connections).put("rooms", st.rooms.size).toString()
            return NanoHTTPD.newFixedLengthResponse(NanoHTTPD.Response.Status.OK, "application/json", body)
        }
        return NanoHTTPD.newFixedLengthResponse(NanoHTTPD.Response.Status.NOT_FOUND, "text/plain", "Not found")
    }

    private fun tooMany(): NanoHTTPD.Response {
        val status = object : NanoHTTPD.Response.IStatus {
            override fun getDescription() = "429 Too Many Requests"
            override fun getRequestStatus() = 429
        }
        return NanoHTTPD.newFixedLengthResponse(status, "text/plain", "Too many connections")
    }

    /** Behind the tunnel every socket is 127.0.0.1, so prefer the forwarded address. Used only for rate limiting. */
    private fun clientIp(session: NanoHTTPD.IHTTPSession): String {
        val h = session.headers
        val f = h["cf-connecting-ip"] ?: h["x-forwarded-for"]?.substringBefore(',')?.trim()
        return (f ?: session.remoteIpAddress ?: "?").take(64)
    }

    private fun admit(ip: String): Boolean {
        if (sockets.size >= maxConnections) return false
        if ((perIp[ip] ?: 0) >= MAX_PER_IP) return false
        val now = System.currentTimeMillis()
        val dq = recent.getOrPut(ip) { ArrayDeque() }
        synchronized(dq) {
            while (dq.isNotEmpty() && now - dq.first() > NEW_CONN_WINDOW_MS) dq.removeFirst()
            if (dq.size >= NEW_CONN_PER_WINDOW) return false
            dq.addLast(now)
        }
        if (recent.size > 256) recent.entries.removeIf { e -> synchronized(e.value) { e.value.isEmpty() || now - e.value.last() > NEW_CONN_WINDOW_MS } }
        return true
    }

    // ------------------------------------------------------------------ WebSocket

    override fun openWebSocket(handshake: NanoHTTPD.IHTTPSession): NanoWSD.WebSocket =
        Ws(handshake, clientIp(handshake))

    private inner class Ws(handshake: NanoHTTPD.IHTTPSession, val ip: String) : NanoWSD.WebSocket(handshake) {
        private val queue = LinkedBlockingQueue<String>(256)
        @Volatile private var closed = false
        private var writer: Thread? = null
        private var player: Player? = null
        /** What the engine talks to. Never blocks: frames go through a bounded queue and a writer thread. */
        val conn: Conn = object : Conn {
            override fun send(text: String): Boolean = !closed && queue.offer(text)
            override fun close() { closeConn() }
        }

        override fun onOpen() {
            sockets[this] = true
            perIp.merge(ip, 1) { a, b -> a + b }
            writer = Thread({
                try {
                    while (!closed) send(queue.take())
                } catch (e: InterruptedException) {
                    // closing
                } catch (e: Exception) {
                    shutdownQuietly()
                }
            }, "ws-writer").apply { isDaemon = true; start() }
            player = engine.onConnect(conn)
        }

        override fun onClose(code: NanoWSD.WebSocketFrame.CloseCode?, reason: String?, initiatedByRemote: Boolean) {
            cleanup()
        }

        override fun onMessage(message: NanoWSD.WebSocketFrame) {
            val p = player ?: return
            if (message.opCode != NanoWSD.WebSocketFrame.OpCode.Text) return
            val text = message.textPayload ?: return
            if (text.length > RoomEngine.MAX_MESSAGE_CHARS) return
            engine.onMessage(p, text)
        }

        override fun onPong(pong: NanoWSD.WebSocketFrame?) { player?.let { engine.touch(it) } }

        override fun onException(exception: IOException?) { cleanup() }

        fun closeConn() {
            if (closed) return
            closed = true
            writer?.interrupt()
            try { close(NanoWSD.WebSocketFrame.CloseCode.NormalClosure, "bye", false) } catch (e: IOException) { /* gone */ }
            cleanup()
        }

        private fun shutdownQuietly() { closed = true; try { close(NanoWSD.WebSocketFrame.CloseCode.InternalServerError, "io", false) } catch (e: IOException) { } ; cleanup() }

        private var cleaned = false
        private fun cleanup() {
            synchronized(this) { if (cleaned) return; cleaned = true }
            closed = true
            writer?.interrupt()
            if (sockets.remove(this) != null) perIp.computeIfPresent(ip) { _, n -> if (n <= 1) null else n - 1 }
            player?.let { engine.onDisconnect(it) }
        }
    }
}
