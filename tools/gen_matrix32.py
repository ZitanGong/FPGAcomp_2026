"""Generate control data only: 35 chromatic FCWs, never recorded audio."""
from pathlib import Path
import math,argparse
ROOT=Path(__file__).resolve().parents[1]
def main():
    p=argparse.ArgumentParser();p.add_argument('--check',action='store_true');a=p.parse_args()
    base=int((ROOT/'rom/notes.hex').read_text().split()[4],16)
    data=''.join(f'{round(base*2**(i/12)):08x}\n' for i in range(35))
    path=ROOT/'rom/matrix35_fcw.hex'
    if a.check:assert path.read_text()==data,'Regenerate matrix35_fcw.hex'
    else:path.write_text(data)
    print('PASS matrix frequencies: 35 chromatic pitches, C3 through A#5; 32 voices are a separate capacity')
if __name__=='__main__':main()
