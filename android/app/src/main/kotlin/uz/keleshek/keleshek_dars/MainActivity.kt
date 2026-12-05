package uz.keleshek.keleshek_dars

import android.app.ActivityManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Dars paytidagi "fokus rejimi":
 *  - "Bezovta qilmang" (faqat media va budilnik ovozi qoladi, xabarnomalar ko'rinmaydi)
 *  - ekranni ilovaga qulflash (screen pinning)
 * Avvalgi sozlamalar saqlanadi va dars tugagach tiklanadi.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "keleshek/focus"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "hasDndAccess" -> result.success(nm().isNotificationPolicyAccessGranted)
                        "openDndSettings" -> {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(null)
                        }
                        "enableDnd" -> result.success(enableDnd())
                        "disableDnd" -> {
                            restoreDnd()
                            result.success(null)
                        }
                        "startPin" -> {
                            try {
                                startLockTask()
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                        "stopPin" -> {
                            try {
                                if (isPinned()) stopLockTask()
                            } catch (_: Exception) {
                            }
                            result.success(null)
                        }
                        "isPinned" -> result.success(isPinned())
                        "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                        "updateFilePath" -> {
                            val dir = File(cacheDir, "updates")
                            dir.mkdirs()
                            result.success(File(dir, "keleshek-dars.apk").absolutePath)
                        }
                        "canInstall" -> result.success(
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                                packageManager.canRequestPackageInstalls()
                        )
                        "openInstallSettings" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                )
                                startActivity(intent)
                            }
                            result.success(null)
                        }
                        "installApk" -> {
                            val path = call.arguments as String
                            Thread {
                                try {
                                    installApk(File(path))
                                    runOnUiThread { result.success(true) }
                                } catch (e: Exception) {
                                    runOnUiThread { result.success(false) }
                                }
                            }.start()
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("focus", e.message, null)
                }
            }
    }

    /** Yangi APK'ni PackageInstaller orqali o'rnatadi (Android tasdiq oynasini ko'rsatadi). */
    private fun installApk(file: File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        val sessionId = installer.createSession(params)
        installer.openSession(sessionId).use { session ->
            session.openWrite("keleshek-dars", 0, file.length()).use { out ->
                file.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val intent = Intent(this, MainActivity::class.java).setAction(INSTALL_ACTION)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
            val pending = PendingIntent.getActivity(this, sessionId, intent, flags)
            session.commit(pending.intentSender)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != INSTALL_ACTION) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            @Suppress("DEPRECATION")
            val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (confirm != null) {
                confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(confirm)
            }
        }
    }

    companion object {
        private const val INSTALL_ACTION = "uz.keleshek.keleshek_dars.INSTALL_STATUS"
    }

    private fun nm(): NotificationManager =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun prefs() = getSharedPreferences("focus", Context.MODE_PRIVATE)

    private fun isPinned(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
    }

    private fun enableDnd(): Boolean {
        val nm = nm()
        if (!nm.isNotificationPolicyAccessGranted) return false
        val p = prefs()
        if (!p.getBoolean("active", false)) {
            val old = nm.notificationPolicy
            p.edit()
                .putBoolean("active", true)
                .putInt("filter", nm.currentInterruptionFilter)
                .putInt("cat", old.priorityCategories)
                .putInt("calls", old.priorityCallSenders)
                .putInt("msgs", old.priorityMessageSenders)
                .putInt("vis", old.suppressedVisualEffects)
                .apply()
        }
        // Dars ovozi (media) va budilnik ishlaydi, qolgan hammasi jim.
        var categories = NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS
        var visual = NotificationManager.Policy.SUPPRESSED_EFFECT_SCREEN_OFF or
            NotificationManager.Policy.SUPPRESSED_EFFECT_SCREEN_ON
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            categories = categories or NotificationManager.Policy.PRIORITY_CATEGORY_MEDIA
            visual = NotificationManager.Policy.SUPPRESSED_EFFECT_FULL_SCREEN_INTENT or
                NotificationManager.Policy.SUPPRESSED_EFFECT_LIGHTS or
                NotificationManager.Policy.SUPPRESSED_EFFECT_PEEK or
                NotificationManager.Policy.SUPPRESSED_EFFECT_STATUS_BAR or
                NotificationManager.Policy.SUPPRESSED_EFFECT_BADGE or
                NotificationManager.Policy.SUPPRESSED_EFFECT_AMBIENT or
                NotificationManager.Policy.SUPPRESSED_EFFECT_NOTIFICATION_LIST
        }
        nm.notificationPolicy = NotificationManager.Policy(categories, 0, 0, visual)
        nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
        return true
    }

    private fun restoreDnd() {
        val p = prefs()
        if (!p.getBoolean("active", false)) return
        val nm = nm()
        if (nm.isNotificationPolicyAccessGranted) {
            try {
                nm.notificationPolicy = NotificationManager.Policy(
                    p.getInt("cat", 0),
                    p.getInt("calls", 0),
                    p.getInt("msgs", 0),
                    p.getInt("vis", 0),
                )
            } catch (_: Exception) {
            }
            var filter = p.getInt("filter", NotificationManager.INTERRUPTION_FILTER_ALL)
            if (filter <= 0) filter = NotificationManager.INTERRUPTION_FILTER_ALL
            nm.setInterruptionFilter(filter)
        }
        p.edit().putBoolean("active", false).apply()
    }
}
