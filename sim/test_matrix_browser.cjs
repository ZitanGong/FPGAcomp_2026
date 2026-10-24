const fs=require('fs'),vm=require('vm'),assert=require('assert'),path=require('path');
const P=require('../web/matrix32.js');
class Element{
 constructor(){this.children=[];this.disabled=false;this.value='';this.textContent='';this.checked=false;this.dataset={};this.style={};this.classList={toggle(){}};}
 append(...x){this.children.push(...x);}replaceChildren(...x){this.children=x;}setPointerCapture(){}removeAttribute(){}
}
async function main(){
 const ids=[...fs.readFileSync(path.join(__dirname,'../web/matrix32.html'),'utf8').matchAll(/id="([^"]+)"/g)].map(x=>x[1]);
 const el=Object.fromEntries(ids.map(x=>[x,new Element()]));el.source.value='ble';el.layout.value='1';el.timbre.value='1';
 const writes=[],callbacks={},holds=[];let session=0,request=null,notification=null;
 const notify={properties:{notify:true},addEventListener:(type,fn)=>notification=fn,startNotifications:async()=>notify};
 const writer={properties:{write:true},writeValueWithResponse:packet=>{writes.push(Array.from(packet));if(session===1 && writes.length===1)return new Promise((resolve,reject)=>holds.push({resolve,reject}));return Promise.resolve();}};
 const battery={uuid:'battery',getCharacteristics:async()=>[{properties:{notify:true},startNotifications:()=>{throw Error('Wrong service');}}]};
 const uart={uuid:'9ecadc24-0ee5-a9e0-93f3-a3b50100406e',getCharacteristics:async()=>[notify,writer]};
 const device={name:'ATK test',addEventListener:(type,fn)=>callbacks[type]=fn,gatt:{connected:false,
  connect:async()=>{session++;device.gatt.connected=true;return {getPrimaryServices:async()=>[battery,uart]};},
  disconnect:()=>{device.gatt.connected=false;callbacks.gattserverdisconnected();}}};
 const context={document:{getElementById:x=>el[x],createElement:()=>new Element(),addEventListener(){},hidden:false},
  navigator:{bluetooth:{requestDevice:async options=>{request=options;return device;}}},isSecureContext:true,
  setTimeout:()=>1,clearTimeout(){},setInterval:()=>1,clearInterval(){},addEventListener(){},console};
 vm.createContext(context);vm.runInContext(fs.readFileSync(path.join(__dirname,'../web/matrix32.js'),'utf8'),context);
 await el.connect.onclick();assert(request.optionalServices.includes(uart.uuid));assert.equal(writes.length,1);assert.equal(writes[0][1],67);
 // A disconnected write may remain unresolved in a browser stack. It must not
 // block a NEW connection or disconnect that new connection on late rejection.
 callbacks.gattserverdisconnected();device.gatt.connected=false;
 await el.connect.onclick();await new Promise(setImmediate);
 assert.equal(writes.length,3,'Old unresolved write blocked reconnect capability/status probes');
 assert.equal(writes[1][1],67);assert.equal(writes[2][1],65);
 holds[0].reject(Error('Late failure from old link'));await new Promise(setImmediate);
 assert.equal(el.connection.textContent,'ATK test');assert(!el.disconnect.disabled);
 function feed(cmd,data){const bytes=P.frame(cmd,data);notification({target:{value:new DataView(bytes.buffer)}});}
 feed(134,[1,1,1,1,0,0,0,0,0,0,0]);assert(!el.layout.disabled);
 el.keyboard.children[34].onpointerdown({pointerId:7,preventDefault(){}});await new Promise(setImmediate);
 assert.deepEqual(writes.at(-1).slice(3,8),[0,0,0,0,4]);
 await el.disconnect.onclick();assert(el.layout.disabled);
 console.log('PASS browser BLE: ATK service access, same-service UART pair, real notification parser, high-bit gate, disconnect/reconnect with unresolved old write and stale rejection isolation');
}
main().catch(e=>{console.error(e);process.exitCode=1;});
