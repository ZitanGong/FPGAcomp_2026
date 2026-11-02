"""Build compact Chinese/ASCII glyph ROMs, without a framebuffer.

Uses installed Microsoft YaHei. Committed ROMs make synthesis independent of
Pillow and the font installation; the font itself is not redistributed.
"""
from pathlib import Path
import math,json,hashlib
from PIL import Image,ImageFont,ImageDraw
ROOT=Path(__file__).resolve().parents[1]
categories=['声音','包络','音高','效果','键盘','预设','练习']
items=[['音色','音量','半音模式'],['曲线编辑','起音','衰减','保持','释音','包络开关'],
 ['选择音符','单音微调','整体弯音'],['延迟开关','延迟时间','反馈','延迟混合','混响开关','混响混合','混响衰减','高频阻尼'],
 ['键盘布局','半音模式','全键测试'],['钢琴','拨弦','风琴','氛围','默认','保存','读取'],['选择曲目','速度','开始继续','暂停','停止']]
english=[['TIMBRE','LEVEL','TOUCH'],['GRAPH','ATTACK','DECAY','SUSTAIN','RELEASE','ENABLE'],
 ['NOTE','CENTS','BEND'],['DELAY','TIME','FEEDBACK','MIX','REVERB','MIX','DECAY','DAMPING'],
 ['KEY GRID','TOUCH','ALL KEYS'],['PIANO','PLUCK','ORGAN','PAD','DEFAULT','SAVE','RECALL'],['SONG','BPM','START','PAUSE','STOP']]
def row(labels):return ''.join(s.ljust(8) for s in labels)
header='返回'.ljust(28)+'退出'
pages=[['同时按住四角进入菜单','','','','','','',''],
 [header,'设置',row(categories[:4]),row(['SOUND','ENVELOPE','PITCH','EFFECTS']),row(categories[4:]),row(['LAYOUT','PRESETS','PRACTICE']),'','点击卡片选择 / 右上角退出']]
for cat,labels,sub in zip(categories,items,english):
 pages.append([header,cat,row(labels[:4]),row(sub[:4]),row(labels[4:]),row(sub[4:]),'','抬指后选择下一项 / 左上角返回'])
for cat in categories:pages.append([header,cat+'设置','','左右滑动调节',row(['起音','衰减','保持','释音']),'上下滑动调节保持音量','当前值','抬指后返回 / 右上角回到演奏'])
pages[9][2]=row(['正弦','风琴','拨弦','钢琴'])
pages[9][4]=row(['关闭','开启'])
pages[12][2]=row(['短','中','长','很长'])
pages[12][4]=row(['明亮','均衡','柔和'])
pages[13][2]=row(['5x7','4x7','3x7'])
pages[13][4]=row(['3x7','4x7','5x7','停止'])
pages[13][5]='全部同时发声5秒 / 音量最高2'
pages[15]=[header,'脱机练习',row(['音阶练习','小星星','节奏练习','下载曲谱']),row(['等待','准时','偏早','偏晚']),row(['漏音','结束','暂停','预备']),'左灯目标 / 右灯实按 / C3-B5','先用手机传入曲谱 / 与SD卡无关','同时按住四角进入菜单']
extra='CDEFGAB0123456789-+.% /:毫秒音分'
chars=sorted(set(''.join(''.join(p) for p in pages)+extra)-set(map(chr,range(128))))
used=set(''.join(''.join(p) for p in pages)+extra+'MSBPM')
spare=list(range(32))+[i for i in range(97,127) if chr(i) not in used]
assert len(chars)<=128+len(spare),len(chars)
allocated={c:(i+128 if i<128 else spare[i-128]) for i,c in enumerate(chars)}
codes={chr(i):i for i in range(32,128) if i not in allocated.values()}|allocated
font_path=Path('C:/Windows/Fonts/msyh.ttc');font=ImageFont.truetype(str(font_path),15,index=0)
glyph=[0]*4096
for char,index in codes.items():
 if ord(char)<32:continue
 im=Image.new('L',(16,16));draw=ImageDraw.Draw(im)
 box=font.getbbox(char);width,height=box[2]-box[0],box[3]-box[1]
 draw.text(((16-width)//2-box[0],(16-height)//2-box[1]),char,font=font,fill=255)
 for y in range(16):glyph[index*16+y]=sum((im.getpixel((x,y))>=100)<<(15-x) for x in range(16))
(ROOT/'rom/menu_font.hex').write_text(''.join(f'{v:04x}\n' for v in glyph),encoding='ascii')
data=[codes[c] for p in pages for line in p for c in line[:32].ljust(32)]
data.extend([32]*(4096-len(data)))
(ROOT/'rom/menu_text.hex').write_text(''.join(f'{v:02x}\n' for v in data),encoding='ascii')
(ROOT/'rom/menu_glyphs.json').write_text(json.dumps({'font_sha256':hashlib.sha256(font_path.read_bytes()).hexdigest(),'codes':codes},ensure_ascii=False,indent=2),encoding='utf-8')
values=[round((2**((i-200)/1200)-1)*32768)&65535 if i<=400 else 0 for i in range(512)]
(ROOT/'rom/note_cents.hex').write_text(''.join(f'{x:04x}\n' for x in values))
(ROOT/'rom/bend_display.hex').write_text(''.join(f'{max(-200,min(200,round(1200*math.log2(1+(i*16-4088)/32768))))&65535:04x}\n' for i in range(512)))
print(f'PASS: {len(chars)} Chinese glyphs, 16 menu pages, 401 cents ratios')
# A symmetric 1:2 Lissajous: x=cos(t), y=sin(2t). One ROM stores
# each column's segment bounds; mirrored bounds give the other branch.
curve=[]
previous=64
for column in range(512):
 x=2*column/511-1
 y=round(64+56*2*x*math.sqrt(max(0,1-x*x)))
 curve.append(min(y,previous)|(max(y,previous)<<8));previous=y
(ROOT/'rom/menu_lissajous.hex').write_text(''.join(f'{x:04x}\n' for x in curve))
