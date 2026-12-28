#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* Minimal libretro host. One core and one game at a time.
 * All calls except omega_audio_read must come from the same thread. */

bool omega_open(const char *core_path, const char *system_dir, const char *save_dir);
bool omega_load_game(const char *rom_path);
void omega_run_frame(void);
void omega_close(void);

/* Latest video frame, RGB565. NULL before the first frame. */
const uint16_t *omega_frame(unsigned *width, unsigned *height, size_t *pitch);
double omega_fps(void);
double omega_sample_rate(void);

/* Bitmask indexed by RETRO_DEVICE_ID_JOYPAD_*. */
void omega_set_buttons(uint16_t mask);

/* Reads interleaved stereo frames; safe from the audio thread. Returns frames read. */
size_t omega_audio_read(int16_t *out, size_t frames);

/* Battery-backed cartridge RAM. */
void *omega_sram(size_t *size);
