(function(root){
  'use strict';
  function crc(bytes){let c=0;for(const b of bytes){c^=b;for(let i=0;i<8;i++)c=c&128?((c<<1)^7)&255:(c<<1)&255;}return c;}
  class FrameParser{
    constructor(onFrame,onError=()=>{}){this.onFrame=onFrame;this.onError=onError;this.reset();this.good=0;this.bad=0;}
    reset(){this.buf=[];this.last=0;}
    feed(bytes,now=Date.now()){
      if(this.buf.length&&now-this.last>500){this.bad++;this.onError('partial-timeout',this.buf.slice());this.buf=[];}
      this.last=now;this.buf.push(...bytes);
      while(this.buf.length){
        const start=this.buf.indexOf(0xa5);
        if(start<0){this.buf=[];break;}if(start)this.buf.splice(0,start);
        if(this.buf.length<3)break;
        const cmd=this.buf[1],len=this.buf[2];
        const lengths={0x81:8,0x82:3,0x83:3,0x84:21,0x86:11,0xc0:4,0xc3:19};
        if((cmd in lengths&&len!==lengths[cmd])||(!(cmd in lengths)&&cmd!==0x85)||len>32){
          this.bad++;this.onError('invalid-header',this.buf.slice(0,3));this.buf.shift();continue;
        }
        const need=len+4;if(this.buf.length<need)break;
        const f=this.buf.slice(0,need);
        if(crc(f.slice(1,-1))===f.at(-1)){this.good++;this.buf.splice(0,need);this.onFrame(f);}
        else{this.bad++;this.onError('crc-error',f);this.buf.shift();}
      }
    }
  }
  if(typeof module!=='undefined')module.exports={FrameParser,crc};else root.FrameParser=FrameParser;
})(globalThis);
