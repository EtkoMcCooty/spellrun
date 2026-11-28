package com.emccooty.spellrun.updater;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.util.Log;
import androidx.annotation.NonNull;
import java.io.File;
import java.io.IOException;
import java.util.Locale;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/**
 * Godot v2 Android plugin enabling in-place APK updates via FileProvider and the OS installer.
 */
public final class SpellRunUpdater extends GodotPlugin {

    private static final String TAG = "SpellRunUpdater";
    private static final String UPDATES_SUBDIR = "updates";
    private static final String FILE_PROVIDER_SUFFIX = ".updater.fileprovider";
    private static final String APK_MIME_TYPE = "application/vnd.android.package-archive";

    public SpellRunUpdater(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "SpellRunUpdater";
    }

    @UsedByGodot
    public boolean canRequestPackageInstalls() {
        Activity activity = getActivity();
        if (activity == null) {
            return false;
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true;
        }
        PackageManager packageManager = activity.getPackageManager();
        if (packageManager == null) {
            return false;
        }
        return packageManager.canRequestPackageInstalls();
    }

    @UsedByGodot
    public boolean openInstallPermissionSettings() {
        Activity activity = getActivity();
        if (activity == null) {
            return false;
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true;
        }
        try {
            Intent intent = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES);
            intent.setData(Uri.parse("package:" + activity.getPackageName()));
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            activity.startActivity(intent);
            return true;
        } catch (RuntimeException err) {
            Log.e(TAG, "Failed to open Android install-unknown-apps settings", err);
            return false;
        }
    }

    @UsedByGodot
    public boolean installApk(String apkPath) {
        Activity activity = getActivity();
        if (activity == null || apkPath == null || apkPath.trim().isEmpty()) {
            return false;
        }
        if (!canRequestPackageInstalls()) {
            Log.w(TAG, "Package install permission not granted yet");
            return false;
        }

        Context context = activity.getApplicationContext();
        if (context == null) {
            context = activity;
        }
        try {
            File canonicalApk = new File(apkPath.trim()).getCanonicalFile();
            if (!canonicalApk.isFile()) {
                Log.w(TAG, "Update APK does not exist: " + canonicalApk.getPath());
                return false;
            }
            if (!canonicalApk.getName().toLowerCase(Locale.ROOT).endsWith(".apk")) {
                Log.w(TAG, "Refusing non-APK file for install: " + canonicalApk.getName());
                return false;
            }
            if (!isInsideUpdatesDirectory(context, canonicalApk)) {
                Log.e(TAG, "Blocked APK outside permitted updates directory: " + canonicalApk.getPath());
                return false;
            }

            String authority = context.getPackageName() + FILE_PROVIDER_SUFFIX;
            Uri contentUri = SpellRunUpdateFileProvider.getUriForFile(context, authority, canonicalApk);

            Intent installIntent = new Intent(Intent.ACTION_VIEW);
            installIntent.setDataAndType(contentUri, APK_MIME_TYPE);
            installIntent.addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
            activity.startActivity(installIntent);
            return true;
        } catch (IOException
                | IllegalArgumentException
                | ActivityNotFoundException
                | SecurityException err) {
            Log.e(TAG, "Failed to launch Android APK installer", err);
            return false;
        } catch (RuntimeException err) {
            Log.e(TAG, "Unexpected runtime failure launching Android APK installer", err);
            return false;
        }
    }

    private static boolean isInsideUpdatesDirectory(Context context, File canonicalApk)
            throws IOException {
        return isUnderUpdatesSubdir(context.getFilesDir(), canonicalApk)
                || isUnderUpdatesSubdir(context.getExternalFilesDir(null), canonicalApk);
    }

    private static boolean isUnderUpdatesSubdir(File baseDir, File canonicalApk)
            throws IOException {
        if (baseDir == null) {
            return false;
        }
        File canonicalRoot = new File(baseDir, UPDATES_SUBDIR).getCanonicalFile();
        String rootPrefix = canonicalRoot.getPath() + File.separator;
        return canonicalApk.getPath().startsWith(rootPrefix);
    }
}
