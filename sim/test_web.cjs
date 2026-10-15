/* Run: node sim/test_web.cjs */
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const {RhythmGame,decodeHex,MAP,EventClock}=require('../web/rhythm-core');
const {BleSession}=require('../web/ble-session');
const {FrameParser,crc}=require('../web/frame-parser');
const delay=ms=>new Promise(r=>setTimeout(r,ms));

(async()=>{
  const html=fs.readFileSync('web/index.html','utf8');
  const frames=[],parser=new FrameParser(f=>frames.push(f));
  const status=[0xa5,0x81,8,3,5,0,7,0,0,0,0];status.push(crc(status.slice(1)));
  // Recover the valid status within a truncated spectrum, including A5 in payload.
  parser.feed([0xa5,0x84,21,0,0,...status,...status],100);
  assert.equal(frames.length,2);
  parser.feed([0xa5,0x58,0x11,...status],101);assert.equal(frames.length,3);
  const keys=[0xa5,0x82,3,0xa5,0,0];keys.push(crc(keys.slice(1)));
  parser.feed(keys.slice(0,4),102);parser.feed(keys.slice(4),103);assert.deepEqual(frames.at(-1),keys);
  for(const match of html.matchAll(/<script>([\s\S]*?)<\/script>/g))new vm.Script(match[1]);
  const notes=decodeHex(fs.readFileSync('rom/song_ode_to_joy.hex','utf8'));
  assert.equal(notes.length,62);assert.equal(notes[0].at,0);assert.equal(notes[1].at,600);
  assert.equal(Math.min(...notes.map(n=>n.pitch)),4);assert.equal(Math.max(...notes.map(n=>n.pitch)),11);
  assert(notes.at(-1).at+notes.at(-1).duration<=38400);
  const key=1<<MAP[9];
  const g=new RhythmGame([{at:0,pitch:9,duration:400},{at:500,pitch:9,duration:400}],{offset:100});
  g.input(key,100);assert.equal(g.score,100);
  g.input(key,600);assert.equal(g.score,100,'held key must not retrigger');
  g.input(0,610);g.input(key,620);assert.equal(g.score,200);
  const chord=new RhythmGame([{at:200,pitch:7,duration:400},{at:200,pitch:9,duration:400}]);
  chord.input((1<<MAP[7])|key,200);assert.equal(chord.hits,2);
  const wrong=new RhythmGame([{at:100,pitch:7,duration:400}]);
  wrong.input(key,100);assert.equal(wrong.wrong,1);wrong.advance(281);assert.equal(wrong.misses,1);
  const grace=new RhythmGame([{at:100,pitch:7,duration:400}],{offset:100});
  grace.advance(350);assert.equal(grace.misses,0);grace.advance(381);assert.equal(grace.misses,1);
  const speed=new RhythmGame([{at:600,pitch:9,duration:300}],{speed:0.5});assert.equal(speed.notes[0].at,1200);
  const stamped=new RhythmGame([{at:100,pitch:9,duration:50}],{graceMs:500});
  stamped.advance(450);assert.equal(stamped.misses,0);
  stamped.input(key,100,450);assert.equal(stamped.score,100);assert.equal(stamped.notes[0].judgedAt,450);
  const late=new RhythmGame([{at:100,pitch:9,duration:50}],{graceMs:500});
  late.input(key,100,800);assert.equal(late.score,0);assert.equal(late.misses,1);
  const bytes32=n=>[n&255,n>>>8&255,n>>>16&255,n>>>24];
  const ec=new EventClock();
  for(let i=0;i<3;i++){
    const token=ec.request(1000+i*100);assert(token);
    assert(ec.accept([...token,...bytes32(500+i*100),...bytes32(502+i*100),0,0,0,0,0,0,0],1022+i*100));
  }
  assert(ec.ready);assert.equal(ec.anchor.rtt,20);assert.equal(ec.time(800),1310);
  ec.seq=65535;ec.drops=0;
  const event=[0,0,...bytes32(800),16,0,0,0,0];
  assert.equal(ec.event(event,1350).gap,false);assert(ec.event(event,1350).duplicate);
  assert(ec.event([2,0,...bytes32(805),0,0,0,0,0],1351).gap);
  ec.anchor={board:0xfffffff0,host:1000};assert.equal(ec.time(0x10),1032);
  const oldToken=ec.request(2000);ec.reset();const newToken=ec.request(2001);
  assert.notDeepEqual(oldToken,newToken,'restart must not reuse an in-flight token');
  assert.equal(ec.accept([...oldToken,...bytes32(1000),...bytes32(1000),0,0,0,0,0,0,0],2020),false);
  const jitterNotes=Array.from({length:60},(_,i)=>({at:i*600,pitch:9,duration:100}));
  const jitter=new RhythmGame(jitterNotes,{graceMs:500});
  for(let i=0;i<60;i++){
    const at=i*600,arrival=at+(i*137)%450;
    jitter.advance(arrival);jitter.input(key,at,arrival);jitter.input(0,at+60,arrival+60);
  }
  assert.equal(jitter.score,6000);assert.equal(jitter.misses,0);
  const eventFrame=[0xa5,0x86,11,...event];eventFrame.push(crc(eventFrame.slice(1)));
  parser.feed(eventFrame,104);assert.deepEqual(frames.at(-1),eventFrame);

  let inflight=0,maxInflight=0,received=[];
  const tx={properties:{write:true},uuid:'tx',async writeValueWithResponse(bytes){
    inflight++;maxInflight=Math.max(maxInflight,inflight);await delay(2);received.push([...bytes]);inflight--;
  }};
  const rx=new EventTarget();rx.properties={notify:true};rx.uuid='rx';rx.startNotifications=async()=>{};
  const dev=new EventTarget();dev.name='test';
  dev.gatt={connected:false,async connect(){this.connected=true;return this;},
    disconnect(){this.connected=false;dev.dispatchEvent(new Event('gattserverdisconnected'));},
    async getPrimaryServices(){return [{uuid:'9ecadc24-0ee5-a9e0-93f3-a3b50100406e',getCharacteristics:async()=>[tx,rx]}];}};
  Object.defineProperty(globalThis,'navigator',{value:{bluetooth:{requestDevice:async()=>dev}},configurable:true});
  let rxCount=0,rxData=[];
  const ble=new BleSession({data:b=>{rxCount++;rxData=[...b];}});
  await ble.start();
  await Promise.all([ble.write(new Uint8Array(25).fill(1)),ble.write(Uint8Array.of(2))]);
  assert.equal(maxInflight,1);assert.deepEqual(received.map(b=>b.length),[20,5,1]);
  rx.value=new DataView(Uint8Array.of(99,4,5,99).buffer,1,2);rx.dispatchEvent(new Event('characteristicvaluechanged'));
  assert.deepEqual(rxData,[4,5]);
  dev.gatt.disconnect();assert.equal(ble.stats.disconnects,1);
  await assert.rejects(ble.write(Uint8Array.of(1)));
  await ble.start();rx.dispatchEvent(new Event('characteristicvaluechanged'));assert.equal(rxCount,2,'one notification listener after reconnect');
  const before=ble.stats.disconnects;await ble.stop();assert.equal(ble.stats.disconnects,before,'manual disconnect not counted');
  assert.equal(ble.retryTimer,null);
  console.log('PASS: syntax, score range/timing, edges/chords/misses/offset/speed, BLE queue/chunks/DataView/reconnect/cleanup');
})().catch(e=>{console.error(e);process.exitCode=1;});
