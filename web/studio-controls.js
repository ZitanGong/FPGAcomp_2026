(function(root){'use strict';
const API={decode(d){if(d.length!==10||d[0]!==1||d[2]>34||d[6]>3||d[7]>5||d[8]>7||d[9]>34)return null;const cents=(d[3]|d[4]<<8)<<16>>16;if(cents< -200||cents>200)return null;return {caps:d[1],note:d[2],cents,saved:!!d[5],page:d[6],category:d[7],item:d[8],selected:d[9]};}};
root.StudioControls=API;if(typeof module!=='undefined')module.exports=API;if(typeof document==='undefined')return;
API.mount=function(ctx){
 const $=id=>document.getElementById(id);let capability=null,note=14,dirty=false,timer=null;
 const monitor=document.createElement('section');monitor.id='studioMonitor';monitor.className='studio-monitor';monitor.dataset.page='play';
 monitor.innerHTML='<div><div class="monitor-label">弦域 / TOUCH STUDIO</div><div class="monitor-title" id="monitorTimbre">等待连接</div><div class="monitor-sub" id="monitorMode">连接你的乐器，让指尖接管声音。</div></div><div class="monitor-readouts"><div><strong id="monitorVoices">—</strong><small>当前按键</small></div><div><strong id="monitorVolume">—</strong><small>输出音量</small></div><div><strong id="monitorLayout">5×7</strong><small>键盘布局</small></div></div><div class="monitor-notes" aria-hidden="true">'+Array.from({length:35},(_,i)=>'<span data-note="'+i+'"></span>').join('')+'</div>';
 document.querySelector('header').after(monitor);
 const panel=document.createElement('section');panel.id='tuningPanel';panel.className='card';panel.dataset.page='sound';panel.hidden=true;
 panel.innerHTML='<div class="studio-eyebrow">PITCH / 每个音，独立调整</div><h2>单音微调</h2><p class="capability-note">正弦／风琴的白键模式支持独立 ±200 音分。先选择音符，再调整并应用；其他音符保持原调。钢琴、拨弦和连续触摸仍使用各自的原始音高规则。</p><div class="tuning-note" id="tuningNotes"></div><div class="row"><label for="noteCents" id="tuningLabel">C4</label><input id="noteCents" type="range" min="-200" max="200" value="0" step="1" disabled><output id="noteCentsValue">0 音分</output><button id="noteApply" class="primary" disabled>应用微调</button><button id="noteZero" disabled>归零</button></div><p id="tuningStatus" role="status">连接后检查固件是否支持单音微调。</p><details><summary>触摸板菜单与预设</summary><p class="capability-note">实体触摸板右上角进入菜单，左上角返回、右上角退出。每次选择后抬手，再选择下一项；菜单内触摸暂停演奏。HDMI 显示当前菜单。</p><div class="row" id="presetButtons"></div><p id="menuEcho">等待触摸菜单固件回读。</p></details>';
 document.querySelector('main').append(panel);
 for(let row=4;row>=0;row--)for(let col=0;col<7;col++){const n=row*7+col,b=document.createElement('button');b.textContent=root.MatrixProtocol.name(n);b.dataset.note=n;b.setAttribute('aria-pressed',String(n===note));b.onclick=()=>{note=n;dirty=false;$('tuningLabel').textContent=root.MatrixProtocol.name(n);$('tuningNotes').querySelectorAll('button').forEach(x=>x.setAttribute('aria-pressed',String(+x.dataset.note===n)));if(ctx.linked()&&capability)ctx.send(0x47,[n]);refresh();};$('tuningNotes').append(b);}
 const presetNames=['原声钢琴','拨弦','风琴','柔和长音','默认设置','保存快照','恢复快照'];presetNames.forEach((name,i)=>{const b=document.createElement('button');b.textContent=name;b.disabled=true;b.dataset.preset=i;b.onclick=()=>{ctx.release();ctx.send(0x31,[i]);ctx.send(0x47,[note]);ctx.send(0x43);};$('presetButtons').append(b);});
 function supported(){return ctx.linked()&&capability&&(capability.caps&2)&&capability.note===note&&ctx.timbre()<2&&!ctx.expression();}
 function refresh(){const linked=ctx.linked();$('monitorTimbre').textContent=linked?['纯净正弦','风琴','拨弦','原声钢琴'][ctx.timbre()]:'等待连接';$('monitorMode').textContent=linked?(ctx.mock()?'模拟预览 · 无硬件发声':ctx.expression()?'触摸表情 · 横向控制音高':'白键模式 · 五八度独立声部'):'连接你的乐器，让指尖接管声音。';$('monitorVoices').textContent=$('voices').textContent;$('monitorVolume').textContent=linked?$('volumeValue').textContent:'—';$('monitorLayout').textContent=['','5×7','4×7','3×7'][+$('layout').value]||'—';
  for(const id of ['noteCents','noteApply','noteZero'])$(id).disabled=!supported();$('presetButtons').querySelectorAll('button').forEach(b=>b.disabled=!linked||!capability||(+b.dataset.preset===6&&!capability.saved));
  if(!linked)$('tuningStatus').textContent='连接后检查固件是否支持单音微调。';else if(!capability)$('tuningStatus').textContent='当前尚未回读单音微调能力，升级配套触摸菜单固件后使用。';else if(capability.note!==note)$('tuningStatus').textContent='正在读取 '+root.MatrixProtocol.name(note)+' 的设置…';else if(!supported())$('tuningStatus').textContent='切换为正弦／风琴，并关闭连续触摸，使用单音微调。';else if(dirty)$('tuningStatus').textContent='参数已修改，点击「应用微调」发送至乐器。';
 }
 API.refresh=refresh;
 API.notes=mask=>{monitor.querySelectorAll('[data-note]').forEach(s=>s.classList.toggle('on',!!(mask&(1n<<BigInt(s.dataset.note)))));refresh();};
 API.received=d=>{const v=API.decode(d);if(!v)return;capability=v;if(v.note===note&&!dirty){$('noteCents').value=v.cents;$('noteCentsValue').textContent=v.cents+' 音分';$('tuningStatus').textContent=(ctx.mock()?'模拟回读':'板卡已回读')+'：'+root.MatrixProtocol.name(note)+' '+(v.cents>0?'+':'')+v.cents+' 音分';}const pages=['演奏','一级菜单','参数选择','参数编辑'];$('menuEcho').textContent=(ctx.mock()?'模拟':'触摸板')+'：'+(pages[v.page]||'未知状态')+'；快照'+(v.saved?'已保存（断电清除）':'尚未保存');refresh();};
 API.reset=()=>{capability=null;dirty=false;clearTimeout(timer);refresh();};
 $('noteCents').oninput=()=>{dirty=true;$('noteCentsValue').textContent=$('noteCents').value+' 音分';refresh();};
 function apply(){if(!supported())return;const c=+$('noteCents').value;ctx.release();ctx.send(0x30,[note,c&255,(c>>8)&255]);dirty=false;ctx.send(0x47,[note]);}
 $('noteApply').onclick=apply;$('noteZero').onclick=()=>{$('noteCents').value=0;$('noteCentsValue').textContent='0 音分';apply();};
 // Unsupported curve drafts remain accessible, away from the main live controls.
 const curves=document.createElement('details');curves.innerHTML='<summary>曲率草稿（仅预览）</summary>';$('curveFields').before(curves);curves.append($('curveFields'),$('curveLinear'));refresh();
};
})(globalThis);
