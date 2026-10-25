const assert=require('node:assert/strict');
const fx=require('./effects-controls.js');
const protocol=require('./natural35.js');
const bytes=[1,3,1,2,3,0,0,32,0,64,7,0,65,1];
const state=fx.decode(bytes);
assert.deepEqual(state,{caps:3,mode:1,active:false,overrun:true,delay:3,feedback:8192,wet:16384,actualDelay:7,actualWet:321});
assert.equal(fx.decode(bytes.slice(1)),null);
for(const [at,value] of [[0,2],[1,1],[2,2],[4,0],[7,97],[9,129],[13,129]]){
 const bad=bytes.slice();bad[at]=value;assert.equal(fx.decode(bad),null);
}
let seen=[];const parser=new protocol.Parser((cmd,d)=>seen.push([cmd,d]));
const packets=fx.commands({mode:1,delay:12817,feedback:24576,wet:32768});
assert.deepEqual(packets,[[41,[17,50]],[42,[0,96]],[43,[0,128]],[40,[1]],[68,[]]]);
for(const [cmd,d] of packets){const frame=protocol.frame(cmd,d);for(const b of frame)parser.feed([b]);}
assert.deepEqual(seen,packets);
seen=[];const reply=protocol.frame(135,bytes);parser.feed(reply.slice(0,6));parser.feed(reply.slice(6));
assert.deepEqual(fx.decode(seen[0][1]),state);
const corrupt=reply.slice();corrupt[corrupt.length-1]^=1;parser.feed(corrupt);assert.equal(seen.length,1);
for(const delta of [{mode:2},{delay:0},{delay:12818},{feedback:24577},{wet:32769},{wet:-1},{delay:1.5}])assert.throws(()=>fx.commands({mode:0,delay:1,feedback:0,wet:0,...delta}));
console.log('PASS FX frontend protocol: bounds, little-endian, CRC, fragmented frames, requested/actual distinction. No browser or hardware claim.');
