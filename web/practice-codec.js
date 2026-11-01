(function(root){'use strict';
const white=[0,-1,1,-1,2,3,-1,4,-1,5,-1,6],notes=['C','D','E','F','G','A','B'];
function midi(bytes){
 const a=new Uint8Array(bytes);if(a.length>2097152)throw Error('MIDI 最大 2 MB');let p=0,limit=a.length,events=0;
 const u8=()=>{if(p>=limit)throw Error('MIDI 文件被截断');return a[p++];},u16=()=>u8()*256+u8(),u32=()=>u16()*65536+u16();
 const skip=n=>{if(n<0||p+n>limit)throw Error('MIDI 区块长度无效');p+=n;};
 const vlq=()=>{let v=0;for(let i=0;i<4;i++){const b=u8();v=v*128+(b&127);if(!(b&128))return v;}throw Error('MIDI 变长整数无效');};
 if(u32()!==0x4d546864)throw Error('不是标准 MIDI 文件');const header=u32();if(header<6)throw Error('MIDI 头太短');
 const format=u16(),tracks=u16(),division=u16();if(format>1||!tracks||tracks>128||!division||(division&32768))throw Error('支持 PPQ 时间制 MIDI 0/1，最多 128 音轨');skip(header-6);
 const tempos=[{tick:0,us:500000}],raw=[],names=[];
 for(let t=0;t<tracks;t++){
  if(u32()!==0x4d54726b)throw Error('缺少 MIDI 音轨');const size=u32(),end=p+size;if(end>limit)throw Error('MIDI 音轨被截断');limit=end;
  let tick=0,running=-1,name='音轨 '+(t+1);const held=new Map();
  while(p<end){if(++events>150000)throw Error('MIDI 事件过多');tick+=vlq();if(tick>division*240*60)throw Error('MIDI 时间过长');let s=u8(),first=-1;
   if(s<128){if(running<0)throw Error('MIDI 缺少运行状态');first=s;s=running;}
   if(s===255){const type=u8(),n=vlq(),at=p;skip(n);if(type===81&&n===3){const us=a[at]*65536+a[at+1]*256+a[at+2];if(!us||tempos.length>=2048)throw Error('MIDI 速度事件无效');tempos.push({tick,us});}if(type===3)name=new TextDecoder().decode(a.slice(at,at+Math.min(80,n))).replace(/[\x00-\x1f]/g,'');if(type===47)break;continue;}
   if(s===240||s===247){skip(vlq());running=-1;continue;}if(s>=240)throw Error('不支持的 MIDI 系统事件');running=s;
   const kind=s&240,ch=s&15,n=first<0?u8():first,v=kind===192||kind===208?0:u8();if(n>=128||v>=128)throw Error('MIDI 数据越界');if(ch===9)continue;const key=ch*128+n;
   if(kind===144&&v){if(!held.has(key))held.set(key,[]);held.get(key).push(tick);}
   else if(kind===128||kind===144){const q=held.get(key);if(q?.length){const start=q.shift();if(tick>start)raw.push([start,tick,n,t]);}}
   if(raw.length>20000)throw Error('音符过多，请选择旋律音轨');
  }
  for(const [key,q]of held)for(const start of q)raw.push([start,Math.max(start+division,tick),key%128,t]);
  names.push(name);p=end;limit=a.length;
 }
 tempos.sort((a,b)=>a.tick-b.tick);const ms=t=>{let total=0,last=0,us=500000;for(const e of tempos){if(e.tick>t)break;total+=(e.tick-last)*us/division/1000;last=e.tick;us=e.us;}return Math.round(total+(t-last)*us/division/1000);};
 const bpm=Math.max(30,Math.min(240,Math.round(60000000/tempos.filter(t=>t.tick===0).at(-1).us)));
 const ns=raw.map(([s,e,p,t])=>({at:ms(s),duration:Math.max(1,ms(e)-ms(s)),midi:p,track:t}));
 if(!ns.length||ns.length>20000||ns.some(n=>n.at+n.duration>1800000))throw Error('曲谱为空或超过 30 分钟');return {bpm,names,notes:ns};
}
function json(value){
 const s=typeof value==='string'?JSON.parse(value):value;if(!Array.isArray(s.notes)||s.notes.length<1||s.notes.length>8192)throw Error('JSON 需有 1–8192 个音符');
 const bpm=Number(s.bpm);if(!Number.isInteger(bpm)||bpm<30||bpm>240)throw Error('BPM 需为 30–240');
 const ns=s.notes.map(n=>{if(Array.isArray(n)){const p=n[2];if(!Number.isInteger(p)||p<0||p>=35)throw Error('35 键编号无效');return {at:n[0],duration:n[1],midi:36+12*Math.floor(p/7)+[0,2,4,5,7,9,11][p%7],track:0};}return {at:Math.round(n.beat*60000/bpm),duration:Math.round(n.duration*60000/bpm),midi:n.midi,track:0};});
 if(ns.some(n=>!Number.isSafeInteger(n.at)||n.at<0||!Number.isSafeInteger(n.duration)||n.duration<1||!Number.isInteger(n.midi)||n.midi<0||n.midi>127||n.at+n.duration>1800000))throw Error('JSON 音符时间或音高无效');
 return {bpm,names:['全部音符'],notes:ns};
}
function crc16(bytes){let c=65535;for(const b of bytes){c^=b<<8;for(let i=0;i<8;i++)c=((c&32768)?(c<<1)^0x1021:c<<1)&65535;}return c;}
function adapt(score,{track=-1,fit=false,start=0,end=0}={}){
 if(!Number.isFinite(start)||!Number.isFinite(end)||start<0||end<0||(end&&end<=start))throw Error('练习片段时间无效');
 let dropped=0,black=0,octaves=0,source=0;const out=[];
 for(const n of score.notes){if(track>=0&&n.track!==track||n.at<start||end&&n.at>=end)continue;source++;let m=n.midi;
  if(!fit&&(m<48||m>83||white[m%12]<0)){dropped++;continue;}
  if(fit){if(m<48||m>83){octaves++;while(m<48)m+=12;while(m>83)m-=12;}if(white[m%12]<0){m--;black++;}}
  out.push({at:n.at,duration:Math.min(n.duration,end?end-n.at:n.duration),pitch:(Math.floor(m/12)-4)*7+white[m%12]});
 }
 if(!out.length)throw Error('这个片段没有 C3–B5 白键音符；可选择适配或更换音轨');
 const first=Math.min(...out.map(n=>n.at)),changes=new Map();
 const point=t=>{if(!changes.has(t))changes.set(t,{delta:Array(21).fill(0),on:0});return changes.get(t);};
 for(const n of out){const at=n.at-first,end=at+n.duration;if(end>1048454)throw Error('板卡曲谱最长约 17 分钟，请选择片段');point(at).delta[n.pitch]++;point(at).on|=1<<n.pitch;point(end).delta[n.pitch]--;}
 const counts=Array(21).fill(0),events=[];let peak=0;
 for(const [t,e]of [...changes].sort((a,b)=>a[0]-b[0])){let mask=0;for(let i=0;i<21;i++){counts[i]+=e.delta[i];if(counts[i]>0)mask|=1<<i;}peak=Math.max(peak,counts.filter(x=>x>0).length);events.push(BigInt(t)|(BigInt(mask)<<20n)|(BigInt(e.on)<<41n));}
 if(events.length>1024)throw Error(`需要 ${events.length} 个事件，板卡可存 1024 个；请选择单一音轨或缩短片段`);
 const bytes=Uint8Array.from(events.flatMap(e=>Array.from({length:8},(_,i)=>Number((e>>BigInt(i*8))&255n))));
 return {bpm:score.bpm,events,bytes,crc:crc16(bytes),source,kept:out.length,dropped,black,octaves,peak,duration:Number(events.at(-1)&0xfffffn),notes:out.map(n=>[n.at-first,n.duration,n.pitch])};
}
function status(d){if(d.length!==20||d[0]!==1)return null;const word=i=>d[i]|d[i+1]<<8;if(word(3)<30||word(3)>240||d[2]>3||word(5)>1024||word(7)>1024)return null;return {active:!!(d[1]&1),paused:!!(d[1]&2),ready:!!(d[1]&4),uploading:!!(d[1]&8),finished:!!(d[1]&16),countIn:!!(d[1]&32),song:d[2],bpm:word(3),received:word(5),total:word(7),token:d[9],error:d[10],elapsed:d[11]|d[12]<<8|d[13]<<16,beat:d[14],feedback:d[15],hits:word(16),misses:word(18)};}
const api={midi,json,adapt,crc16,status,name:n=>notes[n%7]+(3+Math.floor(n/7))};root.PracticeCodec=api;if(typeof module!=='undefined')module.exports=api;
})(globalThis);
