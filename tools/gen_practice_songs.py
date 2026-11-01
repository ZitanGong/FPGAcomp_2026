"""Original simple practice arrangements; note data only, no recorded audio."""
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parents[1]
# C4 major scale, public-domain Twinkle melody, original rhythm exercise.
melodies=[list(range(7,15))+list(range(13,6,-1)),
 [7,7,11,11,12,12,11,10,10,9,9,8,8,7,11,11,10,10,9,9,8,11,11,10,10,9,9,8],
 [7,9,11,7,9,11,14,11,9,7,7,11,9,8,7]]
names=['音阶练习','小星星','节奏练习'];all_events=[];defines=[];charts=[]
for i,melody in enumerate(melodies):
 events=[];t=0;notes=[]
 for j,note in enumerate(melody):
  duration=250 if i==2 and j%4<2 else 500
  mask=1<<note;events += [t|(mask<<20)|(mask<<41),(t+duration-60)]
  notes.append([t,duration-60,note+7]);t+=duration
 defines += [f'localparam SONG{i}_BASE={len(all_events)}, SONG{i}_COUNT={len(events)};']
 all_events+=events;charts.append(dict(id=f'practice-{i}',title=names[i],bpm=120,notes=notes))
# Pack only builtin monophonic arrangements; verify exact event reconstruction.
assert len(all_events)<=128
packed=[]
for event in all_events:
 time=event & ((1<<20)-1);held=(event>>20)&((1<<21)-1);on=(event>>41)&((1<<21)-1)
 assert held==on and (held==0 or held & (held-1)==0)
 note=held.bit_length()-1 if held else 0
 assert 0<=note<16 and time%10==0 and time//10<2048
 value=(bool(held)<<15)|(note<<11)|(time//10)
 decoded_mask=(1<<((value>>11)&15)) if value & 0x8000 else 0
 assert (value&2047)*10 | (decoded_mask<<20) | (decoded_mask<<41)==event
 packed.append(value)
(ROOT/'rom/practice_songs.hex').write_text(''.join(f'{v:04x}\n' for v in packed+[0]*(128-len(packed))))
(ROOT/'src/natural35/practice_songs.vh').write_text('\n'.join(defines)+'\n')
(ROOT/'web/practice-builtins.json').write_text(json.dumps(charts,ensure_ascii=False,indent=2),encoding='utf-8')
print(f'Generated {len(all_events)} events, 3 built-in practice scores')
