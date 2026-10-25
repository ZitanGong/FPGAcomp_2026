(function(root){
 'use strict';
 const FS=52500000/1024;
 function decode(d){
  if(d.length!==14||d[0]!==1)return null;
  const w=i=>d[i]|d[i+1]<<8;
  const s={caps:d[1],mode:d[2],active:!!(d[3]&1),overrun:!!(d[3]&2),delay:w(4),feedback:w(6),wet:w(8),actualDelay:w(10),actualWet:w(12)};
  return (s.caps&3)===3&&s.mode<=1&&s.delay>=1&&s.delay<=12817&&s.feedback<=24576&&s.wet<=32768&&s.actualDelay>=1&&s.actualDelay<=16383&&s.actualWet<=32768?s:null;
 }
 const word=n=>[n&255,n>>>8];
 function commands(v){
  if(![0,1].includes(v.mode)||!Number.isInteger(v.delay)||v.delay<1||v.delay>12817||!Number.isInteger(v.feedback)||v.feedback<0||v.feedback>24576||!Number.isInteger(v.wet)||v.wet<0||v.wet>32768)throw Error('效果参数越界');
  return [[0x29,word(v.delay)],[0x2a,word(v.feedback)],[0x2b,word(v.wet)],[0x28,[v.mode]],[0x44,[]]];
 }
 const api={FS,decode,commands};root.EffectsControls=api;
 if(typeof module!=='undefined')module.exports=api;
 if(typeof document==='undefined')return;
 api.mount=ctx=>{
  const $=id=>document.getElementById(id);let actual=null,dirty=false,pending=null,stamp=0,expired=false;
  const panel=document.createElement('section');panel.className='card';panel.style.marginTop='18px';
  panel.innerHTML=`<h2>05 / 混音后共享效果</h2><p id="fxStatus" role="status"></p>
   <small>所有声部共用一套片上效果器，模式互斥，不串联。当前候选仅实现关闭／短延迟；尚未完成物理时序与实板试听验证。</small>
   <div class="row"><label for="fxMode">模式</label><select id="fxMode"><option value="0">关闭</option><option value="1">短延迟</option><option disabled>小房间混响 · 未实现</option><option disabled>合唱 · 未实现</option></select>
   <label for="fxPreset">参数草稿</label><select id="fxPreset"><option value="">自定义</option><option value="slap">短回声 · 80ms</option><option value="echo">轻回声 · 180ms</option></select></div>
   <div id="fxFields"></div><div class="row"><button id="fxApply" disabled>应用并等待回读</button><button id="fxOff" disabled>关闭效果</button><button id="fxSync" disabled>用板卡参数覆盖草稿</button></div>
   <p id="fxEcho" style="overflow-wrap:anywhere" role="status">板卡回读：尚无</p><small>拖动只编辑草稿；点击应用才发送。切换长度会先淡出、填充缓冲再淡入，实际湿声电平可能暂时为零。预设是试音起点，不是声学测量结果。</small>`;
  document.querySelector('main').append(panel);
  for(const [id,label,min,max,step,value,unit] of [['Delay','延迟',1,250,1,100,'ms'],['Feedback','反馈',0,75,1,25,'%'],['Wet','湿声',0,100,1,25,'%']]){
   const row=document.createElement('div');row.className='row';row.innerHTML=`<label for="fx${id}">${label}</label><input id="fx${id}" type="range" min="${min}" max="${max}" step="${step}" value="${value}"><output id="fx${id}Value"></output>`;$('fxFields').append(row);
   $('fx'+id).oninput=()=>{dirty=true;$('fxPreset').value='';draw();};
   $('fx'+id).dataset.unit=unit;
  }
  const usable=()=>ctx.linked()&&!ctx.mock()&&actual&&!expired;
  function draw(){
   for(const id of ['Delay','Feedback','Wet'])$('fx'+id+'Value').textContent=$('fx'+id).value+' '+$('fx'+id).dataset.unit;
   for(const id of ['fxApply','fxOff','fxSync'])$(id).disabled=!usable();
   $('fxStatus').textContent=!ctx.linked()?'未连接：仅编辑草稿。':ctx.mock()?'模拟模式不提供效果器硬件回读，发送已禁用。':!actual?'等待 v38 效果协议 0x87；旧固件不能使用此面板。':expired?'效果回读已超过3秒未更新，发送暂时禁用。':pending?(Date.now()-stamp>3000?'参数尚未得到匹配回读，请检查连接或重新应用。':'指令已排队，等待匹配的板卡回读。'):dirty?'草稿尚未应用；下方显示实际板卡状态。':'已同步板卡效果状态。';
  }
  function sync(){if(!actual)return;$('fxPreset').value='';$('fxMode').value=actual.mode;$('fxDelay').value=actual.delay/FS*1000;$('fxFeedback').value=actual.feedback/32768*100;$('fxWet').value=actual.wet/32768*100;dirty=false;draw();}
  $('fxMode').onchange=()=>{dirty=true;draw();};
  $('fxPreset').onchange=()=>{const v=$('fxPreset').value;if(!v)return;$('fxMode').value=1;$('fxDelay').value=v==='slap'?80:180;$('fxFeedback').value=v==='slap'?15:30;$('fxWet').value=v==='slap'?15:20;dirty=true;draw();};
  $('fxApply').onclick=()=>{if(!usable())return;pending={mode:+$('fxMode').value,delay:Math.max(1,Math.min(12817,Math.round(+$('fxDelay').value*FS/1000))),feedback:Math.round(+$('fxFeedback').value*32768/100),wet:Math.round(+$('fxWet').value*32768/100)};stamp=Date.now();for(const [c,d] of commands(pending))ctx.send(c,d);draw();};
  $('fxOff').onclick=()=>{if(!usable())return;pending={mode:0};stamp=Date.now();ctx.send(0x28,[0]);ctx.send(0x44);draw();};
  $('fxSync').onclick=()=>{if(!usable())return;pending=null;sync();};
  api.received=d=>{const s=decode(d);if(!s){api.reset();return;}if(!ctx.linked()||ctx.mock())return;const first=!actual;actual=s;expired=false;api.lastRx=Date.now();
   if(pending&&Object.entries(pending).every(([k,v])=>s[k]===v)){pending=null;dirty=false;sync();}else if(!pending&&!dirty)sync();
   $('fxEcho').textContent=`板卡回读：请求=${s.mode?'延迟':'关闭'}，延迟=${(s.delay/FS*1000).toFixed(2)}ms，反馈=${(s.feedback/32768*100).toFixed(1)}%，湿声=${(s.wet/32768*100).toFixed(1)}%；实际处理器=${s.active?'启用':'旁路'}，实际延迟=${(s.actualDelay/FS*1000).toFixed(2)}ms，实际湿声=${(s.actualWet/32768*100).toFixed(1)}%；溢出调度故障=${s.overrun?'有（需检查）':'无'}。`;draw();};
  api.reset=()=>{actual=null;pending=null;expired=false;api.lastRx=0;$('fxEcho').textContent='板卡回读：尚无';draw();};
  api.refresh=draw;
  setInterval(()=>{if(actual&&Date.now()-api.lastRx>3000)expired=true;draw();},500);
  draw();
 };
})(typeof globalThis!=='undefined'?globalThis:this);
