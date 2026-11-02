(function(root){
 'use strict';
 class LiveState{
  constructor(){this.reset();}
  reset(){this.partialAt=0;this.capAt=0;this.mode=0;this.remaining=0;this.count=0;this.xyAt=0;this.points=null;this.sequence=-1;this.completed=-1;this.parts=0;this.pending=new Uint8Array(128);}
  capable(now){return this.capAt>0&&now-this.capAt<=3000;}
  receive(cmd,d,now){
   if(cmd===0x8c){if(d.length!==8||d[0]!==1||d[1]!==3||d[2]>3||d[5]!==[0,35,28,21][d[2]]||d[6]>3||d[7]!==0)return false;
    this.capAt=now;this.mode=d[2];this.remaining=d[3]|d[4]<<8;this.count=d[5];return true;}
   if(cmd!==0x8d||d.length!==36||d[0]!==1||d[2]>3||d[3]!==4)return false;
   if(!this.partialAt||now-this.partialAt>1000){this.sequence=this.completed=-1;this.parts=0;}
   const seq=d[1];if(this.completed===seq)return false;
   if(this.sequence!==seq){if(this.sequence>=0&&((seq-this.sequence)&255)>127)return false;this.sequence=seq;this.parts=0;}
   this.partialAt=now;this.pending.set(d.slice(4),d[2]*32);this.parts|=1<<d[2];
   if(this.parts===15){this.points=this.pending.slice();this.xyAt=now;this.completed=seq;}
   return true;
  }
 }
 const displayGain=(points,setting)=>{if(setting!=='auto')return Number(setting);let peak=0;for(const p of points||[])peak=Math.max(peak,Math.abs(p-128));return peak<2?1:Math.max(1,Math.min(8,112/peak));};
 const API={LiveState,displayGain};root.LiveTools=API;if(typeof module!=='undefined')module.exports=API;
 if(typeof document==='undefined')return;
 const state=new LiveState();let ctx=null,lastSubscribe=0,lastQuery=0,wasLinked=false;
 const panel=document.createElement('div');panel.className='live-tools card';panel.dataset.page='play';panel.id='liveToolsPanel';
 panel.innerHTML='<div class="live-stage"><div class="live-tools-head"><div><h3>让声音展开</h3><p>实时李萨如</p></div><div class="live-stage-controls"><label>显示大小 <select id="liveGain"><option value="auto">自动铺满</option><option value="1">原始</option><option value="2">2 倍</option><option value="4">4 倍</option><option value="8">8 倍</option></select></label><button id="liveExpand">放大观看</button></div></div><canvas id="livePortrait" width="1080" height="600" role="img" aria-label="板卡实际音频的实时李萨如轨迹"></canvas><div class="live-stage-footer"><span id="liveAudioStatus" role="status" aria-atomic="true">等待板卡音频</span><span>显示缩放不改变声音</span></div></div><div class="live-key-note"><p id="fullKeyStatus" role="status" aria-atomic="true">连接板卡后，可测试当前布局的所有键。</p><small>21／28／35 键同时发声 5 秒，音量最高设为 2；点“全部松开”可停止。测试后音量不自动恢复。</small></div>';
 const stage=panel.querySelector('.live-stage'),canvas=panel.querySelector('canvas'),g=canvas.getContext('2d'),gain=panel.querySelector('#liveGain'),expand=panel.querySelector('#liveExpand');
 const dialog=document.createElement('dialog');dialog.className='live-focus';dialog.setAttribute('aria-label','实时李萨如放大视图');document.body.append(dialog);
 expand.onclick=()=>{if(dialog.open)dialog.close();else{dialog.append(stage);expand.textContent='返回演奏';dialog.showModal();paint();}};
 dialog.addEventListener('close',()=>{panel.prepend(stage);expand.textContent='放大观看';expand.focus();paint();});gain.onchange=paint;
 function paint(){
  const now=performance.now(),live=ctx&&ctx.linked()&&!ctx.mock()&&state.xyAt>0&&now-state.xyAt<=1500;
  const w=canvas.width,h=canvas.height;
  g.fillStyle='#242e65';g.fillRect(0,0,w,h);g.strokeStyle='#3a477c';g.lineWidth=1;g.beginPath();g.moveTo(w/2,24);g.lineTo(w/2,h-24);g.moveTo(24,h/2);g.lineTo(w-24,h/2);g.stroke();
  if(live){const scale=displayGain(state.points,gain.value),px=n=>w/2+(state.points[n]-128)*scale/128*(w*.46),py=n=>h/2+(state.points[n]-128)*scale/128*(h*.44);
   g.save();g.beginPath();g.rect(16,16,w-32,h-32);g.clip();g.strokeStyle='#80e4db';g.lineWidth=2.6;g.shadowColor='#80e4db';g.shadowBlur=10;g.beginPath();for(let i=0;i<64;i++){const x=px(i*2),y=py(i*2+1);i?g.lineTo(x,y):g.moveTo(x,y);}g.stroke();g.shadowBlur=0;g.fillStyle='#c3fff7';g.beginPath();g.arc(px(126),py(127),3.5,0,Math.PI*2);g.fill();g.restore();}
  else{g.fillStyle='#ccd7f1';g.font='24px system-ui';g.textAlign='center';g.fillText('等待板卡音频',w/2,h/2);}
  stage.querySelector('#liveAudioStatus').textContent=live?'实时音频 · 8 Hz':ctx?.mock()?'模拟预览 · 无音频':state.xyAt?'音频数据已过期':'等待板卡音频';
 }
 API.refresh=()=>{if(!ctx)return;const now=performance.now(),online=ctx.linked()&&!ctx.mock(),capable=online&&state.capable(now);
  const b=document.getElementById('test32'),layout=ctx.layout();b.disabled=!capable;b.textContent=([null,'5×7','4×7','3×7'][layout]||'当前布局')+' 全键测试';
  panel.querySelector('#fullKeyStatus').textContent=!online?'连接 44 版板卡后，可测试当前布局的所有键。':!capable?'等待新版固件能力回读；旧固件不支持全键测试。':state.mode?`${state.count} 键同时发声 · 剩余约 ${Math.ceil(state.remaining/1000)} 秒`:'全键测试就绪 · 所有键同时发声';paint();
 };
 API.receive=(cmd,d)=>{state.receive(cmd,d,performance.now());API.refresh();};
 API.reset=()=>{state.reset();lastSubscribe=lastQuery=0;wasLinked=false;API.refresh();};
 API.startCurrent=()=>{if(!ctx||!ctx.linked()||ctx.mock()||!state.capable(performance.now()))return;
  root.V40?.stopPlayback?.();ctx.release();ctx.send(5);ctx.send(0x50,[0]);ctx.send(0x57,[ctx.layout()]);panel.querySelector('#fullKeyStatus').textContent='已请求全键测试，等待板卡确认';};
 API.mount=context=>{ctx=context;document.getElementById('keyboard').closest('section').after(panel);document.getElementById('test32').onclick=API.startCurrent;
  setInterval(()=>{if(!ctx)return;const now=performance.now(),linked=ctx.linked()&&!ctx.mock();if(!linked){if(wasLinked)API.reset();wasLinked=false;return;}
   wasLinked=true;if(now-lastQuery>2000||lastQuery===0){ctx.send(0x58);lastQuery=now;}
   const shown=!document.hidden&&document.body.dataset.tab==='play'&&!root.PerformanceRecording?.busy();
   if(state.capable(now)&&shown&&(now-lastSubscribe>=1000||lastSubscribe===0)){ctx.send(0x59,[1]);lastSubscribe=now;}
   if(!shown&&lastSubscribe){ctx.send(0x59,[0]);lastSubscribe=0;}
   API.refresh();},125);API.refresh();};
})(typeof globalThis!=='undefined'?globalThis:this);
