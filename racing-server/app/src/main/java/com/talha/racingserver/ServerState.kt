package com.talha.racingserver

import com.talha.racingserver.engine.RoomSummary
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

enum class ServerStatus { OFFLINE, STARTING, ONLINE, ERROR }

data class UiState(
    val status: ServerStatus = ServerStatus.OFFLINE,
    val error: String = "",
    val port: Int = 0,
    val startedAt: Long = 0L,
    val localAddress: String = "",
    val lanAddress: String = "",
    val connections: Int = 0,
    val rooms: List<RoomSummary> = emptyList(),
    val internetOk: Boolean = false,
    val logs: List<String> = emptyList(),
)

/** Process-wide state shared by the service (writer) and the dashboard (reader). */
object ServerState {
    val state = MutableStateFlow(UiState())
    private val fmt = SimpleDateFormat("HH:mm:ss", Locale.US)

    fun update(f: (UiState) -> UiState) = state.update(f)

    fun log(msg: String) {
        val line = fmt.format(Date()) + "  " + msg
        state.update { it.copy(logs = (it.logs + line).takeLast(150)) }
    }
}
