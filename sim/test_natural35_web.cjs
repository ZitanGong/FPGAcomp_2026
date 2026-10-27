const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),path=require('path');
const P=require('../web/natural35.js'),el={};
class E{
 constructor(tag='div'){this.tagName=tag.toUpperCase();this.children=[];this.disabled=false;this._value='';this.textContent='';this.checked=false;this.dataset={};this.style={};this.attrs={};const classes=new Set();this.classList={toggle(c,on){if(on)classes.add(c);else classes.delete(c)},contains:c=>classes.has(c)};}
 set value(v){this._value=String(v)}get value(){return this._value}
 set innerHTML(s){this._html=s;this.children=parse(s)}get innerHTML(){return this._html||''}
 append(...v){this.children.push(...v)}replaceChildren(...v){this.children=v}
 setAttribute(k,v){this.attrs[k]=String(v)}removeAttribute(k){delete this.attrs[k]}
 setPointerCapture(){}addEventListener(){}click(){this.onclick?.()}
}
function parse(s){return [...s.matchAll(/<([a-z][\w:-]*)\b([^>]*)>/gi)].map(([,tag,attrs])=>{
 const e=new E(tag);for(const [,k,v] of attrs.matchAll(/([\w-]+)="([^"]*)"/g)){
  e.attrs[k]=v;if(k==='id'){e.id=v;el[v]=e}else if(k==='value')e.value=v;else if(k.startsWith('data-'))e.dataset[k.slice(5)]=v;
 }e.disabled=/\bdisabled(?:\s|$|>)/.test(attrs);return e;
})}
const html=fs.readFileSync(path.join(__dirname,'../web/natural35.html'),'utf8');
parse(html);const main=new E('main'),sends=[];
el.source.value='ble';el.volume.value='2';el.timbre.value='3';el.layout.value='1';
const ctx={document:{getElementById:id=>el[id]||null,createElement:t=>new E(t),querySelector:s=>{assert.equal(s,'main');return main},addEventListener(){}},AndroidNative:{send:h=>sends.push(Buffer.from(h,'hex')),scan(){},disconnect(){}},setTimeout:()=>1,clearTimeout(){},setInterval:()=>1,clearInterval(){},addEventListener(){},console};
vm.createContext(ctx);
const scripts=[...html.matchAll(/<script\s+src="([^"]+)"/g)].map(m=>m[1]);
assert.deepEqual(scripts,['performance-controls.js','effects-controls.js','reverb-controls.js','natural35.js']);
for(const file of scripts)vm.runInContext(fs.readFileSync(path.join(__dirname,'../web',file),'utf8'),ctx,{filename:file});
assert.equal(typeof ctx.PerformanceControls.mount,'function');assert.equal(typeof ctx.EffectsControls.mount,'function');
assert(el.demoApply&&el.fxApply,'production control panels must mount');assert(el.demoApply.disabled&&el.fxApply.disabled);
function checkLayout(layout){const lo=layout===1?0:1,hi=layout===3?3:4;assert.equal(el.keyboard.children.length,(hi-lo+1)*7);
 for(let row=hi;row>=lo;row--)for(let col=0;col<7;col++){const b=el.keyboard.children[(hi-row)*7+col],n=row*7+col;assert.equal(b.dataset.note,n);assert.equal(b.children[0].textContent,P.name(n));}
}
function feed(v,l=1,t=3,flags=1,enabled=0){const d=[v,l,flags,t,0,0,0,0,0,0,0];if(v>=4)d.push(enabled,0,0,1,0,2,0,0,128,3,0);ctx.matrixNativeEvent('data',Buffer.from(P.frame(134,d)).toString('hex'))}
function pointer(id=1){return {pointerId:id,preventDefault(){}}}
function mask(){assert.equal(sends.at(-1)[1],P.CMD.GATE);return P.readMask(sends.at(-1).slice(3,8))}
checkLayout(1);ctx.matrixNativeEvent('connected','test');
for(const v of [1,2]){feed(v);assert(el.timbre.disabled&&el.layout.disabled,'old protocol must remain disabled')}
for(const v of [3,4,5])for(const l of [1,2,3]){
 feed(v,l);assert(!el.timbre.disabled&&!el.layout.disabled);checkLayout(l);
 for(const b of el.keyboard.children){const e=pointer();b.onpointerdown(e);assert.equal(mask(),1n<<BigInt(b.dataset.note));b.onpointerup(e);assert.equal(mask(),0n)}
}
feed(5,1);for(const t of [0,1,2,3]){el.timbre.value=t;sends.length=0;el.timbre.onchange();assert(!sends.some(p=>p[1]===P.CMD.LAYOUT));assert.equal(sends.at(-1)[1],P.CMD.TIMBRE);assert.equal(sends.at(-1)[3],t)}
el.testC.onpointerdown(pointer(5));assert.equal(mask(),1n<<14n);el.testC.onpointerup(pointer(5));assert.equal(mask(),0n);
el.volume.value=7;el.test32.onpointerdown(pointer(6));assert.equal(el.volume.value,'2');assert.equal(mask(),(1n<<32n)-1n);el.test32.onpointerup(pointer(6));assert.equal(mask(),0n);
feed(4,1,3);assert(el.demoApply.disabled,'v4 piano ADSR unavailable');feed(5,1,3);assert(!el.demoApply.disabled,'v5 piano ADSR available');
feed(5,1,1,3);assert.match(el.state.textContent,/含半音/);assert.match(el.state.textContent,/锁定起音八度/);
el.expression.checked=true;el.expression.onchange();
feed(4,1,1,3);assert(el.demoApply.disabled,'old continuous engine must not offer ADSR');
feed(5,1,1,3,1);assert(!el.demoApply.disabled,'new continuous organ must allow ADSR');
assert(el.demoBend.disabled&&el.demoHold.disabled,'continuous pitch uses touch gestures, not remote C4/bend controls');
assert.match(el.demoStatus.textContent,/连续表情ADSR已回读确认/);
el.demoA.value=200;el.demoD.value=300;el.demoS.value=25;el.demoR.value=500;
sends.length=0;el.demoApply.onclick();
assert.deepEqual(sends.map(p=>p[1]),[33,34,36,37,38,39,35,34,67]);
assert.equal(sends.find(p=>p[1]===36).readUInt16LE(3),10254);
assert.equal(sends.find(p=>p[1]===38).readUInt16LE(3),16384);
assert(!sends.some(p=>p[1]===P.CMD.EXPRESSION),'applying ADSR must retain continuous mode');
feed(5,1,3);assert(!el.demoApply.disabled,'inactive continuous checkbox must not block piano ADSR');
el.expression.checked=false;el.expression.onchange();feed(5,1,1);
ctx.matrixNativeEvent('data',Buffer.from(P.frame(0x87,[1,3,0,0,3,0,0,32,0,64,3,0,0,64])).toString('hex'));
assert(!el.fxApply.disabled,'valid hardware effects reply enables panel');sends.length=0;el.fxApply.onclick();assert.deepEqual(sends.map(p=>p[1]),[41,42,43,40,68]);
assert(el.rvApply.disabled,'room needs its own capability reply');
ctx.matrixNativeEvent('data',Buffer.from(P.frame(0x88,[1,1,0,0,0,32,0,0])).toString('hex'));
assert(!el.rvApply.disabled);el.rvEnable.checked=true;el.rvWet.value=30;sends.length=0;el.rvApply.onclick();
assert.deepEqual(sends.map(p=>p[1]),[45,44,69]);assert.equal(sends[1][3],1);
ctx.matrixNativeEvent('data',Buffer.from(P.frame(0x88,[1,1,1,1,102,38,0,0])).toString('hex'));
assert.match(el.rvStatus.textContent,/已同步/);assert.match(el.rvEcho.textContent,/开启/);
el.rvOff.onclick();assert.equal(sends.at(-2)[1],44);assert.equal(sends.at(-2)[3],0);
assert(el.rvDecay.disabled&&el.rvDamping.disabled,'old reverb firmware keeps advanced settings disabled');
ctx.matrixNativeEvent('data',Buffer.from(P.frame(0x89,[1,1,2,1,2,1,4,0])).toString('hex'));
assert(!el.rvDecay.disabled&&!el.rvDamping.disabled);el.rvDecay.value=3;el.rvDamping.value=0;sends.length=0;el.rvApply.onclick();
assert.deepEqual(sends.map(p=>p[1]),[46,47,70,45,44,69]);
ctx.matrixNativeEvent('data',Buffer.from(P.frame(0x89,[1,1,3,0,2,1,4,0])).toString('hex'));
assert.match(el.rvStatus.textContent,/等待/,'requested settings alone cannot confirm application');
ctx.matrixNativeEvent('data',Buffer.from(P.frame(0x89,[1,1,3,0,3,0,4,0])).toString('hex'));
assert.match(el.rvExtraEcho.textContent,/2.5秒/);assert.match(el.rvExtraEcho.textContent,/明亮/);
for(const l of [0,4]){feed(5,l);assert(el.timbre.disabled&&el.layout.disabled,'invalid layout disables performance')}
feed(5,2);checkLayout(2);ctx.matrixNativeEvent('disconnected','test');assert(el.timbre.disabled&&el.demoApply.disabled&&el.fxApply.disabled&&el.rvApply.disabled);
console.log('PASS natural35 web: production panels mount; v3/v4/v5 protocol guards; 35/28/21-key layouts and masks; four timbres; ADSR/FX commands; continuous-pitch description. DOM model, not browser/hardware verification.');
