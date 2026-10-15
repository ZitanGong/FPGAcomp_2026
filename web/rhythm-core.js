(function(root){
  'use strict';
  const MAP=[4,5,6,0,1,2,3,11,12,13,7,8,9,10,18,19,20,14,15,16,17];
  function decodeHex(text){
    let at=0;
    const notes=[];
    for(const raw of text.split(/\r?\n/)){
      const s=raw.split('//')[0].trim(); if(!s)continue;
      if(!/^[0-9a-f]{16}$/i.test(s))throw new Error('曲谱必须为每行 16 位十六进制事件');
      const word=BigInt('0x'+s),delta=Number(word>>48n),pitch=Number(word>>40n&255n),dur=Number(word>>32n&255n)*8;
      if(dur&&pitch<21)notes.push({at,pitch,duration:dur});
      // Firmware events store the delay BEFORE THE NEXT event.
      at+=delta;
    }
    if(!notes.length)throw new Error('曲谱没有可演奏音符');
    return notes;
  }
  class RhythmGame{
    constructor(notes,{speed=1,offset=0,windowMs=180,graceMs=0}={}){
      this.notes=notes.map(n=>({...n,at:n.at/speed,duration:n.duration/speed,state:'pending'}));
      this.offset=offset; this.windowMs=windowMs; this.graceMs=graceMs; this.mask=0;
      this.combo=0;this.best=0;this.score=0;this.hits=0;this.misses=0;this.wrong=0;this.last='准备';
      this.end=Math.max(...this.notes.map(n=>n.at+n.duration));
    }
    advance(t){
      // Allow the configured arrival delay before marking an event missed.
      for(const n of this.notes)if(n.state==='pending'&&t-this.offset>n.at+this.windowMs+this.graceMs){
        n.state='miss';this.misses++;this.combo=0;this.last='MISS';
      }
    }
    input(mask,t,receivedAt=t){
      const edges=(mask&~this.mask)&0x1fffff; this.mask=mask;
      this.advance(receivedAt);
      for(let p=0;p<21;p++)if(edges&(1<<MAP[p])){
        const candidates=this.notes.filter(n=>n.pitch===p&&n.state==='pending'&&Math.abs(t-this.offset-n.at)<=this.windowMs);
        candidates.sort((a,b)=>Math.abs(t-this.offset-a.at)-Math.abs(t-this.offset-b.at));
        const n=candidates[0];
        if(!n){if(t>=0){this.wrong++;this.combo=0;this.last='错音 / 超出窗口';}continue;}
        const delta=t-this.offset-n.at,abs=Math.abs(delta);
        n.state='hit';n.delta=delta;n.judgedAt=receivedAt;this.hits++;this.combo++;this.best=Math.max(this.best,this.combo);
        const points=abs<=60?100:abs<=120?70:40;this.score+=points;
        this.last=(points===100?'PERFECT':points===70?'GOOD':'OK')+' '+Math.round(delta)+' ms';
      }
    }
    get accuracy(){return this.notes.length?Math.round(100*this.score/(100*this.notes.length+100*this.wrong)):0;}
  }
  // Minimum network-RTT sample from a rolling window. Assumes approximate
  // path symmetry; residual asymmetry must be measured/calibrated, not hidden.
  class EventClock{
    constructor(){this.reset();}
    reset(){this.pending=new Map();this.samples=[];this.anchor=null;this.seq=null;this.drops=null;this.token=(this.token||0);this.lastSync=0;}
    request(now){
      for(const [id,t] of this.pending)if(now-t>2000)this.pending.delete(id);
      if(this.pending.size)return null;
      const id=++this.token>>>0;this.pending.set(id,now);return [id&255,id>>>8&255,id>>>16&255,id>>>24];
    }
    accept(d,now){
      const u32=i=>(d[i]|d[i+1]<<8|d[i+2]<<16|d[i+3]<<24)>>>0;
      const id=u32(0),sent=this.pending.get(id);if(sent===undefined)return false;
      this.pending.delete(id);
      const rx=u32(4),tx=u32(8),processing=(tx-rx)>>>0,rtt=now-sent-processing;
      if(rtt<0||rtt>500||processing>1000)return false;
      this.samples=this.samples.filter(s=>now-s.at<30000);
      this.samples.push({board:tx,host:now-rtt/2,rtt,at:now});
      this.anchor=this.samples.reduce((a,b)=>a.rtt<b.rtt?a:b);
      this.lastSync=now;
      this.baseline={mask:d[12]|d[13]<<8|d[14]<<16,seq:d[15]|d[16]<<8,drops:d[17]|d[18]<<8};
      return true;
    }
    get ready(){return this.samples.length>=3;}
    time(board){return this.anchor?this.anchor.host+((board-this.anchor.board)|0):null;}
    event(d,now){
      const seq=d[0]|d[1]<<8,board=(d[2]|d[3]<<8|d[4]<<16|d[5]<<24)>>>0;
      const mask=d[6]|d[7]<<8|d[8]<<16,drops=d[9]|d[10]<<8;
      if(seq===this.seq)return {duplicate:true};
      const gap=this.seq!==null&&((seq-this.seq)&65535)!==1;
      const lost=this.drops!==null&&drops!==this.drops;
      this.seq=seq;this.drops=drops;
      const at=this.time(board);
      return {mask,at,gap:gap||lost,age:at===null?null:now-at};
    }
  }
  const api={MAP,decodeHex,RhythmGame,EventClock};
  if(typeof module!=='undefined')module.exports=api;else root.Rhythm=api;
})(globalThis);
