package com.jianzhang.ledger;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;

/** Reads an exported ledger backup, bounded so a bad picker result cannot
 * exhaust memory. */
final class BackupFiles {
    private static final int MAX_BACKUP_BYTES = 64 * 1024 * 1024;

    private BackupFiles() {}

    static String read(InputStream input) throws IOException {
        if (input == null) throw new IOException();
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[16384];
        for (int length = input.read(buffer); length != -1; length = input.read(buffer)) {
            if (output.size() > MAX_BACKUP_BYTES - length) throw new IOException();
            output.write(buffer, 0, length);
        }
        return new String(output.toByteArray(), StandardCharsets.UTF_8);
    }
}