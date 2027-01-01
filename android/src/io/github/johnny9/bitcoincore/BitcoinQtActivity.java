// Copyright (c) 2021-present The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

package io.github.johnny9.bitcoincore;

import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.system.ErrnoException;
import android.system.Os;
import android.util.Log;

import org.qtproject.qt.android.bindings.QtActivity;

import java.io.File;

public class BitcoinQtActivity extends QtActivity
{
    private static final String TAG = "BitcoinQtActivity";
    private static final int REQUEST_POST_NOTIFICATIONS = 1001;

    @Override
    public void onCreate(Bundle savedInstanceState)
    {
        final File filesDir = getFilesDir();
        try {
            Os.setenv("HOME", filesDir.getAbsolutePath(), true);
        } catch (ErrnoException e) {
            Log.e(TAG, "Failed to set HOME environment variable", e);
        }

        final File bitcoinDir = new File(filesDir, ".bitcoin");
        if (!bitcoinDir.exists() && !bitcoinDir.mkdirs()) {
            Log.w(TAG, "Failed to create data directory: " + bitcoinDir.getAbsolutePath());
        }

        // Load Qt and the native application library before starting the
        // same-process foreground service that registers JNI callbacks.
        super.onCreate(savedInstanceState);

        requestNotificationPermissionIfNeeded();
        startBitcoinService();
    }

    @Override
    protected void onDestroy()
    {
        if (isFinishing() && !isChangingConfigurations()) {
            stopService(new Intent(this, BitcoinQtService.class));
        }
        super.onDestroy();
    }

    private void requestNotificationPermissionIfNeeded()
    {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                    != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(
                        new String[]{Manifest.permission.POST_NOTIFICATIONS},
                        REQUEST_POST_NOTIFICATIONS);
            }
        }
    }

    private void startBitcoinService()
    {
        final Intent intent = new Intent(this, BitcoinQtService.class);
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent);
            } else {
                startService(intent);
            }
        } catch (IllegalStateException | SecurityException e) {
            // Covers ForegroundServiceStartNotAllowedException (API 31+) and
            // missing foreground service permissions so startup never crashes.
            Log.w(TAG, "Could not start BitcoinQtService in foreground", e);
        }
    }
}
