package com.jianzhang.ledger;

import net.lingala.zip4j.ZipFile;
import net.lingala.zip4j.exception.ZipException;
import net.lingala.zip4j.model.FileHeader;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.zip.ZipInputStream;

final class BillImportFiles {
    private static final int MAX_BYTES = 16 * 1024 * 1024;

    private BillImportFiles() {}

    static final class ReadError extends IOException {
        final String code;
        ReadError(String code, String message) {
            super(message);
            this.code = code;
        }
    }

    static List<Map<String, Object>> read(File cache, String path, String password) throws IOException {
        if (path == null) throw new IOException();
        File file = new File(path).getCanonicalFile();
        if (!file.getPath().startsWith(cache.getCanonicalPath() + File.separator)) throw new IOException();
        if (file.length() > MAX_BYTES) throw sizeError();
        String name = file.getName().toLowerCase(Locale.ROOT);
        if (!name.endsWith(".zip")) {
            try (InputStream stream = new FileInputStream(file)) {
                return java.util.Collections.singletonList(document(name, readBounded(stream, MAX_BYTES)));
            }
        }

        List<Map<String, Object>> documents = new ArrayList<>();
        char[] secret = password == null ? null : password.toCharArray();
        try (ZipFile zip = new ZipFile(file, secret)) {
            int remaining = MAX_BYTES;
            for (FileHeader header : zip.getFileHeaders()) {
                String entry = header.getFileName().replace('\\', '/').toLowerCase(Locale.ROOT);
                if (header.isDirectory() || entry.startsWith("__macosx/")
                    || (!entry.endsWith(".csv") && !entry.endsWith(".xlsx"))) continue;
                if (documents.size() >= 16 || header.getUncompressedSize() > remaining) throw sizeError();
                if (header.isEncrypted() && (secret == null || secret.length == 0)) {
                    throw new ReadError("zipPassword", "请输入账单压缩包的解压密码");
                }
                try (InputStream stream = zip.getInputStream(header)) {
                    byte[] bytes = readBounded(stream, remaining);
                    remaining -= bytes.length;
                    documents.add(document(entry, bytes));
                } catch (ZipException error) {
                    if (header.isEncrypted()) throw new ReadError("zipPassword", "密码不正确或加密账单已损坏");
                    throw error;
                }
            }
        } finally {
            if (secret != null) Arrays.fill(secret, '\0');
        }
        if (documents.isEmpty()) throw new ReadError("billFile", "压缩包里没有 CSV 或 XLSX 账单");
        return documents;
    }

    private static Map<String, Object> document(String name, byte[] bytes) throws IOException {
        Map<String, Object> result = new HashMap<>();
        if (name.endsWith(".csv")) {
            result.put("csv", csvText(bytes));
        } else if (name.endsWith(".xlsx")) {
            checkWorkbookSize(bytes);
            result.put("xlsx", bytes);
        } else {
            throw new ReadError("billFile", "请选择 CSV、XLSX 或 ZIP 账单");
        }
        return result;
    }

    private static String csvText(byte[] bytes) throws IOException {
        if (bytes.length >= 2 && ((bytes[0] == (byte) 0xff && bytes[1] == (byte) 0xfe)
            || (bytes[0] == (byte) 0xfe && bytes[1] == (byte) 0xff))) {
            return StandardCharsets.UTF_16.newDecoder().decode(ByteBuffer.wrap(bytes)).toString();
        }
        try {
            return StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString();
        } catch (CharacterCodingException ignored) {
            return Charset.forName("GB18030").newDecoder().decode(ByteBuffer.wrap(bytes)).toString();
        }
    }

    private static void checkWorkbookSize(byte[] bytes) throws IOException {
        int remaining = 32 * 1024 * 1024;
        int parts = 0;
        boolean types = false;
        byte[] buffer = new byte[8192];
        try (ZipInputStream workbook = new ZipInputStream(new ByteArrayInputStream(bytes))) {
            java.util.zip.ZipEntry entry;
            while ((entry = workbook.getNextEntry()) != null) {
                types |= "[Content_Types].xml".equals(entry.getName());
                if (++parts > 256) throw sizeError();
                int count;
                while ((count = workbook.read(buffer)) != -1) {
                    remaining -= count;
                    if (remaining < 0) throw sizeError();
                }
            }
        }
        if (!types) throw new ReadError("billFile", "无法识别这份 XLSX 账单");
    }

    private static byte[] readBounded(InputStream stream, int remaining) throws IOException {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[8192];
        int count;
        while ((count = stream.read(buffer)) != -1) {
            remaining -= count;
            if (remaining < 0) throw sizeError();
            output.write(buffer, 0, count);
        }
        return output.toByteArray();
    }

    private static ReadError sizeError() {
        return new ReadError("billFile", "账单文件过大，请按较短的日期范围重新导出");
    }
}
