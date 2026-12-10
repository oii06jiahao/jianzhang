package com.jianzhang.ledger;

import android.util.AtomicFile;

import java.io.File;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

final class LedgerFiles {
    private static final Object LOCK = new Object();
    private final AtomicFile book;
    private final AtomicFile prefs;

    LedgerFiles(File directory) {
        book = new AtomicFile(new File(directory, "jianzhang-v1.json"));
        prefs = new AtomicFile(new File(directory, "jianzhang-prefs-v1.json"));
    }

    String readBook() { return read(book, "null"); }
    String readPrefs() { return read(prefs, ""); }
    boolean writeBook(String value) { return write(book, value); }
    boolean writePrefs(String value) { return write(prefs, value); }

    boolean replaceBook(String previous, String value) {
        synchronized (LOCK) {
            return readBook().equals(previous) && writeBook(value);
        }
    }

    private static String read(AtomicFile file, String failure) {
        synchronized (LOCK) {
            try {
                return new String(file.readFully(), StandardCharsets.UTF_8);
            } catch (FileNotFoundException error) {
                return file.getBaseFile().exists() ? failure : "";
            } catch (IOException error) {
                return failure;
            }
        }
    }

    private static boolean write(AtomicFile file, String value) {
        synchronized (LOCK) {
            FileOutputStream output = null;
            try {
                output = file.startWrite();
                output.write(value.getBytes(StandardCharsets.UTF_8));
                file.finishWrite(output);
                return true;
            } catch (IOException error) {
                if (output != null) file.failWrite(output);
                return false;
            }
        }
    }
}
