const {test}=require('node:test');const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm');
const policy=require('./playback-state.js');const protocol=require('./natural35.js');
const good={connected:true,capable:true,matrixAt:100,statusAt:100,now:100,layout:1,flags:1,statusFlags:0,menuPage:0};
test('remote playback does not expire with telemetry or require touch sensors / zero voices',()=>{
 assert.equal(policy.check({...good,now:20000,touchReady:false,keys:7n}).ready,true);
 assert.equal(policy.check({...good,now:20000}).stale,true);
 assert.equal(policy.check(good,101).ready,false);
 for(const change of [{connected:false},{capable:false},{layout:2},{flags:0},{flags:3},{statusFlags:4},{statusFlags:1},{menuPage:3}])assert.equal(policy.check({...good,...change}).ready,false);
});
test('UART write compatibility and bounded setting coalescing preserve preset ordering',()=>{
 assert.equal(policy.writeMode({write:true,writeWithoutResponse:true}),'without-response');
 assert.equal(policy.writeMode({write:true,writeWithoutResponse:false}),'response');
 assert.equal(policy.writeMode({write:true,writeWithoutResponse:true},'response'),'response');
 let q=[];for(let i=0;i<1000;i++)q=policy.enqueue(q,protocol.frame(36,[i&255,i>>8]));assert.equal(q.length,1);
 q=policy.enqueue(q,protocol.frame(49,[5]));q=policy.enqueue(q,protocol.frame(36,[0,0]));assert.equal(q.length,3);
 q=policy.enqueue(q,protocol.frame(48,[1,0,0]));q=policy.enqueue(q,protocol.frame(48,[2,0,0]));assert.equal(q.length,5);
});
function harness(){
 let now=1000,next=0;const timers=new Map(),ids=new Map(),listeners={},sent=[];
 class Element{
  constructor(tag='div'){this.tag=tag;this.children=[];this.dataset={};this.style={};this.value='';this.textContent='';this.classList={toggle(){},add(){},remove(){}};}
  append(...c){this.children.push(...c);for(const el of c)el.parent=this;}
  before(...c){this.beforeElements=(this.beforeElements||[]).concat(c);}
  replaceChildren(...c){this.children=[];this.append(...c);}
  setAttribute(k,v){this[k]=v;}removeAttribute(k){delete this[k];}
  addEventListener(k,f){this[k]=f;}removeEventListener(k){delete this[k];}
 }
 const element=id=>{if(!ids.has(id))ids.set(id,new Element());return ids.get(id);};
 element('source').value='ble';element('layout').value='1';element('timbre').value='3';element('volume').value='5';
 const timer=(fn,ms,repeat)=>{const id=++next;timers.set(id,{fn,at:now+ms,ms,repeat});return id;};
 const clock={async advance(ms){const end=now+ms;for(let count=0;count<100000;count++){
   for(let i=0;i<12;i++)await Promise.resolve();
   const due=[...timers.entries()].filter(([,v])=>v.at<=end).sort((a,b)=>a[1].at-b[1].at)[0];
   if(!due){now=end;for(let i=0;i<12;i++)await Promise.resolve();return;}
   const [id,t]=due;now=t.at;if(t.repeat)t.at+=t.ms;else timers.delete(id);t.fn();
  }throw Error('timer runaway');}};
 let notifications=null,respond=true,mode={layout:1,expression:0,auto:0,keys:1n},fail=null,inflight=0,maxInflight=0;
 function notify(cmd,data){if(!notifications)return;const b=protocol.frame(cmd,data);notifications({target:{value:new DataView(b.buffer)}});}
 async function write(packet,kind){
  inflight++;maxInflight=Math.max(maxInflight,inflight);
  try{
   sent.push({at:now,packet:[...packet],kind});if(fail){const e=fail;fail=null;throw e;}
   const cmd=packet[1];if(cmd===5)mode.auto=0;if(cmd===15)mode.expression=packet[3];if(cmd===32)mode.layout=packet[3];
   if(respond)timer(()=>{
    if(cmd===0x41)notify(0x81,[3,5,2,7,0,mode.auto|(mode.expression?4:0),0,0]);
    if(cmd===0x43)notify(0x86,[5,mode.layout,1|(mode.expression?2:0),3,2,0,...protocol.maskBytes(mode.keys),0,0,0,0,0,0,0,0,0,0,0]);
   },5,false);
  }finally{inflight--;}
 }
 const characteristic={uuid:'test-uart',properties:{notify:true,write:true,writeWithoutResponse:true},
  addEventListener(_,fn){notifications=fn;},removeEventListener(){notifications=null;},async startNotifications(){},
  writeValueWithResponse:p=>write(p,'response'),writeValueWithoutResponse:p=>write(p,'without-response')};
 let disconnects=0;const device={name:'Test UART',addEventListener(k,fn){this[k]=fn;},removeEventListener(k){delete this[k];},
  gatt:{connected:false,async connect(){this.connected=true;return {async getPrimaryServices(){return [{uuid:'test',async getCharacteristics(){return [characteristic];}}];}};},disconnect(){this.connected=false;disconnects++;device.gattserverdisconnected?.();}}};
 const mounted={};const context={console,Uint8Array,DataView,Map,Set,Promise,performance:{now:()=>now},isSecureContext:true,
  navigator:{userAgent:'Fake Edge',bluetooth:{async requestDevice(){return device;}}},
  setTimeout:(f,ms)=>timer(f,ms,false),clearTimeout:id=>timers.delete(id),setInterval:(f,ms)=>timer(f,ms,true),clearInterval:id=>timers.delete(id),
  document:{getElementById:element,createElement:t=>new Element(t),addEventListener(k,fn){listeners[k]=fn;}},
  addEventListener(k,fn){listeners[k]=fn;},PlaybackState:policy,
  PerformanceControls:{mount(ctx){mounted.controls=ctx;}},EffectsControls:{mount(){}},ReverbControls:{mount(){}},
  StudioControls:{mount(){},decode:require('./studio-controls.js').decode},V40:{mount(ctx){mounted.playback=ctx;}}};
 vm.createContext(context);vm.runInContext(fs.readFileSync(__dirname+'/natural35.js','utf8'),context);
 return {clock,context,element,sent,mounted,device,notify,mode,listeners,get disconnects(){return disconnects;},get maxInflight(){return maxInflight;},set respond(v){respond=v;},set fail(v){fail=v;},
  async connect(){await element('connect').onclick();await clock.advance(700);}};
}
test('actual web session stays connected idle, polls every 2 seconds, serializes and paces GATT',async()=>{
 const h=harness();await h.connect();assert.equal(h.mounted.playback.connected(),true);assert.equal(h.mounted.playback.ready(0),true);
 const previous=h.sent.length;h.mounted.playback.query();await h.clock.advance(300);
 assert.deepEqual(h.sent.slice(previous).map(x=>x.packet[1]),[0x41,0x43],'playback polling must not delay notes with effects queries');
 await h.clock.advance(20000);assert.equal(h.disconnects,0);assert.equal(h.maxInflight,1);
 assert(h.sent.filter(x=>x.packet[1]===0x44).length>=8,'idle polling refreshes effects too');
 assert(h.sent.filter(x=>x.packet[1]===0x43).length>=10);
 for(let i=1;i<h.sent.length;i++)assert(h.sent[i].at-h.sent[i-1].at>=30,'unpaced burst');
 assert(h.sent.every(x=>x.kind==='without-response'));
 h.respond=false;await h.clock.advance(10000);assert.equal(h.mounted.playback.ready(0),true);assert.equal(h.disconnects,0);
});
test('preparation verifies mode after queued writes, and ignores nonzero tail voices',async()=>{
 const h=harness();await h.connect();h.mode.expression=1;h.mode.auto=1;
 const waiting=h.mounted.playback.prepare();await h.clock.advance(700);const after=await waiting;
 assert(after>1000);assert.equal(h.mounted.playback.ready(after),true);assert.equal(h.mounted.playback.keys(),1n);
 const packets=h.sent.map(x=>x.packet[1]);assert(packets.includes(5)&&packets.includes(15)&&packets.includes(32));
 h.notify(0x8a,[1,3,14,0,0,0,2,0,0,14]);assert.equal(h.mounted.playback.ready(0),false);
});
test('GATT busy retries safely; a real write failure closes once and leaves diagnostic button available',async()=>{
 const h=harness();await h.connect();h.fail=Error('GATT operation already in progress');h.mounted.controls.send(2,[3]);await h.clock.advance(500);assert.equal(h.disconnects,0);
 h.fail=Error('NetworkError: device disconnected');h.mounted.controls.send(2,[4]);await h.clock.advance(500);
 assert.equal(h.disconnects,1);assert.equal(h.mounted.playback.connected(),false);
 assert(h.element('log').beforeElements.some(x=>x.id==='exportBleDiagnostics'));
 const n=h.sent.length;await h.clock.advance(5000);assert.equal(h.sent.length,n);
});
test('system disconnect cancels preparation without replaying queued keys on a new session',async()=>{
 const h=harness();await h.connect();h.respond=false;const waiting=h.mounted.playback.prepare().catch(e=>e);
 h.device.gatt.connected=false;h.device.gattserverdisconnected();await h.clock.advance(500);
 assert.match((await waiting).message,/连接/);assert.equal(h.mounted.playback.connected(),false);
 h.respond=true;await h.connect();assert.equal(h.mounted.playback.connected(),true);
});
test('real playback preparation retries state queries without waiting for tail keys',async()=>{
 let now=1000,queries=0;const ctx={connected:()=>true,prepare:async()=>now,ready:()=>queries>=2,query:()=>queries++,state:()=>({reason:'waiting'}),keys:()=>{throw Error('must not wait for voices');}};
 assert.equal(await policy.prepare(ctx,()=>true,()=>now,async ms=>{now+=ms;}),true);assert.equal(queries,2);
});
test('preparation cancellation, timeout and loss of connection have distinct outcomes',async()=>{
 let now=1000;const ctx={connected:()=>true,prepare:async()=>now,ready:()=>false,query(){},state:()=>({reason:'menu is open'})};
 await assert.rejects(policy.prepare(ctx,()=>false,()=>now,async ms=>{now+=ms;}),/取消/);
 await assert.rejects(policy.prepare(ctx,()=>true,()=>now,async ms=>{now+=ms;}),/menu is open/);
 now=1000;ctx.connected=()=>now<1200;
 await assert.rejects(policy.prepare(ctx,()=>true,()=>now,async ms=>{now+=ms;}),/蓝牙已断开/);
 assert.equal(await policy.prepare({...ctx,connected:()=>false},()=>true),false);
});
function effectPanel(file,name){
 let now=1000,linked=true;const nodes=new Map(),timers=[],sent=[];
 const get=id=>{if(!nodes.has(id))nodes.set(id,{value:'0',dataset:{},style:{},append(){},textContent:'',checked:false});return nodes.get(id);};
 const scope={console,Date:{now:()=>now},document:{getElementById:get,createElement:()=>({append(){},style:{}}),querySelector:()=>({append(){}})},setInterval:fn=>timers.push(fn)};
 vm.createContext(scope);vm.runInContext(fs.readFileSync(__dirname+'/'+file,'utf8'),scope);
 scope[name].mount({linked:()=>linked,mock:()=>false,send:(...p)=>sent.push(p)});
 return {api:scope[name],get,sent,age(){now+=10000;timers.forEach(f=>f());},disconnect(){linked=false;scope[name].reset();}};
}
test('effect and reverb panels retain confirmed capability across delayed telemetry but clear on disconnect',()=>{
 const fx=effectPanel('effects-controls.js','EffectsControls');fx.api.received([1,3,1,2,3,0,0,32,0,64,7,0,65,1]);fx.age();
 assert.equal(fx.get('fxApply').disabled,false);fx.get('fxOff').onclick();assert.equal(fx.sent[0][0],0x28);
 fx.disconnect();assert.equal(fx.get('fxApply').disabled,true);
 const rv=effectPanel('reverb-controls.js','ReverbControls');rv.api.received([1,1,1,2,0,32,65,1]);rv.api.receivedExtra([1,1,2,1,3,2,4,0]);rv.age();
 assert.equal(rv.get('rvApply').disabled,false);assert.equal(rv.get('rvDecay').disabled,false);rv.get('rvOff').onclick();assert.equal(rv.sent[0][0],0x2c);
 rv.disconnect();assert.equal(rv.get('rvApply').disabled,true);assert.equal(rv.get('rvDecay').disabled,true);
});
