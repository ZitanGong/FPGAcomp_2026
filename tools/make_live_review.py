"""Labelled fake-GATT UI fixture, isolated from the production web server."""
from pathlib import Path
import subprocess,sys
ROOT=Path(__file__).resolve().parents[1]
subprocess.run([sys.executable,ROOT/'tools/make_web_ble_fixture.py'],check=True)
p=ROOT/'sim_out/web-ble-fixture/fixture-adapter.js';s=p.read_text(encoding='utf-8')
s=s.replace('let emit=null,','let testMode=0,testUntil=0,audioUntil=0,seq=0,tests=[];\nlet emit=null,')
s=s.replace('function matrix(){packet','function matrix(){packet')
s=s.replace('MatrixProtocol.maskBytes(requested|1n)','MatrixProtocol.maskBytes(testMode?(testMode===1?0x7ffffffffn:testMode===2?0x7ffffff80n:0x00fffff80n):(requested|1n))')
s=s.replace('async function write(p){','''function diagnostic(){packet(0x8c,[1,3,testMode,0,0,[0,35,28,21][testMode],testMode?1:0,0]);}
async function write(p){''')
s=s.replace(' const cmd=p[1];',''' const cmd=p[1];
 if(cmd===0x57){testMode=p[3];testUntil=performance.now()+5000;tests.push(testMode);if(testMode){layout=testMode;expression=automatic=0;}setTimeout(()=>{diagnostic();matrix();},12);}
 if(cmd===0x58)setTimeout(diagnostic,12);
 if(cmd===0x59)audioUntil=p[3]?performance.now()+2000:0;
 if(cmd===5||cmd===33||cmd===32){testMode=0;}
''')
s=s.replace('layout});','layout,testMode,tests});')
s+='''
setInterval(()=>{
 if(!connected||!enabled)return;
 if(testMode&&performance.now()>testUntil){testMode=0;diagnostic();matrix();}
 if(performance.now()>audioUntil)return;
 seq=(seq+1)&255;
 for(let chunk=0;chunk<4;chunk++){let data=[1,seq,chunk,4];for(let j=0;j<16;j++){let a=(chunk*16+j)*Math.PI/16;data.push(128+Math.round(85*Math.sin(a)),128+Math.round(75*Math.sin(a-0.8)));}packet(0x8d,data);}
},125);
'''
s=s.replace('const b=MatrixProtocol.frame(cmd,data);emit({target:{value:new DataView(b.buffer)}});','const b=MatrixProtocol.frame(cmd,data);for(let off=0;off<b.length;off+=20){const slice=b.slice(off,off+20);emit({target:{value:new DataView(slice.buffer)}});}')
s=s.replace(' const cmd=p[1];',''' const cmd=p[1];
 if(cmd===0x5a)setTimeout(recordMeta,12);
 if(cmd===0x5b){if(p[3]===1){recId=p[4]|p[5]<<8;recState=1;}else if(recState===1)recState=2;setTimeout(recordMeta,12);}
 if(cmd===0x5c&&recState===2&&(p[3]|p[4]<<8)===recId){let offset=p[5]|p[6]<<8|p[7]<<16;
  if(offset<recBytes.length){const n=Math.min(64,recBytes.length-offset),part=Array.from(recBytes.slice(offset,offset+n));if(corruptNext){part[0]^=1;corruptNext=false;}setTimeout(()=>packet(0x8f,[1,recId&255,recId>>8,offset&255,offset>>8&255,offset>>16,n,...part]),25);}}
''')
s+='''
let recId=42,recState=0,corruptNext=false;
const recBytes=Uint8Array.from({length:6409},(_,i)=>i%6===0?0x77:i%6===3?0xff:0);
function recordMeta(){const d=new Uint8Array(24),v=new DataView(d.buffer);d.set([1,1,recState,1]);v.setUint16(4,recId,true);v.setUint16(6,12817,true);v.setUint32(8,recState?12817:0,true);v.setUint32(12,recState?recBytes.length:0,true);v.setUint32(16,RecordingCodec.crc32(recBytes),true);v.setUint32(20,384512,true);packet(0x8e,d);}
addEventListener('DOMContentLoaded',()=>{const b=document.createElement('button');b.textContent='损坏下一录音包';b.onclick=()=>{corruptNext=true;};document.getElementById('fixture').append(b);});
setInterval(()=>{if(connected&&enabled)recordMeta();},500);
'''
p.write_text(s,encoding='utf-8');print('Live fixture ready; all chart and recording data is explicitly simulated.')
