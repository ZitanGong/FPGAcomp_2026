const {test}=require('node:test'),assert=require('node:assert/strict');
const R=require('./recording-codec.js'),P=require('./natural35.js');
function meta(data,state=2,id=42,samples=data.length*2){const d=new Uint8Array(24),v=new DataView(d.buffer);d.set([1,1,state,1]);v.setUint16(4,id,true);v.setUint16(6,12817,true);v.setUint32(8,samples,true);v.setUint32(12,data.length,true);v.setUint32(16,R.crc32(data),true);v.setUint32(20,384512,true);return d;}
const data=Uint8Array.from({length:135},(_,i)=>i*17&255);
function chunk(offset,id=42,bytes=data){return Uint8Array.from([1,id&255,id>>8,offset&255,offset>>8&255,offset>>16,Math.min(64,bytes.length-offset),...bytes.slice(offset,offset+64)]);}
function setup(bytes=data){const sent=[],done=[],t=new R.Transfer((c,d)=>sent.push([c,d]),(w,m)=>done.push([w,m]));t.receive(0x8e,meta(bytes),100);return {t,sent,done};}
test('known CRC and IMA vector produce a valid PCM16 WAV; padding is excluded',()=>{
 assert.equal(R.crc32(Buffer.from('123456789')),0xcbf43926);
 const b=Uint8Array.of(0x77,0xff),m=R.metadata(meta(b)),w=R.wav(b,m),v=new DataView(w.buffer);
 assert.equal(Buffer.from(w.slice(0,4)).toString(),'RIFF');assert.equal(v.getUint32(24,true),12817);assert.equal(v.getUint32(40,true),8);
 assert.deepEqual([0,1,2,3].map(i=>v.getInt16(44+2*i,true)),[11,41,-22,-158]);
 assert.equal(R.wav(b,R.metadata(meta(b,2,42,3))).length,50);assert.throws(()=>R.wav(Uint8Array.of(0,0),m));
 for(const mutate of [d=>d[0]=2,d=>d[1]=0,d=>d[2]=4,d=>d[3]=2,d=>{d[6]=0;d[7]=0;},d=>d[23]=255,d=>d[12]=1]){const d=meta(b);mutate(d);assert.equal(R.metadata(d),null);}
});
test('full 75-byte wire frames survive every fragmentation boundary; CRC corruption is rejected',()=>{
 const wire=P.frame(0x8f,chunk(0));assert.equal(wire.length,75);
 for(let cut=1;cut<wire.length;cut++){const got=[],p=new P.Parser((c,d)=>got.push([c,d]));p.feed(wire.slice(0,cut));assert.equal(got.length,0);p.feed(wire.slice(cut));assert.equal(got.length,1);assert.deepEqual(got[0][1],[...chunk(0)]);}
 const got=[],p=new P.Parser((c,d)=>got.push(c));const bad=wire.slice();bad[74]^=1;p.feed(bad);p.feed(wire);assert.deepEqual(got,[0x8f]);
});
test('pull transfer ignores duplicates/wrong identity; disconnect and timeout preserve the exact offset',()=>{
 const {t,sent,done}=setup();assert(t.begin(110));assert.equal(t.receive(0x8f,chunk(0,41),120),false);assert.equal(t.receive(0x8f,chunk(64),120),false);
 t.tick(1700,true);assert.equal(sent.filter(x=>x[0]===0x5c).length,2);assert(t.receive(0x8f,chunk(0),1710));assert.equal(t.pos,64);assert.equal(t.receive(0x8f,chunk(0),1720),false);
 t.disconnected();assert(!t.begin(1800));t.receive(0x8e,meta(data),1900);assert(t.begin(1910));assert.deepEqual(sent.at(-1)[1],[42,0,64,0,0]);
 for(let now=3600;now<=8700;now+=1700)t.tick(now,true);assert(!t.downloading);assert.equal(t.pos,64);
 t.receive(0x8e,meta(data),8800);t.begin(8810);t.receive(0x8f,chunk(64),8820);t.receive(0x8f,chunk(128),8830);assert.equal(done.length,1);assert.equal(done[0][0].length,584);
});
test('CRC failure never publishes audio; changed recording invalidates a partial transfer',()=>{
 const {t,done}=setup();t.begin(110);const broken=chunk(0);broken[9]^=1;t.receive(0x8f,broken,120);t.receive(0x8f,chunk(64),130);t.receive(0x8f,chunk(128),140);assert.equal(done.length,0);assert.equal(t.pos,0);assert.match(t.error,/校验失败/);
 t.begin(150);t.receive(0x8f,chunk(0),160);t.receive(0x8e,meta(data,2,43),170);assert(!t.downloading);t.begin(180);assert.equal(t.pos,0);
});
test('start retries use one token and require acknowledgement; stop survives finalizing',()=>{
 const {t,sent}=setup();assert(t.start(110));const first=sent.at(-1);t.tick(1700,true);assert.deepEqual(sent.at(-1),first);
 const id=first[1][1]|first[1][2]<<8;t.receive(0x8e,meta(new Uint8Array(0),1,id,0),1710);assert.equal(t.action,null);assert(!t.start(1720));assert(t.stop(1730));assert.deepEqual(sent.at(-1),[0x5b,[0]]);
 t.receive(0x8e,meta(new Uint8Array(0),3,id,0),1740);assert.equal(t.action,null);assert(!t.start(1750));
});
