"""Generate logarithmic finger-position and one-octave FCW tables."""
from pathlib import Path
import argparse,math
ROOT=Path(__file__).resolve().parents[1]
def tables():
    centres=[(2*i+1)*1024//14 for i in range(7)]
    degrees=[0,2,4,5,7,9,11]
    position=[]
    for x in range(1024):
        k=0 if x<centres[0] else 5 if x>=centres[-1] else next(i for i in range(6) if centres[i]<=x<centres[i+1])
        width=centres[k+1]-centres[k]
        value=degrees[k]*128+((x-centres[k])*(degrees[k+1]-degrees[k])*128+width//2)//width
        # Extend through the end-key centres (roughly -1..12 semitones).
        # A one-semitone bias keeps the existing 11-bit unsigned ROM interface;
        # the bias cancels in current_position - anchor_position.
        position.append(value+128)
    c3=int((ROOT/'rom/notes.hex').read_text().split()[4],16)
    octave=[round(c3*2**(i/1536)) for i in range(1536)]
    octave += [octave[-1]]*(2048-len(octave))
    return {'rom/expression_position_v19.hex':(position,3), 'rom/expression_octave_v19.hex':(octave,8)}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--check',action='store_true');args=p.parse_args()
    for name,(values,width) in tables().items():
        path=ROOT/name;data=''.join(f'{v:0{width}x}\n' for v in values).encode()
        if args.check: assert path.read_bytes().replace(b'\r\n',b'\n')==data,name
        else: path.write_bytes(data)
    print('PASS expression tables: 1024 positions, 1536 one-octave steps, padded to 2048; 1/128-semitone pitch units')
