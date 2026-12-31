package com.smartguardian.smart_guardian_ai

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean

class AlertService : Service() {
    private val running = AtomicBoolean(false)
    private var worker: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val topic = intent?.getStringExtra(EXTRA_TOPIC) ?: preferences().getString(KEY_TOPIC, null)
        if (topic.isNullOrBlank()) {
            stopSelf()
            return START_NOT_STICKY
        }
        preferences().edit().putString(KEY_TOPIC, topic).apply()
        startForeground(FOREGROUND_ID, serviceNotification())
        isRunning = true
        if (running.compareAndSet(false, true)) {
            worker = Thread { listen(topic) }.also {
                it.isDaemon = true
                it.start()
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running.set(false)
        isRunning = false
        worker?.interrupt()
        worker = null
        super.onDestroy()
    }

    private fun preferences() = getSharedPreferences("smart_guardian", Context.MODE_PRIVATE)

    private fun listen(topic: String) {
        while (running.get()) {
            var connection: HttpURLConnection? = null
            try {
                connection = (URL("https://ntfy.sh/$topic/sse").openConnection() as HttpURLConnection).apply {
                    connectTimeout = 15000
                    readTimeout = 120000
                    setRequestProperty("Accept", "text/event-stream")
                }
                val reader = connection.inputStream.bufferedReader()
                val buffer = StringBuilder()
                while (running.get()) {
                    val line = reader.readLine() ?: break
                    when {
                        line.startsWith("data:") -> buffer.append(line.removePrefix("data:").trim())
                        line.isBlank() -> {
                            if (buffer.isNotEmpty()) {
                                handle(buffer.toString())
                                buffer.setLength(0)
                            }
                        }
                    }
                }
            } catch (error: Exception) {
                // Connection dropped or offline; retry below.
            } finally {
                try {
                    connection?.disconnect()
                } catch (error: Exception) {
                }
            }
            if (running.get()) {
                try {
                    Thread.sleep(5000)
                } catch (error: InterruptedException) {
                    break
                }
            }
        }
    }

    private fun handle(payload: String) {
        try {
            val json = JSONObject(payload)
            if (json.optString("event") != "message") return
            val title = json.optString("title").ifBlank { "Smart Guardian alert" }
            val message = json.optString("message")
            if (message.isBlank()) return
            val priority = json.optInt("priority", 4)
            show(title, message, priority)
        } catch (error: Exception) {
        }
    }

    private fun show(title: String, body: String, priority: Int) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(this, ALERT_CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(if (priority >= 4) NotificationCompat.PRIORITY_MAX else NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        manager.notify((System.currentTimeMillis() % 100000).toInt(), notification)
    }

    private fun serviceNotification(): Notification {
        val open = PendingIntent.getActivity(
            this,
            1,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, SERVICE_CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Smart Guardian is watching for alerts")
            .setContentText("Risk alerts from your dashboard arrive even when the app is closed.")
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setOngoing(true)
            .setContentIntent(open)
            .build()
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(ALERT_CHANNEL, "Emergency alerts", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "High-priority fire risk alerts"
            }
        )
        manager.createNotificationChannel(
            NotificationChannel(SERVICE_CHANNEL, "Alert listener", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Keeps the phone connected for remote alerts"
            }
        )
    }

    companion object {
        const val EXTRA_TOPIC = "topic"
        const val KEY_TOPIC = "alert_topic"
        const val FOREGROUND_ID = 4242
        const val ALERT_CHANNEL = "emergency_alerts"
        const val SERVICE_CHANNEL = "alert_listener"

        @Volatile
        var isRunning = false

        fun start(context: Context, topic: String) {
            val intent = Intent(context, AlertService::class.java).putExtra(EXTRA_TOPIC, topic)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, AlertService::class.java))
        }
    }
}
