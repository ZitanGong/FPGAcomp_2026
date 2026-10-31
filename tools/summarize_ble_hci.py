"""Summarize one BLE connection from a Windows tracerpt XML, without addresses.

Usage: python tools/summarize_ble_hci.py trace.xml --output summary.json
Only connection events, parameters and counters are emitted. No advertising,
ACL payloads, device addresses, computer names or absolute timestamps are copied.
"""
import argparse
from collections import Counter
from datetime import datetime
from pathlib import Path
import json
import xml.etree.ElementTree as ET

NS={'e':'http://schemas.microsoft.com/win/2004/08/events/event'}
def summarize(path):
    packets=[];lost=None
    for event in ET.parse(path).getroot():
        values={v.get('Name'):v.text for v in event.findall('e:EventData/e:Data',NS)}
        if 'EventsLost' in values:lost=int(values['EventsLost'])
        if 'BIP_Data' not in values:continue
        raw=bytes.fromhex(values['BIP_Data'].removeprefix('0x'))
        when=event.find('e:System/e:TimeCreated',NS).get('SystemTime')
        packets.append((datetime.fromisoformat(when),int(values['BIP_Type']),raw))
    starts=[(t,int.from_bytes(b[4:6],'little')) for t,k,b in packets
            if k==2 and len(b)>=6 and b[0]==0x3e and b[2] in (1,10) and b[3]==0]
    if len(starts)!=1:raise ValueError('Expected exactly one successful LE connection in this capture')
    start,handle=starts[0];events=[];counts=Counter()
    for when,kind,b in packets:
        record=None
        if kind==2 and len(b)==6 and b[0]==5 and int.from_bytes(b[3:5],'little')==handle:
            record={'event':'disconnect_complete','status':b[2],'reason_hex':f'0x{b[5]:02x}'}
        elif kind==2 and len(b)==12 and b[:3]==bytes([0x3e,10,3]) and int.from_bytes(b[4:6],'little')==handle:
            record={'event':'connection_update_complete','status':b[3],
                    'interval_ms':int.from_bytes(b[6:8],'little')*1.25,
                    'latency_events':int.from_bytes(b[8:10],'little'),
                    'supervision_timeout_ms':int.from_bytes(b[10:12],'little')*10}
        elif kind==1 and len(b)>=6 and int.from_bytes(b[:2],'little')==0x0406 and int.from_bytes(b[3:5],'little')==handle:
            record={'event':'host_disconnect_command','reason_hex':f'0x{b[5]:02x}'}
        elif kind in (3,4) and len(b)>=4 and int.from_bytes(b[:2],'little')&0x0fff==handle:
            counts['incoming_acl_packets' if kind==3 else 'outgoing_acl_packets']+=1
        if record:
            record['seconds_after_hci_connection']=round((when-start).total_seconds(),6)
            events.append(record)
    return {'source':'Windows BTHPORT HCI ETW / tracerpt XML','trace_events_lost':lost,
            'connection_count':len(starts),'events':events,'packet_counts':dict(counts),
            'contains_device_addresses':False,'contains_acl_payloads':False}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('xml',type=Path);parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args();result=summarize(args.xml)
    args.output.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(result,indent=2))
