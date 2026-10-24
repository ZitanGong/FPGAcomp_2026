/* Shared by the browser UI and the Node regression tests. */
(function(root){
  "use strict";
  const PITCH_TO_BIT = [4,5,6,0,1,2,3,11,12,13,7,8,9,10,18,19,20,14,15,16,17];
  const KEY_CODES = [
    "KeyZ","KeyX","KeyC","KeyV","KeyB","KeyN","KeyM",
    "KeyA","KeyS","KeyD","KeyF","KeyG","KeyH","KeyJ",
    "KeyQ","KeyW","KeyE","KeyR","KeyT","KeyY","KeyU"
  ];
  class Keyboard {
    constructor(onChange){ this.sources=new Map(); this.mask=0; this.onChange=onChange; }
    press(source,pitch){
      if (!Number.isInteger(pitch) || pitch<0 || pitch>=21) return;
      this.sources.set(source,pitch); this.update();
    }
    release(source){ this.sources.delete(source); this.update(); }
    clear(notify=true){ this.sources.clear(); this.update(notify); }
    update(notify=true){
      let next=0;
      for(const pitch of this.sources.values()) next |= 1<<PITCH_TO_BIT[pitch];
      if(next===this.mask) return;
      this.mask=next;
      if(notify) this.onChange(next);
    }
    bytes(){ return [this.mask&255,(this.mask>>>8)&255,(this.mask>>>16)&31]; }
  }

  // BLE GATT writes cannot overlap. Keep event order (including quick taps),
  // skip redundant heartbeats while busy, and discard a stale backlog safely.
  class FrameWriter {
    constructor(write,{onError=()=>{},onStale=()=>null,now=()=>Date.now()}={}){
      this.write=write; this.onError=onError; this.onStale=onStale; this.now=now;
      this.queue=[]; this.busy=false; this.closed=false;
    }
    enqueue(bytes,{heartbeat=false}={}){
      if(this.closed || (heartbeat && (this.busy || this.queue.length))) return Promise.resolve(false);
      return new Promise(resolve=>{
        this.queue.push({bytes,resolve,at:this.now()});
        this.pump();
      });
    }
    discard(){ for(const job of this.queue.splice(0)) job.resolve(false); }
    close(){ this.closed=true; this.discard(); }
    async pump(){
      if(this.busy || this.closed) return;
      this.busy=true;
      try {
        while(this.queue.length && !this.closed){
          let job=this.queue.shift();
          if(this.now()-job.at>250 || this.queue.length>32){
            job.resolve(false); this.discard();
            const release=this.onStale();
            if(!release) continue;
            job={bytes:release,resolve:()=>{}};
          }
          try { await this.write(job.bytes); job.resolve(true); }
          catch(error){
            job.resolve(false); this.close(); this.onError(error); break;
          }
        }
      } finally { this.busy=false; }
    }
  }
  const api={PITCH_TO_BIT,KEY_CODES,Keyboard,FrameWriter};
  if(typeof module!=="undefined" && module.exports) module.exports=api;
  else root.PianoControl=api;
})(typeof globalThis!=="undefined" ? globalThis : this);
