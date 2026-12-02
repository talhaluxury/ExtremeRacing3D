package com.talha.racingserver

import com.talha.racingserver.engine.Conn
import com.talha.racingserver.engine.Player
import com.talha.racingserver.engine.RoomEngine
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private class FakeConn : Conn {
    val got = ArrayList<JSONObject>()
    var closed = false
    override fun send(text: String): Boolean { got.add(JSONObject(text)); return true }
    override fun close() { closed = true }
    fun last(t: String): JSONObject? = got.lastOrNull { it.getString("t") == t }
    fun count(t: String) = got.count { it.getString("t") == t }
}

class RoomEngineTest {
    private var now = 1_000_000L
    private val engine = RoomEngine(maxPlayers = 4, clock = { now })

    private fun join(): Pair<Player, FakeConn> { val c = FakeConn(); return engine.onConnect(c) to c }
    private fun msg(p: Player, json: String) = engine.onMessage(p, json)

    private fun lobby(n: Int): Triple<List<Player>, List<FakeConn>, String> {
        val ps = ArrayList<Player>(); val cs = ArrayList<FakeConn>()
        repeat(n) { val (p, c) = join(); ps.add(p); cs.add(c) }
        msg(ps[0], """{"t":"create","name":"A","car":"gt","col":[0.1,0.2,0.3]}""")
        val code = cs[0].last("room")!!.getString("code")
        for (i in 1 until n) msg(ps[i], """{"t":"join","code":"${code.lowercase()}","name":"P$i"}""")
        return Triple(ps, cs, code)
    }

    @Test fun helloCarriesIdAndNoLogin() {
        val (p, c) = join()
        val h = c.last("hello")!!
        assertEquals(p.id, h.getInt("id")); assertFalse(h.getBoolean("login"))
    }

    @Test fun createGivesFourCharCode() {
        val (p, c) = join()
        msg(p, """{"t":"create","name":"ALICE"}""")
        val r = c.last("room")!!
        assertTrue(Regex("^[A-HJ-NP-Z2-9]{4}$").matches(r.getString("code")))
        assertEquals(3, r.getInt("laps")); assertEquals("lobby", r.getString("phase"))
    }

    @Test fun fifthPlayerIsRejected() {
        val (_, cs, code) = lobby(4)
        val (p5, c5) = join()
        msg(p5, """{"t":"join","code":"$code"}""")
        assertTrue(c5.last("err")!!.getString("msg").contains("FULL"))
        assertNull(c5.last("room"))
        assertEquals(4, cs[0].last("room")!!.getJSONArray("players").length())
    }

    @Test fun unknownRoomErrors() {
        val (p, c) = join()
        msg(p, """{"t":"join","code":"ZZZZ"}""")
        assertNotNull(c.last("err"))
    }

    @Test fun startNeedsReadyThenLoadedThenBegin() {
        val (ps, cs, _) = lobby(3)
        msg(ps[0], """{"t":"start"}""")
        assertTrue(cs[0].last("err")!!.getString("msg").startsWith("WAIT"))
        msg(ps[1], """{"t":"ready","v":true}"""); msg(ps[2], """{"t":"ready","v":true}""")
        msg(ps[1], """{"t":"start"}""")
        assertEquals(0, cs[0].count("load"))
        msg(ps[0], """{"t":"start"}""")
        assertEquals(3, cs[0].last("load")!!.getJSONArray("order").length())
        msg(ps[0], """{"t":"loaded"}"""); msg(ps[1], """{"t":"loaded"}""")
        assertEquals(0, cs[0].count("begin"))
        msg(ps[2], """{"t":"loaded"}""")
        assertEquals(1, cs[0].count("begin"))
    }

    @Test fun loadTimeoutBeginsAnyway() {
        val (ps, cs, _) = lobby(2)
        msg(ps[1], """{"t":"ready","v":true}"""); msg(ps[0], """{"t":"start"}""")
        now += RoomEngine.LOAD_TIMEOUT_MS + 1
        engine.tick()
        assertEquals(1, cs[0].count("begin"))
    }

    private fun raceOf(n: Int): Pair<List<Player>, List<FakeConn>> {
        val (ps, cs, _) = lobby(n)
        for (i in 1 until n) msg(ps[i], """{"t":"ready","v":true}""")
        msg(ps[0], """{"t":"start"}""")
        for (p in ps) msg(p, """{"t":"loaded"}""")
        return ps to cs
    }

    @Test fun stateRelayedToOthersNotSender() {
        val (ps, cs) = raceOf(3)
        msg(ps[0], """{"t":"s","p":[1,2,3],"q":[0,0,0,1],"v":[1.5,0,12.5],"st":0.3}""")
        val s = cs[1].last("s")!!
        assertEquals(ps[0].id, s.getInt("id")); assertEquals(12.5, s.getJSONArray("v").getDouble(2), 0.0001)
        assertEquals(0, cs[0].count("s"))
    }

    @Test fun badStatePacketsDropped() {
        val (ps, cs) = raceOf(2)
        msg(ps[0], """{"t":"s","p":[1,2],"q":[0,0,0,1],"v":[0,0,0]}""")
        msg(ps[0], """{"t":"s","p":[1,2,3],"q":[0,0,0,1],"v":"fast"}""")
        msg(ps[0], """{"t":"s","p":[1e99,2,3],"q":[0,0,0,1],"v":[0,0,0]}""")
        assertEquals(0, cs[1].count("s"))
    }

    @Test fun disconnectMidRaceOthersContinueAndEndReturnsToLobby() {
        val (ps, cs) = raceOf(3)
        engine.onDisconnect(ps[2])
        assertEquals(ps[2].id, cs[0].last("left")!!.getInt("id"))
        msg(ps[0], """{"t":"s","p":[9,9,9],"q":[0,0,0,1],"v":[0,0,1]}""")
        assertNotNull(cs[1].last("s"))
        msg(ps[0], """{"t":"end"}"""); msg(ps[1], """{"t":"end"}""")
        val r = cs[0].last("room")!!
        assertEquals("lobby", r.getString("phase"))
    }

    @Test fun hostMigratesWhenHostLeaves() {
        val (ps, cs, _) = lobby(3)
        msg(ps[0], """{"t":"leave"}""")
        assertEquals(ps[1].id, cs[1].last("room")!!.getInt("host"))
    }

    @Test fun lastPlayerLeavingClosesRoom() {
        val (ps, _, _) = lobby(2)
        engine.onDisconnect(ps[0]); engine.onDisconnect(ps[1])
        assertEquals(0, engine.stats().rooms.size)
    }

    @Test fun garbageDoesNotCrash() {
        val (p, c) = join()
        for (s in listOf("not json", "null", "[]", "42", "{}", """{"t":5}""", """{"t":"nope"}""", "\"x\"")) msg(p, s)
        msg(p, "x".repeat(RoomEngine.MAX_MESSAGE_CHARS + 1))
        assertFalse(c.closed)
    }

    @Test fun setupIsHostOnlyAndClamped() {
        val (ps, cs, _) = lobby(2)
        msg(ps[1], """{"t":"setup","track":5,"laps":9}""")
        assertEquals(0, cs[0].last("room")!!.getInt("track"))
        msg(ps[0], """{"t":"setup","track":999,"laps":999}""")
        assertEquals(20, cs[0].last("room")!!.getInt("track")); assertEquals(30, cs[0].last("room")!!.getInt("laps"))
    }

    @Test fun floodingClosesConnection() {
        val (p, c) = join()
        repeat(RoomEngine.MAX_MSGS_PER_SECOND + 5) { msg(p, """{"t":"ready","v":true}""") }
        assertTrue(c.closed)
    }

    @Test fun silentConnectionTimesOut() {
        val (_, c) = join()
        now += RoomEngine.DEAD_AFTER_MS + 1
        engine.tick()
        assertTrue(c.closed); assertEquals(0, engine.connectionCount())
    }
}
