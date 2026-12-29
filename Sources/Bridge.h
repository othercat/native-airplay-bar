// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <stdint.h>
#include <stddef.h>
#ifdef __APPLE__
#include <CoreAudio/CoreAudio.h>
#include <libproc.h>
#endif

typedef struct NPQueue NPQueue;
NPQueue *np_create(void);
void np_free(NPQueue *q);
unsigned np_push(NPQueue *q,const float *l,const float *r,unsigned stride,unsigned frames);
unsigned np_pull(NPQueue *q,int16_t *pcm,unsigned maxFrames);
int np_signal(NPQueue *q);
int np_overrun(NPQueue *q);
void np_ticks(int16_t *pcm,unsigned frames,unsigned rate,uint64_t start);
#ifdef __APPLE__
void np_receive(NPQueue *q, const AudioBufferList *bl);
#endif

// Only the optional Music.app relay creates a listening socket.
typedef struct NPLocal NPLocal;
NPLocal *np_local_open(const char *key);
uint16_t np_local_port(NPLocal *s);
int np_local_poll(NPLocal *s);
void np_local_packet(NPLocal *s, const uint8_t *packet, unsigned length, unsigned rate);
void np_local_close(NPLocal *s);
