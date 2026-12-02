package com.talha.racingserver.ui

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Debug
import android.os.PowerManager
import android.provider.Settings
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.talha.racingserver.ServerState
import com.talha.racingserver.ServerStatus
import com.talha.racingserver.service.ServerService
import kotlinx.coroutines.delay
import java.io.File

private val Bg = Color(0xFF0B0B0F)
private val CardBg = Color(0xFF16161D)
private val Red = Color(0xFFE5202A)
private val Dim = Color(0xFF9A9AA5)
private val Green = Color(0xFF2ECC71)
private val Amber = Color(0xFFF5A623)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { Dashboard() }
    }
}

private fun copy(ctx: Context, label: String, text: String) {
    val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    cm.setPrimaryClip(ClipData.newPlainText(label, text))
    Toast.makeText(ctx, "Copied", Toast.LENGTH_SHORT).show()
}

/** CPU of this process as % of one core, from /proc/self/stat (utime+stime). */
private class CpuMeter {
    private var lastTicks = -1L
    private var lastAt = 0L
    fun sample(): Float {
        val now = System.nanoTime()
        val ticks = try {
            val s = File("/proc/self/stat").readText()
            val f = s.substring(s.lastIndexOf(')') + 2).split(' ')
            f[11].toLong() + f[12].toLong()          // utime, stime (fields 14 and 15 overall)
        } catch (e: Exception) { return 0f }
        val out = if (lastTicks < 0) 0f else {
            val dt = (now - lastAt) / 1e9f
            ((ticks - lastTicks) / 100f) / dt * 100f  // CLK_TCK is 100 on Android
        }
        lastTicks = ticks; lastAt = now
        return out.coerceAtLeast(0f)
    }
}

@Composable
private fun Dashboard() {
    val ctx = LocalContext.current
    val ui by ServerState.state.collectAsState()
    val prefs = remember { ctx.getSharedPreferences("ui", Context.MODE_PRIVATE) }
    var light by remember { mutableStateOf(prefs.getBoolean("light", false)) }
    var manualUrl by remember { mutableStateOf(prefs.getString("manual_url", "") ?: "") }
    var uptime by remember { mutableStateOf("00:00:00") }
    var cpu by remember { mutableStateOf(0f) }
    var memMb by remember { mutableStateOf(0) }

    val askNotif = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33) askNotif.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    // Uptime + CPU/memory: only while the dashboard is visible, slower in lightweight mode.
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(light, ui.startedAt) {
        val meter = CpuMeter()
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                val secs = if (ui.startedAt > 0) (System.currentTimeMillis() - ui.startedAt) / 1000 else 0
                uptime = "%02d:%02d:%02d".format(secs / 3600, secs % 3600 / 60, secs % 60)
                cpu = meter.sample()
                val mi = Debug.MemoryInfo(); Debug.getMemoryInfo(mi)
                memMb = mi.totalPss / 1024
                delay(if (light) 5000 else 1000)
            }
        }
    }

    val online = ui.status == ServerStatus.ONLINE
    val busy = ui.status == ServerStatus.STARTING
    val statusColor = when (ui.status) {
        ServerStatus.ONLINE -> Green; ServerStatus.STARTING -> Amber
        ServerStatus.ERROR -> Red; ServerStatus.OFFLINE -> Dim
    }

    Column(
        Modifier.fillMaxSize().background(Bg).statusBarsPadding()
            .verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text("TALHA RACING SERVER", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Black, letterSpacing = 2.sp)
        Box(Modifier.fillMaxWidth().height(3.dp).background(Red))

        // Status
        Card {
            Row(verticalAlignment = Alignment.CenterVertically) {
                StatusDot(statusColor, animate = (online || busy) && !light)
                Spacer(Modifier.size(14.dp))
                Column {
                    Text(ui.status.name, color = statusColor, fontSize = 34.sp, fontWeight = FontWeight.Black)
                    if (ui.error.isNotEmpty()) Text(ui.error, color = Red, fontSize = 13.sp)
                }
            }
            Spacer(Modifier.height(12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Button(
                    onClick = { ServerService.start(ctx) },
                    enabled = ui.status == ServerStatus.OFFLINE || ui.status == ServerStatus.ERROR,
                    modifier = Modifier.weight(1f).height(64.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Red, disabledContainerColor = Color(0xFF3A1A1D)),
                    shape = RoundedCornerShape(14.dp),
                ) { Text("START SERVER", fontSize = 16.sp, fontWeight = FontWeight.Black) }
                OutlinedButton(
                    onClick = { ServerService.stop(ctx) },
                    enabled = ui.status != ServerStatus.OFFLINE,
                    modifier = Modifier.weight(1f).height(64.dp),
                    shape = RoundedCornerShape(14.dp),
                ) { Text("STOP SERVER", fontSize = 16.sp, fontWeight = FontWeight.Black, color = Color.White) }
            }
        }

        // Numbers
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat("UPTIME", if (online) uptime else "--:--:--", Modifier.weight(1f))
            Stat("CONNECTED", ui.connections.toString(), Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat("CPU (this app)", if (online) "%.1f%%".format(cpu) else "--", Modifier.weight(1f))
            Stat("MEMORY", "$memMb MB", Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat("INTERNET", if (ui.internetOk) "OK" else "NO / UNKNOWN", Modifier.weight(1f), if (ui.internetOk) Green else Amber)
            Stat("ROOMS", ui.rooms.size.toString(), Modifier.weight(1f))
        }

        // Addresses
        Card {
            Label("LOCAL ADDRESS  (use this in the game on THIS phone)")
            AddressRow(ui.localAddress.ifEmpty { "start the server first" }, ui.localAddress.isNotEmpty()) { copy(ctx, "local", ui.localAddress) }
            if (ui.lanAddress.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                Label("SAME Wi-Fi ADDRESS  (friends on your Wi-Fi only)")
                AddressRow(ui.lanAddress, true) { copy(ctx, "lan", ui.lanAddress) }
            }
        }
        Card {
            Label("PUBLIC ADDRESS  (for friends on the internet)")
            Text(
                "NOT CONNECTED. The automatic internet tunnel is not built yet, so friends cannot join from outside your Wi-Fi.",
                color = Amber, fontSize = 13.sp,
            )
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(
                value = manualUrl,
                onValueChange = { manualUrl = it.trim(); prefs.edit().putString("manual_url", manualUrl).apply() },
                label = { Text("Paste a wss:// address you made yourself (not verified)") },
                singleLine = true, modifier = Modifier.fillMaxWidth(),
            )
            if (manualUrl.isNotEmpty()) {
                Spacer(Modifier.height(8.dp))
                val code = ui.rooms.firstOrNull()?.code
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(onClick = { copy(ctx, "public", manualUrl) }, modifier = Modifier.weight(1f)) { Text("COPY", color = Color.White) }
                    OutlinedButton(
                        onClick = {
                            val msg = "Race me in Extreme Racing 3D!\nServer: $manualUrl" + (if (code != null) "\nRoom code: $code" else "")
                            ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, msg), "Share"))
                        },
                        modifier = Modifier.weight(1f),
                    ) { Text("SHARE", color = Color.White) }
                }
            }
        }

        // Rooms
        Card {
            Label("ROOMS")
            if (ui.rooms.isEmpty()) Text("No rooms yet.", color = Dim, fontSize = 14.sp)
            for (r in ui.rooms) {
                Text("${r.code}  -  ${r.phase.uppercase()}  -  track ${r.track + 1}, ${r.laps} laps", color = Color.White, fontWeight = FontWeight.Bold)
                Text(r.players.joinToString(", "), color = Dim, fontSize = 13.sp)
                Spacer(Modifier.height(6.dp))
            }
        }

        // Settings / battery
        Card {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Lightweight mode", color = Color.White, fontWeight = FontWeight.Bold)
                    Text("Slower dashboard refresh, no animation.", color = Dim, fontSize = 12.sp)
                }
                Switch(
                    checked = light,
                    onCheckedChange = { light = it; prefs.edit().putBoolean("light", it).apply() },
                    colors = SwitchDefaults.colors(checkedTrackColor = Red),
                )
            }
            Spacer(Modifier.height(10.dp))
            OutlinedButton(onClick = {
                val pm = ctx.getSystemService(PowerManager::class.java)
                val i = if (pm.isIgnoringBatteryOptimizations(ctx.packageName)) Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + ctx.packageName))
                ctx.startActivity(i)
            }, modifier = Modifier.fillMaxWidth()) { Text("BATTERY SETTINGS  (set to Unrestricted)", color = Color.White) }
        }

        // Logs
        Card {
            Label("SERVER LOG")
            val shown = ui.logs.takeLast(if (light) 20 else 50).reversed()
            if (shown.isEmpty()) Text("Nothing yet.", color = Dim, fontSize = 13.sp)
            for (l in shown) Text(l, color = Dim, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun StatusDot(color: Color, animate: Boolean) {
    val a = if (animate) {
        val t = rememberInfiniteTransition(label = "pulse")
        t.animateFloat(0.35f, 1f, infiniteRepeatable(tween(900), RepeatMode.Reverse), label = "a").value
    } else 1f
    Box(Modifier.size(26.dp).clip(CircleShape).background(color).alpha(a))
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(CardBg).padding(14.dp)) { content() }
}

@Composable
private fun Label(t: String) { Text(t, color = Dim, fontSize = 11.sp, letterSpacing = 1.sp, fontWeight = FontWeight.Bold); Spacer(Modifier.height(4.dp)) }

@Composable
private fun Stat(label: String, value: String, modifier: Modifier, color: Color = Color.White) {
    Column(modifier.clip(RoundedCornerShape(16.dp)).background(CardBg).padding(14.dp)) {
        Text(label, color = Dim, fontSize = 11.sp, letterSpacing = 1.sp, fontWeight = FontWeight.Bold)
        Text(value, color = color, fontSize = 22.sp, fontWeight = FontWeight.Black)
    }
}

@Composable
private fun AddressRow(text: String, canCopy: Boolean, onCopy: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(text, color = Color.White, fontSize = 16.sp, fontFamily = FontFamily.Monospace, modifier = Modifier.weight(1f))
        if (canCopy) OutlinedButton(onClick = onCopy) { Text("COPY", color = Color.White) }
    }
}
