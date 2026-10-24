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
  const $=id=>document.getElementById(id);let actual=null,version=0,timer=null,desiredBend=0;
  const panel=document.createElement('section');panel.id='performancePanel';panel.className='card';panel.style.marginTop='18px';
  panel.innerHTML=`<h2>04 / 实时变调与 ADSR 实验台</h2>
   <p id="demoStatus" role="status">连接后读取能力；需要 v31／v32 参数协议。v30 及以前不会执行这些控制。</p>
   <small>v32支持四种音色的白键ADSR。钢琴／拨弦采用外层包络，保留琴弦自然衰减；释放时间不能延长已消失的尾音。四指连续模式不接入此面板。</small>
   <div class="row"><button id="demoApply" disabled>应用 ADSR 并开启演示</button><button id="demoOff" disabled>关闭演示 · 恢复音色默认包络</button></div>
   <div id="adsrFields"></div>
   <svg viewBox="0 0 640 130" style="width:100%;max-height:150px" role="img" aria-label="ADSR 参数示意，非板上实测"><path id="envPath" fill="none" stroke="#c7f177" stroke-width="3"/><text x="8" y="128" fill="#a0b2a7" font-size="12">A 起音 → D 衰减 → S 持续 → 松键 → R 释放（示意，非实测）</text></svg>
   <div class="row"><label for="demoBend">实时变调</label><input id="demoBend" type="range" min="-200" max="200" step="1" value="0" disabled><output id="bendValue">0 音分</output><button id="bendZero" disabled>归零</button></div>
   <div class="row"><button id="demoHold" disabled>按住 C4 · 松开听释放</button></div>
   <small>选择音色，设置 ADSR 后点击应用，再按住 C4，拖动变调可听到同一声部变音（±2半音，不是新增复音）。ADSR 在下一次触发／阶段转换时读取；应用会先松键。钢琴／拨弦仅支持ADSR，不支持这个变调滑块。外层包络不会复原自然衰减掉的声音。</small>
   <p id="demoEcho" style="font:12px monospace;overflow-wrap:anywhere">板卡回读：尚无</p>`;
  document.querySelector('main').append(panel);
  const fields=[['A','起音',5,1200,'ms'],['D','衰减',100,1200,'ms'],['S','持续电平',50,100,'%'],['R','释放',200,1200,'ms']];
  for(const [id,label,value,max,unit] of fields){const row=document.createElement('div');row.className='row';row.innerHTML=`<label for="demo${id}">${id} ${label}</label><input id="demo${id}" type="range" min="0" max="${max}" value="${value}"><output id="value${id}">${value} ${unit}</output>`;$('adsrFields').append(row);$('demo'+id).oninput=()=>{$('value'+id).textContent=$('demo'+id).value+' '+unit;draw();};}
  function draw(){const a=+$('demoA').value,d=+$('demoD').value,r=+$('demoR').value,s=+$('demoS').value/100;const total=a+d+r+500;const x=t=>8+624*t/total;const y=108-100*s;$('envPath').setAttribute('d',`M8 108 L${x(a)} 8 L${x(a+d)} ${y} L${x(a+d+500)} ${y} L632 108`);}
  function usable(){return ctx.linked()&&[4,5].includes(version)&&(version===5||ctx.timbre()<2)&&!ctx.expression();}
  api.refresh=()=>{const ok=usable();for(const id of ['demoApply'])$(id).disabled=!ok;for(const id of ['demoBend','bendZero'])$(id).disabled=!ok||!actual?.enabled||ctx.timbre()>=2;$('demoHold').disabled=!ok||!actual?.enabled;$('demoOff').disabled=!ctx.linked()||![4,5].includes(version);
   $('demoStatus').textContent=!ctx.linked()?'未连接：参数仅供预览。':![4,5].includes(version)?'当前固件无参数能力：可预览曲线，不发送无效命令。':version===4&&ctx.timbre()>=2?'旧v31固件仅支持正弦/风琴；钢琴/拨弦ADSR需要v32。':ctx.expression()?'请先关闭四指滑音模式，再使用白键引擎演示。':actual?.enabled?(ctx.timbre()<2?'演示已回读确认：可按住C4变调。':'外层ADSR已回读确认：按住C4、松开试听；变调不适用于此音色。'):'参数通道可用：点击应用开启演示。';};
  api.received=d=>{version=d[0];actual=decode(d);if(actual){$('demoEcho').textContent=(ctx.mock()?'模拟回读（非硬件）':'板卡参数回读')+`：启用=${+actual.enabled}，变调Q15=${actual.bend}，A=${(actual.a/FS*1000).toFixed(1)}ms，D=${(actual.d/FS*1000).toFixed(1)}ms，S=${(actual.s/65535*100).toFixed(1)}%，R=${(actual.r/FS*1000).toFixed(1)}ms`;}api.refresh();};
  api.reset=()=>{version=0;actual=null;clearTimeout(timer);timer=null;$('demoEcho').textContent='板卡回读：尚无';api.refresh();};
  $('demoApply').onclick=()=>{if(!usable())return;ctx.release();ctx.send(34,[0]);for(const [cmd,id] of [[36,'A'],[37,'D'],[38,'S'],[39,'R']])ctx.send(cmd,word(id==='S'?Math.round(+$('demoS').value/100*65535):samples(+$('demo'+id).value)));ctx.send(35,word(0));$('demoBend').value=0;$('bendValue').textContent='0 音分';ctx.send(34,[1]);ctx.send(67);};
  $('demoOff').onclick=()=>{ctx.release();clearTimeout(timer);timer=null;ctx.send(34,[0]);ctx.send(67);};
  function sendBend(){timer=null;if(usable()&&actual?.enabled&&ctx.timbre()<2)ctx.send(35,word(bend(desiredBend)));}
  $('demoBend').oninput=()=>{desiredBend=+$('demoBend').value;$('bendValue').textContent=desiredBend+' 音分';if(!timer)timer=setTimeout(sendBend,50);};
  $('bendZero').onclick=()=>{desiredBend=0;$('demoBend').value=0;$('bendValue').textContent='0 音分';clearTimeout(timer);sendBend();};
  ctx.hold('demoHold',1n<<14n);draw();api.refresh();
 };
})(typeof globalThis!=='undefined'?globalThis:this);
