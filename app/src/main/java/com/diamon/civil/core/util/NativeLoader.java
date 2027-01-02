package com.diamon.civil.core.util;

import android.util.Log;

import java.io.File;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

/**
 * Carga bibliotecas nativas Android NDK r30 con nombres SONAME sin versión
 * directamente desde nativeLibraryDir (W^X, sin symlinks de Termux).
 */
public class NativeLoader {
    private static final String TAG = "NativeLoader";
    private static final Set<String> LOADED_LIBRARIES = new HashSet<>();
    private static final Map<String, String> LOAD_FAILURES = new HashMap<>();

    public static void setFilesDir(File filesDir) {
        // Conservado por compatibilidad; las bibliotecas nativas se cargan desde nativeLibraryDir.
    }

    public static synchronized boolean loadLibrary(String libName) {
        if (LOADED_LIBRARIES.contains(libName)) {
            return true;
        }
        try {
            Log.d(TAG, "Loading native library: " + libName);
            System.loadLibrary(libName);
            LOADED_LIBRARIES.add(libName);
            LOAD_FAILURES.remove(libName);
            return true;
        } catch (Throwable t) {
            String detail = t.getMessage() == null ? t.getClass().getSimpleName() : t.getMessage();
            LOAD_FAILURES.put(libName, detail);
            Log.e(TAG, "CRITICAL FAILURE: Could not load " + libName + ": " + detail);
            return false;
        }
    }

    /** Loads a mandatory JNI dependency or fails before any native method is invoked. */
    public static void loadRequiredLibrary(String libName) {
        if (!loadLibrary(libName)) {
            String detail = LOAD_FAILURES.get(libName);
            throw new UnsatisfiedLinkError("Could not load " + libName +
                    (detail == null ? "" : ": " + detail));
        }
    }
}
