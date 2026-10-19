/* Decode actual RTL UART bytes with the same parser used by the browser. */
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..'),P=require('../web/capture-protocol.js');
const dir=path.join(root,'sim_out/touch_capture_v13');
assert.equal(P.crc16(Buffer.from('123456789')),0x29b1);
const wire=Buffer.from(fs.readFileSync(path.join(dir,'wire.hex'),'utf8').trim().split(/\s+/).map(s=>parseInt(s,16)));
const expected=fs.readFileSync(path.join(dir,'expected.hex'),'utf8').trim().split(/\s+/).map(s=>Buffer.from(s,'hex').reverse());
const packets=[],parser=new P.Parser(p=>packets.push(p));
let pos=0;
while(pos<wire.length){const size=1+(pos*17%73);parser.feed(wire.subarray(pos,pos+size));pos+=size;}
assert.equal(parser.badCrc,0);assert.equal(parser.buffer.length,0);assert.equal(parser.discarded,0);
const data=packets.filter(p=>p.kind===0x81||p.kind===0x82);
assert.equal(expected.length,7);assert.equal(data.length,11);
const order=[0,5,1,2,3,4,1,1,2,3,4];
data.forEach((p,i)=>assert.deepEqual(Buffer.from(p.payload),expected[order[i]],`RAM/serial mismatch ${i}`));
const statuses=packets.filter(p=>p.kind===0x80).map(p=>P.decodeStatus(p.payload));
assert(statuses.some(s=>s.badRequests===1));assert(statuses.some(s=>s.result===1));
assert(statuses.some(s=>s.result===2));assert(statuses.some(s=>s.result===3));
const initial=P.decodeFrame(data[0].payload);
for(let i=0;i<108;i++){
  assert.equal(initial.baseline[i],100+i%100);
  assert.equal(initial.filtered[i],4*(100+i%100)+(i%2?17:-60));
  assert.equal(initial.delta[i],i%2?-17:60);
}
assert.equal(initial.oor[5],true);assert.equal(initial.points[0].x,123);assert.equal(initial.points[0].y,456);
assert.equal(initial.points.filter(p=>p.valid).length,1);assert.equal(initial.notes,0x100001);
const frames=data.slice(2,6).map(p=>P.decodeFrame(p.payload));
assert.deepEqual(frames.map(f=>f.index),[0,1,2,3]);assert(frames.every(f=>f.session===1));
assert.deepEqual(frames.slice(1).map((f,i)=>f.tick-frames[i].tick),[50,50,50]);
const record={schema:P.SCHEMA,source:'simulation',tickUs:100,firmware:'RTL tb_touch_capture',
  coordinateSpace:{width:1024,height:576,origin:'bottom-left'},annotation:{scenario:'协议仿真，非实板',expectedFingers:1},frames};
assert.equal(P.summarize(record).durationMs,15);
const cut=structuredClone(record);cut.expectedFrames=4;cut.frames=cut.frames.slice(1,3);
assert.equal(P.summarize(cut).missingFrames,2);
const corrupt=P.packet(0x81,expected[0]);corrupt[80]^=1;
const recovered=[],p2=new P.Parser(p=>recovered.push(p));
p2.feed(Buffer.concat([Buffer.from([0,3,0xd3]),corrupt,P.packet(0x81,expected[0])]));
assert.equal(recovered.length,1);assert.equal(p2.badCrc,1);
const repeated=structuredClone(record);repeated.frames[1].index=0;assert.throws(()=>P.validateRecording(repeated));
const damaged=structuredClone(record);damaged.frames[1].baseline.pop();assert.throws(()=>P.validateRecording(damaged));
const cross=structuredClone(record);cross.frames[1].session=99;assert.throws(()=>P.validateRecording(cross));
const fake=structuredClone(record);delete fake.source;assert.throws(()=>P.validateRecording(fake));
const outOfRange=structuredClone(record);outOfRange.frames[3].index=65536;assert.throws(()=>P.validateRecording(outOfRange));
fs.writeFileSync(path.join(dir,'simulation-example.json'),JSON.stringify(record,null,2)+'\n');
const result={passed:true,wireBytes:wire.length,packets:packets.length,decodedFrames:data.length,
  exactRamComparisons:data.length,checks:['independent CRC known vector','arbitrary serial fragmentation','negative delta preserved','18bit boundary packing','timestamp/age/status','busy and abort results','RAM freeze/re-export','CRC corruption resync','duplicate/damaged/cross-session rejection']};
fs.writeFileSync(path.join(dir,'protocol-result.json'),JSON.stringify(result,null,2)+'\n');
console.log('PASS capture protocol: '+JSON.stringify(result));
