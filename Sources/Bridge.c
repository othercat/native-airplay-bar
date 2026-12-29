// SPDX-License-Identifier: GPL-3.0-only
#include "Bridge.h"
#include <stdatomic.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <arpa/inet.h>
#include <sys/socket.h>
#include <netinet/in.h>

// One Core Audio producer, one user-space consumer. No allocation or locks in the callback.
#define N 131072u
struct NPQueue {
    _Atomic uint64_t w, r;
    _Atomic int signal, overrun;
    int16_t samples[2*N];
};
NPQueue *np_create(void) {
    NPQueue *q = calloc(1,sizeof(*q));
    if(q){atomic_init(&q->w,0); atomic_init(&q->r,0); atomic_init(&q->signal,0); atomic_init(&q->overrun,0);}
    return q;
}
void np_free(NPQueue *q){free(q);}
int np_signal(NPQueue *q){return atomic_exchange(&q->signal,0);}
int np_overrun(NPQueue *q){return atomic_exchange(&q->overrun,0);}
static inline int16_t sample(float f){
    if(!isfinite(f)) return 0;
    if(f>=1) return INT16_MAX;
    if(f<=-1) return INT16_MIN;
    return (int16_t)(f*32767.0f);
}
unsigned np_push(NPQueue *q,const float *l,const float *r,unsigned stride,unsigned frames){
    if(!q||!l||!r||!stride) return 0;
    uint64_t w=atomic_load_explicit(&q->w,memory_order_relaxed);
    uint64_t space=N-(w-atomic_load_explicit(&q->r,memory_order_acquire));
    if(space<frames){frames=(unsigned)space;atomic_store(&q->overrun,1);}
    int live=0;
    for(unsigned i=0;i<frames;i++){
        unsigned dst=2*((w+i)&(N-1));
        int16_t a=sample(l[i*stride]), b=sample(r[i*stride]);
        q->samples[dst]=a; q->samples[dst+1]=b;
        live |= abs(a)>12 || abs(b)>12;
    }
    if(live) atomic_store(&q->signal,1);
    atomic_store_explicit(&q->w,w+frames,memory_order_release);
    return frames;
}
unsigned np_pull(NPQueue *q,int16_t *pcm,unsigned maxFrames) {
    uint64_t r=atomic_load_explicit(&q->r,memory_order_relaxed);
    uint64_t ready=atomic_load_explicit(&q->w,memory_order_acquire)-r;
    unsigned count=ready<maxFrames?(unsigned)ready:maxFrames;
    unsigned at=(unsigned)(r&(N-1));
    unsigned m=count>N-at?N-at:count;
    memcpy(pcm,q->samples+2*at,4*m);
    if(count>m) memcpy(pcm+2*m,q->samples,4*(count-m));
    atomic_store_explicit(&q->r,r+count,memory_order_release);
    return count;
}
#ifdef __APPLE__
void np_receive(NPQueue *q,const AudioBufferList *bl) {
    if(!bl || !bl->mNumberBuffers) return;
    const AudioBuffer *a=&bl->mBuffers[0];
    if(!a->mData||!a->mNumberChannels) return;
    const float *l=a->mData;
    unsigned c=a->mNumberChannels;
    unsigned frames=a->mDataByteSize/(sizeof(float)*c);
    if(c==1 && bl->mNumberBuffers>1) {
        const AudioBuffer *b=&bl->mBuffers[1];
        if(!b->mData||b->mNumberChannels!=1) return;
        if(frames>b->mDataByteSize/4) frames=b->mDataByteSize/4;
        np_push(q,l,(const float *)b->mData,1,frames);
    } else np_push(q,l,c>1?l+1:l,c,frames);
}
#endif

// A quiet, short noise pulse once a second for a route check. No microphone.
void np_ticks(int16_t *pcm,unsigned frames,unsigned rate,uint64_t start){
    if(!rate) return;
    const unsigned width=rate/70;
    for(unsigned i=0;i<frames;i++){
        unsigned k=(unsigned)((start+i)%rate);
        int16_t s=0;
        if(k<width) {
            uint32_t z=k*2654435761u+19u;
            z^=z>>16; z*=0x7feb352du; z^=z>>15;
            float env=(float)(width-k)/width;
            s=(int16_t)(((int)(z>>16)-32768)*0.115f*env*env);
        }
        pcm[2*i]=pcm[2*i+1]=s;
    }
}

#ifndef NP_DIRECT
// Local-only live AAC stream for Music. One random endpoint per run.
// Nonblocking, bounded client queues. No file reads. Never listens on a LAN address.
#define MAX_CLIENTS 6
typedef struct {int fd,live,age;size_t used;char request[8192];} Client;
struct NPLocal {int fd;uint16_t port;char path[96];Client clients[MAX_CLIENTS];};
static void drop(Client *c){
    if(c->fd>=0) close(c->fd);
    memset(c,0,sizeof(*c));c->fd=-1;
}
static int configure(int fd){
    int flags=fcntl(fd,F_GETFL);
    if(flags<0||fcntl(fd,F_SETFL,flags|O_NONBLOCK)<0) return -1;
    if(fcntl(fd,F_SETFD,FD_CLOEXEC)<0) return -1;
#ifdef SO_NOSIGPIPE
    int one=1;
    if(setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof(one))<0)return -1;
#endif
    return 0;
}
static int sendall(int fd,const void *buf,size_t n){
#ifdef MSG_NOSIGNAL
    return send(fd,buf,n,MSG_NOSIGNAL)==(ssize_t)n;
#else
    return send(fd,buf,n,0)==(ssize_t)n;
#endif
}
NPLocal *np_local_open(const char *key){
    if(!key||strlen(key)<20||strlen(key)>72) return NULL;
    NPLocal *s=calloc(1,sizeof(*s)); if(!s)return NULL;
    snprintf(s->path,sizeof(s->path),"/%s.aac",key);
    for(int i=0;i<MAX_CLIENTS;i++) s->clients[i].fd=-1;
    s->fd=socket(AF_INET,SOCK_STREAM,0);
    struct sockaddr_in addr={0};
#ifdef __APPLE__
    addr.sin_len=sizeof(addr);
#endif
    addr.sin_family=AF_INET;
    addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
    socklen_t n=sizeof(addr);
    if(s->fd<0||configure(s->fd)||bind(s->fd,(struct sockaddr*)&addr,n)||
       getsockname(s->fd,(struct sockaddr*)&addr,&n)||listen(s->fd,MAX_CLIENTS)){
        np_local_close(s);return NULL;
    }
    s->port=ntohs(addr.sin_port);
    return s;
}
uint16_t np_local_port(NPLocal *s){return s->port;}
int np_local_poll(NPLocal *s){
    int count=0;
    for(int i=0;i<MAX_CLIENTS;i++){
        Client *c=&s->clients[i];
        if(c->fd<0) {
            int fd=accept(s->fd,NULL,NULL);
            if(fd<0)continue;
            if(configure(fd)){close(fd);continue;}
            c->fd=fd;
        }
        if(c->live){count++;continue;}
        if(c->age++>1200){drop(c);continue;}
        ssize_t n=recv(c->fd,c->request+c->used,sizeof(c->request)-1-c->used,0);
        if(n<0 && (errno==EAGAIN||errno==EWOULDBLOCK||errno==EINTR))continue;
        if(n<=0){drop(c);continue;}
        c->used+=(size_t)n; c->request[c->used]=0;
        if(!strstr(c->request,"\r\n\r\n")) continue;
        char method[8],path[128],http[16];
        if(sscanf(c->request,"%7s %127s %15s",method,path,http)!=3||
            (strcmp(method,"GET")&&strcmp(method,"HEAD"))||strcmp(path,s->path)||
            strncmp(http,"HTTP/1.",7)){
            const char err[]="HTTP/1.0 404 Not Found\r\nContent-Length: 0\r\n\r\n";
            sendall(c->fd,err,sizeof(err)-1);drop(c);continue;
        }
        const char hdr[]="HTTP/1.0 200 OK\r\nContent-Type: audio/aac\r\nCache-Control: no-store\r\n"
                         "Connection: close\r\nAccept-Ranges: none\r\nicy-name: NativePlayBar\r\n\r\n";
        if(!sendall(c->fd,hdr,sizeof(hdr)-1)||!strcmp(method,"HEAD")){drop(c);continue;}
        c->live=1;count++;
    }
    return count;
}
void np_local_packet(NPLocal *s,const uint8_t *packet,unsigned length,unsigned rate){
    if(!length||length>8184||(rate!=44100&&rate!=48000))return;
    unsigned freq=rate==48000?3:4;
    unsigned n=length+7;
    uint8_t out[8192]={0xff,0xf1,(uint8_t)(0x40|(freq<<2)),(uint8_t)(0x80|(n>>11)),
        (uint8_t)(n>>3),(uint8_t)(((n&7)<<5)|0x1f),0xfc};
    memcpy(out+7,packet,length);
    for(int i=0;i<MAX_CLIENTS;i++){
        Client *c=&s->clients[i];
        if(c->live&&!sendall(c->fd,out,n))drop(c);
    }
}
void np_local_close(NPLocal *s){
    if(!s)return;
    if(s->fd>=0)close(s->fd);
    for(int i=0;i<MAX_CLIENTS;i++)drop(&s->clients[i]);
    free(s);
}
#endif
