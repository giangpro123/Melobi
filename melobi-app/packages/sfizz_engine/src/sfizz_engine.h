// Small C interface between Dart and sfizz.
//
// sfizz requires note and controller events to arrive on the audio thread.
// Dart cannot run there, so these functions queue events and the audio
// callback hands them to sfizz. All functions are safe to call from Dart.
#ifndef SFIZZ_ENGINE_H
#define SFIZZ_ENGINE_H

#include <stdint.h>

#define SFE_API __attribute__((visibility("default"))) __attribute__((used))
#define SFE_SLOTS 8

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
  int32_t sample_rate;
  int32_t period_frames;   // frames per device callback
  int32_t running;
  int32_t active_voices;
  int64_t frames_rendered;
  int64_t late_callbacks;  // callbacks that took longer than their deadline
  int64_t dropped_events;  // events lost because the queue was full
  float peak;              // highest output level since the last call
  float load;              // worst render time / deadline since the last call
} sfe_stats;

// sample_rate 0 picks the best rate for the device. Returns 0 on success.
SFE_API int32_t sfe_open(int32_t sample_rate);
// Opens without an audio device; pull audio with sfe_render.
SFE_API int32_t sfe_open_offline(int32_t sample_rate);
SFE_API int32_t sfe_start(void);
SFE_API int32_t sfe_stop(void);
SFE_API void sfe_close(void);

// Blocks while loading, so call it off the UI isolate. The old instrument
// keeps playing until the new one is ready. Returns the region count, or < 0.
SFE_API int32_t sfe_load(int32_t slot, const char* sfz_path);
SFE_API void sfe_unload(int32_t slot);
SFE_API int32_t sfe_preloaded_samples(int32_t slot);
// Copies opcodes sfizz ignored into buffer; returns the full length.
SFE_API int32_t sfe_unknown_opcodes(int32_t slot, char* buffer, int32_t size);

SFE_API void sfe_note_on(int32_t slot, int32_t note, int32_t velocity);
SFE_API void sfe_note_off(int32_t slot, int32_t note);
SFE_API void sfe_all_off(int32_t slot);
// -1..1 across the bend range set in the .sfz file.
SFE_API void sfe_bend(int32_t slot, float amount);
SFE_API void sfe_cc(int32_t slot, int32_t cc, float value);
// Linear gains, smoothed over about 30 ms as in the Max patch.
SFE_API void sfe_gain(int32_t slot, float gain);
SFE_API void sfe_master(float gain);

SFE_API void sfe_get_stats(sfe_stats* out);
// Offline only: renders interleaved stereo. Returns frames written.
SFE_API int32_t sfe_render(float* out, int32_t frames);

#ifdef __cplusplus
}
#endif
#endif
