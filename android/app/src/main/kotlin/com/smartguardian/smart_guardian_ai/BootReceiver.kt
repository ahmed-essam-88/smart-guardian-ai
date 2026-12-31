package com.smartguardian.smart_guardian_ai

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val topic = context.getSharedPreferences("smart_guardian", Context.MODE_PRIVATE)
            .getString(AlertService.KEY_TOPIC, null)
        if (topic.isNullOrBlank()) return
        try {
            AlertService.start(context, topic)
        } catch (error: Exception) {
        }
    }
}
