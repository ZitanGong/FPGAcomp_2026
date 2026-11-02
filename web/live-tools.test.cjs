const {test}=require('node:test'),assert=require('node:assert/strict');
const {LiveState}=require('./live-tools.js');
const chunk=(seq,n)=>Uint8Array.from([1,seq,n,4,...Array.from({length:32},(_,i)=>n*32+i)]);
test('only supported, coherent all-key capabilities enable controls',()=>{
 const s=new LiveState();assert.equal(s.capable(10),false);
 for(let mode=0;mode<4;mode++){assert.equal(s.receive(0x8c,[1,3,mode,136,19,[0,35,28,21][mode],mode?1:0,0],100),true);assert.equal(s.mode,mode);}
 assert.equal(s.capable(3100),true);assert.equal(s.capable(3101),false);
 for(const d of [[1,3,4,0,0,21,1,0],[1,3,1,0,0,32,1,0],[2,3,1,0,0,35,1,0],[1,1,1,0,0,35,1,0],[1,3]])assert.equal(s.receive(0x8c,d,200),false);
 s.reset();assert.equal(s.capable(200),false);
});
test('PCM appears only after four same-sequence chunks; loss never shows a torn frame',()=>{
 const s=new LiveState();for(const n of [2,0,2,3])s.receive(0x8d,chunk(255,n),100+n);assert.equal(s.points,null);
 s.receive(0x8d,chunk(255,1),110);assert.deepEqual([...s.points],Array.from({length:128},(_,i)=>i));
 assert.equal(s.receive(0x8d,chunk(255,1),120),false);assert.equal(s.xyAt,110);
 s.receive(0x8d,chunk(0,0),200);assert.equal(s.receive(0x8d,chunk(254,1),210),false);assert.equal(s.xyAt,110);
 for(const n of [1,2,3])s.receive(0x8d,chunk(0,n),220);assert.equal(s.xyAt,220);
 // Long radio gaps can cross half of the sequence space; restart assembly.
 for(const n of [3,2,1,0])s.receive(0x8d,chunk(200,n),3000);assert.equal(s.xyAt,3000);
 const broken=chunk(201,0);broken[3]=3;assert.equal(s.receive(0x8d,broken,3100),false);
 s.reset();assert.equal(s.points,null);assert.equal(s.xyAt,0);
});

test('display magnification fills the stage without amplifying silence',()=>{const {displayGain}=require('./live-tools.js');assert.equal(displayGain(Uint8Array.of(128,128),'auto'),1);assert.equal(displayGain(Uint8Array.of(144,112),'auto'),7);assert.equal(displayGain(Uint8Array.of(255,1),'auto'),1);assert.equal(displayGain(Uint8Array.of(128,128),4),4);});
