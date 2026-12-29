// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "../Sources/Bridge.h"

typedef struct Monitor Monitor;
Monitor *monitor_create(unsigned rate);
void monitor_free(Monitor *m);
void monitor_push(Monitor *m, const int16_t *samples, unsigned frames);
void monitor_anchor(Monitor *m, double host, double media, int offsetMS);
void monitor_pause(Monitor *m);
void monitor_render(Monitor *m, uint64_t hostTicks, AudioBufferList *output);
uint64_t monitor_frames(Monitor *m);
uint64_t monitor_misses(Monitor *m);
