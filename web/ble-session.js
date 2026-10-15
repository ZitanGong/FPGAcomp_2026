/* Browser GATT transport; also importable by the hardware-free regression tests. */
(function(root){
  'use strict';
  const SERVICE='9ecadc24-0ee5-a9e0-93f3-a3b50100406e';
  class BleSession {
    constructor(hooks={}) {
      this.hooks=hooks; this.device=null; this.rx=null; this.tx=null;
      this.epoch=0; this.pending=0; this.tail=Promise.resolve();
      this.intentional=true; this.retryTimer=null; this.retry=0; this.autoReconnect=false;
      this.stats={connections:0,disconnects:0,rxBytes:0,txBytes:0,writeErrors:0,lastRx:0,connectedAt:0};
      this.history=[];this.notifications=[];
      this.onNotify=e=>{
        const v=e.target.value;
        const bytes=new Uint8Array(v.buffer,v.byteOffset,v.byteLength);
        this.notifications.push({at:Date.now(),bytes:Array.from(bytes,b=>b.toString(16).padStart(2,'0')).join(' ')});
        if(this.notifications.length>600)this.notifications.shift();
        this.stats.rxBytes+=bytes.length; this.stats.lastRx=Date.now();
        this.hooks.data?.(bytes);
      };
      this.onDrop=()=>{
        this.epoch++; this.tx=null; this.detachRx();
        const duration=Date.now()-this.stats.connectedAt;
        if(!this.intentional){
          this.stats.disconnects++;
          this.record('disconnect',{durationMs:duration,lastRxAgoMs:this.stats.lastRx ? Date.now()-this.stats.lastRx : null,
            visibility:globalThis.document?.visibilityState,reason:'GATT event; browser provides no radio reason code'});
        }
        this.hooks.state?.(false);
        if(!this.intentional) this.scheduleRetry();
      };
    }
    record(type,details={}){
      const item={at:new Date().toISOString(),type,...details};
      this.history.push(item); if(this.history.length>300)this.history.shift();
      this.hooks.log?.(type,details);
    }
    detachRx(){if(this.rx)this.rx.removeEventListener('characteristicvaluechanged',this.onNotify);this.rx=null;}
    async start(extra=[]){
      await this.stop();
      if(!navigator.bluetooth)throw new Error('需要支持 Web Bluetooth 的 Chrome/Edge 和 localhost 页面');
      const dev=await navigator.bluetooth.requestDevice({acceptAllDevices:true,optionalServices:[SERVICE,...extra]});
      this.device=dev; this.intentional=false; this.retry=0;
      dev.addEventListener('gattserverdisconnected',this.onDrop);
      try{await this.connectDevice();}catch(e){await this.stop();throw e;}
    }
    async connectDevice(){
      const token=++this.epoch;
      const dev=this.device;
      const server=await dev.gatt.connect();
      const assertCurrent=()=>{if(token!==this.epoch||this.intentional)throw new Error('连接已取消');};
      assertCurrent();
      const services=await server.getPrimaryServices();
      assertCurrent();
      services.sort((a,b)=>(a.uuid===SERVICE?-1:0)-(b.uuid===SERVICE?-1:0));
      let pair=null;
      for(const svc of services){
        const chars=await svc.getCharacteristics(); assertCurrent();
        const tx=chars.find(c=>c.properties.write||c.properties.writeWithoutResponse);
        const rx=chars.find(c=>c.properties.notify||c.properties.indicate);
        if(tx&&rx){pair={tx,rx,service:svc.uuid};break;}
      }
      if(!pair)throw new Error('未找到同一服务内的透传写入与通知特征');
      this.detachRx(); this.rx=pair.rx;
      this.rx.addEventListener('characteristicvaluechanged',this.onNotify);
      await this.rx.startNotifications(); assertCurrent();
      this.tx=pair.tx; this.tail=Promise.resolve();
      this.stats.connectedAt=Date.now(); this.stats.lastRx=0; this.stats.connections++;
      this.record('connected',{name:dev.name,service:pair.service,write:pair.tx.uuid,notify:pair.rx.uuid});
      this.hooks.state?.(true,dev.name||'BLE');
      this.hooks.ready?.();
    }
    scheduleRetry(){
      if(!this.autoReconnect||this.intentional||this.retry>=3)return;
      const delay=[1000,2000,4000][this.retry++];
      clearTimeout(this.retryTimer);
      this.record('reconnect-scheduled',{attempt:this.retry,delayMs:delay});
      this.retryTimer=setTimeout(async()=>{
        if(this.intentional||!this.autoReconnect)return;
        try{await this.connectDevice();}
        catch(e){this.record('reconnect-error',{message:e.message});this.scheduleRetry();}
      },delay);
    }
    write(bytes){
      if(!this.tx||!this.device?.gatt.connected)return Promise.reject(new Error('BLE 尚未连接'));
      if(this.pending>=32)return Promise.reject(new Error('BLE 发送队列已满，请降低发送频率'));
      const token=this.epoch, tx=this.tx; this.pending++;
      const task=this.tail.then(async()=>{
        if(token!==this.epoch)throw new Error('旧连接命令已取消');
        // 20-byte chunks work with the default ATT MTU. A complete UART frame
        // may span notifications/writes; protocol parsing is stream based.
        for(let i=0;i<bytes.length;i+=20){
          if(token!==this.epoch)throw new Error('连接已断开');
          const part=bytes.slice(i,i+20);
          if(tx.properties.write && tx.writeValueWithResponse)await tx.writeValueWithResponse(part);
          else if(tx.properties.writeWithoutResponse)await tx.writeValueWithoutResponse(part);
          else await tx.writeValue(part);
          this.stats.txBytes+=part.length;
        }
      }).catch(e=>{this.stats.writeErrors++;this.record('write-error',{message:e.message});throw e;})
        .finally(()=>{this.pending--;});
      this.tail=task.catch(()=>{}); return task;
    }
    async stop(){
      this.intentional=true; this.epoch++; clearTimeout(this.retryTimer); this.retryTimer=null;
      this.detachRx(); this.tx=null;
      if(this.device){
        this.device.removeEventListener('gattserverdisconnected',this.onDrop);
        if(this.device.gatt.connected)this.device.gatt.disconnect();
      }
      this.hooks.state?.(false);
    }
    report(){return {stats:{...this.stats},pending:this.pending,history:[...this.history],notifications:[...this.notifications],userAgent:globalThis.navigator?.userAgent};}
  }
  if(typeof module!=='undefined')module.exports={BleSession};
  else root.BleSession=BleSession;
})(globalThis);
