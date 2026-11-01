(function(root){'use strict';
class Transfer{
 constructor(send,progress=()=>{}){this.send=send;this.progress=progress;this.waiter=null;this.busy=false;this.serial=0;}
 receive(s){const w=this.waiter;if(!w||s.token!==this.token)return;if(s.error){clearTimeout(w.timer);this.waiter=null;w.reject(Error('板卡拒绝传输，错误码 '+s.error));}else if(w.match(s)){clearTimeout(w.timer);this.waiter=null;w.resolve(s);}}
 cancel(message='传输已取消；板卡曲谱尚未确认'){this.serial++;this.busy=false;if(this.waiter){clearTimeout(this.waiter.timer);this.waiter.reject(Error(message));this.waiter=null;}}
 async request(cmd,data,match,serial){for(let attempt=0;attempt<3;attempt++){
  if(serial!==this.serial)throw Error('传输已取消');
  try{return await new Promise((resolve,reject)=>{this.waiter={resolve,reject,match,timer:setTimeout(()=>{this.waiter=null;reject(Error('等待板卡确认超时'));},1600)};this.send(cmd,data);});}
  catch(e){if(serial!==this.serial||!e.message.includes('超时')||attempt===2)throw e;}
 }}
 async upload(score){if(this.busy)throw Error('已有传输正在进行');this.busy=true;const serial=++this.serial;this.token=1+Math.floor(Math.random()*254);const t=this.token,n=score.events.length;
  try{
   this.progress(0,n,'等待板卡接收');
   await this.request(0x53,[1,n&255,n>>8,score.bpm,0,score.crc&255,score.crc>>8,t],s=>s.total===n&&s.uploading&&s.received===0,serial);
   for(let i=0;i<n;i++){await this.request(0x54,[t,i&255,i>>8,...score.bytes.slice(i*8,i*8+8)],s=>s.total===n&&s.uploading&&s.received===i+1,serial);this.progress(i+1,n,'传输中');}
   this.progress(n,n,'板卡正在校验');await this.request(0x55,[t],s=>s.total===n&&s.ready&&!s.uploading&&s.received===n,serial);
   this.progress(n,n,'板卡已校验，可以脱机练习');
  }finally{if(serial===this.serial)this.busy=false;}
 }
}
root.PracticeTransfer=Transfer;if(typeof module!=='undefined')module.exports=Transfer;
})(globalThis);
