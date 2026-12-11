package ru.coffeetodesk.demo

import android.content.Context
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/** Local demo only. Never store OAuth credentials or production PII here. */
class DemoStore(context: Context) {
    private val preferences = context.getSharedPreferences("coffee_native_demo_v1", Context.MODE_PRIVATE)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    fun load(): DemoState {
        val raw = preferences.getString("state", null) ?: return DemoState()
        val state = json.decodeFromString<DemoState>(raw)
        require(state.version == 1) { "Неизвестная версия демо-данных" }
        return state
    }
    // Commit before showing success: a storage error must not create an apparently paid order.
    fun save(state: DemoState) {
        check(preferences.edit().putString("state", json.encodeToString(state)).commit()) { "Не удалось сохранить демо-данные" }
    }
}
