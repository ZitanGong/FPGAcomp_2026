(function(root){
 'use strict';
 const CMD={TIMBRE:1,VOLUME:2,STOP:5,GATE21:14,EXPRESSION:15,LAYOUT:32,GATE:33,STATUS:67};
 function crc8(bytes){let c=0;for(const b of bytes){c^=b;for(let i=0;i<8;i++)c=c&128?((c<<1)^7)&255:(c<<1)&255;}return c;}
 function frame(cmd,data=[]){const b=[cmd,data.length,...data];return Uint8Array.from([165,...b,crc8(b)]);}
 function maskBytes(mask){if(mask<0n || mask>=(1n<<35n))throw Error('35-bit mask out of range');return Array.from({length:5},(_,i)=>Number((mask>>BigInt(8*i))&255n));}
 function readMask(data,offset=0){let v=0n;for(let i=0;i<5;i++)v|=BigInt(data[offset+i]||0)<<BigInt(i*8);return v;}
 function name(n){return ['C','C♯','D','D♯','E','F','F♯','G','G♯','A','A♯','B'][n%12]+(3+Math.floor(n/12));}
 function legacyMask(mask,inverse=false){let out=0n;for(let p=0;p<21;p++){const e=Math.floor(p/7)*7+(p%7<3?p%7+4:p%7-3);if(mask&(1n<<BigInt(inverse?e:p)))out|=1n<<BigInt(inverse?p:e);}return out;}
 class Parser{constructor(onFrame){this.data=[];this.onFrame=onFrame;}feed(chunk){this.data.push(...chunk);while(this.data.length>=4){if(this.data[0]!==165){this.data.shift();continue;}const len=this.data[2];if(len>64){this.data.shift();continue;}if(this.data.length<len+4)return;const f=this.data.slice(0,len+4);if(crc8(f.slice(1,-1))!==f[f.length-1]){this.data.shift();continue;}this.data.splice(0,len+4);this.onFrame(f[1],f.slice(3,-1));}}}
 const API={CMD,crc8,frame,maskBytes,readMask,name,legacyMask,Parser};
 if(typeof module!=='undefined' && module.exports)module.exports=API;
 root.MatrixProtocol=API;if(typeof document==='undefined')return;
 const $=id=>document.getElementById(id);
 let linked=false,capable=false,matrixCapable=false,legacyStatus=null,matrixReplySeen=false,mock=false,actualLayout=1,requested=0n,actual=0n,device=null,writer=null;
 let refresh=null,pointers=new Map(),heldTests=new Map(),timeout=null,pending=[],draining=null,linkEpoch=0;
 const native=!!root.AndroidNative;
 function log(t){$('log').textContent=(new Date().toLocaleTimeString()+' '+t+'\n'+$('log').textContent).slice(0,5000);}
 function paint(){for(const b of $('keyboard').children){const bit=1n<<BigInt(b.dataset.note);b.classList.toggle('on',!!(actual&bit));b.classList.toggle('pending',!!(requested&bit) && !(actual&bit));b.disabled=!linked || !capable;}}
 function build(layout){const cols=layout===2?8:7,count=layout===0?21:layout===2?32:35;$('keyboard').style.gridTemplateColumns=`repeat(${cols},minmax(0,1fr))`;$('keyboard').replaceChildren();for(let n=0;n<count;n++){const pitch=layout===0?12*Math.floor(n/7)+[0,2,4,5,7,9,11][n%7]:n;const b=document.createElement('button');b.type='button';b.dataset.note=n;b.className=[1,3,6,8,10].includes(pitch%12)?'black':'';const label=document.createElement('span');label.textContent=name(pitch);const number=document.createElement('small');number.textContent=String(n+1).padStart(2,'0');b.append(label,number);b.onpointerdown=e=>{if(!linked || !capable)return;e.preventDefault();b.setPointerCapture(e.pointerId);pointers.set(e.pointerId,n);updatePointers();};const up=e=>{pointers.delete(e.pointerId);updatePointers();};b.onpointerup=up;b.onpointercancel=up;b.onlostpointercapture=up;$('keyboard').append(b);} $('range').textContent=layout===0?'C3 → B5 · 原21自然音键位':layout===2?'C3 → G5 · 4排 × 8列':'C3 → A♯5 · 5排 × 7列';$('voiceLabel').textContent=layout===0?'当前按键 / 21':'实际活跃 / 32';paint();}
 function controls(){for(const id of ['layout','timbre','volume','expression','testC','release'])$(id).disabled=!linked || !capable;$('expression').disabled=!linked || !capable || Number($('timbre').value)>=2;$('layout').disabled=!linked || !matrixCapable;$('test32').disabled=!linked || !matrixCapable || actualLayout===0;$('disconnect').disabled=!linked;$('connect').disabled=linked;$('source').disabled=linked;paint();}
 function received(cmd,d){
  if(cmd===134){
   matrixReplySeen=true;
   if(d.length!==11 || d[0]!==1 || d[1]>2){
    capable=matrixCapable=false;requested=actual=0n;pointers.clear();heldTests.clear();
    $('voices').textContent=$('waiting').textContent='—';
    $('state').textContent='未知矩阵协议：已禁用演奏控制并停止按键续传，请检查配套固件。';controls();return;
   }
  }
  if(cmd===129 && d.length===8){legacyStatus=d.slice();$('expression').checked=!!(d[5]&4);$('volume').value=d[1];$('volumeValue').textContent=d[1];if(actualLayout===0){$('timbre').value=String(d[0]);$('voices').textContent=d[2];}if(capable && !matrixCapable)controls();}
  if(cmd===130 && d.length===3 && actualLayout===0){actual=legacyMask(readMask(d),true);paint();}
  if(cmd===134 && d.length===11 && d[0]===1 && d[1]<=2){capable=true;matrixCapable=true;const changed=actualLayout!==d[1];actualLayout=d[1];if(actualLayout!==0){actual=readMask(d,6);$('voices').textContent=d[4];}else if(changed)actual=0n;$('layout').value=String(actualLayout);$('timbre').value=String(d[3]);$('waiting').textContent=actualLayout===0?0:d[5];$('state').textContent=actualLayout===0?'原21键引擎：钢琴/拨弦保持原模型；也可选正弦/风琴。':!(d[2]&1)?'矩阵未生效：选择正弦/风琴或回原21键。':d[2]&2?'连续模式：轻摆颤音，跨排变音；高亮为当前目标音高最近的半音，输出作短时平滑。':'半音键盘：32个声部，亮键按板卡实际分配显示。';if(changed){requested=0n;pointers.clear();heldTests.clear();build(actualLayout);}controls();if(timeout){clearTimeout(timeout);timeout=null;}}
 }
 const parser=new Parser(received);
 function simulate(cmd,d){
  if(cmd===CMD.LAYOUT){actualLayout=d[0];requested=actual=0n;if(actualLayout!==0){$('timbre').value='1';$('expression').checked=false;}build(actualLayout);}
  if(cmd===CMD.GATE){const want=readMask(d)&((1n<<BigInt(actualLayout===2?32:35))-1n);actual&=want;let count=actual.toString(2).split('1').length-1;for(let n=0;n<35&&count<32;n++){const bit=1n<<BigInt(n);if((want&bit)&&!(actual&bit)){actual|=bit;count++;}}}
  if(cmd===CMD.GATE21)actual=legacyMask(readMask(d),true);
  const voices=actual.toString(2).split('1').length-1,waiting=Number((requested&~actual).toString(2).split('1').length-1);
  received(134,[1,actualLayout,(actualLayout?1:0)|($('expression').checked?2:0),Number($('timbre').value),voices,waiting,...maskBytes(actual)]);
  if(actualLayout===0){$('voices').textContent=voices;paint();}
 }
 async function drain(){const epoch=linkEpoch;if(draining===epoch)return;draining=epoch;try{while(linked&&linkEpoch===epoch&&pending.length){const packet=pending.shift();await writer(packet);}}catch(e){if(linkEpoch===epoch){log(e.message);disconnect();}}finally{if(draining===epoch)draining=null;}}
 function send(cmd,data=[]){if(!linked)throw Error('尚未连接');if(mock){simulate(cmd,data);return Promise.resolve();}const packet=frame(cmd,data);if(native){root.AndroidNative.send(Array.from(packet).map(b=>b.toString(16).padStart(2,'0')).join(''));return Promise.resolve();}if(!writer)throw Error('蓝牙写通道尚未就绪');if([CMD.GATE,CMD.GATE21,CMD.VOLUME].includes(cmd))pending=pending.filter(p=>p[1]!==cmd);pending.push(packet);drain();return Promise.resolve();}
 function publish(){paint();if(linked && capable){if(actualLayout===0)send(CMD.GATE21,maskBytes(legacyMask(requested)).slice(0,3));else send(CMD.GATE,maskBytes(requested));}}
 function updatePointers(){requested=0n;for(const n of pointers.values())requested|=1n<<BigInt(n);for(const mask of heldTests.values())requested|=mask;publish();}
 function release(){pointers.clear();heldTests.clear();requested=0n;publish();}
 function disconnected(reason){linked=false;capable=false;matrixCapable=false;legacyStatus=null;matrixReplySeen=false;requested=actual=0n;pointers.clear();heldTests.clear();writer=null;pending=[];parser.data=[];clearInterval(refresh);clearTimeout(timeout);linkEpoch++;draining=null;$('connection').textContent='未连接 · 不发送指令';$('state').textContent=reason||'链路已断开；板卡超时自动松键。';$('voices').textContent=$('waiting').textContent='—';controls();}
 function connected(label){
  linked=true;capable=false;matrixCapable=false;legacyStatus=null;matrixReplySeen=false;
  $('connection').textContent=label;$('state').textContent='链路已连通，等待固件能力确认…';controls();
  send(CMD.STATUS);send(0x41);
  timeout=setTimeout(()=>{
   if(!linked || matrixCapable)return;
   if(!matrixReplySeen && legacyStatus && (legacyStatus[5]&16)){
    actualLayout=0;capable=true;requested=actual=0n;pointers.clear();heldTests.clear();build(0);
    $('layout').value='0';$('waiting').textContent=0;
    received(129,legacyStatus);
    $('state').textContent='v19 原21键固件：可调音色、音量及演奏；新布局与32音测试已禁用，需配套v20位流。';controls();
   }else $('state').textContent='未确认v19/v20固件能力。检查固件与UUID；不会假装支持32声部。';
  },2500);
  refresh=setInterval(()=>{if(linked && capable && requested)publish();},100);
 }
 function uuid(s){s=s.trim().toLowerCase();return /^[0-9a-f]{4}$/.test(s)?`0000${s}-0000-1000-8000-00805f9b34fb`:s;}
 async function connect(){try{mock=$('source').value==='mock';if(mock){connected('模拟预览 · 不连接板卡');simulate(CMD.STATUS,[]);return;}if(native){root.AndroidNative.scan();return;}if(!navigator.bluetooth || !root.isSecureContext)throw Error('当前页面/浏览器不能使用Web Bluetooth；用电脑localhost、安卓Chrome HTTPS或安卓App。');const custom=$('service').value.trim();const optionalServices=[0xffe0,0xffe1,0xfff0,0xfff1,0xff00,0xff01,'9ecadc24-0ee5-a9e0-93f3-a3b50100406e','6e400001-b5a3-f393-e0a9-e50e24dcca9e'];if(custom)optionalServices.push(uuid(custom));device=await navigator.bluetooth.requestDevice({acceptAllDevices:true,optionalServices});device.addEventListener('gattserverdisconnected',()=>disconnected('链路断开'));const server=await device.gatt.connect();let notify=null,write=null;for(const svc of await server.getPrimaryServices()){if(custom && svc.uuid!==uuid(custom))continue;let n=null,w=null;for(const ch of await svc.getCharacteristics()){if(!n&&(ch.properties.notify||ch.properties.indicate))n=ch;if(!w&&(ch.properties.write||ch.properties.writeWithoutResponse))w=ch;}if(n&&w){notify=n;write=w;break;}}if(!notify||!write)throw Error('未找到同一服务内的透传通知/写特征，请填写模块实际服务UUID。');notify.addEventListener('characteristicvaluechanged',e=>parser.feed(new Uint8Array(e.target.value.buffer,e.target.value.byteOffset,e.target.value.byteLength)));await notify.startNotifications();writer=packet=>write.properties.write?write.writeValueWithResponse(packet):write.writeValueWithoutResponse(packet);connected(device.name||'BLE设备');}catch(e){if(device?.gatt.connected)device.gatt.disconnect();disconnected(e.message);log(e.message);}}
 async function disconnect(){try{release();if(native&&!mock)root.AndroidNative.disconnect();else if(device?.gatt.connected)device.gatt.disconnect();}finally{disconnected();}}
 $('connect').onclick=connect;$('disconnect').onclick=disconnect;$('release').onclick=release;
 $('layout').onchange=()=>{const choice=Number($('layout').value);release();send(CMD.LAYOUT,[choice]);};
 $('timbre').onchange=()=>{const t=Number($('timbre').value);if(t>=2 && actualLayout!==0){release();send(CMD.LAYOUT,[0]);}send(CMD.TIMBRE,[t]);};
 $('volume').oninput=()=>{$('volumeValue').textContent=$('volume').value;if(linked&&capable)send(CMD.VOLUME,[Number($('volume').value)]);};
 $('expression').onchange=()=>{release();send(CMD.EXPRESSION,[$('expression').checked?1:0]);};
 function hold(id,mask){const b=$(id);b.onpointerdown=e=>{if(!linked||!capable || (id==='test32' && (!matrixCapable || actualLayout===0)))return;e.preventDefault();b.setPointerCapture(e.pointerId);heldTests.set(e.pointerId,typeof mask==='function'?mask():mask);updatePointers();};const up=e=>{heldTests.delete(e.pointerId);updatePointers();};b.onpointerup=up;b.onpointercancel=up;b.onlostpointercapture=up;}
 hold('test32',()=>{if(Number($('volume').value)>2){$('volume').value='2';$('volumeValue').textContent='2';send(CMD.VOLUME,[2]);log('32音验证先降音量至2；松开后不自动恢复。');}return (1n<<32n)-1n;});hold('testC',()=>1n<<BigInt(actualLayout===0?7:12));
 document.addEventListener('visibilitychange',()=>{if(document.hidden)release();});root.addEventListener('blur',release);root.addEventListener('pagehide',release);
 root.matrixNativeEvent=(type,payload)=>{try{if(type==='connected')connected(payload);else if(type==='data')parser.feed(Uint8Array.from(payload.match(/../g)||[],h=>parseInt(h,16)));else if(type==='disconnected')disconnected(payload);else if(type==='log')log(payload);}catch(e){log(e.message);}};
 if(native){$('source').value='ble';$('device').textContent='安卓原生 BLE · 只在本机加载页面，不需电脑服务器';$('legacyLink').removeAttribute('href');$('legacyLink').textContent='钢琴/拨弦可在本页选择';}
 build(1);controls();
})(typeof globalThis!=='undefined'?globalThis:this);
