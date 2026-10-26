"""Compare the actual old/new label cones on their original output clock."""
from pathlib import Path
import argparse
import hashlib
import json
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
REL = "src/natural35/natural35_scope_hdmi.v"
OUT = ROOT / "sim_out/resource-labels"
END = "    wire in_panel"


def split(source, start):
    a = source.index(start)
    b = source.index(END, a)
    return source[:a], source[a:b], source[b:]


def declarations_removed(source):
    declarations = (
        "    localparam TOUCH_BASE=1020+MAX_TOUCH*21;\n",
        "    wire [TOUCH_BASE+78-1:0] touch_front;\n",
    )
    for declaration in declarations:
        assert source.count(declaration) == 1, f"missing or repeated declaration: {declaration.strip()}"
        source = source.replace(declaration, "", 1)
    return source


def cone(source, logic, name):
    a = source.index("    function [3:0] freq_digit")
    b = source.index("    endfunction", source.index("    function digit_pixel")) + len("    endfunction")
    return f"""module label_{name}(input pixel_clk,input[13:0]pixel_x,pixel_y,output reg q);
localparam X_START=14'd44,BAR_PITCH=14'd34,LABEL_Y=14'd676;
reg[13:0]draw_x,draw_y;
{source[a:b]}
{logic}
always @(posedge pixel_clk)begin draw_x<=pixel_x;draw_y<=pixel_y;q<=label_on;end
endmodule
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--modelsim", type=Path, default=Path("D:/altera/14.1/modelsim_ase/win32aloem"))
    args = parser.parse_args()
    if args.baseline:
        old = args.baseline.read_text(encoding="utf-8")
    else:
        old = subprocess.check_output(
            ["git", "-c", f"safe.directory={ROOT.as_posix()}", "show", f"77c30d1:{REL}"],
            cwd=ROOT, text=True, encoding="utf-8")
    new = (ROOT / REL).read_text(encoding="utf-8")
    before, old_logic, after = split(old, "    // Split horizontal constant glyph lookup")
    before_new, new_logic, after_new = split(new, "    // Static horizontal glyph rows")
    assert declarations_removed(before + after) == declarations_removed(before_new + after_new), "logic change outside label cone"
    subprocess.run([sys.executable, str(ROOT / "tools/gen_natural35_labels.py"), "--check"], check=True)
    OUT.mkdir(parents=True, exist_ok=True)
    source = OUT / "label_cones.sv"
    source.write_text(cone(old, old_logic, "golden") + cone(new, new_logic, "candidate"), encoding="utf-8")
    work = OUT / "work"
    if not work.exists():
        subprocess.run([str(args.modelsim / "vlib.exe"), str(work)], check=True, cwd=ROOT)
    compiled = subprocess.run(
        [str(args.modelsim / "vlog.exe"), "-sv", "-work", str(work), str(source), str(ROOT / "sim/tb_natural35_labels.sv")],
        cwd=ROOT, text=True, capture_output=True, check=True)
    (OUT / "compile.log").write_text(compiled.stdout + compiled.stderr, encoding="utf-8")
    result = subprocess.run(
        [str(args.modelsim / "vsim.exe"), "-c", "-l", str(OUT / "transcript.log"), "-lib", str(work), "tb_natural35_labels", "-do",
         "onerror {quit -code 1}; run -all; quit -code 0"],
        cwd=ROOT, text=True, capture_output=True, check=True)
    log = result.stdout + result.stderr
    (OUT / "simulation.log").write_text(log, encoding="utf-8")
    assert "PASS natural35 label equivalence" in log and "Fatal:" not in log and "Error:" not in log, log
    report = dict(passed=True, cycles=200226, unchanged_logic_outside_cone=True,
                  declaration_order_only="TOUCH_BASE and touch_front moved before first use for ModelSim compatibility", hardware_tested=False,
                  inputs={REL: hashlib.sha256((ROOT / REL).read_bytes()).hexdigest(),
                          "rom/natural35_labels.hex": hashlib.sha256((ROOT / "rom/natural35_labels.hex").read_bytes()).hexdigest()},
                  baseline_sha256=hashlib.sha256(old.encode("utf-8")).hexdigest(),
                  compiled_cones_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                  bench_sha256=hashlib.sha256((ROOT / "sim/tb_natural35_labels.sv").read_bytes()).hexdigest(), output=log)
    (OUT / "result.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(log)


if __name__ == "__main__":
    main()
