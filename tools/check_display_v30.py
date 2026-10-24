from pathlib import Path
import hashlib, json, re, subprocess
ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT.parent / 'night-20261023/v29-layout-invariant'
OUT = ROOT / 'sim_out/display-test'
BIN = Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    OUT.mkdir(parents=True, exist_ok=True)
    before = {str(p.relative_to(BASE)):sha(p) for d in ['src','rom','constraints'] for p in (BASE/d).rglob('*') if p.is_file()}
    after = {str(p.relative_to(ROOT)):sha(p) for d in ['src','rom','constraints'] for p in (ROOT/d).rglob('*') if p.is_file()}
    changed = [p for p in before if before[p] != after[p]]
    assert changed == [str(Path('src/natural35/top_natural35.v'))], changed
    a = (BASE/'src/natural35/top_natural35.v').read_text()
    b = (ROOT/'src/natural35/top_natural35.v').read_text()
    def strip(s):
        s = re.sub(r'function \[7:0\] peak_level;.*?endfunction', '', s, flags=re.S)
        return re.sub(r'\s+', '', re.sub(r'//[^\n]*', '', s))
    assert strip(a) == strip(b), 'Changes outside the display mapping'
    function = re.search(r'function \[7:0\] peak_level;.*?endfunction', b, re.S).group()
    tb = '''module tb;
FUNCTION
integer i, expected, prev;
initial begin
prev=0;
for(i=0;i<65536;i=i+1) begin
expected = (i>=1020) ? 255 : i/4;
if(peak_level(i)!==expected || peak_level(i)<prev) $fatal(1,"mapping %d",i);
prev=peak_level(i);
end
$display("PASS: 65536 magnitudes, monotonic, saturation, zero and boundaries");
$finish;
end
endmodule
'''.replace('FUNCTION', function)
    (OUT/'tb.v').write_text(tb)
    subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb','-o',str(OUT/'tb.vvp'),str(OUT/'tb.v')],check=True)
    subprocess.run([str(BIN/'vvp.exe'),str(OUT/'tb.vvp')],check=True)
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,baseline=before,candidate=after,audio_source_unchanged=True,hardware_tested=False),indent=2))
    print('PASS: all audio/ROM/constraints unchanged; only display mapping differs')
if __name__=='__main__': main()
