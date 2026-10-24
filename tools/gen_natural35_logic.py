"""Lossless hybrid ROM: 64 complex columns in BSRAM, others in logic."""
from pathlib import Path
import sys,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
parts=['// Generated exact parameter truth tables; no coefficient quantization.', 'generate']
stats=[]
for e in range(9):
    words=[int(s,16) for s in (ROOT/f'rom/natural35_piano_{e:02}.hex').read_text().split()]
    assert len(words)==64
    # All four slots occupied
    cols=[sum(((words[a]>>b)&1)<<a for a in range(64)) for b in range(208)]
    unique=sorted(set(cols)-{0,(1<<64)-1})
    # Largest full truth tables benefit most from RAM; redundant columns
    # share the same storage bit. Both paths register on the original edge.
    def dependencies(col):
        return [b for b in range(6) if any(((col>>a)^(col>>(a^(1<<b))))&1 for a in range(64))]
    stored=sorted(unique,key=lambda c:(-len(dependencies(c)),c))[:64]
    parts += [f'if(ENGINE=={e})begin: bank{e}',f'wire [{len(unique)-1}:0] bits;', 'wire [63:0] ram_q;', 'wire [207:0] data;', 'reg [207:0] held;']
    for lane in range(2):
        params=['.BIT_WIDTH(32)',".READ_MODE(1'b0)",'.RESET_MODE("SYNC")']
        for group in range(8):
            value=sum(((stored[lane*32+b]>>(group*8+j))&1)<<(j*32+b) for j in range(8) for b in range(32))
            params.append(f".INIT_RAM_{group:02X}(256'h{value:064x})")
        parts.append('pROM #(\n    '+',\n    '.join(params)+f''') lane{lane}(
    .DO(ram_q[{lane*32+31}:{lane*32}]),.AD({{3'd0,addr,5'b11111}}),
    .CLK(clk),.CE(en|rst),.OCE(1'b0),.RESET(rst));''')
    lut_cost=0
    for i,col in enumerate(unique):
        if col in stored:
            parts.append(f"assign bits[{i}]=1'b0;")
            continue
        deps=dependencies(col)
        init=sum(((col>>sum(((j>>k)&1)<<b for k,b in enumerate(deps)))&1)<<j for j in range(1<<len(deps)))
        pins=','.join(f'.I{k}(addr[{b}])' for k,b in enumerate(deps))
        if len(deps)==1:
            expr=f'addr[{deps[0]}]' if init==2 else f'~addr[{deps[0]}]'
            parts.append(f'assign bits[{i}]={expr};')
        else:
            parts.append(f"LUT{len(deps)} #(.INIT({1<<len(deps)}'h{init:x})) c{i}(.F(bits[{i}]),{pins});")
        lut_cost+=2**max(0,len(deps)-4)
    for b,col in enumerate(cols):
        expr="1'b0" if col==0 else "1'b1" if col==(1<<64)-1 else f'bits[{unique.index(col)}]'
        parts.append(f'assign data[{b}]={expr};')
        output=f'ram_q[{stored.index(col)}]' if col in stored else f'held[{b}]'
        parts.append(f'assign q[{b}]={output};')
    parts += ["always @(posedge clk) if(rst)held<=208'd0;else if(en)held<=data;", 'end']
    stats.append(dict(engine=e,unique_columns=len(unique),ram_columns=len(stored),upper_lut4_cost=lut_cost))
    # Exhaustively reconstruct ALL valid model records from the truth tables.
    assert all(sum(((cols[b]>>a)&1)<<b for b in range(208))==words[a] for a in range(64))
parts+=['endgenerate','']
path=ROOT/'src/natural35/natural35_config_blocks.vh';data='\n'.join(parts)
if '--check' in sys.argv:
    if path.read_text()!=data:raise SystemExit('Stale parameter logic. Run tools/gen_piano_logic.py.')
else:path.write_text(data,encoding='ascii')
print(json.dumps(dict(passed=True,records=576,bits=208,engines=stats,sha256=hashlib.sha256(path.read_bytes()).hexdigest())))
