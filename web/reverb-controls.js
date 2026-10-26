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
 const api={decode,commands};root.ReverbControls=api;
 if(typeof module!=='undefined')module.exports=api;
 if(typeof document==='undefined')return;
 api.mount=ctx=>{
  const $=id=>document.getElementById(id);let actual=null,pending=null,dirty=false,lastRx=0;
  const panel=document.createElement('section');panel.className='card';
  panel.innerHTML=`<h2>06 / 小房间混响</h2><p>给所有音色加入渐弱的空间尾音。可以和短延迟一起使用。</p>
   <div class="row"><label><input id="rvEnable" type="checkbox">开启混响</label>
   <label for="rvWet">混响量</label><input id="rvWet" type="range" min="0" max="100" value="25"><output id="rvValue">25%</output></div>
   <div class="row"><button id="rvApply" disabled>应用</button><button id="rvOff" disabled>关闭混响</button><button id="rvSync" disabled>读取板卡设置</button></div>
   <p id="rvStatus" role="status"></p><p id="rvEcho" role="status">板卡回读：尚无</p>
   <small>建议从 15%～30% 开始。直接声音持续保留，较大的混响量可能需要降低总音量。更改后点击应用。</small>`;
  document.querySelector('main').append(panel);
  const usable=()=>ctx.linked()&&!ctx.mock()&&actual&&Date.now()-lastRx<=3000;
  function draw(){
   $('rvValue').textContent=$('rvWet').value+'%';
   for(const id of ['rvApply','rvOff','rvSync'])$(id).disabled=!usable();
   $('rvStatus').textContent=!ctx.linked()?'未连接：仅编辑设置。':ctx.mock()?'模拟模式：未连接混响硬件。':!actual?'等待板卡混响能力回读；需要配套新固件。':!usable()?'回读超时，请检查连接。':pending?'已发送，等待板卡确认。':dirty?'设置尚未应用。':'已同步板卡设置。';
  }
  function sync(){if(!actual)return;$('rvEnable').checked=actual.enabled;$('rvWet').value=Math.round(actual.wet*100/32768);dirty=false;draw();}
  $('rvEnable').onchange=$('rvWet').oninput=()=>{dirty=true;draw();};
  $('rvApply').onclick=()=>{if(!usable())return;pending={enabled:$('rvEnable').checked,wet:Math.round(+$('rvWet').value*32768/100)};for(const [c,d] of commands(pending))ctx.send(c,d);draw();};
  $('rvOff').onclick=()=>{if(!usable())return;pending={enabled:false};ctx.send(0x2c,[0]);ctx.send(0x45,[]);draw();};
  $('rvSync').onclick=()=>{if(!usable())return;pending=null;sync();ctx.send(0x45,[]);};
  api.received=d=>{
   const s=decode(d);if(!s){api.reset();return;}if(!ctx.linked()||ctx.mock())return;
   actual=s;lastRx=Date.now();
   if(pending&&Object.entries(pending).every(([k,v])=>s[k]===v)){pending=null;sync();}else if(!pending&&!dirty)sync();
   $('rvEcho').textContent=`请求：${s.enabled?'开启':'关闭'}，混响量 ${(s.wet*100/32768).toFixed(1)}%；实际：${s.active?'开启':'旁路'}，混响量 ${(s.actualWet*100/32768).toFixed(1)}%；处理超时：${s.overrun?'有':'无'}。`;draw();
  };
  api.reset=()=>{actual=null;pending=null;lastRx=0;$('rvEcho').textContent='板卡回读：尚无';draw();};
  api.refresh=draw;setInterval(draw,500);draw();
 };
})(typeof globalThis!=='undefined'?globalThis:this);
