"""Create a local, explicitly labelled fake-GATT browser regression fixture.

The production page and scripts are copied unchanged except for injecting this
test adapter before initialization. No Bluetooth radio or board is accessed.
Serve sim_out/web-ble-fixture, then use the actual Connect / song controls.
"""
from pathlib import Path
import shutil,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/web-ble-fixture'
OUT.mkdir(parents=True,exist_ok=True)
inputs={}
for p in (ROOT/'web').iterdir():
 if p.is_file() and p.suffix in ('.html','.js','.css','.json'):
  shutil.copy2(p,OUT/p.name);inputs[p.relative_to(ROOT).as_posix()]=hashlib.sha256(p.read_bytes()).hexdigest()
(OUT/'fixture-inputs.json').write_text(json.dumps(inputs,indent=2))
script=r"""
let emit=null,enabled=true,requested=0n,expression=1,automatic=1,layout=2,menu=0;
let connected=false,writes=0,gateWrites=0,lastGate='0',queries=0,lastWrite=0,minGap=Infinity;
const listeners=new Map();
function packet(cmd,data){if(!emit)return;const b=MatrixProtocol.frame(cmd,data);emit({target:{value:new DataView(b.buffer)}});}
function matrix(){packet(0x86,[5,layout,1|(expression?2:0),3,2,0,...MatrixProtocol.maskBytes(requested|1n),0,0,0,0,0,0,0,0,0,0,0]);}
function status(){packet(0x81,[3,5,2,7,0,automatic|(expression?4:0),0,0]);}
function tuning(){packet(0x8a,[1,3,14,0,0,0,menu,0,0,14]);}
async function write(p){
 const now=performance.now();if(lastWrite)minGap=Math.min(minGap,now-lastWrite);lastWrite=now;writes++;
 const cmd=p[1];if(cmd===5)automatic=0;if(cmd===15)expression=p[3];if(cmd===32)layout=p[3];
 if(cmd===33){requested=MatrixProtocol.readMask(p,3);lastGate=requested.toString();gateWrites++;}
 if(cmd===0x41||cmd===0x43)queries++;
 if(enabled)setTimeout(()=>{if(cmd===0x41)status();if(cmd===0x43)matrix();if(cmd===0x47)tuning();},12);
}
const ch={uuid:'0000ffe1-0000-1000-8000-00805f9b34fb',properties:{notify:true,write:true,writeWithoutResponse:true},
 addEventListener(_,f){emit=f;},removeEventListener(){emit=null;},async startNotifications(){},
 writeValueWithResponse:write,writeValueWithoutResponse:write};
const device={name:'模拟 BLE 回归 · 无硬件',addEventListener(k,f){listeners.set(k,f);},removeEventListener(k){listeners.delete(k);},
 gatt:{get connected(){return connected;},async connect(){connected=true;return {async getPrimaryServices(){return [{uuid:'0000ffe0-0000-1000-8000-00805f9b34fb',async getCharacteristics(){return [ch];}}];}};},
 disconnect(){connected=false;listeners.get('gattserverdisconnected')?.();}}};
Object.defineProperty(navigator,'bluetooth',{value:{async requestDevice(){return device;}}});
addEventListener('DOMContentLoaded',()=>{
 const panel=document.createElement('aside');panel.id='fixture';panel.style='position:fixed;top:0;left:0;right:0;background:#fff1c7;color:#463512;padding:8px 14px;z-index:9999;font:12px sans-serif';
 panel.innerHTML='<b>自动测试 / 模拟 BLE / 无硬件发声</b> <button id="fixtureTelemetry">暂停状态回读</button> <button id="fixtureBlur">模拟窗口失焦</button> <button id="fixtureMenu">切换触摸菜单</button> <button id="fixtureDrop">模拟系统断线</button><output id="fixtureStats"></output>';
 document.body.append(panel);document.body.style.paddingTop='64px';
 document.getElementById('fixtureTelemetry').onclick=()=>{enabled=!enabled;document.getElementById('fixtureTelemetry').textContent=enabled?'暂停状态回读':'恢复状态回读';};
 document.getElementById('fixtureBlur').onclick=()=>dispatchEvent(new Event('blur'));
 document.getElementById('fixtureMenu').onclick=()=>{menu=menu?0:1;tuning();};
 document.getElementById('fixtureDrop').onclick=()=>device.gatt.disconnect();
 setInterval(()=>{document.getElementById('fixtureStats').textContent=JSON.stringify({connected,enabled,writes,gateWrites,lastGate,queries,minGapMs:Math.round(minGap),menu,expression,automatic,layout});},200);
});
setInterval(()=>{if(enabled&&connected){matrix();status();tuning();}},500);
"""
(OUT/'fixture-adapter.js').write_text(script,encoding='utf-8')
p=OUT/'natural35.html';s=p.read_text(encoding='utf-8').replace('<head>','<head><script src="fixture-adapter.js"></script>');p.write_text(s,encoding='utf-8')
print(OUT)
