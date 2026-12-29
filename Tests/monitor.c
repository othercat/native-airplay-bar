// SPDX-License-Identifier: GPL-3.0-only
#include "../Direct/Monitor.h"
#include <CoreAudio/HostTime.h>
#include <assert.h>
#include <stdio.h>

#define BLOCK 256
static uint64_t at(double t) {
    return AudioConvertNanosToHostTime((uint64_t)(t*1e9 + 0.5));
}
static int16_t sample(unsigned i) { return (int16_t)(1 + i % 32000); }
static void test(unsigned rate) {
    Monitor *m = monitor_create(rate);
    assert(m);
    int16_t source[2*BLOCK];
    float out[2*BLOCK];
    AudioBufferList bl = {1,{{2,sizeof(out),out}}};
    // Drive the ring for three simulated minutes, including many wraps.
    // Pair the same host time with varying positions, just as a route stall
    // or a change in delay would. Check actual sample indices in both channels.
    const int offsets[] = {0, 90, -30, -1500, 4000};
    for (unsigned i=0;i<180*rate;i+=BLOCK) {
        for (unsigned j=0;j<BLOCK;j++) {
            source[2*j] = sample(i+j);
            source[2*j+1] = -source[2*j];
        }
        monitor_push(m,source,BLOCK);
        if (i<8*rate) continue;
        int ms = offsets[(i/BLOCK)%5];
        double time = 10000.0 + (double)i/rate;
        monitor_anchor(m,time,(double)i/rate-2.0,ms);
        monitor_render(m,at(time+128.0/rate),&bl);
        const int expected = (int)i-3*(int)rate-ms*(int)rate/1000+128;
        for (unsigned j=0;j<BLOCK;j++) {
            assert(out[2*j]==sample(expected+j)/32768.0f);
            assert(out[2*j+1]==-out[2*j]);
        }
    }
    assert(monitor_misses(m)==0 && monitor_frames(m)>170*rate);
    monitor_pause(m);
    monitor_render(m,at(10181),&bl);
    for (unsigned j=0;j<2*BLOCK;j++) assert(out[j]==0);
    monitor_anchor(m,10181,1.0,0);
    monitor_render(m,at(10181),&bl); // stale data
    monitor_anchor(m,10181,199.0,0);
    monitor_render(m,at(10181),&bl); // beyond produced data
    assert(monitor_misses(m)==2);
    for (unsigned j=0;j<2*BLOCK;j++) assert(out[j]==0);
    monitor_free(m);
    printf("PASS %u Hz: signed offsets, stereo, wraps, pause and bounds\n",rate);
}
int main(void) { test(44100); test(48000); return 0; }
