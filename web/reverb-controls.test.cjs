const assert=require('node:assert/strict');
const rv=require('./reverb-controls.js');
const protocol=require('./natural35.js');
const bytes=[1,1,1,2,0,32,65,1];
assert.deepEqual(rv.decode(bytes),{enabled:true,active:false,overrun:true,wet:8192,actualWet:321});
for(const [i,v] of [[0,2],[1,0],[2,2],[3,4],[5,129],[7,129]]){
 const b=bytes.slice();b[i]=v;assert.equal(rv.decode(b),null);
}
assert.equal(rv.decode(bytes.slice(1)),null);
assert.deepEqual(rv.commands({enabled:true,wet:8192}),[[45,[0,32]],[44,[1]],[69,[]]]);
for(const v of [-1,32769,1.5,NaN])assert.throws(()=>rv.commands({enabled:true,wet:v}));
assert.throws(()=>rv.commands({enabled:1,wet:0}));
let received=[];const p=new protocol.Parser((c,d)=>received.push([c,d]));
const frame=protocol.frame(0x88,bytes);for(const b of frame)p.feed([b]);
assert.deepEqual(received,[[0x88,bytes]]);
frame[frame.length-1]^=1;p.feed(frame);assert.equal(received.length,1);
console.log('PASS reverb web: CRC, fragmented frames, bounds, actual/requested status.');
