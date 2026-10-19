/* Shared by the browser and Node regression tests. No transport dependencies. */
(function (root) {
  'use strict';
  const BODY = 323, SCHEMA = 'fpga-touch-capture/v1';
  function crc16(bytes, initial = 0xffff) {
    let c = initial;
    for (const b of bytes) {
      c ^= b << 8;
      for (let k = 0; k < 8; k++) c = ((c << 1) ^ (c & 0x8000 ? 0x1021 : 0)) & 0xffff;
    }
    return c;
  }
  function packet(kind, payload = []) {
    const a = new Uint8Array(payload.length + 8);
    a.set([0xd3, 0x91, 1, kind, payload.length & 255, payload.length >> 8]);
    a.set(payload, 6);
    const c = crc16(a.subarray(2, a.length - 2));
    a[a.length - 2] = c & 255; a[a.length - 1] = c >> 8;
    return a;
  }
  class Parser {
    constructor(onPacket) { this.buffer = new Uint8Array(); this.onPacket = onPacket; this.badCrc = 0; this.discarded = 0; }
    feed(data) {
      const a = new Uint8Array(this.buffer.length + data.length);
      a.set(this.buffer); a.set(data, this.buffer.length);
      let p = 0;
      while (a.length - p >= 6) {
        if (a[p] !== 0xd3 || a[p+1] !== 0x91 || a[p+2] !== 1) { p++; this.discarded++; continue; }
        const n = a[p+4] | a[p+5] << 8;
        if (n > 512) { p++; this.discarded++; continue; }
        if (a.length - p < n + 8) break;
        const expected = a[p+n+6] | a[p+n+7] << 8;
        if (crc16(a.subarray(p+2, p+n+6)) !== expected) { p++; this.badCrc++; continue; }
        this.onPacket({kind:a[p+3], payload:a.slice(p+6, p+6+n)});
        p += n + 8;
      }
      this.buffer = a.slice(p);
    }
  }
  const u16 = (a, p) => a[p] | a[p+1] << 8;
  const u32 = (a, p) => (u16(a,p) | u16(a,p+2) << 16) >>> 0;
  function bits(a, base, offset, width) {
    const p = base + (offset >> 3), shift = offset & 7;
    const v = ((a[p] || 0) | (a[p+1] || 0) << 8 | (a[p+2] || 0) << 16 | (a[p+3] || 0) << 24) >>> shift;
    return v & ((1 << width) - 1);
  }
  function pointList(a, base) {
    return Array.from({length:4}, (_, id) => {
      const v = bits(a, base, id * 21, 21);
      return {id, valid:!!(v & 0x100000), x:(v >> 10) & 1023, y:v & 1023};
    });
  }
  function decodeFrame(a) {
    if (a.length !== BODY) throw new Error('触摸帧长度错误');
    const baseline=[], filtered=[], delta=[];
    for (let i=0; i<108; i++) {
      const v = bits(a, 80, i*18, 18);
      baseline.push(v & 255); filtered.push(v >> 8); delta.push((v & 255)*4 - (v >> 8));
    }
    return {tick:u32(a,0), index:u16(a,4), ready:u16(a,6), fault:u16(a,8), reason:bits(a,10,0,18),
      fresh:u16(a,13), ageTicks:Array.from({length:9},(_,i)=>u16(a,15+2*i)),
      oor:Array.from({length:108},(_,i)=>!!bits(a,33,i,1)),
      points:pointList(a,47), notes:bits(a,58,0,21), rawPoints:pointList(a,61),
      mappingAgeTicks:u16(a,72), periodMs:a[74], mappingSeen:!!(a[75]&1), session:u16(a,76),
      baseline, filtered, delta};
  }
  function decodeStatus(a) {
    if (a.length !== 20 || a[0] !== 1 || u16(a,10) !== BODY || u16(a,8) !== 100)
      throw new Error('不兼容的诊断固件');
    return {capacity:a[1], count:a[2], periodMs:a[3], capturing:!!(a[4]&1), writing:!!(a[4]&2),
      result:a[5], session:u16(a,6), tickUs:u16(a,8), bodyBytes:u16(a,10), tick:u32(a,12), badRequests:u16(a,16)};
  }
  function validateRecording(r) {
    if (!r || r.schema !== SCHEMA || !Array.isArray(r.frames) || !r.frames.length) throw new Error('不是有效的触摸记录文件');
    if (!['hardware','synthetic','simulation'].includes(r.source)) throw new Error('记录缺少数据来源');
    let lastIndex=-1, session;
    for (const f of r.frames) {
      for (const [name, max] of [['baseline',255], ['filtered',1023]]) {
        if (!Array.isArray(f[name]) || f[name].length !== 108 || f[name].some(v=>!Number.isInteger(v)||v<0||v>max))
          throw new Error('原始通道数据不完整：'+name);
      }
      if (!Number.isInteger(f.tick) || f.tick<0 || f.tick>0xffffffff || !Number.isInteger(f.index)) throw new Error('帧标识错误');
      if (f.index>=65535 || f.index<=lastIndex) throw new Error('记录包含预览帧、越界帧或重复/倒序帧');
      if (session!==undefined && f.session!==session) throw new Error('记录混入不同批次');
      session=f.session; lastIndex=f.index;
      f.delta=f.baseline.map((b,i)=>b*4-f.filtered[i]);
      if (!Array.isArray(f.ageTicks)||f.ageTicks.length!==9||f.ageTicks.some(v=>!Number.isInteger(v)||v<0||v>65535)) throw new Error('芯片时间戳错误');
      for (const [name,max] of [['ready',511],['fault',511],['reason',262143],['notes',2097151],['mappingAgeTicks',65535],['session',65535]])
        if (!Number.isInteger(f[name])||f[name]<0||f[name]>max) throw new Error('帧状态错误：'+name);
      if (!Array.isArray(f.oor)||f.oor.length!==108||f.oor.some(v=>typeof v!=='boolean')) throw new Error('OOR状态错误');
      for (const name of ['points','rawPoints']) if (!Array.isArray(f[name])||f[name].length!==4||f[name].some((p,i)=>p.id!==i||typeof p.valid!=='boolean'||!Number.isInteger(p.x)||!Number.isInteger(p.y)||p.x<0||p.x>1023||p.y<0||p.y>1023)) throw new Error('坐标记录错误');
    }
    return r;
  }
  function summarize(r) {
    validateRecording(r);
    const fs=r.frames, first=fs[0].tick;
    const intervals=fs.slice(1).map((f,i)=>((f.tick-fs[i].tick)>>>0)*.1);
    const gaps=fs[0].index+fs.slice(1).reduce((n,f,i)=>n+f.index-fs[i].index-1,0)
      +(Number.isInteger(r.expectedFrames)?Math.max(0,r.expectedFrames-fs.at(-1).index-1):0);
    let minDelta=Infinity,maxDelta=-Infinity;
    for(const f of fs)for(const v of f.delta){minDelta=Math.min(minDelta,v);maxDelta=Math.max(maxDelta,v);}
    return {source:r.source, frames:fs.length, durationMs:((fs.at(-1).tick-first)>>>0)*.1,
      minIntervalMs:intervals.length?Math.min(...intervals):0, maxIntervalMs:intervals.length?Math.max(...intervals):0,
      missingFrames:gaps, unhealthyFrames:fs.filter(f=>f.ready!==511||f.fault!==0||f.reason!==0||f.ageTicks.some(a=>a>200)).length,
      minDelta, maxDelta,
      maxDisplayedContacts:Math.max(...fs.map(f=>f.points.filter(p=>p.valid).length))};
  }
  const api={BODY,SCHEMA,crc16,packet,Parser,decodeFrame,decodeStatus,validateRecording,summarize};
  if (typeof module!=='undefined' && module.exports) module.exports=api;
  root.TouchCapture=api;
})(globalThis);
