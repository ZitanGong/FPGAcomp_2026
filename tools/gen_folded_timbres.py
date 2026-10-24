"""Generate or verify the exact half-table; refuse nonsymmetric input waves."""
import argparse
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]


def folded_text(source):
    words=[int(s,16) for s in Path(source).read_text().split()]
    assert len(words)==4096 and all(0<=w<1<<32 for w in words)
    half=[words[b*1024+i] for b in range(4) for i in range(512)]
    for a,expected in enumerate(words):
        idx=(a//1024)*512+((-a if a&512 else a)&511)
        restored=0
        for h in range(2):
            v=(half[idx]>>(h*16))&65535
            if a&512:v=(-v)&65535
            restored|=v<<(h*16)
        assert restored==expected,('Wave is not exactly foldable',a)
    return ''.join(f'{w:08x}\n' for w in half)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,default=ROOT/'rom/timbres4.hex')
    parser.add_argument('--output',type=Path,default=ROOT/'rom/timbres4_half.hex')
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args();text=folded_text(args.source)
    if args.check:
        assert args.output.read_text()==text,'Half-table is stale or corrupt'
    else:args.output.write_text(text,encoding='ascii')
    print('PASS all4096 wave words: half-table exact, signed reflection preserves both channels')


if __name__=='__main__':main()
