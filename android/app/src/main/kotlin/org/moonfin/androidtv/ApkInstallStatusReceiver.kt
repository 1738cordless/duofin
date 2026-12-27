package org.moonfin.androidtv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.util.Log

/// Receives status callbacks from Android's [PackageInstaller] session API
/// for DuoFin's in-app APK updater.
///
/// Using [PackageInstaller] guarantees Android launches the genuine system
/// package installer confirmation sheet instead of handing an APK URI to a
/// third-party file explorer or archive viewer.
class ApkInstallStatusReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_INSTALL_STATUS) return

        val status = intent.getIntExtra(
            PackageInstaller.EXTRA_STATUS,
            PackageInstaller.STATUS_FAILURE,
        )
        val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)

        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirmIntent = extractConfirmIntent(intent)
                if (confirmIntent != null) {
                    confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {
                        context.startActivity(confirmIntent)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to launch system package installer confirmation", e)
                    }
                } else {
                    Log.w(TAG, "PackageInstaller requested user action without EXTRA_INTENT")
                }
            }
            PackageInstaller.STATUS_SUCCESS -> {
                Log.i(TAG, "DuoFin update installed successfully")
            }
            else -> {
                Log.w(TAG, "DuoFin update install ended with status=$status message=$message")
            }
        }
    }

    companion object {
        const val ACTION_INSTALL_STATUS = "org.moonfin.androidtv.ACTION_APK_INSTALL_STATUS"
        private const val TAG = "DuoFinUpdater"

        internal fun extractConfirmIntent(intent: Intent): Intent? {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_INTENT)
            }
        }
    }
}
