(function(root){'use strict';
 const STEPS=[7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767];
 const u16=(d,n)=>d[n]|d[n+1]<<8,u32=(d,n)=>(d[n]|d[n+1]<<8|d[n+2]<<16|d[n+3]<<24)>>>0;
 function crc32(bytes){let c=0xffffffff;for(const b of bytes){c^=b;for(let k=0;k<8;k++)c=c>>>1^((c&1)?0xedb88320:0);}return (~c)>>>0;}
 function metadata(d){
  if(d.length!==24||d[0]!==1||d[1]!==1||d[2]>3||d[3]!==1)return null;
  const m={state:d[2],id:u16(d,4),rate:u16(d,6),samples:u32(d,8),bytes:u32(d,12),crc:u32(d,16),limit:u32(d,20)};
  if(m.rate<8000||m.rate>48000||m.limit<1||m.limit>393216||m.samples>m.limit||m.bytes>196608)return null;
  if(m.state===2&&(!m.samples||m.bytes!==Math.ceil(m.samples/2)))return null;
  m.key=[m.id,m.rate,m.samples,m.bytes,m.crc].join(':');return m;
 }
 function wav(bytes,m){
  if(bytes.length!==m.bytes||crc32(bytes)!==m.crc)throw Error('录音校验失败，请重新回传');
  const out=new Uint8Array(44+m.samples*2),v=new DataView(out.buffer);
  for(const [at,text] of [[0,'RIFF'],[8,'WAVE'],[12,'fmt '],[36,'data']])for(let i=0;i<text.length;i++)out[at+i]=text.charCodeAt(i);
  v.setUint32(4,out.length-8,true);v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);v.setUint32(24,m.rate,true);v.setUint32(28,m.rate*2,true);v.setUint16(32,2,true);v.setUint16(34,16,true);v.setUint32(40,m.samples*2,true);
  let predictor=0,index=0;
  for(let n=0;n<m.samples;n++){const c=bytes[n>>1]>>((n&1)*4)&15,step=STEPS[index];let delta=step>>3;
   if(c&4)delta+=step;if(c&2)delta+=step>>1;if(c&1)delta+=step>>2;
   predictor=Math.max(-32768,Math.min(32767,predictor+(c&8?-delta:delta)));index=Math.max(0,Math.min(88,index+[-1,-1,-1,-1,2,4,6,8][c&7]));v.setInt16(44+n*2,predictor,true);}
  return out;
 }
 class Transfer{
  constructor(send,complete=()=>{}){this.send=send;this.complete=complete;this.meta=null;this.metaAt=0;this.pos=0;this.key='';this.buffer=null;this.downloading=false;this.awaiting=false;this.retries=0;this.lastSend=0;this.lastQuery=0;this.action=null;this.error='';this.token=Math.floor(Math.random()*65536);}
  capable(now){return this.metaAt>0&&now-this.metaAt<4000;}
  disconnected(){this.metaAt=0;this.downloading=false;this.awaiting=false;this.action=null;this.error=this.pos?'连接已断开，重新连接后可继续回传':'';}
  start(now){if(!this.capable(now)||this.downloading||this.meta.state===1||this.meta.state===3)return false;
   this.token=(Math.max(this.token,this.meta.id)+1)&65535;this.action={start:true,token:this.token,tries:0,at:0};this.error='';this.command(now);return true;}
  stop(now){if(!this.capable(now)||this.meta.state!==1)return false;this.action={start:false,tries:0,at:0};this.error='';this.command(now);return true;}
  command(now){const a=this.action;if(!a)return;a.tries++;a.at=now;this.send(0x5b,a.start?[1,a.token&255,a.token>>8]:[0]);}
  begin(now){if(!this.capable(now)||this.meta.state!==2)return false;
   if(this.key!==this.meta.key){this.key=this.meta.key;this.buffer=new Uint8Array(this.meta.bytes);this.pos=0;}
   this.error='';this.downloading=true;this.awaiting=false;this.retries=0;this.request(now);return true;}
  pause(){this.downloading=false;this.awaiting=false;this.error='回传已暂停，可继续';}
  request(now){if(!this.downloading||this.awaiting)return;if(this.pos===this.buffer.length){this.finish();return;}
   this.awaiting=true;this.lastSend=now;const m=this.meta;this.send(0x5c,[m.id&255,m.id>>8,this.pos&255,this.pos>>8&255,this.pos>>16]);}
  finish(){try{const result=wav(this.buffer,this.meta);this.downloading=false;this.awaiting=false;this.error='校验通过，录音已回传';this.complete(result,this.meta);}
   catch(e){this.downloading=false;this.awaiting=false;this.pos=0;this.error=e.message;}}
  receive(cmd,d,now){
   if(cmd===0x8e){const m=metadata(d);if(!m)return false;this.meta=m;this.metaAt=now;
    if(this.downloading&&(m.state!==2||m.key!==this.key)){this.downloading=false;this.awaiting=false;this.error='板卡录音已改变，请重新回传';}
    if(this.action&&(this.action.start?m.id===this.action.token&&m.state!==0:m.state!==1)){this.action=null;this.error='';}return true;}
   if(cmd!==0x8f||!this.downloading||!this.awaiting||d.length<8||d[0]!==1||u16(d,1)!==this.meta.id)return false;
   const offset=d[3]|d[4]<<8|d[5]<<16,n=d[6];if(n<1||n>64||d.length!==7+n||offset!==this.pos||offset+n>this.buffer.length)return false;
   this.buffer.set(d.slice(7),offset);this.pos+=n;this.awaiting=false;this.retries=0;this.request(now);return true;
  }
  tick(now,online){if(!online)return;
   if(!this.lastQuery||now-this.lastQuery>1500){this.send(0x5a,[]);this.lastQuery=now;}
   if(this.action&&now-this.action.at>1500){if(this.action.tries>=3){this.action=null;this.error='板卡未确认录音操作，请检查连接';}else this.command(now);}
   if(this.downloading&&this.awaiting&&now-this.lastSend>1500){if(++this.retries>3){this.pause();this.error='回传超时，已保留进度，可继续';}else{this.awaiting=false;this.request(now);}}
  }
  text(){const m=this.meta;if(this.action)return this.action.start?'正在请求录音，等待板卡确认':'正在停止录音，等待保存完成';
   if(this.downloading)return `正在回传 ${Math.floor(this.pos/this.buffer.length*100)}% · ${this.pos} / ${this.buffer.length} 字节`;
   if(this.error)return this.error;if(!m)return '连接新版板卡后开始录音';
   if(m.state===1)return `录音中 ${(m.samples/m.rate).toFixed(1)} / ${(m.limit/m.rate).toFixed(0)} 秒`;
   if(m.state===3)return '正在保存最后的声音';if(m.state===2)return `板卡录音 ${(m.samples/m.rate).toFixed(1)} 秒 · 可回传`;return '准备好后，开始录下这次演奏';}
 }
 const API={STEPS,crc32,metadata,wav,Transfer};root.RecordingCodec=API;if(typeof module!=='undefined')module.exports=API;
})(typeof globalThis!=='undefined'?globalThis:this);
