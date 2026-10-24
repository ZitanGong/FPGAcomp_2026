const fs=require('fs'),vm=require('vm'),assert=require('assert'),path=require('path');
const P=require('../web/natural35.js');
class E{constructor(){this.children=[];this.disabled=false;this.value='';this.textContent='';this.checked=false;this.dataset={};this.style={};this.classList={toggle(){}};}append(...v){this.children.push(...v)}replaceChildren(...v){this.children=v}setPointerCapture(){}removeAttribute(){}}
const html=fs.readFileSync(path.join(__dirname,'../web/natural35.html'),'utf8');
const el=Object.fromEntries([...html.matchAll(/id="([^"]+)"/g)].map(x=>[x[1],new E()]));
el.source.value='ble';el.volume.value='2';el.timbre.value='3';el.layout.value='1';const sends=[];
const ctx={document:{getElementById:id=>el[id],createElement:()=>new E(),addEventListener(){}},AndroidNative:{send:h=>sends.push(Buffer.from(h,'hex')),scan(){},disconnect(){}},setTimeout:()=>1,clearTimeout(){},setInterval:()=>1,clearInterval(){},addEventListener(){},console};
vm.createContext(ctx);vm.runInContext(fs.readFileSync(path.join(__dirname,'../web/natural35.js'),'utf8'),ctx);
assert.equal(el.keyboard.children.length,35);
for(let r=0;r<5;r++)for(let c=0;c<7;c++){const b=el.keyboard.children[r*7+c],n=(4-r)*7+c;assert.equal(b.dataset.note,n);assert.equal(b.children[0].textContent,['C','D','E','F','G','A','B'][c]+(6-r));}
ctx.matrixNativeEvent('connected','test');
function feed(v,l=1){ctx.matrixNativeEvent('data',Buffer.from(P.frame(134,[v,l,1,3,0,0,0,0,0,0,0])).toString('hex'))}
feed(1);assert(el.timbre.disabled,'v20 chromatic protocol must not be enabled');feed(2);assert(!el.timbre.disabled);assert(el.layout.disabled);
for(let r=0;r<5;r++)for(let c=0;c<7;c++){const b=el.keyboard.children[r*7+c],e={pointerId:1,preventDefault(){}};b.onpointerdown(e);assert.equal(P.readMask(sends.at(-1).slice(3,8)),1n<<BigInt((4-r)*7+c));b.onpointerup(e);}
el.timbre.value='2';sends.length=0;el.timbre.onchange();assert(!sends.some(p=>p[1]===32),'pluck must stay on35 keys');assert.equal(sends.at(-1)[3],2);
el.testC.onpointerdown({pointerId:5,preventDefault(){}});assert.equal(P.readMask(sends.at(-1).slice(3,8)),1n<<14n);
feed(2,2);assert(el.timbre.disabled,'unsupported layout must disable controls');
console.log('PASS natural35 web: reversed rows, all35 key masks, centre C4, four timbres, incompatible protocol guard');
