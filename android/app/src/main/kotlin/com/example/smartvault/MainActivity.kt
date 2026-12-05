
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

    private val channelName = "smartvault/storage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "hasAllFilesAccess" -> {
                    val granted = if (
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
                    ) {
                        Environment.isExternalStorageManager()
                    } else {
                        false
                    }

                    result.success(granted)
                }

                "openAllFilesAccessSettings" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                            Uri.parse("package:$packageName")
                        )

                        startActivity(intent)
                        result.success(true)

                    } catch (exception: Exception) {
                        try {
                            val fallbackIntent = Intent(
                                Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION
                            )

                            startActivity(fallbackIntent)
                            result.success(true)

                        } catch (fallbackException: Exception) {
                            result.error(
                                "SETTINGS_ERROR",
                                fallbackException.message,
                                null
                            )
                        }
                    }
                }

                "getStorageStats" -> {
                    try {
                        val storagePath =
                            Environment.getExternalStorageDirectory().path

                        val stat = StatFs(storagePath)

                        val totalBytes =
                            stat.totalBytes

                        val availableBytes =
                            stat.availableBytes

                        val usedBytes =
                            totalBytes - stat.freeBytes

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
                            exception.message,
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
