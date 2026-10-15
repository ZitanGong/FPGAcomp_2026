/* Practice stays on the PC. The FPGA synthesises the sound from physical keys. */
(() => {
  'use strict';
  const panel=document.createElement('section');panel.id='practicePanel';
  const skin=document.createElement('link');skin.rel='stylesheet';skin.href='practice.css';document.head.appendChild(skin);
  panel.innerHTML=`
    <div class="practice-heading"><div><p class="eyebrow">LIVE INSTRUMENT / RHYTHM LAB</p><h2>把每一次触键，落在节拍上。</h2></div><div class="heading-right"><span>21 KEYS · C3—B5</span><button class="btn" id="practiceFocus">专注模式</button></div></div>
    <div class="stage">
      <canvas id="practiceCanvas" width="1260" height="708" aria-label="21 键下落音符与判定线"></canvas>
      <div class="stage-progress"><div id="gameProgress"></div></div>
      <div class="stage-top"><div><div class="song-title" id="stageTitle"></div><div class="song-sub" id="stageSubtitle">PIANO PRACTICE / TAP</div></div><div class="score-block"><div id="gameScore" data-score="0">0000000</div><div id="gameAccuracy">完成得分率 0%</div></div></div>
      <div class="combo-block"><div id="gameCombo">0</div><div class="combo-label">COMBO</div></div>
      <div id="gameFeedback" role="status">选择曲目，准备开始</div>
      <div class="stage-caption"><span>按键与音符中心对齐 · 横线处触发</span><span id="stageMode">模拟练习</span></div>
    </div>
    <div class="practice-row practice-controls">
      <label>练习曲 <select id="practiceSong"></select></label>
      <label>速度 <select id="practiceSpeed"><option value="0.5">50%</option><option value="0.75">75%</option><option value="1" selected>100%</option></select></label>
      <label>判定校准（正值抵消偏晚） <input id="practiceOffset" type="number" min="-250" max="250" step="5" value="0">ms</label>
      <button class="btn primary" id="practiceStart">开始练习</button>
      <button class="btn" id="practiceStop" disabled>结束</button>
    </div>
    <p id="practiceInfo" class="muted"></p>
    <p class="muted">模拟模式用 A S D F G H J 或屏幕琴键测试，不发声。真机采用 FPGA 时间戳判定，需要新版固件；TAP 只判起音。同步无法消除上下行不对称误差，仍建议有线对照校准。</p>
    <p class="muted" id="eventTiming">事件时钟：未同步</p>
    <details><summary>连接诊断与断连记录</summary>
      <div class="practice-row">
        <label><input type="checkbox" id="bleRetry">断连后最多重连 3 次</label>
        <label><input type="checkbox" id="bleHeartbeat">每 2 秒发 PING（对照测试）</label>
        <button class="btn" id="downloadDiag">导出断连记录</button>
      </div>
      <div id="linkDiag">尚无 BLE 数据</div>
      <p class="muted">默认关闭重连和主动心跳，便于观察原始故障。GATT 断开事件不含底层断开原因；记录能区分断连、接收停滞和发送错误，不能单凭它判定供电或射频故障。</p>
    </details>`;
  document.querySelector('main').before(panel);
  const el=id=>document.getElementById(id),canvas=el('practiceCanvas'),ctx=canvas.getContext('2d');
  PRACTICE_SCORES.forEach((c,i)=>{const o=document.createElement('option');o.value=i;o.textContent=c.title;el('practiceSong').appendChild(o);});
  el('practiceSong').value='1';
  let game=null,active=false,arming=false,start=0,lastKeys=0,lastFrame=0,lastStatus=0,boardAuto=false,mockMask=0;
  let armTimer=null,sessionCounter=0,gameSource='mock',frozenTime=0;
  const eventClock=new Rhythm.EventClock();
  let synchronized=false,eventAge=null;
  function requestSync(){
    if(!S.connected||S.transport==='mock')return;
    const token=eventClock.request(performance.now());if(token)send(0x43,token);
  }
  setInterval(()=>{if(arming||active)requestSync();},500);
  function tryBegin(){if(arming&&lastStatus&&!boardAuto&&eventClock.ready&&synchronized)begin();}
  function statusText(text){el('gameFeedback').textContent=text;el('gameFeedback').dataset.grade=text.startsWith('PERFECT')?'perfect':/MISS|错音/.test(text)?'miss':'normal';}
  function description(){const c=PRACTICE_SCORES[+el('practiceSong').value];
    const names=c.notes.map(n=>n.pitch),dur=Math.max(...c.notes.map(n=>n.at+n.duration));
    el('stageTitle').textContent=c.title;
    el('practiceInfo').textContent=`${c.notes.length} 个音符 · ${(dur/1000).toFixed(1)} 秒 · ${PITCH_NAMES[Math.min(...names)]}—${PITCH_NAMES[Math.max(...names)]} · 网页练习谱，不启动板上自动演奏。`;
    game=null;frozenTime=-1800;
  }
  description();el('practiceSong').onchange=description;
  el('practiceFocus').onclick=()=>{const on=document.body.classList.toggle('gameFocus');el('practiceFocus').textContent=on?'返回控制台':'专注模式';};
  document.addEventListener('keydown',e=>{if(e.code==='Escape'){document.body.classList.remove('gameFocus');el('practiceFocus').textContent='专注模式';}});
  function controls(on){
    ['practiceSong','practiceSpeed','practiceOffset','practiceStart'].forEach(id=>el(id).disabled=on);
    el('practiceStop').disabled=!on;
    ['btnPlay','btnPause','btnStop'].forEach(id=>el(id).disabled=on|| (id!=='btnPlay'&&!S.playing));
  }
  function stop(message){
    if(active)frozenTime=performance.now()-start;
    active=false;arming=false;sessionCounter++;clearTimeout(armTimer);controls(false);
    if(message)statusText(message);
  }
  function begin(){
    arming=false;clearTimeout(armTimer);active=true;gameSource=S.transport;start=performance.now()+3000;
    mockMask=0;game.mask=lastKeys;lastFrame=performance.now();
    statusText('3 秒准备');
    el('stageSubtitle').textContent=`${S.transport==='mock'?'SIMULATION':S.transport.toUpperCase()} / TAP / ${el('practiceSpeed').selectedOptions[0].textContent}`;
  }
  el('practiceStart').onclick=()=>{
    if(!S.connected){statusText('请先连接模拟设备、串口或 BLE');return;}
    const offset=Number(el('practiceOffset').value);
    if(!Number.isFinite(offset)||offset< -250||offset>250){statusText('判定校准应为 -250–250 ms');return;}
    game=new Rhythm.RhythmGame(PRACTICE_SCORES[+el('practiceSong').value].notes,{speed:+el('practiceSpeed').value,offset,graceMs:S.transport==='mock'?0:500});
    controls(true);
    if(S.transport==='mock'){lastKeys=0;begin();return;}
    arming=true;lastKeys=S.keys;lastStatus=0;eventClock.reset();synchronized=false;eventAge=null;statusText('等待 SOLO 与 FPGA 时钟同步…');
    send(CMD.STOP,[]);send(CMD.GET_STATUS,[]);
    requestSync();
    armTimer=setTimeout(()=>stop('同步失败：请烧录事件时间戳新版固件，并检查链路后重试'),6000);
  };
  el('practiceStop').onclick=()=>stop('本轮已结束');
  window.addEventListener('fpga-frame',e=>{
    const {cmd,data:d,at}=e.detail;
    if(S.transport==='mock')return;
    lastFrame=at;
    if(cmd===0x81&&d.length>=6){
      boardAuto=Boolean(d[5]&1);lastStatus=at;
      if(arming&&!boardAuto)tryBegin();
      else if(active&&boardAuto)stop('板子进入自动演奏，本轮已终止，避免代打计分');
    }
    if(cmd===0x82&&d.length>=3){
      const mask=d[0]|d[1]<<8|d[2]<<16;
      if(!active&&!arming)lastKeys=mask; // snapshots never score or create edges
    }
    if(cmd===0xc3&&d.length===19&&eventClock.accept(d,at)){
      const b=eventClock.baseline;
      if(active&&(b.seq!==eventClock.seq||b.drops!==eventClock.drops)){
        stop('事件序号校验不一致，本轮中止；可能丢帧或 FPGA 重启');return;
      }
      if(!active){
        lastKeys=b.mask;eventClock.seq=b.seq;eventClock.drops=b.drops;
        synchronized=true;tryBegin();
      }
    }
    if(cmd===0x86&&d.length===11){
      const ev=eventClock.event(d,at);if(ev.duplicate)return;
      lastKeys=ev.mask;eventAge=ev.age;
      if(active&&!boardAuto){
        if(ev.gap){stop('按键事件丢失或队列溢出，本轮中止；请导出诊断记录');return;}
        if(ev.at===null||ev.age>500||ev.age< -100){stop('事件延迟或时钟异常，本轮中止，请重新同步');return;}
        game.input(ev.mask,ev.at-start,at-start);
        statusText(game.last);
      }
    }
  });
  window.addEventListener('fpga-link',e=>{eventClock.reset();synchronized=false;if(!e.detail.connected&&(active||arming))stop('链路断开，本轮已终止；重连后重新开始');});
  document.addEventListener('visibilitychange',()=>{
    bleDevice.record('visibility',{state:document.visibilityState});
    if(document.hidden&&(active||arming))stop('页面切到后台，本轮已终止');
  });
  function mockKey(p,on){
    if(!active||S.transport!=='mock')return;
    const bit=1<<Rhythm.MAP[p];mockMask=on?mockMask|bit:mockMask&~bit;
    game.input(mockMask,performance.now()-start);lastKeys=mockMask;
  }
  const computer=['KeyA','KeyS','KeyD','KeyF','KeyG','KeyH','KeyJ'];
  document.addEventListener('keydown',e=>{
    if(e.repeat||/INPUT|SELECT|TEXTAREA/.test(e.target.tagName))return;
    const k=computer.indexOf(e.code);if(k>=0&&active&&S.transport==='mock'){e.preventDefault();mockKey(k+7,true);}
  });
  document.addEventListener('keyup',e=>{const k=computer.indexOf(e.code);if(k>=0)mockKey(k+7,false);});
  const pointers=new Map();
  canvas.addEventListener('pointerdown',e=>{
    const r=canvas.getBoundingClientRect(),cx=(e.clientX-r.left)/r.width*1260,cy=(e.clientY-r.top)/r.height*708;
    if(cy<584||cy>658||cx<60||cx>=1200)return;
    const p=Math.floor((cx-60)/(1140/21));
    pointers.set(e.pointerId,p);canvas.setPointerCapture(e.pointerId);mockKey(p,true);
  });
  const releasePointer=e=>{const p=pointers.get(e.pointerId);if(p!==undefined){pointers.delete(e.pointerId);mockKey(p,false);}};
  canvas.addEventListener('pointerup',releasePointer);canvas.addEventListener('pointercancel',releasePointer);
  el('bleRetry').onchange=e=>{bleDevice.autoReconnect=e.target.checked;};
  el('downloadDiag').onclick=()=>{
    const report={...bleDevice.report(),source:S.transport,eventTiming:{anchor:eventClock.anchor,samples:eventClock.samples,lastAge:eventAge,sequence:eventClock.seq,dropped:eventClock.drops},log:logEl.textContent};
    const url=URL.createObjectURL(new Blob([JSON.stringify(report,null,2)],{type:'application/json'}));
    const a=document.createElement('a');a.href=url;a.download='ble-diagnostics-'+Date.now()+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
  };
  setInterval(()=>{
    if(el('bleHeartbeat').checked&&S.transport==='ble'&&S.connected)send(CMD.PING,[]);
  },2000);
  setInterval(()=>{
    const st=bleDevice.stats;
    el('eventTiming').textContent=eventClock.ready?`事件时钟：已同步 · 最优往返 ${eventClock.anchor.rtt.toFixed(1)} ms · 估计到达延迟 ${eventAge===null?'—':eventAge.toFixed(1)} ms · FPGA 丢事件 ${eventClock.drops??0}（非精确单向测量）`:'事件时钟：未同步 / 模拟模式不需要';
    el('linkDiag').textContent=`BLE 连接 ${st.connections} 次 / 意外断开 ${st.disconnects} 次 / RX ${st.rxBytes} B / TX ${st.txBytes} B / 写入错误 ${st.writeErrors} / 排队 ${bleDevice.pending} / 最近接收 ${st.lastRx?((Date.now()-st.lastRx)/1000).toFixed(1)+' s 前':'无'} / 页面 ${document.visibilityState}`;
  },500);
  function draw(now){
    const t=now-start;
    if(active){
      if(S.transport!==gameSource)stop('数据源已改变，请重新开始');
      else if(S.transport!=='mock'&&now-eventClock.lastSync>5000)stop('时钟同步超过 5 秒未更新，本轮中止');
      else if(S.transport!=='mock'&&(now-lastFrame>2500||now-lastStatus>2500))stop('遥测或状态超过 2.5 秒未更新，本轮已终止');
      else {
        game.advance(t);
        statusText(t<0?`${Math.ceil(-t/1000)} 秒准备`:game.last);
        if(t>game.end+game.offset+game.windowMs+game.graceMs)stop(`完成 · 命中 ${game.hits}/${game.notes.length} · 漏音 ${game.misses} · 错音 ${game.wrong} · 最佳连击 ${game.best}`);
      }
    }
    ctx.clearRect(0,0,1260,708);
    const bg=ctx.createLinearGradient(0,0,1260,708);bg.addColorStop(0,'#18233a');bg.addColorStop(.55,'#101a2b');bg.addColorStop(1,'#272039');ctx.fillStyle=bg;ctx.fillRect(0,0,1260,708);
    const halo=ctx.createRadialGradient(820,300,0,820,300,650);halo.addColorStop(0,'#45617a33');halo.addColorStop(1,'#10162600');ctx.fillStyle=halo;ctx.fillRect(0,0,1260,708);
    // Quiet geometric scenery, drawn locally; no external image/audio assets.
    ctx.fillStyle='#28384a45';ctx.beginPath();ctx.moveTo(0,510);ctx.lineTo(260,275);ctx.lineTo(480,485);ctx.lineTo(760,215);ctx.lineTo(1260,560);ctx.lineTo(1260,708);ctx.lineTo(0,708);ctx.fill();
    ctx.strokeStyle='#b7e5ff08';ctx.lineWidth=1;for(let i=0;i<18;i++){ctx.beginPath();ctx.moveTo(i*100-400,708);ctx.lineTo(i*100+300,0);ctx.stroke();}
    const left=60,lane=1140/21,lineY=570;
    const displayT=active?t:frozenTime;
    const chart=game?game.notes:PRACTICE_SCORES[+el('practiceSong').value].notes;
    for(let p=0;p<21;p++){
      const x=left+p*lane,pressed=lastKeys&(1<<Rhythm.MAP[p]);
      ctx.strokeStyle=p%7===0?'#a5cde524':'#a5cde508';ctx.beginPath();ctx.moveTo(x,135);ctx.lineTo(x,658);ctx.stroke();
      if(pressed){const glow=ctx.createLinearGradient(0,430,0,658);glow.addColorStop(0,'#a6eaff00');glow.addColorStop(1,'#a6eaff40');ctx.fillStyle=glow;ctx.fillRect(x+2,430,lane-4,228);}
      ctx.fillStyle=pressed?'#a6eaff36':'#c0ddff08';ctx.fillRect(x+3,584,lane-6,74);
      ctx.fillStyle=pressed?'#dff7ff':'#91a8bf';ctx.font='14px Segoe UI';ctx.textAlign='center';ctx.fillText(PITCH_NAMES[p],x+lane/2,620);
      ctx.fillStyle=pressed?'#dff7ff':'#64829c';ctx.fillRect(x+lane*.3,638,lane*.4,2);
    }
    ctx.save();ctx.beginPath();ctx.rect(left,125,1140,lineY-125);ctx.clip();
    for(const n of chart){
      if(n.state==='hit'||n.state==='miss')continue;
      // Tap judgment is at the CENTER of the thin note, not the bottom of a
      // tall duration rectangle. Every visible note uses the same geometry.
      const y=lineY-(n.at-displayT)*.16;if(y<120||y>lineY+8)continue;
      const x=left+n.pitch*lane+6,w=lane-12;
      ctx.shadowColor='#86d9ff';ctx.shadowBlur=12;ctx.fillStyle='#99dfff';ctx.fillRect(x,y-4,w,8);
      ctx.shadowBlur=0;ctx.fillStyle='#effbff';ctx.fillRect(x+2,y-3,w-4,2);
    }
    ctx.restore();
    ctx.shadowColor='#afeaff';ctx.shadowBlur=14;ctx.fillStyle='#e6f8ff';ctx.fillRect(left,lineY-1,1140,2);ctx.shadowBlur=0;
    // Event-triggered particles sit exactly on the same keyboard center/line.
    if(game)for(const n of game.notes){
      if(n.state!=='hit'||n.judgedAt===undefined)continue;
      const age=displayT-n.judgedAt;if(age<0||age>450)continue;
      const a=age/450,x=left+(n.pitch+.5)*lane;ctx.globalAlpha=1-a;
      ctx.strokeStyle=Math.abs(n.delta)<=60?'#ffe2a0':'#a6eaff';ctx.lineWidth=2;
      ctx.beginPath();ctx.arc(x,lineY,8+a*32,0,Math.PI*2);ctx.stroke();
      for(let k=0;k<8;k++){const ang=k*Math.PI/4;ctx.fillStyle=ctx.strokeStyle;ctx.fillRect(x+Math.cos(ang)*(12+a*45)-2,lineY+Math.sin(ang)*(12+a*45)-2,4,4);}
      ctx.globalAlpha=1;
    }
    el('stageMode').textContent=S.transport==='mock'?'模拟练习 / 无硬件音频':S.transport.toUpperCase()+' / 实体琴键';
    if(game){
      el('gameScore').textContent=String(game.score).padStart(7,'0');el('gameScore').dataset.score=game.score;
      el('gameCombo').textContent=game.combo;
      el('gameAccuracy').textContent='完成得分率 '+game.accuracy+'%';
      el('gameProgress').style.width=Math.max(0,Math.min(100,displayT/game.end*100))+'%';
    }else{
      el('gameScore').textContent='0000000';el('gameScore').dataset.score=0;el('gameCombo').textContent='0';el('gameProgress').style.width='0%';el('gameAccuracy').textContent='完成得分率 0%';
    }
    requestAnimationFrame(draw);
  }
  requestAnimationFrame(draw);
})();
