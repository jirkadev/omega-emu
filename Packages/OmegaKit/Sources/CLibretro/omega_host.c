#include "omega_host.h"
#include "libretro.h"
#include <dlfcn.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#define RING_FRAMES 4096u /* power of two */

static struct {
    void *handle;
    bool loaded;
    void (*init)(void);
    void (*deinit)(void);
    void (*run)(void);
    bool (*load_game)(const struct retro_game_info *);
    void (*unload_game)(void);
    void (*get_av_info)(struct retro_system_av_info *);
    void *(*get_memory_data)(unsigned);
    size_t (*get_memory_size)(unsigned);
} core;

static char system_path[1024], save_path[1024];
static uint16_t *frame;
static size_t frame_capacity, frame_pitch;
static unsigned frame_width, frame_height;
static struct retro_system_av_info av;
static uint16_t buttons;
static int16_t ring[RING_FRAMES * 2];
static _Atomic size_t ring_head, ring_tail;

static bool environment(unsigned cmd, void *data) {
    switch (cmd) {
    case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT:
        return *(const enum retro_pixel_format *)data == RETRO_PIXEL_FORMAT_RGB565;
    case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
        *(const char **)data = system_path;
        return true;
    case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
        *(const char **)data = save_path;
        return true;
    case RETRO_ENVIRONMENT_GET_CAN_DUPE:
        *(bool *)data = true;
        return true;
    default:
        return false;
    }
}

static void video(const void *data, unsigned width, unsigned height, size_t pitch) {
    if (!data) return; /* duplicated frame */
    size_t bytes = pitch * height;
    if (bytes > frame_capacity) {
        uint16_t *grown = realloc(frame, bytes);
        if (!grown) return;
        frame = grown;
        frame_capacity = bytes;
    }
    memcpy(frame, data, bytes);
    frame_width = width;
    frame_height = height;
    frame_pitch = pitch;
}

static size_t audio_batch(const int16_t *data, size_t frames) {
    size_t head = atomic_load_explicit(&ring_head, memory_order_relaxed);
    size_t tail = atomic_load_explicit(&ring_tail, memory_order_acquire);
    for (size_t i = 0; i < frames && head - tail < RING_FRAMES; i++, head++)
        memcpy(&ring[(head % RING_FRAMES) * 2], &data[i * 2], 2 * sizeof(int16_t));
    atomic_store_explicit(&ring_head, head, memory_order_release);
    return frames;
}

static void audio_sample(int16_t left, int16_t right) {
    int16_t pair[2] = {left, right};
    audio_batch(pair, 1);
}

size_t omega_audio_read(int16_t *out, size_t frames) {
    size_t tail = atomic_load_explicit(&ring_tail, memory_order_relaxed);
    size_t head = atomic_load_explicit(&ring_head, memory_order_acquire);
    size_t n = 0;
    for (; n < frames && tail != head; n++, tail++)
        memcpy(&out[n * 2], &ring[(tail % RING_FRAMES) * 2], 2 * sizeof(int16_t));
    atomic_store_explicit(&ring_tail, tail, memory_order_release);
    return n;
}

static void input_poll(void) {}

static int16_t input_state(unsigned port, unsigned device, unsigned index, unsigned id) {
    (void)index;
    if (port != 0 || device != RETRO_DEVICE_JOYPAD || id > 15) return 0;
    return (buttons >> id) & 1;
}

void omega_set_buttons(uint16_t mask) { buttons = mask; }

#define LOAD(field, name) \
    if (!(*(void **)&core.field = dlsym(core.handle, name))) goto fail
#define SETTER(name, type, callback)                          \
    do {                                                      \
        void (*set)(type);                                    \
        if (!(*(void **)&set = dlsym(core.handle, name))) goto fail; \
        set(callback);                                        \
    } while (0)

bool omega_open(const char *core_path, const char *system_dir, const char *save_dir) {
    omega_close();
    core.handle = dlopen(core_path, RTLD_NOW | RTLD_LOCAL);
    if (!core.handle) return false;
    strlcpy(system_path, system_dir, sizeof system_path);
    strlcpy(save_path, save_dir, sizeof save_path);
    LOAD(init, "retro_init");
    LOAD(deinit, "retro_deinit");
    LOAD(run, "retro_run");
    LOAD(load_game, "retro_load_game");
    LOAD(unload_game, "retro_unload_game");
    LOAD(get_av_info, "retro_get_system_av_info");
    LOAD(get_memory_data, "retro_get_memory_data");
    LOAD(get_memory_size, "retro_get_memory_size");
    SETTER("retro_set_environment", retro_environment_t, environment);
    SETTER("retro_set_video_refresh", retro_video_refresh_t, video);
    SETTER("retro_set_audio_sample", retro_audio_sample_t, audio_sample);
    SETTER("retro_set_audio_sample_batch", retro_audio_sample_batch_t, audio_batch);
    SETTER("retro_set_input_poll", retro_input_poll_t, input_poll);
    SETTER("retro_set_input_state", retro_input_state_t, input_state);
    core.init();
    return true;
fail:
    dlclose(core.handle);
    memset(&core, 0, sizeof core);
    return false;
}

bool omega_load_game(const char *rom_path) {
    if (!core.handle || core.loaded) return false;
    struct retro_game_info info = {.path = rom_path};
    if (!core.load_game(&info)) return false;
    core.get_av_info(&av);
    core.loaded = true;
    return true;
}

void omega_run_frame(void) {
    if (core.loaded) core.run();
}

void omega_close(void) {
    if (!core.handle) return;
    if (core.loaded) core.unload_game();
    core.deinit();
    dlclose(core.handle);
    memset(&core, 0, sizeof core);
    free(frame);
    frame = NULL;
    frame_capacity = frame_pitch = 0;
    frame_width = frame_height = 0;
    buttons = 0;
    atomic_store(&ring_head, 0);
    atomic_store(&ring_tail, 0);
}

const uint16_t *omega_frame(unsigned *width, unsigned *height, size_t *pitch) {
    *width = frame_width;
    *height = frame_height;
    *pitch = frame_pitch;
    return frame;
}

double omega_fps(void) { return av.timing.fps; }
double omega_sample_rate(void) { return av.timing.sample_rate; }

void *omega_sram(size_t *size) {
    *size = core.loaded ? core.get_memory_size(RETRO_MEMORY_SAVE_RAM) : 0;
    return core.loaded ? core.get_memory_data(RETRO_MEMORY_SAVE_RAM) : NULL;
}
