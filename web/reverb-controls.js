(function(root){
 'use strict';
 function decode(d){
  if(d.length!==8||d[0]!==1||d[1]!==1||d[2]>1||d[3]>3)return null;
  const wet=d[4]|d[5]<<8,actualWet=d[6]|d[7]<<8;
  return wet<=32768&&actualWet<=32768?{enabled:!!d[2],active:!!(d[3]&1),overrun:!!(d[3]&2),wet,actualWet}:null;
 }
 function commands(v){
  if(typeof v.enabled!=='boolean'||!Number.isInteger(v.wet)||v.wet<0||v.wet>32768)throw Error('混响参数越界');
  return [[0x2d,[v.wet&255,v.wet>>>8]],[0x2c,[Number(v.enabled)]],[0x45,[]]];
 }
 function decodeExtra(d){
  if(d.length!==8||d[0]!==1||d[1]!==1||d[2]>3||d[3]>2||d[4]>3||d[5]>2||d[6]!==4||d[7]!==0)return null;
  return {decay:d[2],damping:d[3],actualDecay:d[4],actualDamping:d[5],gain:d[6]};
 }
 function extraCommands(v){
  if(!Number.isInteger(v.decay)||v.decay<0||v.decay>3||!Number.isInteger(v.damping)||v.damping<0||v.damping>2)throw Error('混响衰减或阻尼越界');
  return [[0x2e,[v.decay]],[0x2f,[v.damping]],[0x46,[]]];
 }
 const api={decode,commands,decodeExtra,extraCommands};root.ReverbControls=api;
 if(typeof module!=='undefined')module.exports=api;
 if(typeof document==='undefined')return;
 api.mount=ctx=>{
  const $=id=>document.getElementById(id);let actual=null,extra=null,pending=null,dirty=false,lastRx=0,lastExtra=0;
  const times=['约0.5秒','约1.2秒','约1.6秒','约2.5秒'],tones=['明亮','标准','柔和'];
  const panel=document.createElement('section');panel.className='card';
  panel.innerHTML=`<h2>06 / 小房间混响</h2><p>给所有音色加入渐弱的空间尾音。可以和短延迟一起使用。</p>
   <div class="row"><label><input id="rvEnable" type="checkbox">开启混响</label>
   <label for="rvWet">混响量</label><input id="rvWet" type="range" min="0" max="100" value="25"><output id="rvValue">25%</output></div>
   <div class="row"><label for="rvDecay">衰减时长</label><select id="rvDecay" disabled><option value="0">短 · 约0.5秒</option><option value="1">中 · 约1.2秒</option><option value="2">长 · 约1.6秒</option><option value="3">很长 · 约2.5秒</option></select>
   <label for="rvDamping">音色阻尼</label><select id="rvDamping" disabled><option value="0">明亮</option><option value="1">标准</option><option value="2">柔和</option></select></div>
   <div class="row"><button id="rvApply" disabled>应用</button><button id="rvOff" disabled>关闭混响</button><button id="rvSync" disabled>读取板卡设置</button></div>
   <p id="rvStatus" role="status"></p><p id="rvEcho" role="status">板卡回读：尚无</p>
   <p id="rvExtraEcho" role="status">衰减控制：等待配套固件回读。</p>
   <small>新固件湿声返回增益为旧版的4倍，建议从15%～25%开始；干声持续保留。时长按标准阻尼标定，实际听感随音色与阻尼变化，单声道输出。较大混响量可能限幅。修改后点击应用。</small>`;
  document.querySelector('main').append(panel);
  $('rvDecay').value='2';$('rvDamping').value='1';
  const usable=()=>ctx.linked()&&!ctx.mock()&&actual;
  const advanced=()=>usable()&&extra;
  function draw(){
   $('rvValue').textContent=$('rvWet').value+'%';
   for(const id of ['rvApply','rvOff','rvSync'])$(id).disabled=!usable();
   for(const id of ['rvDecay','rvDamping'])$(id).disabled=!advanced();
   $('rvStatus').textContent=!ctx.linked()?'未连接：仅编辑设置。':ctx.mock()?'模拟模式：未连接混响硬件。':!actual?'等待板卡混响能力回读；需要配套新固件。':(Date.now()-lastRx>3000 || extra&&Date.now()-lastExtra>3000)?'混响状态回读延迟；仍可发送设置，等待板卡确认。':pending?'已发送，等待板卡确认。':dirty?'设置尚未应用。':'已同步板卡设置。';
  }
  function sync(){if(!actual)return;$('rvEnable').checked=actual.enabled;$('rvWet').value=Math.round(actual.wet*100/32768);if(extra){$('rvDecay').value=extra.decay;$('rvDamping').value=extra.damping;}dirty=false;draw();}
  function confirm(){if(pending&&actual&&Object.entries(pending).every(([k,v])=>k==='decay'?extra?.actualDecay===v:k==='damping'?extra?.actualDamping===v:actual[k]===v)){pending=null;sync();}else if(!pending&&!dirty)sync();}
  $('rvEnable').onchange=$('rvWet').oninput=$('rvDecay').onchange=$('rvDamping').onchange=()=>{dirty=true;draw();};
  $('rvApply').onclick=()=>{if(!usable())return;pending={enabled:$('rvEnable').checked,wet:Math.round(+$('rvWet').value*32768/100)};if(advanced()){Object.assign(pending,{decay:+$('rvDecay').value,damping:+$('rvDamping').value});for(const [c,d] of extraCommands(pending))ctx.send(c,d);}for(const [c,d] of commands(pending))ctx.send(c,d);draw();};
  $('rvOff').onclick=()=>{if(!usable())return;pending={enabled:false};ctx.send(0x2c,[0]);ctx.send(0x45,[]);draw();};
  $('rvSync').onclick=()=>{if(!usable())return;pending=null;sync();ctx.send(0x45,[]);ctx.send(0x46,[]);};
  api.received=d=>{
   const s=decode(d);if(!s){api.reset();return;}if(!ctx.linked()||ctx.mock())return;
   actual=s;lastRx=Date.now();
   confirm();
   $('rvEcho').textContent=`请求：${s.enabled?'开启':'关闭'}，混响量 ${(s.wet*100/32768).toFixed(1)}%；实际：${s.active?'开启':'旁路'}，混响量 ${(s.actualWet*100/32768).toFixed(1)}%；处理超时：${s.overrun?'有':'无'}。`;draw();
  };
  api.receivedExtra=d=>{const s=decodeExtra(d);if(!s||!ctx.linked()||ctx.mock())return;extra=s;lastExtra=Date.now();confirm();$('rvExtraEcho').textContent=`衰减：${times[s.actualDecay]}；阻尼：${tones[s.actualDamping]}；湿声返回增益：×${s.gain}。`;draw();};
  api.reset=()=>{actual=extra=null;pending=null;lastRx=lastExtra=0;$('rvEcho').textContent='板卡回读：尚无';$('rvExtraEcho').textContent='衰减控制：等待配套固件回读。';draw();};
  api.refresh=draw;setInterval(draw,500);draw();
 };
})(typeof globalThis!=='undefined'?globalThis:this);
