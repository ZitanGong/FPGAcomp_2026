"""Generate stepped C2..B6 parameters; keep all existing fixed-mode ROMs intact."""
from pathlib import Path
import math
import re
ROOT=Path(__file__).resolve().parents[1]

def main():
    s=(ROOT/'src/natural35/natural35_synth.v').read_text()
    def table(name):
        return {int(a):int(b) for a,b in re.findall(r'(\d+):\s*'+name+r'=(?:\d+\x27d)?(\d+)',s)}
    refs=table('legacy_index');gains=table('ks_note_gain');losses=table('ks_loss_shift')
    whites=(0,2,4,5,7,9,11)
    rows=[]
    for n in range(64):
        n=min(n,59)
        # Use the lower adjacent white-key model for a black key.
        white=(n//12)*7+max(i for i,v in enumerate(whites) if v<=n%12)
        hz=440*2**((36+n-69)/12);fs=52500000/1024;period=fs/hz
        delay=math.floor(period);omega=2*math.pi/period;angle=2*math.pi-delay*omega
        # Exact phase of (1-b)+b*z^-1 at the desired fundamental.
        blend=round(4096*math.sin(angle)/(math.sin(omega-angle)+math.sin(angle)))
        assert 1<=delay<=1023 and 0<=blend<=4096
        fcw=round(hz/fs*2**32)
        ref=refs[white];gain=gains[ref];loss=losses.get(ref,8)
        word=(fcw<<50)|(delay<<40)|(blend<<27)|(loss<<22)|(gain<<6)|white
        rows.append(f'{word:021x}')
    (ROOT/'rom/expression_physical.hex').write_text('\n'.join(rows)+'\n',encoding='ascii')
    models=[]
    for i in range(21):
        words=(ROOT/f'rom/piano_{i:02}.hex').read_text().split()
        assert len(words)==16
        models.extend(f'{int(w,16):052x}' for w in words)
    models+=['0'*52]*(512-len(models))
    (ROOT/'rom/expression_piano_models.hex').write_text('\n'.join(models)+'\n',encoding='ascii')
    print('Generated 60 equal-tempered pitches (+4 bounded entries), 21 unchanged piano models')

if __name__=='__main__':main()
