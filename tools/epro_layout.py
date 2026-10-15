#!/usr/bin/env python3
"""Extract the touch board layout from an EasyEDA Pro project.

Input : the .epro2 file (a zip holding fpga.epru, EasyEDA Pro's multi-document
        JSON format).
Output: a summary on stdout plus web/board-layout.js, the table the console
        draws. Regenerate it whenever the PCB changes.

How it works: the electrodes are top-layer FILL primitives, either a polygon
(half-diamond triangle) or a rotated rect ("R", x, y, w, h, angle) for a full
diamond. The chip side comes from the pad nets: pad 2/3 are SCLn/SDAn (which
tells the bus), pad 8..19 are ELE0..ELE11, and pad 7 is the ADD strap that sets
the I2C address (directly, or through a series resistor).

Usage:
    python tools/epro_layout.py ProPrj_fpga_2026-10-15.epro2
"""
import json
import os
import re
import sys
import zipfile


def load_epru(path):
    with zipfile.ZipFile(path) as z:
        name = [n for n in z.namelist() if n.endswith(".epru")][0]
        return z.read(name).decode("utf-8", errors="replace")


def documents(text):
    """The .epru file is a sequence of {docType,...}||{body} records."""
    starts = [m.start() for m in re.finditer(r'\{"docType":"', text)]
    starts.append(len(text))
    out = []
    for i in range(len(starts) - 1):
        seg = text[starts[i]:starts[i + 1]]
        m = re.search(r'"docType":"([A-Z_]+)"', seg[:200])
        if m:
            out.append((m.group(1), seg))
    return out


def objects(doc):
    """Each object is glued as {header}||{body}|\\n."""
    return doc.split("}|\n")


def parse_path(obj):
    i = obj.find('"path":[')
    if i < 0:
        return None
    j = i + len('"path":')
    depth = 0
    for k in range(j, len(obj)):
        if obj[k] == "[":
            depth += 1
        elif obj[k] == "]":
            depth -= 1
            if depth == 0:
                return json.loads(obj[j:k + 1])
    return None


def shape_of(sub):
    """Return the electrode outline as a list of (x, y) in design units."""
    if isinstance(sub[0], str):                       # ["R", cx, cy, w, h, 45, ..]
        _, cx, cy, w, h, ang = sub[:6]
        if abs(ang - 45) > 1:
            raise ValueError("unexpected rect angle %r" % ang)
        r = w * (2 ** 0.5) / 2.0                      # half diagonal
        return [(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], "dia"
    nums = [v for v in sub if isinstance(v, (int, float))]
    pts = [(nums[i], nums[i + 1]) for i in range(0, len(nums) - 1, 2)]
    return pts, "tri"


def tri_dir(pts):
    """Apex direction in EasyEDA screen coordinates (y grows downward)."""
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    if (max(xs) - min(xs)) > (max(ys) - min(ys)):     # horizontal base
        base_y = max(ys) if sum(1 for p in pts if p[1] == max(ys)) == 2 else min(ys)
        apex_y = min(ys) if base_y == max(ys) else max(ys)
        return "up" if apex_y < base_y else "down"
    base_x = max(xs) if sum(1 for p in pts if p[0] == max(xs)) == 2 else min(xs)
    apex_x = min(xs) if base_x == max(xs) else max(xs)
    return "left" if apex_x < base_x else "right"


def strap_addr(net):
    """MPR121 ADD strap -> 7-bit address."""
    if net in ("GND", "VSS"):
        return 0x5A
    if net in ("VCC", "VDD", "3V3", "+3V3"):
        return 0x5C
    if re.match(r"SDA\d*$", net):
        return 0x5B
    if re.match(r"SCL\d*$", net):
        return 0x5D
    return None


def main(path):
    text = load_epru(path)
    pcbs = [d for t, d in documents(text) if t == "PCB"]
    if not pcbs:
        raise SystemExit("no PCB document in project")

    designator, pads_of, other_pad = {}, {}, {}
    copper = {}
    pad_re = re.compile(r'\\"PAD_NET\\",\\"([0-9a-f]+)\\",\\"(\d+)\\"')

    for doc in pcbs:
        for obj in objects(doc):
            if '"key":"Designator"' in obj:
                m = re.search(r'"parentId":"([0-9a-f]+)"', obj)
                v = re.search(r'"value":"([^"]*)"', obj)
                if m and v:
                    designator.setdefault(m.group(1), v.group(1))
            elif obj.startswith('{"type":"PAD_NET"'):
                m = pad_re.search(obj)
                n = re.search(r'"padNet":"([^"]*)"', obj)
                if m and n:
                    pads_of.setdefault(m.group(1), {})[int(m.group(2))] = n.group(1)
            elif obj.startswith('{"type":"FILL"'):
                n = re.search(r'"netName":"(E\d+)"', obj)
                if n and n.group(1) not in copper:
                    sub = parse_path(obj)
                    if sub:
                        copper[n.group(1)] = sub[0]

    # a two-pin series part on the ADD net: find its other pad
    net_members = {}
    for comp, pads in pads_of.items():
        for num, net in pads.items():
            net_members.setdefault(net, []).append((comp, num))
    for net, members in net_members.items():
        for comp, num in members:
            pads = pads_of[comp]
            if len(pads) == 2:
                mate = [n for p, n in pads.items() if p != num]
                if mate:
                    other_pad[(comp, num)] = mate[0]

    chips = {}
    for comp, ref in designator.items():
        pads = pads_of.get(comp, {})
        scl, sda = pads.get(2, ""), pads.get(3, "")
        if not (scl.startswith("SCL") and sda.startswith("SDA")):
            continue
        # Pad 4 is ADDR (pad 7 is REXT, the 75k bias resistor, easy to confuse).
        addr_net = pads.get(4, "")
        addr = strap_addr(addr_net)
        if addr is None:                              # strapped through a series part
            for mate in net_members.get(addr_net, []):
                if mate[0] != comp and mate in other_pad:
                    addr = strap_addr(other_pad[mate])
        chips[ref] = {
            "bus": int(re.sub(r"\D", "", scl)),
            "addr": addr,
            "add_net": addr_net,
            "rext_net": pads.get(7, ""),
            "ele": [pads.get(8 + i) for i in range(12)],
        }

    ele = {}
    for name, sub in copper.items():
        pts, kind = shape_of(sub)
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        bbox = (min(xs), min(ys), max(xs), max(ys))
        ele[name] = {
            "bbox": bbox,
            "kind": kind if kind == "dia" else "tri_" + tri_dir(pts),
            "poly": [((x - bbox[0]) / (bbox[2] - bbox[0]) * 100.0,
                      (y - bbox[1]) / (bbox[3] - bbox[1]) * 100.0) for x, y in pts],
        }
    for ref, info in chips.items():
        for ch, name in enumerate(info["ele"]):
            if name in ele:
                ele[name].update(chip=ref, ch=ch)

    print("chips=%d electrodes=%d" % (len(chips), len(ele)))
    for ref in sorted(chips, key=lambda s: (chips[s]["bus"], s)):
        i = chips[ref]
        print("  %-4s bus%d addr=%s addr_net=%-8s ele=%s" %
              (ref, i["bus"],
               ("0x%02X" % i["addr"]) if i["addr"] else "?",
               i["add_net"], ",".join(e or "-" for e in i["ele"])))
    missing = [e for e in sorted(ele, key=lambda s: int(s[1:])) if "chip" not in ele[e]]
    print("not on any chip: %s" % (missing or "none"))
    empty = [(r, c) for r, i in chips.items() for c, e in enumerate(i["ele"]) if not e]
    print("unused channels: %s" % (empty or "none"))
    uncoppered = sorted({e for i in chips.values() for e in i["ele"] if e} - set(ele),
                        key=lambda s: int(s[1:]))
    print("referenced but not drawn on the PCB: %s" % (uncoppered or "none"))
    return chips, ele


def emit_web(chips, ele, out_js, out_c):
    """Write the table the console draws and the C table for the firmware.

    Slot order (the order of values on the serial line) is chip-major: chips
    sorted by (bus, designator), then ELE0..ELE11. The page derives the same
    index from (chip, channel), so both sides agree without a 108-entry table.

    Screen orientation: EasyEDA's y grows downward, which came out upside down
    on the real board, so the emitted y (position and polygon) is flipped.
    """
    refs = sorted(chips, key=lambda r: (chips[r]["bus"], r))
    slot = {}
    for ci, ref in enumerate(refs):
        for ch in range(12):
            name = chips[ref]["ele"][ch]
            if name:
                slot[name] = ci * 12 + ch

    names = sorted(ele, key=lambda s: int(s[1:]))
    x0 = min(ele[n]["bbox"][0] for n in names)
    y0 = min(ele[n]["bbox"][1] for n in names)
    x1 = max(ele[n]["bbox"][2] for n in names)
    y1 = max(ele[n]["bbox"][3] for n in names)
    W, H = x1 - x0, y1 - y0

    lines = [
        "// Generated by tools/epro_layout.py from the .epro2 project. Do not edit.",
        "// Cells sit where the copper actually is; y is flipped because EasyEDA's",
        "// y axis grows downward and the board view came out upside down without it.",
        "const BOARD = {",
        "  aspect: %.4f," % (W / H),
        "  cells: [",
    ]
    for n in names:
        g = ele[n]
        bx0, by0, bx1, by1 = g["bbox"]
        left = (bx0 - x0) / W * 100.0
        # flip y: bottom of the design bbox becomes the top of the panel
        top = (y1 - by1) / H * 100.0
        w = (bx1 - bx0) / W * 100.0
        h = (by1 - by0) / H * 100.0
        poly = ", ".join("%.1f%% %.1f%%" % (px, 100.0 - py) for px, py in g["poly"])
        lines.append(
            '    { n:"%s", chip:"%s", ch:%d, bus:%d, addr:0x%02X, i:%d, '
            'x:%.2f, y:%.2f, w:%.3f, h:%.3f, poly:"%s" },'
            % (n, g.get("chip", "?"), g.get("ch", -1), chips[g["chip"]]["bus"],
               chips[g["chip"]]["addr"], slot.get(n, -1), left, top, w, h, poly))
    lines += ["  ]", "};", ""]
    with open(out_js, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))
    print("wrote %s (%d cells, aspect %.3f)" % (out_js, len(names), W / H))

    c = ["/* Generated by tools/epro_layout.py -- chip order on the wire. */",
         "static const struct { uint8_t bus; uint8_t addr; } CHIPS[%d] = {" % len(refs)]
    for ref in refs:
        i = chips[ref]
        c.append("  { %d, 0x%02X },  /* %s */" % (i["bus"], i["addr"], ref))
    c.append("};")
    c.append("#define CHIP_COUNT %d" % len(refs))
    c.append("#define CHANNEL_COUNT %d" % (len(refs) * 12))
    text = "\n".join(c)
    with open(out_c, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text + "\n")
    print("wrote %s" % out_c)
    print(text)


if __name__ == "__main__":
    proj = sys.argv[1] if len(sys.argv) > 1 else "ProPrj_fpga_2026-10-15.epro2"
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    chips, ele = main(proj)
    emit_web(chips, ele,
             os.path.join(root, "web", "board-layout.js"),
             os.path.join(root, "web", "board-chips.h"))
    # 固件那边直接用同一份表，省得两边各写一遍还可能写错。
    fw_dir = os.path.join(os.path.dirname(os.path.dirname(root)), "stm32",
                          "STM32_MPR121_595_USB", "USER")
    if os.path.isdir(fw_dir):
        with open(os.path.join(root, "web", "board-chips.h"), encoding="utf-8") as src:
            with open(os.path.join(fw_dir, "heat_chips.h"), "w",
                      encoding="ascii", newline="\n") as dst:
                dst.write(src.read())
        print("copied heat_chips.h into %s" % fw_dir)
    else:
        print("firmware folder not found, skipped: %s" % fw_dir)
