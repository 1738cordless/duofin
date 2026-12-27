package org.moonfin.androidtv

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/// Bridges DuoFin's in-app APK update download to Android's system package installer.
///
/// Primary path uses Android's [PackageInstaller] Session API so the OS itself
/// stages the APK and opens the native system installer prompt, preventing
/// third-party file managers or archive apps from intercepting the APK.
/// Falls back to an installer-targeted [Intent.ACTION_INSTALL_PACKAGE] only if
/// the session API is rejected by an unusual ROM.
class UpdaterMethodCallHandler(private val activity: Activity) :
    MethodChannel.MethodCallHandler {

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canInstallPackages" -> result.success(canInstallPackages())
            "openInstallSettings" -> result.success(openInstallSettings())
            "installApk" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.success(false)
                    return
                }
                installApkAsync(path, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun canInstallPackages(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            true
        }

    private fun openInstallSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}"),
            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun installApkAsync(path: String, result: MethodChannel.Result) {
        val file = File(path)
        if (!file.exists() || !file.isFile || file.length() <= 0L) {
            result.success(false)
            return
        }

        thread(name = "duofin-apk-installer") {
            val launched = installViaPackageInstallerSession(file) ||
                installViaSystemInstallerIntent(file)
            mainHandler.post { result.success(launched) }
        }
    }

    private fun installViaPackageInstallerSession(file: File): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return false
        val appContext = activity.applicationContext
        val installer = appContext.packageManager.packageInstaller
        var session: PackageInstaller.Session? = null
        var sessionId = -1

        return try {
            // Abandon stale uncommitted sessions left behind by cancelled updates.
            for (info in installer.mySessions) {
                try {
                    installer.abandonSession(info.sessionId)
                } catch (_: Exception) {
                }
            }

            val params = PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL,
            ).apply {
                setAppPackageName(appContext.packageName)
                setSize(file.length())
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setRequireUserAction(
                        PackageInstaller.SessionParams.USER_ACTION_REQUIRED,
                    )
                }
            }

            sessionId = installer.createSession(params)
            session = installer.openSession(sessionId)

            file.inputStream().use { input ->
                session.openWrite("duofin_update.apk", 0, file.length()).use { output ->
                    input.copyTo(output, bufferSize = 256 * 1024)
                    session.fsync(output)
                }
            }

            val callbackIntent = Intent(appContext, ApkInstallStatusReceiver::class.java).apply {
                action = ApkInstallStatusReceiver.ACTION_INSTALL_STATUS
            }
            val mutabilityFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_MUTABLE
            } else {
                0
            }
            val pendingIntent = PendingIntent.getBroadcast(
                appContext,
                sessionId,
                callbackIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or mutabilityFlag,
            )

            session.commit(pendingIntent.intentSender)
            session.close()
            session = null
            true
        } catch (e: Exception) {
            Log.w(TAG, "PackageInstaller session failed; falling back to installer intent", e)
            try {
                session?.abandon()
                session?.close()
            } catch (_: Exception) {
            }
            if (sessionId != -1) {
                try {
                    installer.abandonSession(sessionId)
                } catch (_: Exception) {
                }
            }
            false
        }
    }

    private fun installViaSystemInstallerIntent(file: File): Boolean {
        return try {
            val uri = FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.updater",
                file,
            )
            @Suppress("DEPRECATION")
            val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                data = uri
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK,
                )
                putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                putExtra(Intent.EXTRA_INSTALLER_PACKAGE_NAME, activity.packageName)
            }

            val installerPkg = resolveKnownPackageInstaller(installIntent)
            if (installerPkg != null) {
                installIntent.setPackage(installerPkg)
            }

            mainHandler.post {
                try {
                    activity.startActivity(installIntent)
                } catch (_: Exception) {
                    launchViewFallback(uri)
                }
            }
            true
        } catch (e: Exception) {
            Log.e(TAG, "Fallback installer intent failed", e)
            false
        }
    }

    private fun launchViewFallback(uri: Uri) {
        try {
            val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, APK_MIME_TYPE)
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK,
                )
            }
            val installerPkg = resolveKnownPackageInstaller(viewIntent)
            if (installerPkg != null) {
                viewIntent.setPackage(installerPkg)
            }
            activity.startActivity(viewIntent)
        } catch (e: Exception) {
            Log.e(TAG, "ACTION_VIEW APK fallback failed", e)
        }
    }

    private fun resolveKnownPackageInstaller(intent: Intent): String? {
        val pm = activity.packageManager
        for (pkg in SYSTEM_INSTALLER_PACKAGES) {
            val probe = Intent(intent).setPackage(pkg)
            val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.resolveActivity(probe, PackageManager.ResolveInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.resolveActivity(probe, 0)
            }
            if (resolved != null) return pkg
        }
        return null
    }

    companion object {
        private const val TAG = "DuoFinUpdater"
        private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
        private val SYSTEM_INSTALLER_PACKAGES = listOf(
            "com.google.android.packageinstaller",
            "com.android.packageinstaller",
            "com.samsung.android.packageinstaller",
            "com.miui.packageinstaller",
        )
    }
}
