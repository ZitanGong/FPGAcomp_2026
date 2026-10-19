"use strict";
const assert=require("node:assert/strict");
const {Keyboard,FrameWriter,PITCH_TO_BIT,KEY_CODES}=require("../web/manual-keyboard.js");
const flush=()=>new Promise(resolve=>setImmediate(resolve));

(async()=>{
  const changes=[];
  const keys=new Keyboard(mask=>changes.push(mask));
  assert.equal(new Set(KEY_CODES).size,21);
  assert.equal(new Set(PITCH_TO_BIT).size,21);
  for(let p=0;p<21;p++){
    keys.press("finger",p); assert.equal(keys.mask,1<<PITCH_TO_BIT[p]);
    keys.release("finger"); assert.equal(keys.mask,0);
  }
  keys.press("mouse",0); keys.press("keyboard",0); keys.release("mouse");
  assert.equal(keys.mask,1<<4,"one source must not release another source's note");
  keys.press("finger2",7); keys.press("finger3",14);
  assert.equal(keys.mask,0x040810); assert.deepEqual(keys.bytes(),[0x10,0x08,0x04]);
  const count=changes.length;
  keys.press("keyboard",0); assert.equal(changes.length,count,"repeat must not retrigger");
  keys.clear(); assert.equal(keys.mask,0); assert.equal(keys.sources.size,0);
  keys.press("bad",-1); keys.press("bad",21); assert.equal(keys.mask,0);

  let finishWrite,active=0,maxActive=0;
  const sent=[],errors=[];
  let now=0,stale=0;
  const writer=new FrameWriter(bytes=>{
    sent.push(bytes); active++; maxActive=Math.max(maxActive,active);
    return new Promise(resolve=>{finishWrite=()=>{active--;resolve();};});
  },{now:()=>now,onError:e=>errors.push(e),onStale:()=>{stale++;return "release";}});
  const down=writer.enqueue("down"); const up=writer.enqueue("up");
  assert.equal(await writer.enqueue("heartbeat",{heartbeat:true}),false);
  assert.deepEqual(sent,["down"]);
  finishWrite(); await flush(); assert.deepEqual(sent,["down","up"]);
  finishWrite(); await Promise.all([down,up]); await flush(); assert.equal(maxActive,1);

  const stuck=writer.enqueue("slow"), backlog=writer.enqueue("stale-down");
  now=300; finishWrite(); await flush();
  assert.equal(stale,1); assert.equal(await backlog,false);
  assert.equal(sent.at(-1),"release"); finishWrite(); await stuck; await flush();
  assert.equal(errors.length,0);
  writer.close(); assert.equal(await writer.enqueue("late"),false);

  const fail=new FrameWriter(async()=>{throw Error("link lost");},{onError:e=>errors.push(e)});
  assert.equal(await fail.enqueue("down"),false);
  assert.equal(errors.length,1); assert.equal(fail.closed,true);
  assert.equal(await fail.enqueue("up"),false);
  console.log("PASS manual keyboard: 21 mappings, chords, shared-note ownership, repeat, clear, ordered writes, stale-queue release, disconnect");
})().catch(error=>{console.error(error);process.exitCode=1;});
