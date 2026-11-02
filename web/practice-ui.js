(function(root){'use strict';let receiver=()=>{},reset=()=>{};
root.OfflinePractice={receive:d=>receiver(d),reset:()=>reset(),mount(ctx){
 const codec=root.PracticeCodec,$=id=>document.getElementById(id),el=document.createElement('section');el.className='offline-studio';
 el.innerHTML=`<div class="practice-heading"><div><h2>把练习留在琴上</h2><p>下载一次，指尖接着演奏。手机断开后，节拍和指引仍在。</p></div><span class="practice-range">21 键 · C3–B5</span></div>
 <div class="practice-console"><div><h3>脱机练习</h3><p id="offlineState" role="status">连接新版固件后，可控制板卡练习。</p></div><div class="practice-beats" aria-label="四拍节拍指示"><i>1</i><i>2</i><i>3</i><i>4</i></div>
 <button id="offlineReconnect">重新检测板卡</button><div class="row"><label>板卡曲目 <select id="offlineSong"><option value="0">音阶练习</option><option value="1">小星星</option><option value="2">节奏练习</option><option value="3">下载曲谱</option></select></label><label>速度 <input id="offlineBpm" type="number" min="30" max="240" value="120"> BPM</label><button id="offlineTempo">设置速度</button></div>
 <div class="row"><button class="primary" id="offlineStart">开始 / 继续</button><button id="offlinePause">暂停</button><button id="offlineStop">停止</button></div><small>左灯：提前闪烁、到音常亮；右灯：实际按下。四拍预备后开始，声音由你演奏。菜单内冻结计时。下载曲谱来自手机或电脑传输，当前固件不读取 SD / TF 卡。</small></div>
 <div class="practice-catalog-head"><h3>在线曲库</h3><label>筛选曲目 <input type="search" id="onlineSearch" placeholder="曲名或作曲家"></label><label class="file-import">导入 MIDI / JSON<input type="file" id="offlineImport" accept=".mid,.midi,.json"></label></div>
 <p class="sub">Mutopia Project 公开曲谱。每首保留原始 MIDI、作者与许可；下载后先检查音域。</p><div id="onlineList" class="online-list" aria-live="polite">正在读取目录…</div>
 <div id="offlinePreview" class="practice-preview" hidden><div class="practice-heading"><div><h3 id="offlineTitle"></h3><p id="offlineSource"></p></div><span>音域适配</span></div>
 <div class="row"><label>音轨 <select id="offlineTrack"></select></label><label>片段起点（秒）<input id="offlineFrom" type="number" min="0" value="0"></label><label>终点（0 为全曲）<input id="offlineUntil" type="number" min="0" value="0"></label></div>
 <label class="practice-fit"><input id="offlineFit" type="checkbox"> 适配到 C3–B5：超出音域移八度，黑键近似为相邻白键</label>
 <p id="offlineAnalysis" role="status"></p><div id="offlineKeys" class="practice-key-range" aria-label="练习使用的 C3 至 B5 音符"></div>
 <div class="row"><button class="primary" id="offlineUpload">传入板卡</button><button id="offlineCancel" hidden>取消传输</button></div><p id="offlineReady" role="status"></p><progress id="offlineProgress" value="0" max="1" aria-label="板卡曲谱传输进度"></progress><p id="offlineTransfer" role="status">确认音域适配结果后，再传入板卡。</p><small>板卡最多 1024 个时间事件，下载槽断电清除。手机和浏览器缓存仍保留。四点节拍为四拍分组，不代表原谱拍号。</small></div>`;
 const library=$('songList').parentElement;library.prepend(el);let board=null,parsed=null,adapted=null,catalog=[],selected=null,downloadBusy=false,wasConnected=false,queryStarted=0,queryAttempts=0;
 const transfer=new root.PracticeTransfer((c,d)=>ctx.send(c,d),(i,n,label)=>{$('offlineProgress').max=n;$('offlineProgress').value=i;$('offlineTransfer').textContent=label+` · ${i}/${n}`;refresh();});
 const controls=['offlineSong','offlineBpm','offlineTempo','offlineStart','offlinePause','offlineStop'];
 function queryBoard(){if(!ctx.linked()||ctx.mock()||transfer.busy)return;queryStarted=Date.now();queryAttempts=1;ctx.send(0x48,[]);}
 $('offlineReconnect').onclick=()=>{board=null;queryBoard();refresh();};
 function refresh(){const connected=ctx.linked()&&!ctx.mock(),enabled=connected&&!!board&&!transfer.busy;
  if(connected&&!wasConnected)queryBoard();wasConnected=connected;
  if(connected&&!board&&!transfer.busy&&queryAttempts<3&&Date.now()-queryStarted>=queryAttempts*2000){queryAttempts++;ctx.send(0x48,[]);}
  $('offlineReconnect').disabled=!connected||transfer.busy;
  const capability=Date.now()-queryStarted<8000?'正在检测板卡练习功能…':'板卡未返回练习功能。请确认已烧录新版位流，再重新检测；插入 SD / TF 卡不会启用此功能。';
  $('offlineReady').textContent=!connected?'先连接板卡蓝牙，即可传入已适配的曲谱。':!board?capability:transfer.busy?'正在传输，请保持蓝牙连接。':!adapted?'请先完成音域适配检查。':'板卡已就绪，可以传入曲谱；完整校验后才能开始。';
  for(const id of controls)$(id).disabled=!enabled;
  $('offlineSong').options[3].disabled=!board?.ready;$('offlineUpload').disabled=!enabled||!adapted;
  $('offlineCancel').hidden=!transfer.busy;
  for(const id of ['offlineTrack','offlineFrom','offlineUntil','offlineFit','offlineImport'])$(id).disabled=transfer.busy;
  if(!connected)$('offlineState').textContent='板卡未连接；已开始的脱机练习会在板卡继续。';
  else if(!board)$('offlineState').textContent=capability;
  else if(board){$('offlineState').textContent=(board.finished?'本轮完成':board.paused?'已暂停':board.active?(board.countIn?'四拍预备':'练习中'):'等待开始')+` · 命中 ${board.hits} · 漏音 ${board.misses}`;
   [...el.querySelectorAll('.practice-beats i')].forEach((x,i)=>x.classList.toggle('on',board.active&&!board.paused&&i===board.beat));}
 }
 receiver=d=>{const state=codec.status(d);if(!state)return;board=state;transfer.receive(state);if(document.activeElement!==$('offlineBpm'))$('offlineBpm').value=state.bpm;if(document.activeElement!==$('offlineSong'))$('offlineSong').value=state.song;refresh();};
 reset=()=>{board=null;wasConnected=false;queryAttempts=0;transfer.cancel('蓝牙断开；本次上传未确认。重新连接后重传，已启动的板卡练习不受影响。');refresh();};
 $('offlineSong').onchange=()=>ctx.send(0x51,[Number($('offlineSong').value)]);
 $('offlineTempo').onclick=()=>{const v=Number($('offlineBpm').value);if(!Number.isInteger(v)||v<30||v>240){$('offlineState').textContent='速度需为 30–240 BPM';return;}ctx.send(0x52,[v,0]);};
 for(const [id,value]of [['offlineStart',1],['offlinePause',2],['offlineStop',0]])$(id).onclick=()=>{ctx.release();ctx.send(0x50,[value]);};
 const cacheKey=e=>new URL('score-cache/'+e.id+'-'+e.sha256,location.href).href;
 async function cached(e){try{return await(await caches.open('touchstudio-midi-v1')).match(cacheKey(e));}catch{return null;}}
 async function verify(bytes,e){const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))].map(b=>b.toString(16).padStart(2,'0')).join('');if(hash!==e.sha256)throw Error('文件校验失败，请重新下载');}
 async function download(e){if(downloadBusy||transfer.busy)return;downloadBusy=true;const b=$('online-'+e.id);b.disabled=true;b.textContent='下载中…';
  try{
   $('onlineError').textContent='';let bytes=null,origin='本地缓存',response=await cached(e);
   if(response){try{bytes=await response.arrayBuffer();await verify(bytes,e);}catch{bytes=null;try{await(await caches.open('touchstudio-midi-v1')).delete(cacheKey(e));}catch{}}}
   if(!bytes){
    try{response=await fetch('/api/scores/'+encodeURIComponent(e.id),{signal:AbortSignal.timeout(12000)});if(!response.ok)throw Error('曲库接口暂不可用');origin=response.headers.get('X-Score-Source')==='bundled'?'网络暂不可用，已载入随附原谱':'已从 Mutopia 下载';}
    catch{response=await fetch('scores/'+encodeURIComponent(e.id)+'.mid',{signal:AbortSignal.timeout(5000)});if(!response.ok)throw Error('曲库服务未启动或文件缺失。请运行本工程的 Start-Practice.cmd 后刷新页面。');origin='已载入随附原谱';}
    bytes=await response.arrayBuffer();
   }
   if(bytes.byteLength>2097152)throw Error('曲谱超过 2 MB');await verify(bytes,e);const score=codec.midi(bytes);
   let saved=false;try{await(await caches.open('touchstudio-midi-v1')).put(cacheKey(e),new Response(bytes));saved=true;}catch{}
   preview(score,e.title,`${e.composer} · ${e.license} · ${origin} · ${saved?'已缓存，可离线打开':'缓存不可用，本次文件已载入'}`,e);b.textContent=saved?'打开缓存':'下载并适配';
  }catch(error){$('onlineError').textContent=error instanceof TypeError||error.name==='TimeoutError'?'无法连接本地曲库服务。请运行本工程的 Start-Practice.cmd，保持窗口打开，再刷新此页面。':error.message;b.textContent='重试下载';}finally{downloadBusy=false;b.disabled=false;}}

 function preview(score,title,source,entry){parsed=score;selected=entry;$('offlinePreview').hidden=false;$('offlineTitle').textContent=title;$('offlineSource').textContent=source;$('offlineTrack').replaceChildren();
  for(const [value,label]of [[-1,'全部音轨'],...score.names.map((s,i)=>[i,s])]){if(value>=0&&!score.notes.some(n=>n.track===value))continue;const o=new Option(label,value);$('offlineTrack').add(o);}
  $('offlineFrom').value=$('offlineUntil').value=0;$('offlineFit').checked=false;analyze();$('offlinePreview').scrollIntoView({behavior:'smooth',block:'start'});}
 function analyze(){adapted=null;try{adapted=codec.adapt(parsed,{track:Number($('offlineTrack').value),fit:$('offlineFit').checked,start:Number($('offlineFrom').value)*1000,end:Number($('offlineUntil').value)*1000});
  const a=adapted;$('offlineAnalysis').textContent=`保留 ${a.kept}/${a.source} 个音符 · 跳过 ${a.dropped} · 黑键近似 ${a.black} · 移八度 ${a.octaves} · 最大 ${a.peak} 音同时 · ${a.events.length}/1024 事件`;
  $('offlineKeys').replaceChildren();const used=new Set(a.notes.map(n=>n[2]));for(let row=2;row>=0;row--)for(let c=0;c<7;c++){const n=row*7+c,x=document.createElement('span');x.textContent=codec.name(n);x.classList.toggle('used',used.has(n));$('offlineKeys').append(x);}
 }catch(error){$('offlineAnalysis').textContent=error.message;$('offlineKeys').replaceChildren();}refresh();}
 for(const id of ['offlineTrack','offlineFrom','offlineUntil','offlineFit'])$(id).onchange=analyze;
 $('offlineImport').onchange=async e=>{const f=e.target.files[0];if(!f)return;try{if(f.size>2097152)throw Error('文件最大 2 MB');preview(/\.json$/i.test(f.name)?codec.json(await f.text()):codec.midi(await f.arrayBuffer()),f.name,'本地导入',null);}catch(error){$('onlineError').textContent=error.message;}e.target.value='';};
 $('offlineUpload').onclick=async()=>{if(!adapted||transfer.busy)return;ctx.release();ctx.send(0x50,[0]);try{await transfer.upload(adapted);ctx.send(0x51,[3]);}catch(error){$('offlineTransfer').textContent=error.message;}refresh();};
 $('offlineCancel').onclick=()=>{ctx.send(0x56,[transfer.token]);transfer.cancel();$('offlineTransfer').textContent='传输已取消。缓存保留，可重新传输。';refresh();};
 async function render(){const list=$('onlineList');list.replaceChildren();const query=$('onlineSearch').value.toLocaleLowerCase();for(const e of catalog.filter(e=>(e.title+' '+e.composer).toLocaleLowerCase().includes(query))){
  const row=document.createElement('article');row.className='online-song';const info=document.createElement('div'),title=document.createElement('h4'),sub=document.createElement('p'),link=document.createElement('a');title.textContent=e.title;sub.textContent=e.composer+' · '+e.license;link.textContent='来源与许可';link.href=e.page;link.target='_blank';link.rel='noopener';info.append(title,sub,link);
  const b=document.createElement('button');b.id='online-'+e.id;b.textContent=await cached(e)?'打开缓存':'下载并适配';b.onclick=()=>download(e);row.append(info,b);list.append(row);
 }const error=document.createElement('p');error.id='onlineError';error.setAttribute('role','status');list.append(error);}
 $('onlineSearch').oninput=render;fetch('online-scores.json').then(r=>{if(!r.ok)throw Error('目录读取失败');return r.json();}).then(data=>{catalog=data.scores;return render();}).catch(e=>{$('onlineList').textContent='曲库目录读取失败。请运行本工程的 Start-Practice.cmd，保持窗口打开，再刷新此页面。';});
 refresh();setInterval(refresh,1000);
 }};
})(globalThis);
