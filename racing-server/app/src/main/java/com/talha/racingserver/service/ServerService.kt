package com.talha.racingserver.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.talha.racingserver.R
import com.talha.racingserver.ServerState
import com.talha.racingserver.ServerStatus
import com.talha.racingserver.engine.RacingServer
import com.talha.racingserver.engine.RoomEngine
import com.talha.racingserver.ui.MainActivity
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * Foreground service that owns the game server. The server lives and dies with this service,
 * so it keeps running while the player is inside Extreme Racing 3D.
 */
class ServerService : Service() {

    companion object {
        const val ACTION_START = "com.talha.racingserver.START"
        const val ACTION_STOP = "com.talha.racingserver.STOP"
        const val PORT_DEFAULT = 8080
        private const val CHANNEL = "server"
        private const val NOTIF_ID = 1
        private const val PREFS = "server"
        private const val KEY_WANTED = "wanted_running"
        private const val WATCHDOG_MS = 30_000L
        private const val MAX_RESTARTS = 3

        fun start(ctx: Context) {
            val i = Intent(ctx, ServerService::class.java).setAction(ACTION_START)
            ctx.startForegroundService(i)
        }

        fun stop(ctx: Context) {
            // Plain startService is fine: a stop request reaches an already-running foreground service.
            ctx.startService(Intent(ctx, ServerService::class.java).setAction(ACTION_STOP))
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var server: RacingServer? = null
    private var engine: RoomEngine? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var netCallback: ConnectivityManager.NetworkCallback? = null
    private var restarts = 0
    private var uiPending = false
    private var lastNotifText = ""

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopEverything("stopped by user")
                return START_NOT_STICKY
            }
            ACTION_START -> beginServer()
            else -> {
                // Restarted by Android after the process was killed: only come back if the user wanted it running.
                val wanted = getSharedPreferences(PREFS, MODE_PRIVATE).getBoolean(KEY_WANTED, false)
                if (wanted) { ServerState.log("service restarted by Android, recovering"); beginServer() }
                else { stopSelf(); return START_NOT_STICKY }
            }
        }
        return START_STICKY
    }

    private fun beginServer() {
        ensureChannel()
        val n = buildNotification("Starting...")
        ServiceCompat.startForeground(
            this, NOTIF_ID, n,
            if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0,
        )
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putBoolean(KEY_WANTED, true).apply()
        if (server != null) return
        ServerState.update { it.copy(status = ServerStatus.STARTING, error = "") }
        watchNetwork()
        acquireWakeLock()
        if (!launchServer()) return
        main.postDelayed(watchdog, WATCHDOG_MS)
    }

    /** Binds the first free port starting at 8080. */
    private fun launchServer(): Boolean {
        val eng = RoomEngine(maxPlayers = 4, log = { ServerState.log(it) })
        eng.onChange = { scheduleUiUpdate() }
        var lastErr = ""
        for (port in PORT_DEFAULT..PORT_DEFAULT + 9) {
            val s = RacingServer(port, eng, log = { ServerState.log(it) })
            try {
                s.begin()
                server = s; engine = eng
                ServerState.update {
                    it.copy(
                        status = ServerStatus.ONLINE, error = "", port = port, startedAt = System.currentTimeMillis(),
                        localAddress = "ws://127.0.0.1:$port", lanAddress = lanIp()?.let { ip -> "ws://$ip:$port" } ?: "",
                    )
                }
                ServerState.log("server online on port $port")
                scheduleUiUpdate()
                return true
            } catch (e: Exception) {
                lastErr = e.message ?: e.javaClass.simpleName
                try { s.shutdown() } catch (_: Exception) { }
            }
        }
        ServerState.update { it.copy(status = ServerStatus.ERROR, error = "Could not open a port (8080-8089): $lastErr") }
        ServerState.log("ERROR: could not start: $lastErr")
        updateNotification("Error: could not start")
        return false
    }

    private val watchdog = object : Runnable {
        override fun run() {
            val s = server
            if (s != null && !s.isAlive) {
                ServerState.log("server stopped unexpectedly")
                try { s.shutdown() } catch (_: Exception) { }
                server = null
                if (restarts < MAX_RESTARTS) {
                    restarts++
                    ServerState.log("restarting server ($restarts/$MAX_RESTARTS)")
                    if (!launchServer()) return
                } else {
                    ServerState.update { it.copy(status = ServerStatus.ERROR, error = "Server crashed repeatedly. Press START to try again.") }
                    updateNotification("Error: server crashed")
                    return
                }
            }
            main.postDelayed(this, WATCHDOG_MS)
        }
    }

    private fun stopEverything(reason: String) {
        ServerState.log(reason)
        main.removeCallbacks(watchdog)
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putBoolean(KEY_WANTED, false).apply()
        try { server?.shutdown() } catch (_: Exception) { }
        server = null; engine = null
        unwatchNetwork()
        releaseWakeLock()
        restarts = 0
        ServerState.update {
            it.copy(status = ServerStatus.OFFLINE, error = "", port = 0, startedAt = 0L, localAddress = "",
                lanAddress = "", connections = 0, rooms = emptyList())
        }
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        // Safety net if the system destroys us without a STOP request.
        main.removeCallbacks(watchdog)
        try { server?.shutdown() } catch (_: Exception) { }
        server = null
        unwatchNetwork()
        releaseWakeLock()
        if (ServerState.state.value.status != ServerStatus.OFFLINE) {
            ServerState.update { it.copy(status = ServerStatus.OFFLINE, port = 0, startedAt = 0L, connections = 0, rooms = emptyList()) }
        }
        super.onDestroy()
    }

    // ------------------------------------------------------------------ UI / notification

    /** Engine callbacks can be frequent; push to the UI at most twice a second. */
    private fun scheduleUiUpdate() {
        if (uiPending) return
        uiPending = true
        main.postDelayed({
            uiPending = false
            val st = engine?.stats() ?: return@postDelayed
            ServerState.update { it.copy(connections = st.connections, rooms = st.rooms) }
            updateNotification("Online :${ServerState.state.value.port}  |  ${st.playersInRooms} player(s)")
        }, 500)
    }

    private fun ensureChannel() {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Racing server", NotificationManager.IMPORTANCE_LOW))
        }
    }

    private fun buildNotification(text: String): Notification {
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, ServerService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle("TALHA RACING SERVER")
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .addAction(0, "STOP SERVER", stop)
            .build()
    }

    private fun updateNotification(text: String) {
        if (text == lastNotifText) return
        lastNotifText = text
        getSystemService(NotificationManager::class.java).notify(NOTIF_ID, buildNotification(text))
    }

    // ------------------------------------------------------------------ wake lock / network

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(PowerManager::class.java)
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "TalhaRacingServer:server").apply {
            setReferenceCounted(false); acquire()
        }
    }

    private fun releaseWakeLock() {
        try { if (wakeLock?.isHeld == true) wakeLock?.release() } catch (_: Exception) { }
        wakeLock = null
    }

    private fun watchNetwork() {
        if (netCallback != null) return
        val cm = getSystemService(ConnectivityManager::class.java)
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) { setInternet(cm.getNetworkCapabilities(network)) }
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) { setInternet(caps) }
            override fun onLost(network: Network) {
                setInternet(null)
                ServerState.log("internet connection lost")
            }
            private fun setInternet(caps: NetworkCapabilities?) {
                val ok = caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
                if (ok != ServerState.state.value.internetOk) {
                    ServerState.update { it.copy(internetOk = ok, lanAddress = lanIp()?.let { ip -> "ws://$ip:${it.port}" } ?: "") }
                    if (ok) ServerState.log("internet connection OK")
                }
            }
        }
        try { cm.registerDefaultNetworkCallback(cb); netCallback = cb } catch (_: Exception) { }
    }

    private fun unwatchNetwork() {
        val cb = netCallback ?: return
        try { getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(cb) } catch (_: Exception) { }
        netCallback = null
    }

    private fun lanIp(): String? = try {
        NetworkInterface.getNetworkInterfaces().toList()
            .filter { it.isUp && !it.isLoopback }
            .flatMap { it.inetAddresses.toList() }
            .firstOrNull { it is Inet4Address && !it.isLoopbackAddress }?.hostAddress
    } catch (_: Exception) { null }
}
