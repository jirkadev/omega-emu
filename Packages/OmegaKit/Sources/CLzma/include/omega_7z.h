#ifndef OMEGA_7Z_H
#define OMEGA_7Z_H

#include <stdint.h>

/* Result codes of omega_7z_extract (negative on failure). */
enum {
    OMEGA_7Z_OPEN = -1,        /* cannot open the file */
    OMEGA_7Z_CORRUPT = -2,     /* not a 7z archive or damaged */
    OMEGA_7Z_TOO_LARGE = -3,   /* declared sizes exceed the limits */
    OMEGA_7Z_UNSUPPORTED = -4, /* encrypted or unknown method */
    OMEGA_7Z_WRITE = -5,       /* cannot write an output file */
    OMEGA_7Z_MEMORY = -6
};

/* Extracts files whose extension is in the comma separated list `extensions` (lower case, no dots)
   into `dest_dir`, flattening paths to the last component. Existing files are left alone.
   `on_file` is called with the path of each file written. Returns the number written or a negative code. */
int omega_7z_extract(const char *archive_path, const char *dest_dir, const char *extensions,
                     uint64_t max_entry_bytes, uint64_t max_total_bytes,
                     void (*on_file)(const char *path, void *context), void *context);

#endif
