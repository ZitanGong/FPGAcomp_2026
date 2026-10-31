(function(root){'use strict';
// Telemetry freshness is diagnostic, not a lease on an otherwise live GATT
// connection. Touch calibration and sounding/releasing voices are irrelevant
// to remote note playback. Only explicit, decoded mode changes stop it.
function check(s,after=0){
 let reason='';
 if(!s.connected)reason='蓝牙已断开，请重新连接';
 else if(!s.capable)reason='尚未确认五八度协议，请检查网页与固件版本';
 else if(after && (s.matrixAt<after || s.statusAt<after))reason='正在确认演奏模式';
 else if(s.menuPage>0)reason='触摸板正在设置菜单中，请先从右上角退出菜单';
 else if(s.layout!==1)reason='键盘布局已改变，请重新开始播放';
 else if(!(s.flags&1))reason='当前固件未启用五八度发声引擎';
 else if((s.flags&2)||(s.statusFlags&4))reason='已切换到触摸表情模式';
 else if(s.statusFlags&1)reason='板载曲谱正在播放，请先停止板载曲谱';
 return {ready:!reason,reason,stale:s.now-Math.min(s.matrixAt,s.statusAt)>3000};
}
function writeMode(properties,preference='auto'){
 if(preference==='response' && properties.write)return 'response';
 return properties.writeWithoutResponse?'without-response':'response';
}
// Coalesce absolute settings only within the current transaction. Saving a
// preset is a barrier: replacing an earlier setting would change the snapshot.
function enqueue(queue,packet){
 const cmd=packet[1],setting=[1,2,14,15,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48].includes(cmd);
 const query=cmd>=0x41&&cmd<=0x47;
 let boundary=-1;
 for(let i=queue.length-1;i>=0;i--)if([3,4,5,6,0x31].includes(queue[i][1])){boundary=i;break;}
 const same=p=>p[1]===cmd && (cmd!==0x30&&cmd!==0x47 || p[3]===packet[3]);
 const result=queue.filter((p,i)=>!(i>boundary && (setting||query) && same(p)));
 result.push(packet);return result;
}
async function prepare(ctx,active,clock=()=>performance.now(),delay=ms=>new Promise(r=>setTimeout(r,ms))){
 if(!ctx.connected())return false;
 const since=await ctx.prepare();let queried=clock();
 while(clock()-since<6000){
  if(!active())throw Error('已取消');
  if(!ctx.connected())throw Error('蓝牙已断开，请重新连接');
  if(ctx.ready(since))return true;
  if(clock()-queried>=700){ctx.query();queried=clock();}
  await delay(80);
 }
 throw Error(ctx.state(since).reason+'；请检查设备页的链路记录');
}
const api={check,writeMode,enqueue,prepare};root.PlaybackState=api;
if(typeof module!=='undefined')module.exports=api;
})(globalThis);
