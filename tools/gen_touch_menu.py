"""Deterministic fonts, menu labels and equal-tempered cents lookup."""
from pathlib import Path
import math
ROOT=Path(__file__).resolve().parents[1]
FONT={
'A':'0E11111F111111','B':'1E11111E11111E','C':'0F10101010100F','D':'1E11111111111E',
'E':'1F10101E10101F','F':'1F10101E101010','G':'0F10101711110F','H':'1111111F111111',
'I':'0E04040404040E','J':'0702020212120C','K':'11121418141211','L':'1010101010101F',
'M':'111B1515111111','N':'11191513111111','O':'0E11111111110E','P':'1E11111E101010',
'Q':'0E11111115120D','R':'1E11111E141211','S':'0F10100E01011E','T':'1F040404040404',
'U':'1111111111110E','V':'11111111110A04','W':'11111115151B11','X':'11110A040A1111',
'Y':'11110A04040404','Z':'1F01020408101F','0':'0E11131519110E','1':'040C040404040E',
'2':'0E11010204081F','3':'1E01010E01011E','4':'02060A121F0202','5':'1F10101E01011E',
'6':'0E10101E11110E','7':'1F010204040404','8':'0E11110E11110E','9':'0E11110F01010E',
'-':'0000001F000000','+':'0004041F040400','/':'01010204081010',':':'00040400040400',
'.':'00000000000C0C','<':'02040810080402','>':'08040201020408','=':'00001F001F0000','%':'19190204081313'}
glyph=[0]*1024
for c,h in FONT.items():
 for row in range(7):glyph[ord(c)*8+row]=int(h[row*2:row*2+2],16)<<3
(ROOT/'rom/menu_font.hex').write_text(''.join(f'{x:02x}\n' for x in glyph))
categories=['SOUND','ENVELOPE','PITCH','EFFECTS','LAYOUT','PRESETS']
items=[['TIMBRE','VOLUME','TOUCH'],['GRAPH','ATTACK','DECAY','SUSTAIN','RELEASE','ENABLE'],
 ['NOTE','CENTS','BEND'],['DELAY','TIME','FEEDBACK','MIX','REVERB','MIX','DECAY','DAMPING'],
 ['KEY GRID','TOUCH'],['PIANO','PLUCK','ORGAN','PAD','DEFAULT','SAVE','RECALL']]
pages=[['TOUCH STUDIO','LIVE PERFORMANCE','MENU: TOP RIGHT','35 KEYS / 10 TOUCHES','SINE ORGAN PLUCK PIANO','HDMI CONTROL DISPLAY','',''],
 ['< BACK                      EXIT','SETTINGS','SOUND   ENVELOPEPITCH   EFFECTS','','LAYOUT  PRESETS','','','LIFT BETWEEN SELECTIONS']]
for cat,labels in zip(categories,items):
 pages.append(['< BACK                      EXIT',cat,''.join(t.ljust(8) for t in labels[:4]),'',
  ''.join(t.ljust(8) for t in labels[4:]),'','','SELECT A PARAMETER'])
for cat in categories:pages.append(['< BACK                      EXIT',cat+' / EDIT','','DRAG TO CHANGE','','','VALUE:','LIFT THEN BACK OR EXIT'])
data=[]
for p in pages:
 for line in p:data.extend(line[:32].ljust(32).encode('ascii'))
data.extend([32]*(4096-len(data)))
(ROOT/'rom/menu_text.hex').write_text(''.join(f'{x:02x}\n' for x in data))
values=[round((2**((i-200)/1200)-1)*32768)&65535 if i<=400 else 0 for i in range(512)]
(ROOT/'rom/note_cents.hex').write_text(''.join(f'{x:04x}\n' for x in values))
print('PASS: menu font, 14 text pages, 401 cents ratios')
(ROOT/'rom/bend_display.hex').write_text(''.join(f'{max(-200,min(200,round(1200*math.log2(1+(i*16-4088)/32768))))&65535:04x}\n' for i in range(512)))
