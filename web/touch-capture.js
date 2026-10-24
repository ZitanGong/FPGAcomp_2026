'use strict';
const P=TouchCapture, $=id=>document.getElementById(id), sleep=ms=>new Promise(r=>setTimeout(r,ms));
const state={link:null, pending:null, busy:false, recording:null, frame:null, selected:5, playTimer:null, reader:null, writer:null, port:null, device:null, readTask:null, epoch:0, status:null};
const colours=['#f3df6c','#fb8fc0','#7acbff','#e7a1ff'];
function log(s){const l=$('log'); l.textContent=`${new Date().toLocaleTimeString()} ${s}\n`+l.textContent.slice(0,5000);}
function controls(){const on=!!state.link,b=state.busy; for(const id of ['snapshot','capture','recover']) $(id).disabled=!on||b;
  $('connect').disabled=on||b;$('disconnect').disabled=!on||b;$('transport').disabled=on||b;
  $('save').disabled=!state.recording||b;for(const id of ['demo','file']) $(id).disabled=b;
  $('play').disabled=!state.recording||b;$('seek').disabled=!state.recording||b;}
const parser=new P.Parser(p=>{
  try {
    if(p.kind===0x80) state.status=P.decodeStatus(p.payload);
    if(state.pending && state.pending.match(p)){const q=state.pending;state.pending=null;clearTimeout(q.timer);q.resolve(p);}
  } catch(e){log(e.message);}
});
function feed(a){parser.feed(a);}
async function request(cmd,args=[],match=p=>p.kind===0x80,timeout=5000){
  if(!state.link) throw Error('连接已断开'); if(state.pending) throw Error('上一请求尚未完成');
  const reply=new Promise((resolve,reject)=>{state.pending={resolve,reject,match,timer:setTimeout(()=>{state.pending=null;reject(Error('等待诊断响应超时：确认已下载v13记录版，或使用“取回板上已有记录”重试'));},timeout)};});
  try{await state.link.write(P.packet(cmd,args));}catch(e){const q=state.pending;state.pending=null;if(q){clearTimeout(q.timer);q.reject(e);}}
  return reply;
}
async function fetchFrame(index,session){
  for(let retry=0;retry<3;retry++){
    try{return P.decodeFrame((await request(6,[index],p=>p.kind===0x82 && P.decodeFrame(p.payload).index===index && P.decodeFrame(p.payload).session===session)).payload);}
    catch(e){if(retry===2)throw e;log(`第${index+1}帧重读：${e.message}`);await sleep(250);}
  }
}
async function operation(fn){if(state.busy)return;state.busy=true;stopPlay();controls();try{await fn();}catch(e){log(e.message);$('progress').textContent='操作未完成，已保留上次完整记录';}finally{state.busy=false;controls();}}
function lost(message='连接已断开'){
  state.link=null;state.epoch++;$('connection').textContent=message;
  if(state.pending){const p=state.pending;state.pending=null;clearTimeout(p.timer);p.reject(Error(message));}controls();
}
async function disconnect(){
  lost();
  if(state.device?.gatt.connected)state.device.gatt.disconnect();state.device=null;
  if(state.reader)await state.reader.cancel().catch(()=>{});
  if(state.readTask)await state.readTask.catch(()=>{});
  if(state.writer){state.writer.releaseLock();state.writer=null;}
  if(state.port){await state.port.close().catch(()=>{});state.port=null;}
}
async function serialConnect(){
  if(!navigator.serial)throw Error('请在Edge/Chrome中通过 localhost 打开');
  state.port=await navigator.serial.requestPort();await state.port.open({baudRate:115200});
  state.writer=state.port.writable.getWriter();state.reader=state.port.readable.getReader();
  const reader=state.reader,port=state.port;
  state.link={write:a=>state.writer.write(a)};
  state.readTask=(async()=>{try{while(true){const r=await reader.read();if(r.done)break;if(r.value)feed(r.value);}}catch(e){log(e.message);}finally{reader.releaseLock();if(state.reader===reader)state.reader=null;if(state.port===port)lost();}})();
}
async function bleConnect(){
  if(!navigator.bluetooth)throw Error('请在支持Web Bluetooth的Edge/Chrome中通过localhost打开');
  const services=[0xffe0,0xffe1,0xfff0,0xfff1,0xff00,0xff01,
    '9ecadc24-0ee5-a9e0-93f3-a3b50100406e','9ecadc24-0ee5-a9e0-93f3-a3b50300406e','9ecadc24-0ee5-a9e0-93f3-a3b50200406e'];
  for(let u of $('service').value.split(/[\s,;]+/).filter(Boolean)){if(/^[0-9a-f]{4}$/i.test(u))u=parseInt(u,16);services.push(u);}
  const d=await navigator.bluetooth.requestDevice({acceptAllDevices:true,optionalServices:services});
  state.device=d;d.addEventListener('gattserverdisconnected',()=>{if(state.device===d)lost();});
  const server=await d.gatt.connect();let writer,reader;
  for(const s of await server.getPrimaryServices())for(const c of await s.getCharacteristics()){
    if(!writer&&(c.properties.write||c.properties.writeWithoutResponse))writer=c;
    if(!reader&&(c.properties.notify||c.properties.indicate))reader=c;
  }
  if(!writer||!reader)throw Error('未找到双向透传特征，请补充服务UUID后重连');
  reader.addEventListener('characteristicvaluechanged',e=>{const v=e.target.value;feed(new Uint8Array(v.buffer,v.byteOffset,v.byteLength));});
  await reader.startNotifications();
  state.link={write:a=>writer.properties.write ? writer.writeValueWithResponse(a) : writer.writeValueWithoutResponse(a)};
}
$('connect').onclick=()=>operation(async()=>{
  if(state.port||state.device)await disconnect();
  parser.buffer=new Uint8Array();parser.badCrc=0;parser.discarded=0;
  try{if($('transport').value==='serial')await serialConnect();else await bleConnect();
    const s=P.decodeStatus((await request(1)).payload);$('connection').textContent='v13诊断固件已连接';
    log(`协议确认：${s.capacity}帧缓存，${s.tickUs} µs时间单位，已有${s.count}帧`);$('progress').textContent='可以开始记录';
  }catch(e){await disconnect();throw e;}
});
$('disconnect').onclick=()=>operation(disconnect);
$('snapshot').onclick=()=>operation(async()=>{const f=P.decodeFrame((await request(2,[],p=>p.kind===0x81)).payload);render(f,'硬件单帧预览');$('progress').textContent='预览不计入导出记录';});
function info(){return{scenario:$('scenario').value,expectedFingers:Number($('expected').value),note:$('note').value.trim()};}
$('scenario').onchange=()=>{const s=$('scenario').value;$('expected').value=s==='空载'?0:s==='六指和弦'?6:s.startsWith('单指')?1:2;};
async function retrieve(s,labels){
  if(s.capturing||s.writing)throw Error('板上仍在记录，请稍后取回');if(!s.count)throw Error('板上没有记录');
  const fs=[];
  for(let i=0;i<s.count;i++){const f=await fetchFrame(i,s.session);fs.push(f);render(f,'硬件记录取回中');$('progress').textContent=`取回 ${i+1}/${s.count} 帧`;}
  const r={schema:P.SCHEMA,source:'hardware',createdAt:new Date().toISOString(),firmware:'touch-capture-v13',
    transport:$('transport').value,tickUs:100,coordinateSpace:{width:1024,height:576,origin:'bottom-left'},
    annotation:labels,expectedFrames:s.count,crcErrors:parser.badCrc,frames:fs};
  load(r);$('progress').textContent=`完整取回${fs.length}帧；可以保存JSON`;log('完整记录已载入；请保存原始JSON。这里没有把四触点结果当作真实手指数。');
}
$('capture').onclick=()=>operation(async()=>{
  const labels=info(),period=Number($('period').value);
  for(let i=3;i>0;i--){$('progress').textContent=`${i} 秒后开始：${labels.scenario}`;await sleep(1000);if(!state.link)throw Error('连接已断开');}
  let s=P.decodeStatus((await request(3,[period])).payload);
  if(s.result||!s.capturing)throw Error('记录请求未接受，请先取回已有记录或等待传输完成');
  const session=s.session;log(`开始批次${session}，${period}ms间隔；现在做按压动作`);$('progress').textContent='正在板上记录…';
  await sleep(period*s.capacity+100);
  for(let n=0;n<20;n++){s=P.decodeStatus((await request(1)).payload);if(!s.capturing&&!s.writing)break;await sleep(100);}
  if(s.session!==session||s.count!==s.capacity)throw Error('批次不一致或记录不完整，请使用取回按钮检查');
  await retrieve(s,labels);
});
$('recover').onclick=()=>operation(async()=>retrieve(P.decodeStatus((await request(1)).payload),info()));
$('save').onclick=()=>{const r=state.recording;if(!r)return;const url=URL.createObjectURL(new Blob([JSON.stringify(r,null,2)],{type:'application/json'}));
  const a=document.createElement('a');a.href=url;a.download=`touch-${r.source}-${r.frames[0].session}-${new Date().toISOString().replace(/[:.]/g,'-')}.json`;a.click();setTimeout(()=>URL.revokeObjectURL(url),10000);};
$('file').onchange=()=>operation(async()=>{const f=$('file').files[0];if(f){load(JSON.parse(await f.text()));log('已载入本地记录：'+f.name);}});
const NS='http://www.w3.org/2000/svg', polygons=new Map(), overlay=document.createElementNS(NS,'g');
for(const c of BOARD.cells){const p=document.createElementNS(NS,'polygon');p.setAttribute('points',c.pts);p.setAttribute('fill','#173643');p.addEventListener('click',()=>{state.selected=c.i;if(state.frame)render(state.frame);});$('board').append(p);polygons.set(c.i,p);}
$('board').append(overlay);
function heat(v){let s=Math.max(0,Math.min(255,v*2));if(v<0)return '#254d88';if(s<64)return `rgb(0,${s*4},${255-s*2})`;if(s<128)return `rgb(${(s-64)*4},255,${128-(s-64)*2})`;if(s<192)return `rgb(255,${255-(s-128)*2},0)`;return `rgb(255,${126-(s-192)*2},0)`;}
function render(f,source){state.frame=f;if(source)$('source').textContent=source;
  for(const c of BOARD.cells){const chip=Math.floor(c.i/12),good=(f.ready>>chip&1)&&!(f.fault>>chip&1)&&f.ageTicks[chip]<=200;
    const p=polygons.get(c.i);p.setAttribute('fill',good?heat(f.delta[c.i]):'#33414a');p.classList.toggle('selected',c.i===state.selected);
    p.setAttribute('stroke-dasharray',good?'':'30 20');}
  overlay.replaceChildren();
  const w=5585,h=3162.84;
  for(const p of f.points){if(!p.valid)continue;const c=document.createElementNS(NS,'circle');c.setAttribute('cx',p.x/1023*w);c.setAttribute('cy',(1-p.y/575)*h);c.setAttribute('r',65);c.setAttribute('fill','none');c.setAttribute('stroke',colours[p.id]);c.setAttribute('stroke-width',20);overlay.append(c);}
  for(const p of f.rawPoints){if(!p.valid)continue;const x=p.x/1023*w,y=(1-p.y/575)*h,c=document.createElementNS(NS,'path');c.setAttribute('d',`M${x-50},${y}h100 M${x},${y-50}v100`);c.setAttribute('stroke',colours[p.id]);c.setAttribute('stroke-width',12);overlay.append(c);}
  const c=BOARD.cells.find(c=>c.i===state.selected),i=c.i,chip=Math.floor(i/12),ages=f.ageTicks;
  $('details').textContent=`${c.n} · 通道${i} · 芯片${chip}\nbaseline = ${f.baseline[i]} × 4\nfiltered = ${f.filtered[i]}\n有符号差值 = ${f.delta[i]}\n芯片数据年龄 = ${ages[chip]===65535?'未刷新/已超量程':(ages[chip]*.1).toFixed(1)+' ms'}\nready=${f.ready>>chip&1} fault=${f.fault>>chip&1} OOR=${+f.oor[i]}\n原因码=${f.reason>>(chip*2)&3}\n旧算法触点数 = ${f.points.filter(p=>p.valid).length}\n映射结果年龄 = ${(f.mappingAgeTicks*.1).toFixed(1)} ms`;
}
function load(r){P.validateRecording(r);if(r.tickUs!==100)throw Error('记录时间单位不兼容');const coords=r.coordinateSpace;if(!coords||coords.width!==1024||coords.height!==576||coords.origin!=='bottom-left')throw Error('当前回放仅支持1024×576、左下原点的记录');
  stopPlay();state.recording=r;const s=P.summarize(r);$('seek').max=r.frames.length-1;$('seek').value=0;$('seek').disabled=false;$('play').disabled=false;
  $('summary').textContent=`来源：${s.source==='hardware'?'实板记录':s.source==='simulation'?'RTL仿真':'模拟演示'}\n${s.frames}帧 · 首末帧跨度${s.durationMs.toFixed(1)} ms\n采样间隔 ${s.minIntervalMs.toFixed(1)}—${s.maxIntervalMs.toFixed(1)} ms\n缺失帧 ${s.missingFrames}\n状态异常/陈旧帧 ${s.unhealthyFrames}\n差值范围 ${s.minDelta}—${s.maxDelta}\n旧算法最多显示 ${s.maxDisplayedContacts}点\n预期手指数仅为人工标注，尚未自动评分。`;
  show(0);controls();
}
function show(i){const r=state.recording;if(!r)return;$('seek').value=i;render(r.frames[i],r.source==='hardware'?'实板记录':r.source==='simulation'?'RTL仿真记录':'模拟演示 · 非实板');$('frame').textContent=`${i+1}/${r.frames.length} · ${(((r.frames[i].tick-r.frames[0].tick)>>>0)*.1).toFixed(1)} ms`;}
function stopPlay(){clearTimeout(state.playTimer);state.playTimer=null;$('play').textContent='播放';}
$('seek').oninput=()=>{stopPlay();show(Number($('seek').value));};
$('play').onclick=()=>{if(state.playTimer)return stopPlay();let i=Number($('seek').value);if(i===state.recording.frames.length-1)i=0;$('play').textContent='暂停';
  const step=()=>{show(i);if(++i>=state.recording.frames.length)return stopPlay();const fs=state.recording.frames;state.playTimer=setTimeout(step,Math.min(2000,Math.max(1,((fs[i].tick-fs[i-1].tick)>>>0)*.1)));};step();};
$('demo').onclick=()=>{const frames=[];for(let j=0;j<96;j++){const baseline=Array(108).fill(150),filtered=Array(108).fill(600);const x=1500+j*15,y=1600;
  for(const c of BOARD.cells){const d=50*Math.exp(-((c.cx-x)**2+(c.cy-y)**2)/(2*360**2));filtered[c.i]=600-Math.round(d);}
  const pts=Array.from({length:4},(_,id)=>({id,valid:id===0,x:Math.round(x/5585*1023),y:Math.round((1-y/3162.84)*575)}));
  frames.push({tick:j*50,index:j,session:0,ready:511,fault:0,reason:0,fresh:511,ageTicks:Array(9).fill(0),oor:Array(108).fill(false),points:pts,rawPoints:pts,notes:0,mappingAgeTicks:0,mappingSeen:true,periodMs:5,baseline,filtered});}
  load({schema:P.SCHEMA,source:'synthetic',tickUs:100,coordinateSpace:{width:1024,height:576,origin:'bottom-left'},annotation:{scenario:'模拟移动单指'},frames});log('已载入模拟数据，仅验证页面与回放，不代表实板效果。');};
controls();
