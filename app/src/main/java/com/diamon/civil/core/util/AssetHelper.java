package com.diamon.civil.core.util;

import android.content.Context;
import android.content.SharedPreferences;
import android.content.res.AssetManager;
import android.util.Log;

import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/**
 * Extrae los recursos de datos puros (scripts Tcl 8.6, DrawResources de OCCT 8.0.2
 * y proj.db de VTK 9.7.2) desde assets/calculix/runtime_data.zip a filesDir/usr/.
 * Todos los ejecutables (ccx, gmsh, DRAWEXE, tclsh) y bibliotecas .so viven en
 * nativeLibraryDir cumpliendo Android W^X (16 KiB, sin symlinks de Termux).
 */
public class AssetHelper {
    private static final String TAG = "AssetHelper";
    private static final String PREFS_NAME = "AssetHelperPrefs";
    private static final String KEY_RUNTIME_VERSION = "runtime_version";
    private static final String RUNTIME_VERSION = "calculix-2.24-occt802-vtk972-v1";
    private static final int BUFFER_SIZE = 16384;

    private final Context context;

    public AssetHelper(Context context) {
        this.context = context.getApplicationContext();
    }

    public static File getUsrDir(Context context) {
        return new File(context.getFilesDir(), "usr");
    }

    public static File getTclLibDir(Context context) {
        return new File(getUsrDir(context), "lib/tcl8.6");
    }

    public static File getCasRootDir(Context context) {
        return new File(getUsrDir(context), "share/opencascade");
    }

    public static File getDrawResourcesDir(Context context) {
        return new File(getUsrDir(context), "share/opencascade/resources/DrawResources");
    }

    public static File getVtkProjDir(Context context) {
        return new File(getUsrDir(context), "share/vtk-9.7/proj");
    }

    /**
     * Garantiza que los datos del runtime están extraídos y los binarios nativos
     * están disponibles en nativeLibraryDir.
     */
    public synchronized boolean ensureRuntimeReady() {
        if (areAssetsExtracted() && hasNativeExecutables()) {
            return true;
        }
        File usrDir = getUsrDir(context);
        if (!usrDir.exists() && !usrDir.mkdirs()) {
            Log.e(TAG, "Could not create runtime directory: " + usrDir.getAbsolutePath());
            return false;
        }
        try {
            unzipAsset(context.getAssets(), "calculix/runtime_data.zip", usrDir);
            SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
            prefs.edit().putString(KEY_RUNTIME_VERSION, RUNTIME_VERSION).apply();
            return hasNativeExecutables();
        } catch (IOException e) {
            Log.e(TAG, "Error extracting calculix runtime_data.zip: " + e.getMessage(), e);
            return false;
        }
    }

    public boolean areAssetsExtracted() {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String ver = prefs.getString(KEY_RUNTIME_VERSION, "");
        if (!RUNTIME_VERSION.equals(ver)) {
            return false;
        }
        return new File(getTclLibDir(context), "init.tcl").isFile()
                && new File(getDrawResourcesDir(context), "DrawPlugin").isFile();
    }

    private boolean hasNativeExecutables() {
        File nativeDir = new File(context.getApplicationInfo().nativeLibraryDir);
        File ccx = new File(nativeDir, "libccx_bin.so");
        File gmsh = new File(nativeDir, "libgmsh_bin.so");
        File draw = new File(nativeDir, "libDRAWEXE_bin.so");
        boolean ok = ccx.isFile() && gmsh.isFile() && draw.isFile();
        if (!ok) {
            Log.e(TAG, "Missing native binaries in " + nativeDir.getAbsolutePath()
                    + " (ccx=" + ccx.isFile() + ", gmsh=" + gmsh.isFile() + ", draw=" + draw.isFile() + ")");
        }
        return ok;
    }

    private static void unzipAsset(AssetManager am, String assetPath, File destDir) throws IOException {
        String destCanonical = destDir.getCanonicalPath() + File.separator;
        byte[] buffer = new byte[BUFFER_SIZE];
        try (InputStream raw = am.open(assetPath);
             ZipInputStream zis = new ZipInputStream(new BufferedInputStream(raw, BUFFER_SIZE))) {
            ZipEntry entry;
            while ((entry = zis.getNextEntry()) != null) {
                File outFile = new File(destDir, entry.getName());
                if (!outFile.getCanonicalPath().startsWith(destCanonical)) {
                    throw new IOException("Blocked zip-slip entry: " + entry.getName());
                }
                if (entry.isDirectory()) {
                    if (!outFile.exists() && !outFile.mkdirs()) {
                        throw new IOException("Failed to create dir: " + outFile);
                    }
                } else {
                    File parent = outFile.getParentFile();
                    if (parent != null && !parent.exists() && !parent.mkdirs()) {
                        throw new IOException("Failed to create parent dir: " + parent);
                    }
                    try (FileOutputStream fos = new FileOutputStream(outFile)) {
                        int read;
                        while ((read = zis.read(buffer)) != -1) {
                            fos.write(buffer, 0, read);
                        }
                    }
                }
                zis.closeEntry();
            }
        }
    }
}
