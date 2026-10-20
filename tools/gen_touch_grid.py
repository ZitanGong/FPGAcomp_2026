"""Static coordinate-grid raster; dynamic points remain hardware-generated."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
FONT={'0': 15623448110, '1': 4701950094, '2': 15603929375, '3': 32247317566, '4': 2359917634, '5': 33840628798, '7': 33321787656, 'A': 15621670449, 'B': 32801506878, 'C': 16660316687, 'D': 32801080894, 'E': 33840644639, 'F': 33840644624, 'G': 16660547119, 'X': 18834663985, 'Y': 18834657412}
pixels=[0]*(640*360)
def put(x,y,v):
    if 640<=x<1280 and 0<=y<360: pixels[y*640+x-640]=v
def text(x,y,ch):
    bits=FONT.get(ch,0)
    for r in range(7):
        for c in range(5):
            if (bits>>(34-r*5-c))&1:
                for yy in range(2):
                    for xx in range(2): put(x+2*c+xx,y+2*r+yy,3)
for y in range(48,336):
    for x in range(704,1216): put(x,y,1)
for c in range(8):
    for y in range(48,336): put(704+c*512//7,y,2)
for y in (48,144,240):
    for x in range(704,1216): put(x,y,2)
for y in range(47,337): put(703,y,3)
for x in range(703,1217): put(x,336,3)
for r in range(3):
    for c in range(7):
        text(711+c*512//7,56+r*96,'CDEFGAB'[c]);text(723+c*512//7,56+r*96,str(5-r))
for x,y,ch in [(690,337,'0'),(1228,330,'X'),(688,21,'Y'),(666,48,'5'),(678,48,'7'),(690,48,'5')]: text(x,y,ch)
for i in range(4): text(738+i*110,23,str(i+1))
(ROOT/'rom/touch_grid.hex').write_text(''.join(f'{v:x}\n' for v in pixels))
# Separate ten-track legend; preserve the legacy ROM byte-for-byte.
for ch,rows in {
    '6':['01110','10000','10000','11110','10001','10001','01110'],
    '8':['01110','10001','10001','01110','10001','10001','01110'],
    '9':['01110','10001','10001','01111','00001','00001','01110']
}.items():FONT[ch]=int(''.join(rows),2)
for y in range(21,38):
    for x in range(736,1190):put(x,y,0)
for i in range(10):text(738+i*46,23,str(i))
(ROOT/'rom/touch_grid10.hex').write_text(''.join(f'{v:x}\n' for v in pixels))
print('PASS static coordinate grid ROM: 640 x 360 x 2 bits')
