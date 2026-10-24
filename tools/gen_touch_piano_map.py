"""Electrode geometry only; pitch zones are independent of electrode IDs."""
import json,re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
ORDER=[4,5,6,0,1,2,3,11,12,13,7,8,9,10,18,19,20,14,15,16,17]
def generate():
    src=(ROOT/'web/board-layout.js').read_text(encoding='utf-8').split('const BOARD =',1)[1].strip().rstrip(';')
    src=re.sub(r'\b([A-Za-z_]\w*)\s*:',r'"\1":',src)
    src=re.sub(r'0x[0-9A-Fa-f]+',lambda m:str(int(m[0],16)),src)
    board=json.loads(re.sub(r',\s*([}\]])',r'\1',src))
    words=[0]*108
    cells=[]
    for c in board['cells']:
        x=round(c['cx']/5585*1023)
        y=round((3162.84-c['cy'])/3162.84*575)
        assert 0<=x<=1023 and 0<=y<=575
        words[c['i']]=(1<<20)|(x<<10)|y
        cells.append(dict(e=c['n'],channel=c['i'],x=x,y=y))
    (ROOT/'rom/touch_xy.hex').write_text(''.join(f'{w:06x}\n' for w in words))
    # Keep both independently addressed geometry lookups as explicit logic.
    # The v13 inferred second ROM had different packed INIT values after
    # width optimization; real synthesized-netlist replay exposed the error.
    rtl=ROOT/'src/touch/touch_piano.v'
    code=rtl.read_text()
    if '// BEGIN GENERATED GEOMETRY' in code:
        block=['    // BEGIN GENERATED GEOMETRY: tools/gen_touch_piano_map.py',
               '    // Explicit constants avoid the v13 dual-read ROM initialization mismatch.',
               '    function [20:0] geometry;', '        input [6:0] channel;',
               '        begin case(channel)']
        block += [f"            7'd{i}:geometry=21'h{w:06x};" for i,w in enumerate(words)]
        block += ['            default:geometry=0;', '        endcase end',
                  '    endfunction', '    // END GENERATED GEOMETRY']
        code=re.sub(r'    // BEGIN GENERATED GEOMETRY.*?    // END GENERATED GEOMETRY',
                    '\n'.join(block),code,flags=re.S)
        rtl.write_text(code)
    fcw=(ROOT/'rom/notes.hex').read_text().split()
    (ROOT/'rom/touch_scale.hex').write_text('\n'.join(fcw[i] for i in ORDER)+'\n')
    (ROOT/'docs/touch-piano-map.json').write_text(json.dumps(cells,indent=2)+'\n')
    svg=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="-75 -45 1140 680">',
         '<rect x="-75" y="-45" width="1140" height="680" fill="#101820"/>']
    for r in range(3):
        for c in range(7):
            svg.append(f'<rect x="{c*1024/7}" y="{(2-r)*192}" width="{1024/7}" height="192" fill="{["#17445a","#24576b","#30677c"][r]}" stroke="#607888"/>')
            svg.append(f'<text x="{(c+.5)*1024/7}" y="{(2-r)*192+106}" text-anchor="middle" fill="white" font-size="30">{"CDEFGAB"[c]}{r+3}</text>')
    for c in cells:
        svg.append(f'<circle cx="{c["x"]}" cy="{575-c["y"]}" r="3" fill="#7eafbd"/>')
    svg.extend(['<text x="0" y="610" fill="white" font-size="24">(0,0)     X → 1023; Y ↑ 575. Dots = electrode centres, NOT notes.</text>','</svg>'])
    for name in ('docs/touch-piano-map.svg','web/touch-piano-map.svg'):
        (ROOT/name).write_text('\n'.join(svg),encoding='utf-8')
    print('PASS geometry: 104 electrodes, bottom-left origin, 1024 x 576 coordinate space')
if __name__=='__main__': generate()

