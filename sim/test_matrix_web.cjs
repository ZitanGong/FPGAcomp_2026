const fs=require('fs'),vm=require('vm'),assert=require('assert'),path=require('path');
const P=require('../web/matrix32.js');
for(let n=0;n<35;n++){const mask=1n<<BigInt(n);assert.equal(P.readMask(P.maskBytes(mask)),mask);}
for(let n=0;n<21;n++)assert.equal(P.legacyMask(P.legacyMask(1n<<BigInt(n)),true),1n<<BigInt(n));
assert.throws(()=>P.maskBytes(1n<<35n));
let got=[];const parser=new P.Parser((cmd,data)=>got.push({cmd,data}));
const good=P.frame(134,[1,1,1,0,32,3,...P.maskBytes((1n<<32n)-1n)]);
parser.feed([1,2,3,...good.slice(0,7)]);assert.equal(got.length,0);parser.feed(good.slice(7));assert.equal(got.length,1);
const bad=Array.from(good);bad[bad.length-1]^=1;parser.feed([...bad,...good]);assert.equal(got.length,2);
class Element{
 constructor(){this.children=[];this.disabled=false;this.value='';this.textContent='';this.checked=false;this.dataset={};this.style={};this.classes=new Set();this.classList={toggle:(k,v)=>v?this.classes.add(k):this.classes.delete(k)};}
 append(...items){this.children.push(...items);}replaceChildren(...items){this.children=items;}addEventListener(){}setPointerCapture(){}removeAttribute(){}
}
const ids=[...fs.readFileSync(path.join(__dirname,'../web/matrix32.html'),'utf8').matchAll(/id="([^"]+)"/g)].map(x=>x[1]);
const el=Object.fromEntries(ids.map(id=>[id,new Element()]));el.source.value='ble';el.layout.value='1';el.timbre.value='1';el.volume.value='3';
const sends=[],events={};const context={document:{getElementById:id=>el[id],createElement:()=>new Element(),addEventListener:(type,fn)=>events['document:'+type]=fn,hidden:false},
 AndroidNative:{send:hex=>sends.push(Uint8Array.from(hex.match(/../g),h=>parseInt(h,16))),scan(){},disconnect(){}},
 setTimeout:fn=>{events.timeout=fn;return 1;},clearTimeout(){},setInterval:()=>1,clearInterval(){},addEventListener:(type,fn)=>events[type]=fn,console};
vm.createContext(context);vm.runInContext(fs.readFileSync(path.join(__dirname,'../web/matrix32.js'),'utf8'),context);
assert.equal(el.keyboard.children.length,35);assert(el.layout.disabled);assert.equal(sends.length,0);
context.matrixNativeEvent('connected','native test');assert.equal(sends.at(-2)[1],67);assert.equal(sends.at(-1)[1],65);assert(el.layout.disabled,'A BLE connection alone must not fake matrix capability');
function feed(cmd,data){context.matrixNativeEvent('data',Buffer.from(P.frame(cmd,data)).toString('hex'));}
feed(134,[1,1,1,1,0,0,0,0,0,0,0]);assert(!el.layout.disabled);
const down={pointerId:1,preventDefault(){}};el.keyboard.children[34].onpointerdown(down);
assert.equal(sends.at(-1)[1],33);assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[0,0,0,0,4]);
el.keyboard.children[34].onpointerup(down);assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[0,0,0,0,0]);
el.volume.value='6';el.test32.onpointerdown(down);
assert.equal(sends.at(-2)[1],2);assert.equal(sends.at(-2)[3],2);assert.equal(el.volume.value,'2');
assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[255,255,255,255,0]);events.blur();assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[0,0,0,0,0]);assert.equal(el.volume.value,'2');
const chord={pointerId:100,preventDefault(){}},extra={pointerId:101,preventDefault(){}};
el.test32.onpointerdown(chord);el.keyboard.children[34].onpointerdown(extra);
assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[255,255,255,255,4]);
el.test32.onpointerup(chord);assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[0,0,0,0,4]);
el.keyboard.children[34].onpointerup(extra);assert.deepEqual(Array.from(sends.at(-1).slice(3,8)),[0,0,0,0,0]);
feed(134,[1,2,1,0,32,0,255,255,255,255,0]);assert.equal(el.keyboard.children.length,32);assert.equal(el.voices.textContent,32);assert.equal(el.keyboard.children.filter(b=>b.classes.has('on')).length,32);
el.timbre.value='3';el.timbre.onchange();assert.equal(sends.at(-2)[1],32);assert.equal(sends.at(-2)[3],0);assert.equal(sends.at(-1)[1],1);assert.equal(sends.at(-1)[3],3);
feed(134,[1,0,0,3,0,0,0,0,0,0,0]);assert.equal(el.keyboard.children.length,21);assert(el.test32.disabled);
assert(el.expression.disabled,'Piano/pluck must not advertise continuous pitch control');
el.keyboard.children[7].onpointerdown(down);assert.equal(sends.at(-1)[1],14);assert.deepEqual(Array.from(sends.at(-1).slice(3,6)),[0,8,0]);
feed(130,[0,8,0]);assert(el.keyboard.children[7].classes.has('on'));
context.matrixNativeEvent('disconnected','test');assert(el.layout.disabled);assert(el.keyboard.children.every(b=>!b.classes.has('on')));
context.matrixNativeEvent('connected','old v19');
feed(129,[3,5,0,7,0,16,0,0]);assert(el.timbre.disabled,'Do not enable from legacy status before capability timeout');
events.timeout();assert(el.layout.disabled);assert(el.test32.disabled);assert(!el.timbre.disabled);assert(el.expression.disabled);
assert.equal(el.keyboard.children.length,21);assert.match(el.state.textContent,/v19 原21键/);
sends.length=0;el.keyboard.children[7].onpointerdown(down);
assert.equal(sends.at(-1)[1],14);assert.deepEqual(Array.from(sends.at(-1).slice(3,6)),[0,8,0]);
el.keyboard.children[7].onpointerup(down);assert(!sends.some(x=>x[1]===32 || x[1]===33));
const beforeBlocked=sends.length;el.test32.onpointerdown(down);assert.equal(sends.length,beforeBlocked);
feed(134,[2,2,1,1,0,0,0,0,0,0,0]);assert(el.timbre.disabled);assert(el.keyboard.children.every(b=>b.disabled),'Late unknown protocol must revoke old fallback controls');
context.matrixNativeEvent('disconnected','test');context.matrixNativeEvent('connected','unsupported future matrix');
feed(129,[1,5,0,7,0,16,0,0]);feed(134,[2,2,1,1,0,0,0,0,0,0,0]);events.timeout();
assert(el.timbre.disabled);assert(el.layout.disabled,'Unknown matrix version must not fall back to old commands');
context.matrixNativeEvent('disconnected','test');context.matrixNativeEvent('connected','unknown');
feed(129,[3,5,0,7,0,0,0,0]);events.timeout();assert(el.timbre.disabled);assert(el.layout.disabled);
feed(134,[1,255,1,1,0,0,0,0,0,0,0]);assert(el.layout.disabled);
feed(134,[1,2,1,1,0,0,0,0,0,0,0]);events.timeout();
assert(!el.layout.disabled);assert.equal(el.keyboard.children.length,32);assert(!el.test32.disabled);
context.matrixNativeEvent('disconnected','test');
console.log('PASS matrix web: all35 BigInt bits, CRC/fragments, 35/32/21 layouts, v19-only fallback with no matrix commands, unknown/invalid capability guard and late upgrade, low-volume32 test, pointer/blur releases, legacy mapping/timbre routing and native bridge');
(async()=>{
 const e=Object.fromEntries(ids.map(id=>[id,new Element()]));e.source.value='mock';e.layout.value='1';e.timbre.value='1';e.volume.value='3';
 const ctx={document:{getElementById:id=>e[id],createElement:()=>new Element(),addEventListener(){},hidden:false},setTimeout:()=>1,clearTimeout(){},setInterval:()=>1,clearInterval(){},addEventListener(){},console};
 vm.createContext(ctx);vm.runInContext(fs.readFileSync(path.join(__dirname,'../web/matrix32.js'),'utf8'),ctx);await e.connect.onclick();
 const finger=n=>({pointerId:n,preventDefault(){}});
 e.keyboard.children[34].onpointerdown(finger(1));assert.equal(e.voices.textContent,1);assert(e.keyboard.children[34].classes.has('on'));
 e.test32.onpointerdown(finger(2));assert.equal(e.voices.textContent,32);assert.equal(e.waiting.textContent,1);assert(e.keyboard.children[34].classes.has('on'),'held high note was stolen');
 e.keyboard.children[34].onpointerup(finger(1));assert.equal(e.waiting.textContent,0);
 for(let n=32;n<35;n++)e.keyboard.children[n].onpointerdown(finger(n));assert.equal(e.waiting.textContent,3);
 e.test32.onpointerup(finger(2));assert.equal(e.voices.textContent,3);assert.equal(e.waiting.textContent,0);for(let n=32;n<35;n++)assert(e.keyboard.children[n].classes.has('on'));
 e.layout.value='0';e.layout.onchange();e.timbre.value='3';e.timbre.onchange();assert(e.expression.disabled);
 e.layout.value='1';e.layout.onchange();assert.equal(e.timbre.value,'1');assert(!e.expression.disabled);
 await e.disconnect.onclick();console.log('PASS mock matrix allocation: all35 pitches, held voices retained, 32-capacity/3-waiting, released-slot reuse and layout-to-organ transition');
})().catch(error=>{console.error(error);process.exitCode=1;});
