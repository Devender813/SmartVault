
package com.example.smartvault

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var hotspot: android.net.wifi.WifiManager.LocalOnlyHotspotReservation? = null
    private var hotspotResult: MethodChannel.Result? = null
    private var hotspotGeneration = 0

    private fun stopDropHotspot() {
        hotspotGeneration++
        if (Build.VERSION.SDK_INT >= 26) runCatching { hotspot?.close() }
        hotspot = null
        hotspotResult?.error("STOPPED", "Hotspot stopped.", null)
        hotspotResult = null
    }

    @Suppress("DEPRECATION")
    private fun startDropHotspot(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) {
            result.error("VERSION", "Start a phone hotspot in Settings, then return here.", null)
            return
        }
        stopDropHotspot()
        val generation = hotspotGeneration
        hotspotResult = result
        val handler = android.os.Handler(android.os.Looper.getMainLooper())
        fun failed(message: String) {
            if (generation != hotspotGeneration) return
            hotspotResult?.error("HOTSPOT", message, null)
            hotspotResult = null
            stopDropHotspot()
        }
        try {
            val wifi = requireNotNull(applicationContext.getSystemService(android.net.wifi.WifiManager::class.java))
            wifi.startLocalOnlyHotspot(object : android.net.wifi.WifiManager.LocalOnlyHotspotCallback() {
                override fun onStarted(reservation: android.net.wifi.WifiManager.LocalOnlyHotspotReservation) {
                    if (generation != hotspotGeneration) {
                        reservation.close()
                        return
                    }
                    hotspot = reservation
                    val config = reservation.softApConfiguration
                    val name = config.ssid
                    val password = config.passphrase
                    if (name.isNullOrBlank() || password.isNullOrBlank()) {
                        failed("A protected offline hotspot is unavailable.")
                        return
                    }
                    hotspotResult?.success(mapOf("name" to name, "password" to password))
                    hotspotResult = null
                }
                override fun onStopped() = failed("Android stopped the hotspot.")
                override fun onFailed(reason: Int) = failed("Hotspot unavailable ($reason). Check Wi-Fi and turn off tethering, or use your existing hotspot.")
            }, handler)
            handler.postDelayed({
                if (generation == hotspotGeneration && hotspotResult != null) failed("Hotspot timed out. Retry or use Wi-Fi Settings.")
            }, 20000L)
        } catch (_: Exception) {
            failed("Allow Nearby devices and check Wi-Fi settings.")
        }
    }

    private var dropPermission: MethodChannel.Result? = null

    private fun askDropPermission(permission: String, result: MethodChannel.Result) {
        if (checkSelfPermission(permission) == android.content.pm.PackageManager.PERMISSION_GRANTED) {
            result.success(true)
        } else if (dropPermission != null) {
            result.success(false)
        } else {
            dropPermission = result
            requestPermissions(arrayOf(permission), 4268)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode == 4268) {
            dropPermission?.success(grantResults.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED)
            dropPermission = null
        } else {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    private fun showDropNotice(text: String) {
        if (Build.VERSION.SDK_INT < 26 || !getSharedPreferences("drop", MODE_PRIVATE).getBoolean("notify", false)) return
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != android.content.pm.PackageManager.PERMISSION_GRANTED) return
        val manager = getSystemService(android.app.NotificationManager::class.java)
        manager.createNotificationChannel(android.app.NotificationChannel("drop", "SmartVault Drop", android.app.NotificationManager.IMPORTANCE_LOW))
        manager.notify(4268, android.app.Notification.Builder(this, "drop")
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("SmartVault Drop")
            .setContentText(text)
            .setAutoCancel(true)
            .build())
    }

    private var media: LocalMedia? = null

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        stopDropHotspot()
        media?.close()
        media = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private val channelName = "smartvault/storage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        media = LocalMedia(flutterEngine.dartExecutor.binaryMessenger, cacheDir)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "dropNearby" -> {
                    if (Build.VERSION.SDK_INT >= 33) {
                        askDropPermission("android.permission.NEARBY_WIFI_DEVICES", result)
                    } else result.error("VERSION", "Use the phone hotspot in Settings on Android 12 or older.", null)
                }
                "dropHotspot" -> startDropHotspot(result)
                "stopDropHotspot" -> { stopDropHotspot(); result.success(null) }
                "dropHotspotActive" -> result.success(hotspot != null)
                "dropWifi" -> {
                    result.success(runCatching { startActivity(Intent(Settings.ACTION_WIFI_SETTINGS)) }.isSuccess)
                }
                "dropNetwork" -> {
                    if (Build.VERSION.SDK_INT >= 37 && applicationInfo.targetSdkVersion >= 37) {
                        askDropPermission("android.permission.ACCESS_LOCAL_NETWORK", result)
                    } else result.success(true)
                }
                "dropNotifications" -> {
                    val enable = call.arguments == true
                    getSharedPreferences("drop", MODE_PRIVATE).edit().putBoolean("notify", enable).apply()
                    if (enable && Build.VERSION.SDK_INT >= 33) {
                        askDropPermission("android.permission.POST_NOTIFICATIONS", result)
                    } else result.success(!enable || Build.VERSION.SDK_INT >= 26)
                }
                "dropNotice" -> {
                    runCatching { showDropNotice(call.arguments as String) }
                    result.success(null)
                }

                "hasAllFilesAccess" -> {
                    val granted =
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                            Environment.isExternalStorageManager()

                    result.success(granted)
                }

                "openAllFilesAccessSettings" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    try {
                        val appSettingsIntent = Intent(
                            Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                            Uri.parse("package:$packageName")
                        )

                        startActivity(appSettingsIntent)
                        result.success(true)

                    } catch (exception: Exception) {

                        try {
                            val fallbackIntent = Intent(
                                Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION
                            )

                            startActivity(fallbackIntent)
                            result.success(true)

                        } catch (fallbackException: Exception) {
                            result.success(false)
                        }
                    }
                }

                "getStorageStats" -> {
                    try {
                        val storagePath =
                            Environment.getExternalStorageDirectory().path

                        val stat = StatFs(storagePath)

                        val totalBytes = stat.totalBytes
                        val availableBytes = stat.availableBytes
                        val usedBytes = totalBytes - availableBytes

                        result.success(
                            mapOf(
                                "totalBytes" to totalBytes,
                                "availableBytes" to availableBytes,
                                "usedBytes" to usedBytes
                            )
                        )

                    } catch (exception: Exception) {
                        result.error(
                            "STORAGE_STATS_ERROR",
                            exception.message ?: "Unable to read storage statistics",
                            null
                        )
                    }
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
    }
}
