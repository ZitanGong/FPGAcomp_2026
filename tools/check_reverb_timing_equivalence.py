"""Compare timing-only RTL edits with the checked-in pre-reverb design."""
from pathlib import Path
import os, subprocess, hashlib, json, re

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/reverb-timing-equivalence'
BIN=Path(os.environ['IVERILOG_BIN'])
BASE='d1030dd17efc9f7eb883c0d74e46ccbfffadb84e'

def old(path):
    return subprocess.check_output(['git','show',f'{BASE}:{path}'],cwd=ROOT).decode()

def run(name, sources):
    image=OUT/f'{name}.vvp'
    for label,args in [('compile',[BIN/'iverilog.exe','-g2012','-s',name,'-o',image,*sources]),
                       ('run',[BIN/'vvp.exe',image])]:
        p=subprocess.run(list(map(str,args)),cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
        (OUT/f'{name}-{label}.log').write_text(p.stdout)
        if p.returncode or (label=='run' and ('PASS' not in p.stdout or 'FATAL' in p.stdout)):
            raise RuntimeError(p.stdout)
    return p.stdout

def cover():
    path='src/touch/touch_patch_cover.v'
    ref=OUT/'cover_reference.v'
    ref.write_text(old(path).replace('module touch_patch_cover','module touch_patch_cover_reference',1))
    bench=OUT/'tb_cover_equivalence.sv'
    bench.write_text('''`timescale 1ns/1ps
module tb_cover_equivalence;
reg clk=0,rst=1,start=0;always #5 clk=~clk;
reg[3:0] n=0;reg[191:0] energy=0,noise_energy=0;
reg[719:0] masks=0,noise_masks=0;reg[59:0] valid=0,noise_valid=0;
wire[1:0] done;integer seed=20261026,trial,k,j,b,bits,timeout,compares=0;
reg[11:0] mask;reg[31:0] rnd;
genvar s;
generate for(s=0;s<2;s=s+1)begin: S
 wire[191:0] e=(s==1 && !start)?noise_energy:energy;
 wire[719:0] m=(s==1 && !start)?noise_masks:masks;
 wire[59:0] v=(s==1 && !start)?noise_valid:valid;
 wire ba,bb,da,db,oa,ob;wire[3:0]ca,cb;wire[119:0]pa,pb;
 wire[11:0] costa,costb;wire[19:0]cyclesa,cyclesb;
 touch_patch_cover #(.SNAPSHOT(s)) a(clk,rst,start,n,e,m,v,ba,da,oa,ca,pa,costa,cyclesa);
 touch_patch_cover_reference #(.SNAPSHOT(s)) b(clk,rst,start,n,e,m,v,bb,db,ob,cb,pb,costb,cyclesb);
 assign done[s]=da;
 always @(posedge clk)begin #1;
  if({ba,da,oa,ca,pa,costa,cyclesa}!=={bb,db,ob,cb,pb,costb,cyclesb})
    $fatal(1,"cover differs snapshot=%0d trial=%0d new=%h old=%h",s,trial,{ba,da,oa,ca,pa,costa,cyclesa},{bb,db,ob,cb,pb,costb,cyclesb});
 end
end endgenerate
initial begin
 repeat(3)@(negedge clk);rst=0;
 for(trial=0;trial<180;trial=trial+1)begin
  n=trial<16?trial:($unsigned($random(seed))%11);
  masks=0;valid=0;
  for(k=0;k<12;k=k+1)begin
   energy[k*16+:16]=trial%9==0?16'hffff:$unsigned($random(seed))%1000;
   for(j=0;j<5;j=j+1)begin
    mask=1<<k;bits=1;
    for(b=0;b<12;b=b+1)if(b<n && bits<4 && ($unsigned($random(seed))%3)==0)begin
      if(!mask[b])bits=bits+1;mask[b]=1;
    end
    masks[(k*5+j)*12+:12]=mask;
    valid[k*5+j]=($unsigned($random(seed))%4)!=0;
   end
  end
  start=1;@(negedge clk);start=0;timeout=0;
  while(done!==2'b11)begin
   noise_energy={$random(seed),$random(seed),$random(seed),$random(seed),$random(seed),$random(seed)};
   for(k=0;k<22;k=k+1)noise_masks[k*32+:32]=$random(seed);
   noise_valid={$random(seed),$random(seed)};
   @(negedge clk);timeout=timeout+1;compares=compares+2;
   if(timeout>100000)$fatal(1,"timeout");
   // Interrupt a few transactions, requiring both designs to reset together.
   if(trial%17==16 && timeout==19)begin rst=1;@(negedge clk);rst=0;start=1;@(negedge clk);start=0;end
  end
  repeat(2)@(negedge clk);
 end
 $display("PASS touch cover: %0d per-cycle comparisons,180 transactions,SNAPSHOT0/1,0..15 cells,overflow,mid-transaction reset",compares);$finish;
end
endmodule
''')
    return run('tb_cover_equivalence',[ROOT/path,ref,bench])

def cfg():
    path='src/natural35/natural35_synth.v'
    current=(ROOT/path).read_text(encoding='utf-8')
    block=current[current.index('    wire[319:0]env_cfg_groups;'):current.index('    wire[1215:0]tuned;')]
    reference=old(path)
    legacy=reference[reference.index('    reg[63:0]env_cfg_q;'):reference.index('    wire[1215:0]tuned;')]
    bench=OUT/'tb_cfg_equivalence.sv'
    bench.write_text('''`timescale 1ns/1ps
module tb_cfg_equivalence;
reg clk=0,rst=1,ce=0;always #5 clk=~clk;
reg[15:0] a_n,d_n,s_lv,r_n;integer seed=5193,t,g;
'''+block+legacy+'''
initial begin
for(t=0;t<10000;t=t+1)begin
 @(negedge clk);rst=(t==0 || $unsigned($random(seed))%79==0);ce=$random(seed);
 a_n=$random(seed);d_n=$random(seed);s_lv=$random(seed);r_n=$random(seed);
 @(posedge clk);#1;
 for(g=0;g<5;g=g+1)if(env_cfg_groups[g*64+:64]!==env_cfg_q)$fatal(1,"ADSR config timing changed");
end
$display("PASS five ADSR config copies:50000 cycle comparisons,random CE/parameters/reset");$finish;
end
endmodule
''')
    assert '(g/7)*64+:64' in current and 'env_cfg_q[' not in current
    return run('tb_cfg_equivalence',[bench])

def bars():
    path='src/natural35/natural35_scope_hdmi.v'
    sources=[]
    for suffix,text in [('new',(ROOT/path).read_text(encoding='utf-8')),('old',old(path))]:
        block=text[text.index('    reg [13:0] draw_x,draw_y;'):text.index('    // Static horizontal glyph')]
        assignments='''reg bar_track_on_q;
always @(posedge pixel_clk)begin bar_track_on_q<=bar_track_on;
'''
        if suffix=='new':assignments+='bar_fill_groups_q<=bar_fill_groups;end\n'
        else:assignments+='bar_fill_on_q<=bar_fill_on;end\nreg bar_fill_on_q;\n'
        params='\n'.join(re.findall(r'    localparam (?:X_START|BAR_PITCH|BAR_W|Y_TOP|Y_BOT)\s*=.*?;',text))
        p=OUT/f'bars_{suffix}.sv'
        p.write_text(f'''module bars_{suffix}(input pixel_clk,input[13:0] pixel_x,pixel_y,input[489:0] tops,output track,fill);
{params}
wire[13:0]bar_top_r[0:34];genvar q;
generate for(q=0;q<35;q=q+1)begin assign bar_top_r[q]=tops[q*14+:14];end endgenerate
{block}
{assignments}
assign track=bar_track_on_q;assign fill=bar_fill_on_q;
endmodule
''')
        sources.append(p)
    bench=OUT/'tb_bars_equivalence.sv'
    bench.write_text('''`timescale 1ns/1ps
module tb_bars_equivalence;
reg clk=0;always #5 clk=~clk;
reg[13:0] x=0,y=0;reg[489:0]tops=0;wire ta,tb,fa,fb;integer xx,yy,k,t=0,seed=715;
bars_new a(clk,x,y,tops,ta,fa);bars_old b(clk,x,y,tops,tb,fb);
always @(posedge clk)begin #1;if(t>2 && {ta,fa}!=={tb,fb})$fatal(1,"bar pixel differs x%0d y%0d",x,y);end
initial begin
 for(yy=0;yy<720;yy=yy+1)for(xx=0;xx<1280;xx=xx+1)begin
  @(negedge clk);x=xx;y=yy;t=t+1;
  if(xx%32==0)for(k=0;k<35;k=k+1)tops[k*14+:14]=390+$unsigned($random(seed))%285;
 end
 for(xx=0;xx<10000;xx=xx+1)begin
  @(negedge clk);x=$random(seed);y=$random(seed);t=t+1;
  if(xx%8==0)x[0]=1'bx;if(xx%16==0)y[7]=1'bx;
  for(k=0;k<35;k=k+1)tops[k*14+:14]=$random(seed);
 end
 repeat(4)@(negedge clk);
 $display("PASS bars:%0d pixels,1280x720 raster,changing heights,14-bit random/X coordinates,identical cycle",t);$finish;
end
endmodule
''')
    return run('tb_bars_equivalence',sources+[bench])

if __name__=='__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    paths=['src/touch/touch_patch_cover.v','src/natural35/natural35_synth.v','src/natural35/natural35_scope_hdmi.v']
    frozen={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}
    logs=[cfg(),cover(),bars()]
    assert frozen=={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,baseline_commit=BASE,inputs=frozen,logs=logs),indent=2))
    print('\n'.join(logs))
