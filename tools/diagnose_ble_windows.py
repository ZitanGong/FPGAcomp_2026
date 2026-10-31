"""Receive-only native Windows BLE comparison, with no device addresses logged.

Optional runtime: pip install --target sim_out/ble-runtime bleak==1.1.1
Close other clients first. This never pairs, changes drivers or sends notes.
"""
from pathlib import Path
import argparse,asyncio,json,sys,time
from datetime import datetime,timezone
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'sim_out/ble-runtime'))
from bleak import BleakClient,BleakScanner
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--profile',choices=['default','throughput','balanced'],default='default')
parser.add_argument('--seconds',type=int,default=65)
args=parser.parse_args()
if not 10<=args.seconds<=300:parser.error('--seconds must be between 10 and 300')
OUT=ROOT/('sim_out/windows-ble-diagnostic-'+args.profile+'.json')
SERVICE='9ecadc24-0ee5-a9e0-93f3-a3b50100406e'
NOTIFY='9ecadc24-0ee5-a9e0-93f3-a3b50300406e'
async def main():
 result={'client':'Bleak 1.1.1 / Windows WinRT','writes':0,'notifications':0,'rx_bytes':0,'intentional_disconnect':False,'profile':args.profile,'started_utc':datetime.now(timezone.utc).isoformat()}
 start=last_rx=0;lost=asyncio.Event();preference=None
 def received(_,data):
  nonlocal last_rx
  last_rx=time.monotonic();result['notifications']+=1;result['rx_bytes']+=len(data)
 def disconnected(_):
  if start and not result['intentional_disconnect']:
   result['system_disconnect_seconds']=round(time.monotonic()-start,3)
   result['last_rx_age_ms']=round((time.monotonic()-last_rx)*1000) if last_rx else None
   lost.set()
 try:
  print('Scanning only for ATK-BLE02...',flush=True)
  found=await BleakScanner.discover(timeout=20,return_adv=True)
  result['scan_device_count']=len(found)
  matches=[d for d,adv in found.values() if (adv.local_name or d.name or '').strip(' \0').upper()=='ATK-BLE02']
  result['target_count']=len(matches)
  if len(matches)!=1:raise RuntimeError(f'Expected one ATK-BLE02; found {len(matches)}. No device connected.')
  async with BleakClient(matches[0],services=[SERVICE],timeout=25,disconnected_callback=disconnected) as client:
   start=time.monotonic();result['mtu']=client.mtu_size
   requester=client._backend._requester  # Bleak 1.1.1 WinRT device; runtime pinned above.
   if args.profile!='default':
    from winrt.windows.devices.bluetooth import BluetoothLEPreferredConnectionParameters as Params
    wanted=Params.throughput_optimized if args.profile=='throughput' else Params.balanced
    preference=requester.request_preferred_connection_parameters(wanted)
    result['preference_status']=preference.status.name
   def parameters():
    p=requester.get_connection_parameters()
    return {'interval_units_1_25ms':p.connection_interval,'latency_events':p.connection_latency,'timeout_units_10ms':p.link_timeout}
   result['initial_parameters']=parameters()
   await client.start_notify(NOTIFY,received)
   print(f'Connected. Receive-only observation for up to {args.seconds} seconds; profile={args.profile}.',flush=True)
   try:await asyncio.wait_for(lost.wait(),timeout=args.seconds)
   except asyncio.TimeoutError:result['stable_for_seconds']=args.seconds
   if client.is_connected:result['final_parameters']=parameters()
   result['intentional_disconnect']=client.is_connected
 except Exception as e:result['error']=str(e)
 finally:
  if preference is not None:preference.close()
  OUT.write_text(json.dumps(result,indent=2),encoding='utf-8');print(json.dumps(result,indent=2),flush=True)
asyncio.run(main())
