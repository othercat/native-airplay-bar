#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Check the C capture queue, channel conversion, localhost-only relay, and ADTS.
Requires Python 3, a C compiler and ffmpeg (tests only).
"""
import ctypes as C
from contextlib import contextmanager
from pathlib import Path
import select, socket, subprocess as sp, tempfile, time
src=Path(__file__).resolve().parents[1]/'Sources'
with tempfile.TemporaryDirectory() as folder:
    path=Path(folder)/'core.so'
    sp.run(['cc','-std=c11','-O2','-Wall','-Wextra','-Werror','-fPIC','-shared',str(src/'Bridge.c'),'-o',str(path)],check=True)
    lib=C.CDLL(str(path))
P,U,I,F=C.c_void_p,C.c_uint,C.c_int,C.c_float
def fun(name,restype,*params):
    f=getattr(lib,'np_'+name)
    f.argtypes=params
    f.restype=restype
    return f
q=fun('create',P)()
push=fun('push',U,P,P,P,U,U)
pull=fun('pull',U,P,P,U)
live=fun('signal',I,P)
overrun=fun('overrun',I,P)
inp=(F*10)(-1.2,1.3,0.5,-0.5,0,0,float('inf'),float('nan'),-1,1)
out=(C.c_int16*10)()
for k in range(27000):
    assert push(q,inp,C.byref(inp,4),2,5)==5
    assert pull(q,out,5)==5
    assert list(out)==[-32768,32767,16383,-16383,0,0,0,0,-32768,32767]
assert live(q)==1 and live(q)==0
assert pull(q,out,5)==0 and overrun(q)==0
x=(F*131073)()
assert push(q,x,x,1,len(x))==131072 and overrun(q)==1 and push(q,x,x,1,1)==0
fun("free",None,P)(q)
print('PASS  PCM, channel separation, NaN, clipping, wrap, overrun')
pulse=fun('ticks',None,P,U,U,C.c_uint64)
start=fun('local_open',P,C.c_char_p)
port=fun('local_port',C.c_uint16,P)
poll=fun('local_poll',I,P)
pack=fun('local_packet',None,P,P,U,U)
close=fun('local_close',None,P)
for rate in (44100,48000):
    samples=(C.c_int16*(rate*4))()
    pulse(samples,rate*2,rate,0)
    pcm=bytes(samples)
    assert pcm[:4*rate]==pcm[4*rate:] and max(samples)<4000 and max(samples)>1000
    assert not any(pcm[4*rate//50:4*rate])
    cmd=['ffmpeg','-v','error','-f','s16le','-ar',str(rate),'-ac','2','-i','pipe:0','-c:a','aac','-b:a','192k','-f','adts','pipe:1']
    original=sp.run(cmd,input=pcm,stdout=sp.PIPE,check=True).stdout
    packets=[]
    while original:
        h=original[:7]
        n=((h[3]&3)<<11)|(h[4]<<3)|(h[5]>>5)
        assert 7<n<=len(original)
        packets.append(original[7:n])
        original=original[n:]
    key=b'1234567890-test-local-1234567890'
    s=start(key)
    assert s
    addr=('127.0.0.1',port(s))
    @contextmanager
    def request(method,path):
        with socket.create_connection(addr,timeout=2) as sock:
            sock.sendall(method+b' /'+path+b'.aac HTTP/1.1\r\nHost: localhost\r\n')
            # Exercise a split request. The nonblocking server also needs polling
            # while the client waits for the response, even on loopback.
            poll(s)
            sock.sendall(b'\r\n')
            deadline=time.monotonic()+2
            headers=b''
            while b'\r\n\r\n' not in headers:
                if time.monotonic() >= deadline:
                    raise TimeoutError(f'No complete HTTP response for {method!r}')
                poll(s)
                if not select.select([sock],[],[],0.005)[0]:
                    continue
                chunk=sock.recv(512)
                assert chunk, 'Connection closed before the response headers'
                headers+=chunk
            yield sock,headers
    with request(b'GET',b'wrong') as (_,headers):
        assert b'404' in headers
    with request(b'HEAD',key) as (_,headers):
        assert b'audio/aac' in headers
    with request(b'GET',key) as (good,headers):
        assert b'200 OK' in headers
        for p in packets: pack(s,p,len(p),rate)
        close(s)
        received=b''.join(iter(lambda:good.recv(65536),b''))
    with socket.socket() as client:
        client.settimeout(1)
        assert client.connect_ex(addr)!=0, 'Stopped stream still accepts connections'
    raw=sp.run(['ffmpeg','-v','error','-f','aac','-i','pipe:0','-f','s16le','pipe:1'],
               input=received,stdout=sp.PIPE,check=True).stdout
    assert len(raw)>=len(pcm) and any(raw)
    print(f'PASS  {rate} Hz, pulses, HTTP HEAD/GET/404, {len(packets)} AAC packets and decode')
