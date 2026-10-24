"""Rebuild/check lossless display tables from the original uncompressed ROMs."""
from pathlib import Path
import sys,json
ROOT=Path(__file__).resolve().parents[1]
reports=[]
def pack(source,width,height,size,map_bits,pixel_bits,map_depth,pad,stem):
    original=[int(v,16) for v in (ROOT/'rom'/source).read_text().split()]
    assert len(original)==width*height and width%size==height%size==0
    assert all(0<=v<2**pixel_bits for v in original)
    tiles=[];lookup={};mapping=[]
    columns=width//size
    for ty in range(height//size):
        for tx in range(columns):
            tile=tuple(original[(ty*size+y)*width+tx*size+x] for y in range(size) for x in range(size))
            if tile not in lookup:lookup[tile]=len(tiles);tiles.append(tile)
            mapping.append(lookup[tile])
    assert len(tiles)<=2**map_bits,'More unique tiles than this hardware format supports'
    assert all(tiles[mapping[(y//size)*columns+x//size]][(y%size)*size+x%size]==original[y*width+x]
               for y in range(height) for x in range(width))
    data=[v for tile in tiles for v in tile]
    assert len(data)<=16384 and len(mapping)<=map_depth
    data += [pad]*(16384-len(data));mapping += [0]*(map_depth-len(mapping))
    for name,values,digits in [(stem+'_map.hex',mapping,(map_bits+3)//4),(stem+'_pixels.hex',data,(pixel_bits+3)//4)]:
        text=''.join(f'{v:0{digits}x}\n' for v in values);path=ROOT/'rom'/name
        if '--check' in sys.argv:
            if not path.exists() or path.read_text()!=text:
                raise SystemExit('Stale display asset '+name+': run python tools/gen_display_assets_v17.py')
        else:path.write_text(text,encoding='ascii')
    reports.append(dict(source=source,tiles=len(tiles),pixels_checked=len(original)))
pack('touch_grid10.hex',640,360,8,8,2,3600,0,'touch_grid10')
pack('touch_map_304x172.hex',304,172,4,10,7,4096,127,'touch_heat')
print(json.dumps(dict(passed=True,displays=reports)))
