#include "sfizz_engine.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstring>
#include <memory>
#include <mutex>

#include <sfizz.h>

#include "miniaudio_config.h"

namespace {

constexpr int kBlock = 256;
constexpr uint32_t kQueueSize = 2048;  // power of two
constexpr float kCeiling = 0.966f;     // -0.3 dB, as in the Max limiter

enum class Op : uint8_t { noteOn, noteOff, allOff, bend, cc, gain, master };

struct Event {
  Op op;
  int8_t slot;
  int16_t a;
  float value;
};

struct SynthDeleter {
  void operator()(sfizz_synth_t* s) const { sfizz_free(s); }
};
using Synth = std::unique_ptr<sfizz_synth_t, SynthDeleter>;

// Events for a slot whose lock the audio thread could not take this block
// (a load, unload or diagnostic held it). Kept in order and applied first
// next block, so a note-off is never lost.
constexpr int kPending = 256;

struct Slot {
  std::mutex mutex;  // the audio thread only ever try_locks it
  Synth synth;
  float gain = 1.0f;
  float target = 1.0f;
  std::array<Event, kPending> pending;  // audio thread only
  int pendingCount = 0;
};

struct Engine {
  std::array<Slot, SFE_SLOTS> slots;

  std::array<Event, kQueueSize> queue;
  std::atomic<uint32_t> head{0};
  std::atomic<uint32_t> tail{0};
  std::mutex producers;

  ma_context context{};
  ma_device device{};
  bool hasDevice = false;
  std::atomic<bool> open{false};
  std::atomic<bool> running{false};
  int sampleRate = 48000;
  int period = 0;

  float master = 1.0f;
  float masterTarget = 1.0f;
  float limiter = 1.0f;
  float smooth = 0.001f;
  float release = 0.0001f;

  std::atomic<int64_t> frames{0};
  std::atomic<int64_t> late{0};
  std::atomic<int64_t> dropped{0};
  std::atomic<int32_t> voices{0};
  std::atomic<float> peak{0.0f};
  std::atomic<float> load{0.0f};

  float left[kBlock];
  float right[kBlock];
};

Engine g;
std::mutex lifecycle;

bool validSlot(int slot) { return slot >= 0 && slot < SFE_SLOTS; }

void push(Event e) {
  std::lock_guard<std::mutex> lock(g.producers);
  const uint32_t h = g.head.load(std::memory_order_relaxed);
  if (h - g.tail.load(std::memory_order_acquire) >= kQueueSize) {
    g.dropped.fetch_add(1, std::memory_order_relaxed);
    return;
  }
  g.queue[h & (kQueueSize - 1)] = e;
  g.head.store(h + 1, std::memory_order_release);
}

void pushSlot(Op op, int slot, int a, float value) {
  if (validSlot(slot)) {
    push({op, static_cast<int8_t>(slot), static_cast<int16_t>(a), value});
  }
}

void raise(std::atomic<float>& target, float value) {
  float old = target.load(std::memory_order_relaxed);
  while (value > old &&
         !target.compare_exchange_weak(old, value, std::memory_order_relaxed)) {
  }
}

void apply(const Event& e, sfizz_synth_t* s) {
  switch (e.op) {
    case Op::noteOn:
      sfizz_send_note_on(s, 0, e.a, static_cast<int>(e.value));
      break;
    case Op::noteOff:
      sfizz_send_note_off(s, 0, e.a, 0);
      break;
    case Op::allOff:
      sfizz_all_sound_off(s);
      break;
    case Op::bend:
      sfizz_send_hd_pitch_wheel(s, 0, e.value);
      break;
    case Op::cc:
      sfizz_send_hdcc(s, 0, e.a, e.value);
      break;
    default:
      break;
  }
}

// Audio thread. No allocation, no blocking locks.
void renderBlock(float* out, int n) {
  std::array<std::unique_lock<std::mutex>, SFE_SLOTS> locks;
  for (int i = 0; i < SFE_SLOTS; ++i) {
    locks[i] = std::unique_lock<std::mutex>(g.slots[i].mutex, std::try_to_lock);
  }

  // Events held back last block go first, in their original order.
  for (int i = 0; i < SFE_SLOTS; ++i) {
    Slot& slot = g.slots[i];
    if (slot.pendingCount == 0 || !locks[i].owns_lock()) continue;
    if (slot.synth) {
      for (int k = 0; k < slot.pendingCount; ++k) apply(slot.pending[k], slot.synth.get());
    }
    slot.pendingCount = 0;
  }

  uint32_t t = g.tail.load(std::memory_order_relaxed);
  const uint32_t h = g.head.load(std::memory_order_acquire);
  for (; t != h; ++t) {
    const Event& e = g.queue[t & (kQueueSize - 1)];
    if (e.op == Op::master) {
      g.masterTarget = e.value;
      continue;
    }
    Slot& slot = g.slots[e.slot];
    if (e.op == Op::gain) {
      slot.target = e.value;
    } else if (!locks[e.slot].owns_lock() || slot.pendingCount > 0) {
      // Busy slot (or older events still waiting): keep it for next block.
      if (slot.pendingCount < kPending) {
        slot.pending[slot.pendingCount++] = e;
      } else {
        g.dropped.fetch_add(1, std::memory_order_relaxed);
      }
    } else if (slot.synth) {
      apply(e, slot.synth.get());
    }
  }
  g.tail.store(t, std::memory_order_release);

  std::memset(out, 0, sizeof(float) * 2 * n);
  int voices = 0;
  for (int i = 0; i < SFE_SLOTS; ++i) {
    Slot& slot = g.slots[i];
    if (!locks[i].owns_lock() || !slot.synth) continue;
    float* channels[2] = {g.left, g.right};
    sfizz_render_block(slot.synth.get(), channels, 2, n);
    voices += sfizz_get_num_active_voices(slot.synth.get());
    for (int f = 0; f < n; ++f) {
      slot.gain += (slot.target - slot.gain) * g.smooth;
      out[2 * f] += g.left[f] * slot.gain;
      out[2 * f + 1] += g.right[f] * slot.gain;
    }
  }
  g.voices.store(voices, std::memory_order_relaxed);

  float peak = 0.0f;
  for (int f = 0; f < n; ++f) {
    g.master += (g.masterTarget - g.master) * g.smooth;
    const float l = out[2 * f] * g.master;
    const float r = out[2 * f + 1] * g.master;
    const float level = std::max(std::fabs(l), std::fabs(r));
    const float wanted = level > kCeiling ? kCeiling / level : 1.0f;
    g.limiter = wanted < g.limiter
                    ? wanted
                    : g.limiter + (wanted - g.limiter) * g.release;
    out[2 * f] = l * g.limiter;
    out[2 * f + 1] = r * g.limiter;
    peak = std::max(peak, level * g.limiter);
  }
  raise(g.peak, peak);
  g.frames.fetch_add(n, std::memory_order_relaxed);
}

void render(float* out, int frames) {
  while (frames > 0) {
    const int n = std::min(frames, kBlock);
    renderBlock(out, n);
    out += 2 * n;
    frames -= n;
  }
}

void onAudio(ma_device*, void* out, const void*, ma_uint32 frames) {
  const auto start = std::chrono::steady_clock::now();
  render(static_cast<float*>(out), static_cast<int>(frames));
  const std::chrono::duration<float> took =
      std::chrono::steady_clock::now() - start;
  const float load = took.count() * g.sampleRate / frames;
  raise(g.load, load);
  if (load > 1.0f) g.late.fetch_add(1, std::memory_order_relaxed);
}

void prepare(int sampleRate) {
  g.sampleRate = sampleRate;
  g.smooth = 1.0f - std::exp(-1.0f / (0.010f * sampleRate));
  g.release = 1.0f - std::exp(-1.0f / (0.150f * sampleRate));
  g.master = g.masterTarget = g.limiter = 1.0f;
  g.tail.store(g.head.load());
  g.frames = 0;
  g.late = 0;
  g.dropped = 0;
  for (Slot& slot : g.slots) {
    slot.gain = slot.target = 1.0f;
    slot.pendingCount = 0;
  }
  g.open = true;
}

// iOS stops the device when the audio session is interrupted (a call, an
// alarm, Siri) and only tells us when it ends. Start again if the app still
// wants sound; otherwise the app would stay silent until relaunched.
void onNotify(const ma_device_notification* n) {
  if (n->type == ma_device_notification_type_interruption_ended &&
      g.running.load()) {
    ma_device_start(n->pDevice);
  }
}

}  // namespace

int32_t sfe_open(int32_t sample_rate) {
  std::lock_guard<std::mutex> lock(lifecycle);
  if (g.open) return -1;
  ma_device_config config = ma_device_config_init(ma_device_type_playback);
  config.playback.format = ma_format_f32;
  config.playback.channels = 2;
  config.sampleRate = static_cast<ma_uint32>(sample_rate);
  config.performanceProfile = ma_performance_profile_low_latency;
  config.dataCallback = onAudio;
  config.notificationCallback = onNotify;
  config.aaudio.usage = ma_aaudio_usage_game;
  config.aaudio.contentType = ma_aaudio_content_type_music;
#if defined(__APPLE__)
  if (sample_rate == 0) config.sampleRate = 48000;
#endif
  ma_context_config context = ma_context_config_init();
  // The default asks iOS for microphone access, which also drops Bluetooth
  // headphones to phone-call quality. This app only plays.
  context.coreaudio.sessionCategory = ma_ios_session_category_playback;
  ma_result result = ma_context_init(nullptr, 0, &context, &g.context);
  if (result != MA_SUCCESS) return static_cast<int32_t>(result);
  result = ma_device_init(&g.context, &config, &g.device);
  if (result != MA_SUCCESS) {
    ma_context_uninit(&g.context);
    return static_cast<int32_t>(result);
  }
  g.hasDevice = true;
  g.period = static_cast<int>(g.device.playback.internalPeriodSizeInFrames);
  prepare(static_cast<int>(g.device.sampleRate));
  return 0;
}

int32_t sfe_open_offline(int32_t sample_rate) {
  std::lock_guard<std::mutex> lock(lifecycle);
  if (g.open || sample_rate <= 0) return -1;
  g.period = kBlock;
  prepare(sample_rate);
  return 0;
}

int32_t sfe_start(void) {
  std::lock_guard<std::mutex> lock(lifecycle);
  if (!g.hasDevice) return -1;
  const ma_result result = ma_device_start(&g.device);
  g.running = result == MA_SUCCESS;
  return static_cast<int32_t>(result);
}

int32_t sfe_stop(void) {
  std::lock_guard<std::mutex> lock(lifecycle);
  if (!g.hasDevice) return -1;
  g.running = false;
  return static_cast<int32_t>(ma_device_stop(&g.device));
}

void sfe_close(void) {
  std::lock_guard<std::mutex> lock(lifecycle);
  if (!g.open) return;
  if (g.hasDevice) {
    ma_device_uninit(&g.device);
    ma_context_uninit(&g.context);
  }
  g.hasDevice = false;
  g.running = false;
  for (int i = 0; i < SFE_SLOTS; ++i) sfe_unload(i);
  g.open = false;
}

int32_t sfe_load(int32_t slot, const char* sfz_path) {
  if (!g.open || !validSlot(slot) || sfz_path == nullptr) return -1;
  Synth synth(sfizz_create_synth());
  if (!synth) return -2;
  sfizz_set_sample_rate(synth.get(), static_cast<float>(g.sampleRate));
  sfizz_set_samples_per_block(synth.get(), kBlock);
  // Match the Max patch: sfizz 1.2.3 levels, and the 64 voices and 0 dB volume
  // stored in its presets. Legacy levels must be set before loading.
  sfizz_set_legacy_levels(synth.get(), true);
  sfizz_set_volume(synth.get(), 0.0f);
  sfizz_set_num_voices(synth.get(), 64);
  if (!sfizz_load_file(synth.get(), sfz_path)) return -3;
  if (!g.hasDevice) sfizz_enable_freewheeling(synth.get());
  const int regions = sfizz_get_num_regions(synth.get());
  {
    std::lock_guard<std::mutex> lock(g.slots[slot].mutex);
    g.slots[slot].synth.swap(synth);
  }
  return regions;  // the previous synth is freed here, off the audio thread
}

void sfe_unload(int32_t slot) {
  if (!validSlot(slot)) return;
  Synth old;
  std::lock_guard<std::mutex> lock(g.slots[slot].mutex);
  old.swap(g.slots[slot].synth);
}

int32_t sfe_preloaded_samples(int32_t slot) {
  if (!validSlot(slot)) return -1;
  std::lock_guard<std::mutex> lock(g.slots[slot].mutex);
  Synth& s = g.slots[slot].synth;
  return s ? static_cast<int32_t>(sfizz_get_num_preloaded_samples(s.get())) : 0;
}

int32_t sfe_unknown_opcodes(int32_t slot, char* buffer, int32_t size) {
  if (!validSlot(slot) || buffer == nullptr || size <= 0) return -1;
  buffer[0] = '\0';
  std::lock_guard<std::mutex> lock(g.slots[slot].mutex);
  Synth& s = g.slots[slot].synth;
  if (!s) return 0;
  char* text = sfizz_get_unknown_opcodes(s.get());
  if (text == nullptr) return 0;
  const int32_t length = static_cast<int32_t>(std::strlen(text));
  std::strncpy(buffer, text, size - 1);
  buffer[size - 1] = '\0';
  sfizz_free_memory(text);
  return length;
}

void sfe_note_on(int32_t slot, int32_t note, int32_t velocity) {
  if (note < 0 || note > 127) return;
  if (velocity <= 0) return sfe_note_off(slot, note);
  pushSlot(Op::noteOn, slot, note,
           static_cast<float>(std::min(velocity, 127)));
}
void sfe_note_off(int32_t slot, int32_t note) {
  if (note >= 0 && note <= 127) pushSlot(Op::noteOff, slot, note, 0.0f);
}
void sfe_all_off(int32_t slot) { pushSlot(Op::allOff, slot, 0, 0.0f); }
void sfe_bend(int32_t slot, float amount) {
  pushSlot(Op::bend, slot, 0, std::clamp(amount, -1.0f, 1.0f));
}
void sfe_cc(int32_t slot, int32_t cc, float value) {
  if (cc >= 0 && cc < 512) {
    pushSlot(Op::cc, slot, cc, std::clamp(value, 0.0f, 1.0f));
  }
}
void sfe_gain(int32_t slot, float gain) {
  pushSlot(Op::gain, slot, 0, std::clamp(gain, 0.0f, 4.0f));
}
void sfe_master(float gain) {
  push({Op::master, 0, 0, std::clamp(gain, 0.0f, 4.0f)});
}

void sfe_get_stats(sfe_stats* out) {
  if (out == nullptr) return;
  out->sample_rate = g.sampleRate;
  out->period_frames = g.period;
  out->running = g.running ? 1 : 0;
  out->active_voices = g.voices;
  out->frames_rendered = g.frames;
  out->late_callbacks = g.late;
  out->dropped_events = g.dropped;
  out->peak = g.peak.exchange(0.0f);
  out->load = g.load.exchange(0.0f);
}

int32_t sfe_render(float* out, int32_t frames) {
  if (!g.open || g.hasDevice || out == nullptr || frames <= 0) return -1;
  render(out, frames);
  return frames;
}
