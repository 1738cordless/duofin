package org.moonfin.androidtv

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/// Relaunches DuoFin after the in-app updater installs a new APK.
///
/// Android kills the old process while replacing the package and then sends
/// [Intent.ACTION_MY_PACKAGE_REPLACED] to the updated app. Starting the
/// launcher intent directly brings the new version back on most devices; the
/// short alarm using the same launch intent covers ROMs that defer background
/// activity starts.
class UpdateRestartReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        restartApp(context)
    }

    companion object {
        private const val TAG = "DuoFinUpdater"
        private const val REQUEST_CODE_RELAUNCH = 0x0D0F
        private const val RELAUNCH_DELAY_MS = 900L

        /// Brings the updated app to the foreground. Safe to call when the app
        /// is already running: the launcher intent resumes the existing task.
        fun restartApp(context: Context) {
            val launchIntent = context.packageManager
                .getLaunchIntentForPackage(context.packageName)
                ?.apply {
                    addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED,
                    )
                } ?: return

            try {
                context.startActivity(launchIntent)
            } catch (e: Exception) {
                Log.w(TAG, "Direct relaunch after update failed", e)
            }
            scheduleRelaunchAlarm(context, launchIntent)
        }

        private fun scheduleRelaunchAlarm(context: Context, launchIntent: Intent) {
            try {
                val mutability = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    REQUEST_CODE_RELAUNCH,
                    launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or mutability,
                )
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                    ?: return
                alarmManager.set(
                    AlarmManager.RTC,
                    System.currentTimeMillis() + RELAUNCH_DELAY_MS,
                    pendingIntent,
                )
            } catch (e: Exception) {
                Log.w(TAG, "Could not schedule relaunch alarm", e)
            }
        }
    }
}
