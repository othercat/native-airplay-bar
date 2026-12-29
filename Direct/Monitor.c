// SPDX-License-Identifier: GPL-3.0-only
#include "Monitor.h"
#include <CoreAudio/HostTime.h>
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

// Single producer and one real-time reader. Store complete stereo frames
// atomically, even across a wrap after a long device stall.
#define CAPACITY (1u << 20)
#define PAUSED INT64_MIN
struct Monitor {
    unsigned rate;
    _Atomic int64_t intercept;
    _Atomic uint64_t end, rendered, misses;
    _Atomic uint32_t pcm[CAPACITY];
};

Monitor *monitor_create(unsigned rate) {
    Monitor *m = calloc(1,sizeof(*m));
    if (!m) return NULL;
    m->rate = rate;
    atomic_init(&m->intercept, PAUSED);
    // The WAVE stream starts with exactly one second of silence.
    atomic_init(&m->end, rate);
    atomic_init(&m->rendered, 0);
    atomic_init(&m->misses, 0);
    for (unsigned i=0;i<CAPACITY;i++) atomic_init(&m->pcm[i],0);
    return m;
}
void monitor_free(Monitor *m) { free(m); }
uint64_t monitor_frames(Monitor *m) { return atomic_load(&m->rendered); }
uint64_t monitor_misses(Monitor *m) { return atomic_load(&m->misses); }

void monitor_push(Monitor *m, const int16_t *samples, unsigned frames) {
    uint64_t end = atomic_load_explicit(&m->end,memory_order_relaxed);
    for (unsigned i=0;i<frames;i++) {
        uint32_t pair;
        memcpy(&pair, samples+2*i, sizeof(pair));
        atomic_store_explicit(&m->pcm[(end+i)&(CAPACITY-1)],pair,memory_order_relaxed);
    }
    atomic_store_explicit(&m->end,end+frames,memory_order_release);
}

void monitor_pause(Monitor *m) { atomic_store(&m->intercept,PAUSED); }

// Map the player's position to the system clock outside the audio thread.
// Positive offset delays only the Mac. Re-anchor periodically to follow stalls.
void monitor_anchor(Monitor *m, double host, double media, int offsetMS) {
    if (!isfinite(host) || !isfinite(media) || media < 0) { monitor_pause(m); return; }
    int64_t delta = llround(((media-host) - offsetMS/1000.0)*1e9);
    atomic_store(&m->intercept,delta);
}

void monitor_render(Monitor *m, uint64_t hostTicks, AudioBufferList *output) {
    if (!output || output->mNumberBuffers != 1) return;
    AudioBuffer *out = &output->mBuffers[0];
    if (!out->mData || out->mNumberChannels != 2) return;
    unsigned frames = out->mDataByteSize / (2*sizeof(float));
    float *dst = out->mData;
    int64_t delta = atomic_load(&m->intercept);
    if (delta == PAUSED) { memset(dst,0,out->mDataByteSize); return; }
    int64_t ns = (int64_t)AudioConvertHostTimeToNanos(hostTicks) + delta;
    int64_t start = llround(ns * (m->rate / 1e9));
    uint64_t end = atomic_load_explicit(&m->end,memory_order_acquire);
    if (start < 0 || (uint64_t)start+frames > end || end-(uint64_t)start > CAPACITY) {
        memset(dst,0,out->mDataByteSize);
        if (start >= 0) atomic_fetch_add(&m->misses,1);
        return;
    }
    for (unsigned i=0;i<frames;i++) {
        uint32_t pair = atomic_load_explicit(&m->pcm[(start+i)&(CAPACITY-1)],memory_order_relaxed);
        int16_t sample[2];
        memcpy(sample,&pair,sizeof(pair));
        dst[2*i] = sample[0]/32768.0f;
        dst[2*i+1] = sample[1]/32768.0f;
    }
    atomic_fetch_add(&m->rendered,frames);
}
