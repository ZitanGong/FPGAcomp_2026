(function(root){
 'use strict';
 const CMD={TIMBRE:1,VOLUME:2,STOP:5,GATE21:14,EXPRESSION:15,LAYOUT:32,GATE:33,STATUS:67};
 const validMatrix=d=>(d.length===11&&d[0]===3 || d.length===22&&(d[0]===4||d[0]===5))&&d[1]>=1&&d[1]<=3;
 // Retry only an explicit BUSY rejection, not an ambiguous failed command.
 async function writeSafely(write,packet,alive,record,delay=ms=>new Promise(r=>setTimeout(r,ms))){
  for(let attempt=0;attempt<3;attempt++){
   if(!alive())throw Error('连接已更换，取消旧指令');
   try{await write(packet);return;}catch(e){
    if(!/operation.*in progress|GATT.*busy/i.test(e.message)||attempt===2||!alive())throw e;
    record('write-busy',{attempt:attempt+1});await delay(60*(attempt+1));
   }
  }
 }
 function crc8(bytes){let c=0;for(const b of bytes){c^=b;for(let i=0;i<8;i++)c=c&128?((c<<1)^7)&255:(c<<1)&255;}return c;}
 function frame(cmd,data=[]){const b=[cmd,data.length,...data];return Uint8Array.from([165,...b,crc8(b)]);}
 function maskBytes(mask){if(mask<0n || mask>=(1n<<35n))throw Error('35-bit mask out of range');return Array.from({length:5},(_,i)=>Number((mask>>BigInt(8*i))&255n));}
 function readMask(data,offset=0){let v=0n;for(let i=0;i<5;i++)v|=BigInt(data[offset+i]||0)<<BigInt(i*8);return v;}
 function name(n){return ['C','D','E','F','G','A','B'][n%7]+(2+Math.floor(n/7));}
 function legacyMask(mask,inverse=false){let out=0n;for(let p=0;p<21;p++){const e=Math.floor(p/7)*7+(p%7<3?p%7+4:p%7-3);if(mask&(1n<<BigInt(inverse?e:p)))out|=1n<<BigInt(inverse?p:e);}return out;}
 class Parser{constructor(onFrame){this.data=[];this.onFrame=onFrame;}feed(chunk){this.data.push(...chunk);while(this.data.length>=4){if(this.data[0]!==165){this.data.shift();continue;}const len=this.data[2];if(len>64){this.data.shift();continue;}if(this.data.length<len+4)return;const f=this.data.slice(0,len+4);if(crc8(f.slice(1,-1))!==f[f.length-1]){this.data.shift();continue;}this.data.splice(0,len+4);this.onFrame(f[1],f.slice(3,-1));}}}
 const API={CMD,crc8,frame,maskBytes,readMask,name,legacyMask,Parser,validMatrix,writeSafely};
 if(typeof module!=='undefined' && module.exports)module.exports=API;
 root.MatrixProtocol=API;if(typeof document==='undefined')return;
 const $=id=>document.getElementById(id);
 let linked=false,capable=false,matrixCapable=false,physicalSemitones=false,legacyStatus=null,matrixReplySeen=false,mock=false,actualLayout=1,requested=0n,actual=0n,device=null,writer=null;
 let refresh=null,pointers=new Map(),heldTests=new Map(),timeout=null,pending=[],draining=null,linkEpoch=0;
 let matrixAt=0,statusAt=0,matrixFlags=0;
 let connecting=false,connectToken=0,notifyChar=null,notifyHandler=null,disconnectHandler=null;
 const history=[];let connectedAt=0,lastRx=0,rxBytes=0,txBytes=0;
 function record(type,data={}){history.push({at:new Date().toISOString(),type,...data});if(history.length>300)history.shift();}
 function detach(){if(device&&disconnectHandler)device.removeEventListener('gattserverdisconnected',disconnectHandler);if(notifyChar&&notifyHandler)notifyChar.removeEventListener('characteristicvaluechanged',notifyHandler);notifyChar=notifyHandler=disconnectHandler=null;}
 function failLink(reason){record('app-close',{reason});const old=device;detach();disconnected(reason);if(old?.gatt.connected)old.gatt.disconnect();}
 const native=!!root.AndroidNative;
 let demoMock=[0,0,0,0,1,7,20,0,128,14,40];
 function log(t){$('log').textContent=(new Date().toLocaleTimeString()+' '+t+'\n'+$('log').textContent).slice(0,5000);}
 function paint(){root.StudioControls?.notes?.(actual);for(const b of $('keyboard').children){const bit=1n<<BigInt(b.dataset.note);b.classList.toggle('on',!!(actual&bit));b.classList.toggle('pending',!!(requested&bit) && !(actual&bit));b.disabled=!linked || !capable;}}
 function build(layout){$('keyboard').style.gridTemplateColumns='repeat(7,minmax(0,1fr))';$('keyboard').replaceChildren();
  const lo=layout===1?0:1,hi=layout===3?3:4;
  for(let row=hi;row>=lo;row--)for(let col=0;col<7;col++){
   const n=row*7+col,b=document.createElement('button');b.type='button';b.dataset.note=n;
   const label=document.createElement('span');label.textContent=name(n);const number=document.createElement('small');number.textContent=['do','re','mi','fa','sol','la','si'][col];b.append(label,number);
   b.onpointerdown=e=>{if(!linked||!capable)return;e.preventDefault();b.setPointerCapture(e.pointerId);pointers.set(e.pointerId,n);updatePointers();};
   const up=e=>{pointers.delete(e.pointerId);updatePointers();};b.onpointerup=up;b.onpointercancel=up;b.onlostpointercapture=up;$('keyboard').append(b);
  }
  $('range').textContent=`左下 ${name(lo*7)} → 右上 ${name(hi*7+6)} · ${(hi-lo+1)}×7`;$('voiceLabel').textContent='当前按键 / 35声部';paint();
 }
 function controls(){for(const id of ['layout','timbre','volume','expression','testC','release','playFullScore','stopScore'])$(id).disabled=!linked || !capable;$('expression').disabled=!linked || !capable || (Number($('timbre').value)>=2&&!physicalSemitones);$('layout').disabled=!linked || !matrixCapable;$('test32').disabled=!linked || !matrixCapable || actualLayout===0;$('disconnect').disabled=!linked;$('connect').disabled=linked;$('source').disabled=linked;paint();root.PerformanceControls?.refresh?.();root.EffectsControls?.refresh?.();root.ReverbControls?.refresh?.();root.StudioControls?.refresh?.();}
 function received(cmd,d){
  if(cmd===0x8a){root.StudioControls?.received?.(d);return;}
  if(cmd===134){matrixAt=validMatrix(d)?performance.now():0;matrixFlags=validMatrix(d)?d[2]:0;}if(cmd===129&&d.length===8)statusAt=performance.now();
  if(cmd===0x89){root.ReverbControls?.receivedExtra?.(d);return;}
  if(cmd===0x88){root.ReverbControls?.received?.(d);return;}
  if(cmd===0x87){root.EffectsControls?.received?.(d);return;}
  if(cmd===134){
   physicalSemitones=validMatrix(d)&&!!(d[2]&4);
   matrixReplySeen=true;
   if(!validMatrix(d)){
    capable=matrixCapable=false;requested=actual=0n;pointers.clear();heldTests.clear();
    $('voices').textContent=$('waiting').textContent='—';
    root.PerformanceControls?.reset?.();
    $('state').textContent=`未知矩阵协议：收到版本 ${d[0]??'空'}、长度 ${d.length}、布局 ${d[1]??'空'}；本网页支持 v3/11字节、v4或v5/22字节，布局1–3。演奏已禁用，请检查网页/APK与固件是否配套。`;controls();return;
   }
  }
  if(cmd===129 && d.length===8){legacyStatus=d.slice();$('expression').checked=!!(d[5]&4);$('volume').value=d[1];$('volumeValue').textContent=d[1];if(actualLayout===0){$('timbre').value=String(d[0]);$('voices').textContent=d[2];}if(capable && !matrixCapable)controls();else root.PerformanceControls?.refresh?.();}
  if(cmd===130 && d.length===3 && actualLayout===0){actual=legacyMask(readMask(d),true);paint();}
  if(cmd===134 && validMatrix(d)){capable=true;matrixCapable=true;const changed=actualLayout!==d[1];actualLayout=d[1];if(actualLayout!==0){actual=readMask(d,6);$('voices').textContent=d[4];}else if(changed)actual=0n;$('layout').value=String(actualLayout);$('timbre').value=String(d[3]);$('waiting').textContent=actualLayout===0?0:d[5];$('state').textContent=actualLayout===0?'原21键引擎：钢琴/拨弦保持原模型；也可选正弦/风琴。':!(d[2]&1)?'等待五八度引擎。':d[2]&2?(d[3]>=2?'半音模式：横移逐半音换音；纵向锁定起音八度。高亮指示邻近白键。':'连续模式：横向连续滑音（含半音）；纵向锁定起音八度。高亮仅指示邻近白键。'):'自然音白键：四种音色；实体板及屏幕左下角最低音。';if(changed){requested=0n;pointers.clear();heldTests.clear();build(actualLayout);}controls();root.PerformanceControls?.received?.(d);if(timeout){clearTimeout(timeout);timeout=null;}}
 }
 const parser=new Parser(received);
 let noteMock=Array(35).fill(0),snapshotMock=null;
 function simulate(cmd,d){
  if(cmd===0x30&&d[0]<35)noteMock[d[0]]=(d[1]|d[2]<<8)<<16>>16;
  if(cmd===0x31){
   const p=d[0];
   if(p===5)snapshotMock={demo:demoMock.slice(),notes:noteMock.slice(),timbre:$('timbre').value,volume:$('volume').value,expression:$('expression').checked,layout:actualLayout};
   else if(p===6&&snapshotMock){demoMock=snapshotMock.demo.slice();noteMock=snapshotMock.notes.slice();$('timbre').value=snapshotMock.timbre;$('volume').value=snapshotMock.volume;$('volumeValue').textContent=snapshotMock.volume;$('expression').checked=snapshotMock.expression;actualLayout=snapshotMock.layout;build(actualLayout);}
   else if(p<5){$('timbre').value=String(p===0||p===4?3:p===1?2:p===2?1:0);demoMock=[+(p===3),0,0,...[p===3?25635:256,5127,45874,p===3?41016:10254].flatMap(n=>[n&255,n>>8])];if(p===4){noteMock.fill(0);$('volume').value=5;$('volumeValue').textContent=5;$('expression').checked=false;actualLayout=1;build(1);}}
  }
  if(cmd===0x47){const n=d[0],v=noteMock[n];received(0x8a,[1,3,n,v&255,(v>>8)&255,+!!snapshotMock,0,0,0,14]);return;}
  if(cmd===34){demoMock[0]=d[0];if(!d[0])demoMock[1]=demoMock[2]=0;}
  if(cmd>=35&&cmd<=39){const offset=1+(cmd-35)*2;demoMock[offset]=d[0];demoMock[offset+1]=d[1];}
  if(cmd===CMD.LAYOUT){actualLayout=d[0];requested=actual=0n;$('expression').checked=false;build(actualLayout);}
  if(cmd===CMD.GATE){const want=readMask(d)&((1n<<35n)-1n);actual&=want;let count=actual.toString(2).split('1').length-1;for(let n=0;n<35&&count<35;n++){const bit=1n<<BigInt(n);if((want&bit)&&!(actual&bit)){actual|=bit;count++;}}}
  if(cmd===CMD.GATE21)actual=legacyMask(readMask(d),true);
  const voices=actual.toString(2).split('1').length-1,waiting=Number((requested&~actual).toString(2).split('1').length-1);
  received(134,[5,actualLayout,(actualLayout?1:0)|($('expression').checked?2:0),Number($('timbre').value),voices,waiting,...maskBytes(actual),...demoMock]);
  if(actualLayout===0){$('voices').textContent=voices;paint();}
 }
 async function drain(){const epoch=linkEpoch;if(draining===epoch)return;draining=epoch;try{while(linked&&linkEpoch===epoch&&pending.length){const packet=pending.shift();const currentWriter=writer;let timer;try{await Promise.race([writeSafely(currentWriter,packet,()=>linked&&linkEpoch===epoch,record),new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('GATT写入超过5秒；停止发送，需重新连接')),5000);})]);if(linkEpoch===epoch)txBytes+=packet.length;}finally{clearTimeout(timer);}}}catch(e){if(linkEpoch===epoch){record('write-error',{name:e.name,message:e.message});log(e.message);failLink('发送失败：'+e.message);}}finally{if(draining===epoch)draining=null;}}
 function send(cmd,data=[]){if(!linked)throw Error('尚未连接');if(mock){simulate(cmd,data);return Promise.resolve();}const packet=frame(cmd,data);if(native){root.AndroidNative.send(Array.from(packet).map(b=>b.toString(16).padStart(2,'0')).join(''));txBytes+=packet.length;return Promise.resolve();}if(!writer)throw Error('蓝牙写通道尚未就绪');if([CMD.GATE,CMD.GATE21,CMD.VOLUME,35].includes(cmd))pending=pending.filter(p=>p[1]!==cmd);if(pending.length>=32){failLink('发送队列拥塞，已停止发送；请重新连接');return Promise.resolve();}pending.push(packet);drain();return Promise.resolve();}
 function publish(){paint();if(linked && capable){if(actualLayout===0)send(CMD.GATE21,maskBytes(legacyMask(requested)).slice(0,3));else send(CMD.GATE,maskBytes(requested));}}
 function updatePointers(){requested=0n;for(const n of pointers.values())requested|=1n<<BigInt(n);for(const mask of heldTests.values())requested|=mask;publish();}
 function release(){pointers.clear();heldTests.clear();requested=0n;publish();}
 function disconnected(reason){matrixAt=statusAt=0;record('disconnected',{reason,sessionMs:connectedAt?Date.now()-connectedAt:0,lastRxAgeMs:lastRx?Date.now()-lastRx:null,rxBytes,txBytes,pending:pending.length});detach();connecting=false;connectToken++;linked=false;capable=false;matrixCapable=false;root.PerformanceControls?.reset?.();root.EffectsControls?.reset?.();root.ReverbControls?.reset?.();root.StudioControls?.reset?.();legacyStatus=null;matrixReplySeen=false;requested=actual=0n;pointers.clear();heldTests.clear();writer=null;pending=[];parser.data=[];clearInterval(refresh);clearTimeout(timeout);linkEpoch++;draining=null;$('connection').textContent='未连接 · 不发送指令';$('state').textContent=reason||'链路已断开；板卡超时自动松键。';$('voices').textContent=$('waiting').textContent='—';controls();}
 function connected(label){
  connectedAt=Date.now();lastRx=0;rxBytes=txBytes=0;record('connected',{label});
  root.PerformanceControls?.reset?.();
  linked=true;capable=false;matrixCapable=false;physicalSemitones=false;legacyStatus=null;matrixReplySeen=false;
  $('connection').textContent=label;$('state').textContent='链路已连通，等待固件能力确认…';controls();
  root.EffectsControls?.reset?.();root.ReverbControls?.reset?.();
  send(CMD.STATUS);send(0x41);send(0x47,[14]);if(!mock){send(0x44);send(0x45);send(0x46);}
  timeout=setTimeout(()=>{
   if(!linked || matrixCapable)return;
   if(false){
    actualLayout=0;capable=true;requested=actual=0n;pointers.clear();heldTests.clear();build(0);
    $('layout').value='0';$('waiting').textContent=0;
    received(129,legacyStatus);
    $('state').textContent='v19 原21键固件：可调音色、音量及演奏；新布局与32音测试已禁用，需配套v20位流。';controls();
   }else $('state').textContent='需要配套 v23 多布局固件；旧版半音协议不兼容，演奏已禁用。';
  },2500);
  refresh=setInterval(()=>{if(linked && capable && requested)publish();},100);
 }
 function uuid(s){s=s.trim().toLowerCase();return /^[0-9a-f]{4}$/.test(s)?`0000${s}-0000-1000-8000-00805f9b34fb`:s;}
 async function connect(){
  if(connecting||linked)return;connecting=true;const token=++connectToken;$('connect').disabled=true;
  try{
   mock=$('source').value==='mock';
   if(mock){connected('模拟预览 · 不连接板卡');simulate(CMD.STATUS,[]);return;}
   if(native){root.AndroidNative.scan();return;}
   if(!navigator.bluetooth||!root.isSecureContext)throw Error('请使用电脑localhost、安卓Chrome HTTPS或安卓App');
   const custom=$('service').value.trim();const optionalServices=[0xffe0,0xffe1,0xfff0,0xfff1,0xff00,0xff01,'9ecadc24-0ee5-a9e0-93f3-a3b50100406e','6e400001-b5a3-f393-e0a9-e50e24dcca9e'];if(custom)optionalServices.push(uuid(custom));
   const selected=await navigator.bluetooth.requestDevice({acceptAllDevices:true,optionalServices});if(token!==connectToken)return;
   detach();device=selected;
   disconnectHandler=()=>{if(token!==connectToken||device!==selected)return;record('gatt-disconnected',{note:'浏览器未提供底层HCI原因'});disconnected('设备/系统报告蓝牙断开；可导出链路记录后重新连接。');};
   selected.addEventListener('gattserverdisconnected',disconnectHandler);
   const server=await selected.gatt.connect();if(token!==connectToken)return;
   let notify=null,write=null;
   for(const svc of await server.getPrimaryServices()){
    if(custom&&svc.uuid!==uuid(custom))continue;let n=null,w=null;
    for(const ch of await svc.getCharacteristics()){if(!n&&(ch.properties.notify||ch.properties.indicate))n=ch;if(!w&&(ch.properties.write||ch.properties.writeWithoutResponse))w=ch;}
    if(n&&w){notify=n;write=w;record('service',{service:svc.uuid,notify:n.uuid,write:w.uuid});break;}
   }
   if(token!==connectToken)return;if(!notify||!write)throw Error('未找到同一服务内的透传通知/写特征');
   notifyChar=notify;notifyHandler=e=>{if(token!==connectToken)return;const v=e.target.value;lastRx=Date.now();rxBytes+=v.byteLength;parser.feed(new Uint8Array(v.buffer,v.byteOffset,v.byteLength));};
   notify.addEventListener('characteristicvaluechanged',notifyHandler);await notify.startNotifications();if(token!==connectToken)return;
   writer=async packet=>{if(write.properties.write)await write.writeValueWithResponse(packet);else{await write.writeValueWithoutResponse(packet);await new Promise(r=>setTimeout(r,25));}};
   connected(selected.name||'BLE设备');
  }catch(e){if(token===connectToken){record('connect-error',{name:e.name,message:e.message});failLink(e.message);log(e.message);}}
  finally{if(token===connectToken){connecting=false;controls();}}
 }
 async function disconnect(){record('manual-disconnect');if(native&&!mock)root.AndroidNative.disconnect();failLink('已主动断开；固件门控超时自动松键。');}
 $('connect').onclick=connect;$('disconnect').onclick=disconnect;$('release').onclick=release;
 $('layout').onchange=()=>{const choice=Number($('layout').value);release();send(CMD.LAYOUT,[choice]);};
 $('timbre').onchange=()=>{const t=Number($('timbre').value);release();send(CMD.TIMBRE,[t]);};
 $('volume').oninput=()=>{$('volumeValue').textContent=$('volume').value;if(linked&&capable)send(CMD.VOLUME,[Number($('volume').value)]);};
 $('expression').onchange=()=>{release();send(CMD.EXPRESSION,[$('expression').checked?1:0]);controls();};
 function hold(id,mask){const b=$(id);b.onpointerdown=e=>{if(!linked||!capable || (id==='test32' && (!matrixCapable || actualLayout===0)))return;e.preventDefault();b.setPointerCapture(e.pointerId);heldTests.set(e.pointerId,typeof mask==='function'?mask():mask);updatePointers();};const up=e=>{heldTests.delete(e.pointerId);updatePointers();};b.onpointerup=up;b.onpointercancel=up;b.onlostpointercapture=up;}
 hold('test32',()=>{if(Number($('volume').value)>2){$('volume').value='2';$('volumeValue').textContent='2';send(CMD.VOLUME,[2]);log('32音验证先降音量至2；松开后不自动恢复。');}return (1n<<32n)-1n;});hold('testC',()=>1n<<BigInt(14));
 document.addEventListener('visibilitychange',()=>{if(document.hidden)release();});root.addEventListener('blur',release);root.addEventListener('pagehide',release);
 root.matrixNativeEvent=(type,payload)=>{try{if(type==='connected')connected(payload);else if(type==='data'){lastRx=Date.now();rxBytes+=payload.length/2;parser.feed(Uint8Array.from(payload.match(/../g)||[],h=>parseInt(h,16)));}else if(type==='disconnected')disconnected(payload);else if(type==='log'){record('native-log',{message:payload});log(payload);}}catch(e){record('ui-error',{message:e.message});log(e.message);}};
 const exportLog=document.createElement('button');exportLog.textContent='导出蓝牙诊断（含服务UUID，不含设备地址）';exportLog.onclick=()=>{const data=JSON.stringify({version:'v31-blefix1',at:new Date().toISOString(),linked,history},null,2);const blob=new Blob([data],{type:'application/json'}),url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download='ble-diagnostics-'+Date.now()+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);};$('log').append(exportLog);
 if(native){$('source').value='ble';$('device').textContent='安卓原生 BLE · 只在本机加载页面，不需电脑服务器';$('legacyLink').removeAttribute('href');$('legacyLink').textContent='钢琴/拨弦可在本页选择';}
 $('playFullScore').onclick=()=>{release();send(6,[1]);send(3);log('请求播放完整原调曲谱（需配套 v23 位流）');};
 $('stopScore').onclick=()=>{release();send(5);};
 root.PerformanceControls.mount({send,release,hold,linked:()=>linked,mock:()=>mock,timbre:()=>Number($('timbre').value),expression:()=>$('expression').checked});
 root.EffectsControls.mount({send,linked:()=>linked,mock:()=>mock});
 root.ReverbControls.mount({send,linked:()=>linked,mock:()=>mock});
 build(1);controls();
 root.V40.mount({connected:()=>linked&&!mock,ready:after=>linked&&!mock&&matrixCapable&&matrixAt>=after&&statusAt>=after&&performance.now()-matrixAt<3000&&performance.now()-statusAt<3000&&actualLayout===1&&(matrixFlags&1)&&!(matrixFlags&2)&&legacyStatus&&!(legacyStatus[5]&5),keys:()=>actual,
 prepare:()=>{release();send(5);send(15,[0]);send(32,[1]);send(65);send(67);},query:()=>{if(linked&&!mock){send(65);send(67);}},release,gate:mask=>{if(linked&&capable){requested=mask;publish();}}});
 root.StudioControls.mount({send,release,linked:()=>linked,mock:()=>mock,timbre:()=>Number($('timbre').value),expression:()=>$('expression').checked});
})(typeof globalThis!=='undefined'?globalThis:this);
