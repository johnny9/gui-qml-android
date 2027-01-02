// Copyright (c) 2021-present The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

package io.github.johnny9.bitcoincore;

import android.Manifest;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.system.ErrnoException;
import android.system.Os;
import android.util.Log;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;

import androidx.core.content.FileProvider;

import org.qtproject.qt.android.bindings.QtActivity;

import java.io.File;
import java.lang.ref.WeakReference;

public class BitcoinQtActivity extends QtActivity
{
    private static final String TAG = "BitcoinQtActivity";
    private static final int REQUEST_POST_NOTIFICATIONS = 1001;
    private static WeakReference<BitcoinQtActivity> sInstance;

    public static void moveToBackground()
    {
        final BitcoinQtActivity activity = sInstance != null ? sInstance.get() : null;
        if (activity != null) {
            activity.runOnUiThread(() -> activity.moveTaskToBack(true));
        }
    }

    public static boolean shareFile(final String filePath, final String mimeType, final String chooserTitle)
    {
        final BitcoinQtActivity activity = sInstance != null ? sInstance.get() : null;
        if (activity == null || filePath == null || filePath.isEmpty()) {
            return false;
        }
        try {
            final File file = new File(filePath).getCanonicalFile();
            if (!file.isFile() || !file.canRead()) {
                Log.w(TAG, "Cannot share unreadable file: " + filePath);
                return false;
            }
            final Uri contentUri = FileProvider.getUriForFile(
                    activity, activity.getPackageName() + ".qtprovider", file);
            final String resolvedMime = (mimeType != null && !mimeType.isEmpty()) ? mimeType : "text/plain";
            final String resolvedTitle = (chooserTitle != null && !chooserTitle.isEmpty()) ? chooserTitle : file.getName();

            final Intent sendIntent = new Intent(Intent.ACTION_SEND);
            sendIntent.setType(resolvedMime);
            sendIntent.putExtra(Intent.EXTRA_STREAM, contentUri);
            sendIntent.putExtra(Intent.EXTRA_SUBJECT, file.getName());
            sendIntent.setClipData(ClipData.newRawUri(file.getName(), contentUri));
            sendIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);

            final Intent chooser = Intent.createChooser(sendIntent, resolvedTitle);
            chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            activity.runOnUiThread(() -> {
                try {
                    activity.startActivity(chooser);
                } catch (ActivityNotFoundException e) {
                    Log.e(TAG, "No activity available to share file: " + file.getName(), e);
                }
            });
            return true;
        } catch (Exception e) {
            Log.e(TAG, "Failed to share file: " + filePath, e);
            return false;
        }
    }

    @Override
    public void onCreate(Bundle savedInstanceState)
    {
        sInstance = new WeakReference<>(this);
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

        configureSystemBarInsets();
        requestNotificationPermissionIfNeeded();
        startBitcoinService();
    }

    @Override
    public void onConfigurationChanged(Configuration newConfig)
    {
        super.onConfigurationChanged(newConfig);
        applySystemBarAppearance(newConfig);
        final View contentView = findViewById(android.R.id.content);
        if (contentView != null) {
            contentView.requestApplyInsets();
        }
    }

    private void configureSystemBarInsets()
    {
        final View contentView = findViewById(android.R.id.content);
        if (contentView == null) {
            return;
        }

        applySystemBarAppearance(getResources().getConfiguration());

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            final Window window = getWindow();
            if (window != null) {
                window.setDecorFitsSystemWindows(false);
            }
            contentView.setOnApplyWindowInsetsListener((view, windowInsets) -> {
                final Insets bars = windowInsets.getInsets(
                        WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom);
                // Do not consume IME insets so QtInputDelegate keeps keyboard resizing working.
                return windowInsets;
            });
            contentView.requestApplyInsets();
        }
    }

    private void applySystemBarAppearance(Configuration config)
    {
        final Window window = getWindow();
        if (window == null || config == null) {
            return;
        }

        final boolean isDark =
                (config.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        final int bgColor = isDark ? Color.BLACK : Color.WHITE;

        final View decorView = window.getDecorView();
        if (decorView != null) {
            decorView.setBackgroundColor(bgColor);
        }
        final View contentView = findViewById(android.R.id.content);
        if (contentView != null) {
            contentView.setBackgroundColor(bgColor);
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            final WindowInsetsController controller = window.getInsetsController();
            if (controller != null) {
                final int lightMask = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                        | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                controller.setSystemBarsAppearance(isDark ? 0 : lightMask, lightMask);
            }
        }
    }

    @Override
    protected void onDestroy()
    {
        if (sInstance != null && sInstance.get() == this) {
            sInstance.clear();
        }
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
