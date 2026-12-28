package com.banghuazhao.swiftcomp;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.SharedPreferences;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;

import androidx.lifecycle.DefaultLifecycleObserver;
import androidx.lifecycle.LifecycleOwner;

import com.google.android.play.core.appupdate.AppUpdateInfo;
import com.google.android.play.core.appupdate.AppUpdateManager;
import com.google.android.play.core.appupdate.AppUpdateManagerFactory;
import com.google.android.play.core.appupdate.AppUpdateOptions;
import com.google.android.play.core.install.InstallStateUpdatedListener;
import com.google.android.play.core.install.model.AppUpdateType;
import com.google.android.play.core.install.model.InstallStatus;
import com.google.android.play.core.install.model.UpdateAvailability;

import java.util.concurrent.TimeUnit;

/** Google Play handles consent and the download. Only the user can restart the app. */
final class PlayUpdates implements DefaultLifecycleObserver {
    private static final long REMINDER_INTERVAL = TimeUnit.DAYS.toMillis(7);
    private final Activity activity;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Runnable check = this::checkUpdate;
    private final InstallStateUpdatedListener listener = state -> {
        if (state.installStatus() == InstallStatus.DOWNLOADED) offerRestart();
    };

    private AppUpdateManager manager;
    private AlertDialog restartDialog;
    private boolean resumed;
    private boolean inFlow;
    private boolean offeredRestart;
    private long nextCheck;
    private int generation;
    private int focusRetries;
    private boolean listening;

    PlayUpdates(Activity activity) {
        this.activity = activity;
    }

    @Override public void onResume(LifecycleOwner owner) {
        resumed = true;
        focusRetries = 2;
        main.postDelayed(check, 2000);
    }

    @Override public void onPause(LifecycleOwner owner) {
        resumed = false;
        generation++;
        main.removeCallbacks(check);
        if (listening) {
            manager.unregisterListener(listener);
            listening = false;
        }
    }

    @Override public void onDestroy(LifecycleOwner owner) {
        if (restartDialog != null) restartDialog.dismiss();
    }

    // A consent form or other dialog can take focus without pausing the activity.
    private boolean readyOrRetry() {
        if (!resumed || activity.isFinishing() || activity.isDestroyed()) return false;
        if (!inFlow && activity.hasWindowFocus()) return true;
        if (focusRetries > 0) {
            focusRetries--;
            main.removeCallbacks(check);
            main.postDelayed(check, 2000);
        }
        return false;
    }

    private void checkUpdate() {
        if (SystemClock.elapsedRealtime() < nextCheck || !readyOrRetry()) return;
        try {
            if (manager == null) manager = AppUpdateManagerFactory.create(activity);
            if (!listening) {
                manager.registerListener(listener);
                listening = true;
            }
            int request = ++generation;
            manager.getAppUpdateInfo().addOnSuccessListener(info -> {
                if (request != generation || !readyOrRetry()) return;
                if (info.installStatus() == InstallStatus.DOWNLOADED) {
                    offerRestart();
                } else if (info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                        && info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)) {
                    offerDownload(info);
                } else if (info.updateAvailability() == UpdateAvailability.UPDATE_NOT_AVAILABLE) {
                    nextCheck = SystemClock.elapsedRealtime() + TimeUnit.HOURS.toMillis(6);
                }
            });
        } catch (RuntimeException unavailable) {
            // Google Play may be unavailable on this device.
        }
    }

    private void offerDownload(AppUpdateInfo info) {
        SharedPreferences prefs = activity.getSharedPreferences("play_updates", Activity.MODE_PRIVATE);
        long now = System.currentTimeMillis();
        long last = prefs.getLong("prompt_time", 0);
        if (prefs.getInt("prompt_version", -1) == info.availableVersionCode()
                && now >= last && now - last < REMINDER_INTERVAL) return;

        inFlow = true;
        try {
            AppUpdateOptions options = AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build();
            manager.startUpdateFlow(info, activity, options).addOnCompleteListener(result -> {
                inFlow = false;
                // A failed Play launch is not a decision by the user.
                if (!result.isSuccessful()) return;
                int code = result.getResult();
                if (code == Activity.RESULT_OK || code == Activity.RESULT_CANCELED) {
                    prefs.edit().putInt("prompt_version", info.availableVersionCode())
                            .putLong("prompt_time", now).apply();
                }
            });
        } catch (RuntimeException unavailable) {
            inFlow = false;
        }
    }

    private void offerRestart() {
        if (offeredRestart || !readyOrRetry()) return;
        offeredRestart = true;
        restartDialog = new AlertDialog.Builder(activity)
                .setMessage(R.string.play_update_ready)
                .setNegativeButton(android.R.string.cancel, null)
                .setPositiveButton(R.string.play_update_restart, (dialog, button) -> {
                    if (resumed && !activity.isFinishing() && !activity.isDestroyed()) {
                        try {
                            manager.completeUpdate().addOnFailureListener(error -> offeredRestart = false);
                        } catch (RuntimeException unavailable) {
                            offeredRestart = false;
                        }
                    }
                })
                .show();
    }
}
