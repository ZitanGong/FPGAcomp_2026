"""Lossless 4x4 heatmap lookup packing, with exhaustive reconstruction proof."""
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parents[1]
pixels=[int(v,16) for v in (ROOT/'rom/touch_map_304x172.hex').read_text().split()]
assert len(pixels)==304*172
tiles=[];lookup={};mapping=[]
for ty in range(43):
    for tx in range(76):
        tile=tuple(pixels[(ty*4+y)*304+tx*4+x] for y in range(4) for x in range(4))
        if tile not in lookup:lookup[tile]=len(tiles);tiles.append(tile)
        mapping.append(lookup[tile])
assert len(tiles)<=1024
assert all(tiles[mapping[(y//4)*76+x//4]][(y%4)*4+x%4]==pixels[y*304+x]
           for y in range(172) for x in range(304))
data=[v for tile in tiles for v in tile];data += [127]*(16384-len(data))
mapping += [0]*(4096-len(mapping))
(ROOT/'rom/touch_heat_map.hex').write_text(''.join(f'{v:03x}\n' for v in mapping),encoding='ascii')
(ROOT/'rom/touch_heat_pixels.hex').write_text(''.join(f'{v:02x}\n' for v in data),encoding='ascii')
print(json.dumps(dict(tiles=len(tiles),pixels_checked=len(pixels),original_bits=len(pixels)*7,packed_bits=len(mapping)*10+len(data)*7)))
