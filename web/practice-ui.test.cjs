const test=require('node:test'),assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
function fixture(){
 const nodes=new Map(),beats=Array.from({length:4},()=>({classList:{toggle(){}}}));
 class Element{
  constructor(){this.value='0';this.options=[];this.children=[];this.classList={toggle(){}};this.disabled=false;this.hidden=false;this.textContent='';}
  set innerHTML(s){for(const m of s.matchAll(/id="([^"]+)"/g))nodes.set(m[1],new Element());nodes.get('offlineSong').options=Array.from({length:4},()=>({}));}
  append(...x){this.children.push(...x);}prepend(...x){this.children.unshift(...x);}replaceChildren(){this.children=[];}setAttribute(){}scrollIntoView(){}querySelectorAll(){return beats;}
  add(o){if(!this.options.length)this.value=o.value;this.options.push(o);}
 }
 const library=new Element();nodes.set('songList',{parentElement:library});let connected=false,now=10000,tick;const sent=[];
 const parsed={names:['Track'],notes:[{track:0}]};
 const codec={status:d=>d,json:()=>parsed,adapt:()=>({kept:1,source:1,dropped:0,black:0,octaves:0,peak:1,events:[{}],notes:[[0,1,0]]}),name:n=>'C'+n};
 class Transfer{constructor(){this.busy=false;}receive(){}cancel(){}upload(){return Promise.resolve();}}
 const scope={document:{createElement:()=>new Element(),getElementById:id=>nodes.get(id),activeElement:null},PracticeCodec:codec,PracticeTransfer:Transfer,Option:class{constructor(label,value){this.value=value;}},Date:{now:()=>now},setInterval:cb=>{tick=cb;},fetch:async()=>({ok:true,json:async()=>({scores:[]})}),location:{href:'http://localhost/natural35.html'},URL,Response,Uint8Array,Number,Set};
 vm.createContext(scope);vm.runInContext(fs.readFileSync('web/practice-ui.js','utf8'),scope);
 scope.OfflinePractice.mount({linked:()=>connected,mock:()=>false,send:(c,d)=>sent.push([c,d]),release(){}});
 return{nodes,sent,api:scope.OfflinePractice,connect(){connected=true;tick();},advance(ms){now+=ms;tick();},disconnect(){connected=false;scope.OfflinePractice.reset();},async import(){await nodes.get('offlineImport').onchange({target:{files:[{name:'test.json',size:12,text:async()=>'{}'}],value:'file'}});}};
}
test('missing board capability has a bounded query, explanation and retry',()=>{
 const f=fixture();assert.equal(f.nodes.get('offlineStart').disabled,true);f.connect();assert.equal(f.sent.filter(x=>x[0]===0x48).length,1);
 f.advance(2000);f.advance(2000);f.advance(5000);assert.match(f.nodes.get('offlineState').textContent,/新版位流/);assert.equal(f.sent.length,3);f.advance(60000);assert.equal(f.sent.length,3);
 f.nodes.get('offlineReconnect').onclick();assert.equal(f.sent.length,4);assert.match(f.nodes.get('offlineState').textContent,/检测/);
});
test('adapted score uploads only after capability readback and disables on disconnect',async()=>{
 const f=fixture();await f.import();assert.equal(f.nodes.get('offlineUpload').disabled,true);assert.match(f.nodes.get('offlineReady').textContent,/先连接/);
 f.connect();assert.equal(f.nodes.get('offlineUpload').disabled,true);
 f.api.receive({ready:false,bpm:120,song:0,hits:0,misses:0});assert.equal(f.nodes.get('offlineUpload').disabled,false);assert.equal(f.nodes.get('offlineSong').options[3].disabled,true);
 f.api.receive({ready:true,bpm:120,song:3,hits:0,misses:0});assert.equal(f.nodes.get('offlineSong').options[3].disabled,false);
 f.disconnect();assert.equal(f.nodes.get('offlineUpload').disabled,true);assert.equal(f.nodes.get('offlineStart').disabled,true);
});
