#include "omega_7z.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "sdk/7z.h"
#include "sdk/7zAlloc.h"
#include "sdk/7zCrc.h"
#include "sdk/7zFile.h"

#define INPUT_BUFFER 4096

/* Converts UTF-16 to UTF-8; returns the length written (without terminator). */
static size_t utf8_from_utf16(const UInt16 *in, size_t count, char *out) {
    size_t n = 0;
    for (size_t i = 0; i < count; i++) {
        uint32_t c = in[i];
        if (c >= 0xD800 && c < 0xDC00 && i + 1 < count && in[i + 1] >= 0xDC00 && in[i + 1] < 0xE000) {
            c = 0x10000 + ((c - 0xD800) << 10) + (in[++i] - 0xDC00);
        }
        if (c < 0x80) out[n++] = (char)c;
        else if (c < 0x800) { out[n++] = (char)(0xC0 | (c >> 6)); out[n++] = (char)(0x80 | (c & 0x3F)); }
        else if (c < 0x10000) { out[n++] = (char)(0xE0 | (c >> 12)); out[n++] = (char)(0x80 | ((c >> 6) & 0x3F)); out[n++] = (char)(0x80 | (c & 0x3F)); }
        else { out[n++] = (char)(0xF0 | (c >> 18)); out[n++] = (char)(0x80 | ((c >> 12) & 0x3F)); out[n++] = (char)(0x80 | ((c >> 6) & 0x3F)); out[n++] = (char)(0x80 | (c & 0x3F)); }
    }
    out[n] = 0;
    return n;
}

/* True when the file name's extension is one of the comma separated `extensions`. */
static int wanted(const char *name, const char *extensions) {
    const char *dot = strrchr(name, '.');
    if (!dot || !dot[1]) return 0;
    dot++;
    size_t len = strlen(dot);
    for (const char *p = extensions; *p;) {
        const char *end = strchr(p, ',');
        size_t n = end ? (size_t)(end - p) : strlen(p);
        if (n == len) {
            size_t i = 0;
            while (i < n && tolower((unsigned char)dot[i]) == p[i]) i++;
            if (i == n) return 1;
        }
        if (!end) break;
        p = end + 1;
    }
    return 0;
}

static int code_for(SRes res) {
    switch (res) {
    case SZ_ERROR_MEM: return OMEGA_7Z_MEMORY;
    case SZ_ERROR_UNSUPPORTED: return OMEGA_7Z_UNSUPPORTED;
    default: return OMEGA_7Z_CORRUPT;
    }
}

int omega_7z_extract(const char *archive_path, const char *dest_dir, const char *extensions,
                     uint64_t max_entry_bytes, uint64_t max_total_bytes,
                     void (*on_file)(const char *path, void *context), void *context) {
    ISzAlloc alloc = {SzAlloc, SzFree};
    CFileInStream stream;
    CLookToRead2 look;
    CSzArEx db;
    int result = 0;

    FileInStream_CreateVTable(&stream);
    stream.wres = 0;
    if (InFile_Open(&stream.file, archive_path)) return OMEGA_7Z_OPEN;
    LookToRead2_CreateVTable(&look, False);
    look.buf = (Byte *)ISzAlloc_Alloc(&alloc, INPUT_BUFFER);
    if (!look.buf) { File_Close(&stream.file); return OMEGA_7Z_MEMORY; }
    look.bufSize = INPUT_BUFFER;
    look.realStream = &stream.vt;
    LookToRead2_INIT(&look);

    CrcGenerateTable();
    SzArEx_Init(&db);
    SRes res = SzArEx_Open(&db, &look.vt, &alloc, &alloc);
    if (res != SZ_OK) {
        result = code_for(res);
        goto done;
    }

    /* Refuse archives that would unpack to too much before decoding anything. */
    uint64_t total = 0;
    for (UInt32 i = 0; i < db.NumFiles; i++) {
        if (SzArEx_IsDir(&db, i)) continue;
        uint64_t size = SzArEx_GetFileSize(&db, i);
        total += size;
        if (size > max_entry_bytes || total > max_total_bytes) { result = OMEGA_7Z_TOO_LARGE; goto done; }
    }

    UInt32 blockIndex = 0xFFFFFFFF;
    Byte *outBuffer = NULL;
    size_t outBufferSize = 0;
    UInt16 *wide = NULL;
    size_t wideCapacity = 0;
    int written = 0;

    for (UInt32 i = 0; i < db.NumFiles && result == 0; i++) {
        if (SzArEx_IsDir(&db, i)) continue;

        size_t units = SzArEx_GetFileNameUtf16(&db, i, NULL);
        if (units > wideCapacity) {
            UInt16 *grown = (UInt16 *)realloc(wide, units * sizeof(UInt16));
            if (!grown) { result = OMEGA_7Z_MEMORY; break; }
            wide = grown;
            wideCapacity = units;
        }
        SzArEx_GetFileNameUtf16(&db, i, wide);
        char *name = (char *)malloc(units * 4 + 1);
        if (!name) { result = OMEGA_7Z_MEMORY; break; }
        utf8_from_utf16(wide, units ? units - 1 : 0, name);

        /* Flatten to the last path component, so nothing can escape dest_dir. */
        const char *base = name;
        for (const char *c = name; *c; c++) if (*c == '/' || *c == '\\') base = c + 1;
        int skip = !*base || base[0] == '.' || strncmp(name, "__MACOSX", 8) == 0 || !wanted(base, extensions);

        if (!skip) {
            size_t offset = 0, processed = 0;
            res = SzArEx_Extract(&db, &look.vt, i, &blockIndex, &outBuffer, &outBufferSize,
                                 &offset, &processed, &alloc, &alloc);
            if (res != SZ_OK) {
                result = code_for(res);
            } else {
                size_t pathLength = strlen(dest_dir) + strlen(base) + 2;
                char *path = (char *)malloc(pathLength);
                if (!path) {
                    result = OMEGA_7Z_MEMORY;
                } else {
                    snprintf(path, pathLength, "%s/%s", dest_dir, base);
                    FILE *existing = fopen(path, "rb");
                    if (existing) {
                        fclose(existing);
                    } else {
                        FILE *out = fopen(path, "wb");
                        if (!out || fwrite(outBuffer + offset, 1, processed, out) != processed) result = OMEGA_7Z_WRITE;
                        if (out) fclose(out);
                        if (result == 0) { written++; if (on_file) on_file(path, context); }
                    }
                    free(path);
                }
            }
        }
        free(name);
    }
    free(wide);
    ISzAlloc_Free(&alloc, outBuffer);
    if (result == 0) result = written;

done:
    SzArEx_Free(&db, &alloc);
    ISzAlloc_Free(&alloc, look.buf);
    File_Close(&stream.file);
    return result;
}
