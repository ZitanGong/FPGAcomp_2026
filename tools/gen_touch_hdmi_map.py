"""Generate the HDMI channel ROM from the same measured copper map as the web UI."""
import json
import re
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]

def generate():
    text = (ROOT / 'web/board-layout.js').read_text(encoding='utf-8')
    source = text.split('const BOARD =', 1)[1].strip().rstrip(';')
    source = re.sub(r'\b([A-Za-z_]\w*)\s*:', r'"\1":', source)
    source = re.sub(r'0x[0-9A-Fa-f]+', lambda m: str(int(m[0], 16)), source)
    source = re.sub(r',\s*([}\]])', r'\1', source)
    board = json.loads(source)
    print('Map keys:', list(board))
    view = board['viewBox']
    if isinstance(view, str):
        view = [float(x) for x in view.split()]
    image = Image.new('L', (304, 172), 127)
    draw = ImageDraw.Draw(image)
    for cell in board['cells']:
        pts = cell['pts']
        if isinstance(pts, str):
            pts = [tuple(map(float, pair.split(','))) for pair in pts.split()]
        points = [((x-view[0])*303/view[2], (y-view[1])*171/view[3]) for x,y in pts]
        draw.polygon(points, fill=cell['i'])
    values = list(image.getdata())
    expected = {c['i'] for c in board['cells']}
    assert len(expected) == 104
    assert set(values)-{127} == expected, 'Missing or unexpected electrode'
    (ROOT/'rom/touch_map_304x172.hex').write_text(''.join(f'{v:02x}\n' for v in values), encoding='ascii')
    print(f'PASS: {len(values)} ROM pixels, all 104 electrodes, 4 unused channels excluded')

if __name__ == '__main__':
    generate()
