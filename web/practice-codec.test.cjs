const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const c=require('./practice-codec.js'),Transfer=require('./practice-transfer.js');
test('CRC16 CCITT-FALSE standard vector',()=>assert.equal(c.crc16(Buffer.from('123456789')),0x29b1));
test('range adaptation is explicit and preserves durations and repeated attacks',()=>{
 const s={bpm:120,names:['piano'],notes:[{at:0,duration:300,midi:60,track:0},{at:100,duration:300,midi:61,track:0},{at:300,duration:250,midi:60,track:0},{at:400,duration:200,midi:96,track:0}]};
 const exact=c.adapt(s);assert.equal(exact.kept,2);assert.equal(exact.dropped,2);assert.equal(exact.events.length,3);assert.equal(Number(exact.events[1]&0xfffffn),300);assert.equal(exact.events[1]>>41n,128n);
 const fit=c.adapt(s,{fit:true});assert.equal(fit.kept,4);assert.equal(fit.black,1);assert.equal(fit.octaves,1);assert.equal(fit.events.at(-1)>>20n,0n);
 assert.throws(()=>c.adapt(s,{start:600}),/没有/);
});
test('JSON bounds, event capacity and file parser reject malformed input',()=>{
 assert.throws(()=>c.midi(new Uint8Array(12)),/MIDI/);assert.throws(()=>c.json({bpm:120,notes:[[0,-1,2]]}),/无效/);
 assert.throws(()=>c.json({bpm:0,notes:[[0,1,2]]}),/BPM/);
 const notes=Array.from({length:600},(_,i)=>({at:i*200,duration:100,midi:60,track:0}));assert.throws(()=>c.adapt({bpm:120,notes}),/1024/);
 const s=c.json({bpm:120,notes:[{beat:0,duration:1,midi:60}]});assert.equal(c.adapt(s).duration,500);
 assert.throws(()=>c.adapt(c.json({bpm:120,notes:[[0,10,14],[1048450,10,14]]})),/17/,'reserve terminal judgement headroom');
 assert.equal(c.adapt(c.json({bpm:120,notes:[[0,10,14],[1048444,10,14]]})).duration,1048454);
});
test('verified Mutopia samples parse and compile with bounded excerpts',()=>{
 for(const id of [1,161,68,777]){const f=path.join(__dirname,'../sim_out/catalog',id+'.mid');const s=c.midi(fs.readFileSync(f));assert.ok(s.notes.length);const a=c.adapt(s,{fit:true,end:30000});assert.ok(a.events.length<=1024);assert.ok(a.bytes.length<=8192);fs.writeFileSync(path.join(__dirname,'../sim_out/catalog',id+'-web.bin'),a.bytes);}
});
test('transfer acknowledges every event and requires final committed state',async()=>{
 const score=c.adapt(c.json({bpm:120,notes:[[0,500,14],[600,300,15]]}));let count=0,committed=false,progress=[];let transfer;
 transfer=new Transfer((cmd,d)=>{queueMicrotask(()=>{if(cmd===0x53)transfer.receive({token:d[7],total:score.events.length,uploading:true,received:0,error:0});else if(cmd===0x54){assert.equal(d[1]|d[2]<<8,count++);transfer.receive({token:d[0],total:score.events.length,uploading:true,received:count,error:0});}else if(cmd===0x55){assert.equal(count,score.events.length);committed=true;transfer.receive({token:d[0],total:count+1,ready:true,uploading:false,received:count,error:0});assert.ok(transfer.waiter,'wrong total must not confirm');transfer.receive({token:d[0],total:count,ready:true,uploading:false,received:count,error:0});}});},(i,n,m)=>progress.push(m));
 await transfer.upload(score);assert.ok(committed);assert.equal(transfer.busy,false);assert.match(progress.at(-1),/已校验/);
});
test('disconnect cancels pending upload and ignores foreign acknowledgements',async()=>{
 const score=c.adapt(c.json({bpm:120,notes:[[0,500,14]]}));let t=new Transfer(()=>{});const pending=t.upload(score);t.receive({token:(t.token+1)%255,uploading:true,received:0,error:0});assert.ok(t.waiter);t.cancel('disconnected');await assert.rejects(pending,/disconnected/);assert.equal(t.busy,false);
});
