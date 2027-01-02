// Copyright (c) 2023-present The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

package io.github.johnny9.bitcoincore;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.graphics.drawable.Icon;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Log;

import java.util.Locale;

public class BitcoinQtService extends Service
{
    private static final String TAG = "BitcoinQtService";
    private static final String CHANNEL_ID = "johnny9_bitcoin_channel_id";
    private static final String ACTION_SHUTDOWN = "io.github.johnny9.bitcoincore.ACTION_SHUTDOWN";
    private static final int NOTIFICATION_ID = 21000000;
    private static final int REQUEST_CODE_SHUTDOWN = 1;

    private PowerManager.WakeLock wakeLock;
    private WifiManager.WifiLock wifiLock;
    private Notification.Builder notificationBuilder;
    private boolean registered = false;
    private boolean connected = false;
    private boolean paused = false;
    private boolean synced = false;
    private boolean shuttingDown = false;
    private int blockHeight = 0;
    private double verificationProgress = 0.0;

    @Override
    public void onCreate()
    {
        super.onCreate();

        NotificationManager notificationManager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && notificationManager != null) {
            NotificationChannel channel = new NotificationChannel(
                    CHANNEL_ID,
                    "Bitcoin Core (johnny9)",
                    NotificationManager.IMPORTANCE_LOW);
            channel.setDescription("Bitcoin Core (johnny9 fork) node status notifications");
            notificationManager.createNotificationChannel(channel);
        }

        Intent intent = new Intent(this, BitcoinQtActivity.class);
        intent.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        int pendingIntentFlags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            pendingIntentFlags |= PendingIntent.FLAG_IMMUTABLE;
        }
        PendingIntent pendingIntent = PendingIntent.getActivity(this, 0, intent, pendingIntentFlags);

        Intent shutdownIntent = new Intent(this, BitcoinQtService.class);
        shutdownIntent.setAction(ACTION_SHUTDOWN);
        PendingIntent shutdownPendingIntent =
                PendingIntent.getService(this, REQUEST_CODE_SHUTDOWN, shutdownIntent, pendingIntentFlags);
        Notification.Action shutdownAction = new Notification.Action.Builder(
                (Icon) null, "Shut down", shutdownPendingIntent).build();

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notificationBuilder = new Notification.Builder(this, CHANNEL_ID);
        } else {
            notificationBuilder = createLegacyNotificationBuilder();
        }
        notificationBuilder
                .setSmallIcon(R.drawable.ic_stat_bitcoin)
                .setColor(0xFFF7931A)
                .setContentTitle("Running Bitcoin Core (johnny9)")
                .setOngoing(true)
                .setContentIntent(pendingIntent)
                .addAction(shutdownAction);

        Notification notification = notificationBuilder.build();
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
            } else {
                startForeground(NOTIFICATION_ID, notification);
            }
        } catch (IllegalStateException | SecurityException e) {
            Log.w(TAG, "Failed to promote BitcoinQtService to foreground", e);
        }

        PowerManager powerManager = (PowerManager) getSystemService(Context.POWER_SERVICE);
        if (powerManager != null) {
            wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Johnny9BitcoinCore::IBD");
            wakeLock.setReferenceCounted(false);
        }

        WifiManager wifiManager = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        if (wifiManager != null) {
            int wifiMode = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
                    ? WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                    : getLegacyWifiMode();
            wifiLock = wifiManager.createWifiLock(wifiMode, "Johnny9BitcoinCore::WIFI_LOCK");
            wifiLock.setReferenceCounted(false);
        }
    }

    @SuppressWarnings("deprecation")
    private Notification.Builder createLegacyNotificationBuilder()
    {
        return new Notification.Builder(this);
    }

    @SuppressWarnings("deprecation")
    private static int getLegacyWifiMode()
    {
        return WifiManager.WIFI_MODE_FULL_HIGH_PERF;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId)
    {
        if (intent != null && ACTION_SHUTDOWN.equals(intent.getAction())) {
            updateShuttingDown();
            try {
                requestShutdown();
            } catch (UnsatisfiedLinkError e) {
                Log.w(TAG, "Native library unavailable for shutdown request; stopping service", e);
                stopSelf();
            }
            return START_NOT_STICKY;
        }
        if (wakeLock != null && !wakeLock.isHeld()) {
            wakeLock.acquire();
        }
        if (wifiLock != null && !wifiLock.isHeld()) {
            wifiLock.acquire();
        }
        if (!registered) {
            try {
                if (register()) {
                    registered = true;
                    Log.d(TAG, "Registered JVM to native module");
                } else {
                    Log.e(TAG, "Failed to register JVM to native module");
                }
            } catch (UnsatisfiedLinkError e) {
                Log.w(TAG, "Native library not yet loaded when registering BitcoinQtService", e);
            }
        }
        return START_NOT_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent)
    {
        return null;
    }

    @Override
    public void onDestroy()
    {
        if (registered) {
            registered = false;
            try {
                unregister();
            } catch (UnsatisfiedLinkError e) {
                Log.w(TAG, "Native library unavailable during BitcoinQtService unregister", e);
            }
        }
        if (wakeLock != null && wakeLock.isHeld()) {
            wakeLock.release();
        }
        if (wifiLock != null && wifiLock.isHeld()) {
            wifiLock.release();
        }
        super.onDestroy();
    }

    public synchronized void updateBlockTipHeight(int blockHeight)
    {
        if (this.blockHeight != blockHeight) {
            this.blockHeight = blockHeight;
            if (synced && connected) {
                updateNotification();
            }
        }
    }

    public synchronized void updateNumberOfPeers(int numPeers)
    {
        boolean newConnectedState = numPeers > 0;
        if (connected != newConnectedState) {
            connected = newConnectedState;
            updateNotification();
        }
    }

    public synchronized void updatePaused(boolean paused)
    {
        if (this.paused != paused) {
            this.paused = paused;
            updateNotification();
        }
    }

    public synchronized void updateVerificationProgress(double progress)
    {
        boolean newSyncedState = progress > 0.999;
        boolean needNotificationUpdate = false;
        if (synced != newSyncedState) {
            synced = newSyncedState;
            needNotificationUpdate = true;
        }
        double clamped = Math.max(0.0, Math.min(1.0, progress));
        double newProgress = Math.floor(clamped * 10000.0) / 100.0;
        if (verificationProgress != newProgress) {
            verificationProgress = newProgress;
            needNotificationUpdate = true;
        }
        if (needNotificationUpdate) {
            updateNotification();
        }
    }

    public synchronized void updateShuttingDown()
    {
        if (!shuttingDown) {
            shuttingDown = true;
            updateNotification();
        }
    }

    private void updateNotification()
    {
        NotificationManager notificationManager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (notificationManager == null || notificationBuilder == null) {
            return;
        }

        if (shuttingDown) {
            notificationBuilder.setContentTitle("Shutting down...");
        } else if (paused) {
            notificationBuilder.setContentTitle("Paused");
        } else if (!connected) {
            notificationBuilder.setContentTitle("Connecting...");
        } else if (!synced) {
            if (verificationProgress < 10.0) {
                notificationBuilder.setContentTitle(
                        String.format(Locale.getDefault(), "%.2f%% synced...", verificationProgress));
            } else {
                notificationBuilder.setContentTitle(
                        String.format(Locale.getDefault(), "%.0f%% synced...", verificationProgress));
            }
        } else {
            notificationBuilder.setContentTitle(
                    String.format(Locale.getDefault(), "Synced · Block %,d", blockHeight));
        }

        notificationManager.notify(NOTIFICATION_ID, notificationBuilder.build());
    }

    public native boolean register();
    public native void unregister();
    public native void requestShutdown();
}
