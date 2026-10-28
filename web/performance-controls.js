(function(root){
 'use strict';
 const FS=52500000/1024;
 function word(n){if(!Number.isInteger(n)||n< -32768||n>65535)throw Error('16-bit value');return [n&255,(n>>>8)&255];}
 function samples(ms){return Math.min(65535,Math.max(0,Math.round(ms*FS/1000)));}
 function bend(cents){return Math.round((2**(Math.max(-200,Math.min(200,cents))/1200)-1)*32768);}
 function decode(d){if(d.length!==22||![4,5].includes(d[0]))return null;const w=i=>d[i]|d[i+1]<<8;return {enabled:!!d[11],bend:(w(12)<<16)>>16,a:w(14),d:w(16),s:w(18),r:w(20)};}
 const api={FS,word,samples,bend,decode};root.PerformanceControls=api;
 if(typeof module!=='undefined')module.exports=api;
 if(typeof document==='undefined')return;
 api.mount=function(ctx){
  const $=id=>document.getElementById(id);let actual=null,version=0,timer=null,desiredBend=0,dirty=false,sending=false,pendingOff=false;
  const curves={A:0,D:0,R:0};let defaultView=true,lastTimbre=-1;
  const panel=document.createElement('section');panel.id='performancePanel';panel.className='card';panel.style.marginTop='18px';
  panel.innerHTML=`<h2>04 / 实时变调与 ADSR 实验台</h2>
   <p id="demoStatus" role="status">连接后读取能力；需要 v31／v32 参数协议。v30 及以前不会执行这些控制。</p>
   <small>v32支持四种音色的白键ADSR。钢琴／拨弦采用外层包络，保留琴弦自然衰减；释放时间不能延长已消失的尾音。连续正弦／风琴的ADSR需要2026-10-27修复版或更新固件；请松手后重新按下触摸板试听。</small>
   <div class="row"><button id="demoApply" disabled>应用 ADSR 并开启演示</button><button id="demoOff" disabled>关闭演示 · 恢复音色默认包络</button></div>
   <div id="adsrFields"></div>
   <p id="envState" role="status"></p>
   <svg id="envEditor" viewBox="0 0 640 180" style="width:100%;min-height:150px;touch-action:none;background:#10201b" aria-label="线性ADSR示意，圆点可拖动，曲率由下方滑块编辑"><path id="envPath" fill="none" stroke="#c7f177" stroke-width="3"/><g id="envHandles"></g><text x="8" y="170" fill="#a0b2a7" font-size="12">A → D → S → 松键 → R；各阶段独立刻度，非实测。</text></svg>
   <div id="curveFields"></div><button id="curveLinear">恢复线性曲线（可发送至当前固件）</button>
   <small>图形固定使用线性示意；曲率编辑功能保留在下方滑块。当前协议4/5只有线性包络，非零曲率不能发送，也不会改变板卡声音。</small>
   <div class="row"><label for="demoBend">实时变调</label><input id="demoBend" type="range" min="-200" max="200" step="1" value="0" disabled><output id="bendValue">0 音分</output><button id="bendZero" disabled>归零</button></div>
   <div class="row"><button id="demoHold" disabled>按住 C4 · 松开听释放</button></div>
   <small>选择音色，设置 ADSR 后点击应用，再按住 C4，拖动变调可听到同一声部变音（±2半音，不是新增复音）。ADSR 在下一次触发／阶段转换时读取；应用会先松键。钢琴／拨弦仅支持ADSR，不支持这个变调滑块。外层包络不会复原自然衰减掉的声音。</small>
   <p id="demoEcho" style="font:12px monospace;overflow-wrap:anywhere">板卡回读：尚无</p>`;
  document.querySelector('main').append(panel);
  const fields=[['A','起音',5,1200,'ms'],['D','衰减',100,1200,'ms'],['S','持续电平',50,100,'%'],['R','释放',200,1200,'ms']];
  for(const [id,label,value,max,unit] of fields){const row=document.createElement('div');row.className='row';row.innerHTML=`<label for="demo${id}">${id} ${label}</label><input id="demo${id}" type="range" min="0" max="${max}" value="${value}"><output id="value${id}">${value} ${unit}</output>`;$('adsrFields').append(row);$('demo'+id).oninput=()=>{dirty=true;defaultView=false;draw();api.refresh();};}
  for(const id of ['A','D','R']){const row=document.createElement('div');row.className='row';row.innerHTML=`<label for="curve${id}">${id} 曲率预览</label><input id="curve${id}" type="range" min="-1" max="1" step="0.01" value="0"><output id="curveValue${id}">0</output>`;$('curveFields').append(row);$('curve'+id).oninput=()=>{curves[id]=+$('curve'+id).value;dirty=true;defaultView=false;draw();api.refresh();};}
  const nonlinear=()=>Object.values(curves).some(v=>v!==0);
  function setFields(v){for(const id of ['A','D','S','R'])$('demo'+id).value=v[id];}
  function defaults(){const t=ctx.timbre();setFields(t===1?{A:5,D:0,S:100,R:100}:t>=2?{A:0,D:0,S:100,R:0}:{A:51/FS*1000,D:2563/FS*1000,S:50,R:5127/FS*1000});for(const k of ['A','D','R'])curves[k]=0;desiredBend=0;$('demoBend').value=0;$('bendValue').textContent='0 音分';defaultView=true;draw();}
  function draw(){
   for(const [id,,, ,unit] of fields)$('value'+id).textContent=$('demo'+id).value+' '+unit;
   const a=+$('demoA').value,d=+$('demoD').value,r=+$('demoR').value,s=+$('demoS').value/100;
   const ax=40+140*a/1200,dx=210+140*d/1200,rx=460+140*r/1200;
   const pts=[[8,140],[ax,20],[dx,140-120*s],[430,140-120*s],[rx,140]];
   let path=`M${pts[0].join(' ')}`,handles=[];
   for(const p of pts.slice(1))path+=` L${p.join(' ')}`;
   for(const id of ['A','D','R']){$('curve'+id).value=curves[id];$('curveValue'+id).textContent=curves[id].toFixed(2);}
   for(const [id,i] of [['A',1],['D',2],['R',4]]){const p=pts[i],overlap=id==='D'&&Math.hypot(p[0]-pts[1][0],p[1]-pts[1][1])<20,hy=p[1]+(overlap?22:0);handles.push(`<circle data-handle="${id}" cx="${p[0]}" cy="${hy}" r="22" fill="transparent"/><circle data-handle="${id}" cx="${p[0]}" cy="${hy}" r="7" fill="#c7f177" stroke="#10201b"/><text x="${Math.max(18,Math.min(608,p[0]))}" y="${hy+(overlap?22:-16)}" text-anchor="middle" fill="white">${id==='D'?'D / S':id==='R'?'R':id}</text>`);}
   $('envPath').setAttribute('d',path);$('envHandles').innerHTML=handles.join('');
   $('envState').textContent=pendingOff?'正在恢复：等待板卡关闭演示的回读。':nonlinear()?'非线性曲线草稿 · 仅预览，当前固件不支持发送。':dirty?'线性参数草稿 · 尚未应用到板卡。':defaultView?(ctx.timbre()>=2?'默认自然包络：外层ADSR已旁路；图中全幅仅表示旁路，不代表琴弦实际衰减。':'默认包络参数示意；以板卡回读的启用状态为准。'):'已同步板卡线性ADSR参数。';
   return pts;
  }
  let dragging=null;
  $('envEditor').onpointerdown=e=>{const h=e.target.dataset.handle;if(!h)return;e.preventDefault();dragging=h;$('envEditor').setPointerCapture(e.pointerId);};
  $('envEditor').onpointermove=e=>{if(!dragging)return;e.preventDefault();const svg=$('envEditor'),p=new DOMPoint(e.clientX,e.clientY).matrixTransform(svg.getScreenCTM().inverse()),clamp=(n,lo,hi)=>Math.max(lo,Math.min(hi,n)),q=clamp((p.x-8)/624,0.001,0.999),a=+$('demoA').value,d=+$('demoD').value,r=+$('demoR').value;const value=(p.x-(dragging==='A'?40:dragging==='D'?210:460))/140*1200;$('demo'+dragging).value=Math.round(clamp(value,0,1200));if(dragging==='D')$('demoS').value=Math.round(clamp((140-p.y)/120*100,0,100));dirty=true;defaultView=false;draw();api.refresh();};
  for(const event of ['onpointerup','onpointercancel','onlostpointercapture'])$('envEditor')[event]=()=>{dragging=null;};
  $('curveLinear').onclick=()=>{for(const k of ['A','D','R'])curves[k]=0;dirty=true;defaultView=false;draw();api.refresh();};
  function continuous(){return ctx.expression();}
  function usable(){return ctx.linked()&&[4,5].includes(version)&&(version===5||ctx.timbre()<2)&&(!continuous()||version===5);}
  api.refresh=()=>{if(lastTimbre!==ctx.timbre()){lastTimbre=ctx.timbre();if(!actual?.enabled&&!dirty)defaults();}const ok=usable();for(const id of ['demoApply'])$(id).disabled=!ok||nonlinear();for(const id of ['demoBend','bendZero'])$(id).disabled=!ok||!actual?.enabled||ctx.timbre()>=2||continuous();$('demoHold').disabled=!ok||!actual?.enabled||continuous();$('demoOff').disabled=!ctx.linked()||![4,5].includes(version);
   $('demoStatus').textContent=!ctx.linked()?'未连接：参数仅供预览。':![4,5].includes(version)?'当前固件无参数能力：可预览曲线，不发送无效命令。':version===4&&ctx.timbre()>=2?'旧v31固件仅支持正弦/风琴；钢琴/拨弦ADSR需要v32。':continuous()?(version===4?'旧版连续引擎不支持ADSR，请更新修复版固件。':actual?.enabled?'触摸模式ADSR已回读确认：松手后重新按下触摸板试听。拨弦／钢琴逐半音重新起音，外层ADSR仍跟随手指按下／松开。':'连续表情：点击应用ADSR后在触摸板上试听；需2026-10-27修复版固件。'):actual?.enabled?(ctx.timbre()<2?'演示已回读确认：可按住C4变调。':'外层ADSR已回读确认：按住C4、松开试听；变调不适用于此音色。'):'参数通道可用：点击应用开启演示。';};
  api.received=d=>{version=d[0];actual=decode(d);if(actual){if(!sending){if(pendingOff&&!actual.enabled){pendingOff=false;dirty=false;defaults();}else if(!dirty&&!actual.enabled)defaults();else if(!dirty&&actual.enabled){defaultView=false;setFields({A:actual.a/FS*1000,D:actual.d/FS*1000,S:actual.s/65535*100,R:actual.r/FS*1000});draw();}}$('demoEcho').textContent=(ctx.mock()?'模拟回读（非硬件）':'板卡参数回读')+`：启用=${+actual.enabled}，变调Q15=${actual.bend}，A=${(actual.a/FS*1000).toFixed(1)}ms，D=${(actual.d/FS*1000).toFixed(1)}ms，S=${(actual.s/65535*100).toFixed(1)}%，R=${(actual.r/FS*1000).toFixed(1)}ms`+(!actual.enabled?'（以上是已存储的实验参数，当前未使用；发声已恢复音色默认包络）':'');}api.refresh();};
  api.reset=()=>{version=0;actual=null;pendingOff=false;clearTimeout(timer);timer=null;$('demoEcho').textContent='板卡回读：尚无';api.refresh();};
  $('demoApply').onclick=()=>{if(!usable()||nonlinear())return;const values=['A','D','S','R'].map(id=>id==='S'?Math.round(+$('demoS').value/100*65535):samples(+$('demo'+id).value));sending=true;pendingOff=false;try{ctx.release();ctx.send(34,[0]);for(const [i,cmd] of [36,37,38,39].entries())ctx.send(cmd,word(values[i]));ctx.send(35,word(0));desiredBend=0;$('demoBend').value=0;$('bendValue').textContent='0 音分';ctx.send(34,[1]);}finally{sending=false;}dirty=false;defaultView=false;ctx.send(67);};
  $('demoOff').onclick=()=>{pendingOff=true;dirty=false;ctx.release();clearTimeout(timer);timer=null;ctx.send(34,[0]);ctx.send(67);draw();};
  function sendBend(){timer=null;if(usable()&&actual?.enabled&&ctx.timbre()<2&&!continuous())ctx.send(35,word(bend(desiredBend)));}
  $('demoBend').oninput=()=>{desiredBend=+$('demoBend').value;$('bendValue').textContent=desiredBend+' 音分';if(!timer)timer=setTimeout(sendBend,50);};
  $('bendZero').onclick=()=>{desiredBend=0;$('demoBend').value=0;$('bendValue').textContent='0 音分';clearTimeout(timer);sendBend();};
  ctx.hold('demoHold',1n<<14n);draw();api.refresh();
 };
})(typeof globalThis!=='undefined'?globalThis:this);
