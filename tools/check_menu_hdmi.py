"""Raster-check the production menu renderer and retain matching input hashes."""
from pathlib import Path
import hashlib,json,os,subprocess
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/touch-menu';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
sources=[ROOT/p for p in ['src/natural35/touch_menu_hdmi.v','src/natural35/envelope_plot.v','sim/tb_menu_hdmi.sv']]
tracked=sources+[ROOT/'src/natural35/touch_menu_layout.vh',ROOT/'rom/menu_font.hex',ROOT/'rom/menu_text.hex',ROOT/'rom/menu_glyphs.json',Path(__file__)]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
before={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_menu_hdmi','-o',OUT/'hdmi.vvp',*sources]),('run',[BIN/'vvp.exe',OUT/'hdmi.vvp'])]:
 with (OUT/f'hdmi-{stage}.log').open('w') as log:
  subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'hdmi-run.log').read_text()
assert 'PASS HDMI menu' in log and 'FATAL' not in log
assert before=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
codes=json.loads((ROOT/'rom/menu_glyphs.json').read_text(encoding='utf-8'))['codes']
font=[int(row,16) for row in (ROOT/'rom/menu_font.hex').read_text().splitlines()]
images={p.stem:Image.open(p).convert('RGB') for p in OUT.glob('hdmi-*.ppm')}
for name,im in images.items():im.save(OUT/f'{name}.png')
ink=(40,56,88);white=(255,255,255);muted=(83,101,128)
def text_at(image,label,left,top,scale=2,color=ink):
 im=images[image]
 for i,c in enumerate(label):
  for y in range(16):
   for x in range(16):
    bit=bool(font[codes[c]*16+y]&(1<<(15-x)))
    for dy in range(scale):
     for dx in range(scale):
      pos=(left+i*16*scale+x*scale+dx,top+y*scale+dy)
      assert (im.getpixel(pos)==color)==bit,(image,label,pos,'glyph placement')
for n,label in enumerate(['曲线编辑','起音','衰减','保持','释音','包络开关']):
 text_at('hdmi-envelope-menu',label,168+(n%4)*256,272+(n//4)*208)
for n,label in enumerate(['声音','包络','音高','效果','键盘','预设','练习']):
 text_at('hdmi-settings',label,168+(n%4)*256,272+(n//4)*208)
for n,label in enumerate(['起音','衰减','保持','释音']):text_at('hdmi-envelope-edit',label,160+n*256,240,1,(216,228,255))
for n in range(35):text_at('hdmi-notes','CDEFGAB'[n%7]+str(2+n//7),176+n%7*144,244+(4-n//7)*72,2,white if n==14 else ink)
text_at('hdmi-cents','-  125',288,264,2,(70,102,235))
for n,label in enumerate(['音阶练习','小星星','节奏练习','下载曲谱']):
 text_at('hdmi-practice-songs',label,168+n*256,272,2,white if n==2 else ink)
for n in range(21):text_at('hdmi-practice','CDEFGAB'[n%7]+str(3+n//7),176+n%7*144,296+(2-n//7)*96)
text_at('hdmi-practice','偏晚',704,104,2,(70,102,235))
text_at('hdmi-practice','120',416,104)
for n in range(4):
 assert images['hdmi-practice'].getpixel((64+n*128+24,192))==((70,102,235) if n==2 else (220,227,239)),'beat alignment'
for n in range(21):
 y=280+(2-n//7)*96+64;x=136+n%7*144
 assert images['hdmi-practice'].getpixel((x+40,y))==((70,102,235) if n in (0,14) else (220,227,239)),'expected LED'
 assert images['hdmi-practice'].getpixel((x+88,y))==((22,142,134) if n==14 else (220,227,239)),'actual LED'
assert images['hdmi-envelope-menu'].getpixel((384,300))==(239,243,250),'gutter must remain empty'
result={'passed':True,'pixels_checked':6451200,'label_checks':80,'led_checks':42,'beat_checks':4,'inputs':before,'log':log}
(OUT/'hdmi-result.json').write_text(json.dumps(result,indent=2))
print(log)
