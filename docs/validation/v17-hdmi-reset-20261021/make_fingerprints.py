"""Build the independent fingerprint manifest for the HDMI reset repair delivery.

Records the exact RTL/constraint/ROM inputs, the synthesised netlist, the new
bitstream, the baseline bitstream it must not replace, and the tool identity.
Run from the repository root:

    python docs/validation/v17-hdmi-reset-20261021/make_fingerprints.py
"""
import hashlib
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
GW = Path(r'C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe')
NEW_FS = ROOT / 'impl/pnr/synth21_touch_performance_v17_localpins_hdmirst_20261021.fs'
BASE_FS = ROOT / 'impl/pnr/synth21_touch_performance_v17_localpins_20261021.fs'
PREV_FS = ROOT / 'impl/pnr/synth21_touch_performance_v16_pins_20261021.fs'
NET = ROOT / 'impl/gwsynthesis/synth21_touch_performance_v17.vg'


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    sources = {}
    for folder in ('src', 'rom', 'constraints'):
        for p in sorted((ROOT / folder).rglob('*')):
            if p.is_file():
                sources[p.relative_to(ROOT).as_posix()] = sha(p)
    for extra in ('sim/tb_hdmi_reset_repair.sv', 'sim/tb_tmds_reset.sv', 'sim/run_hdmi_reset.ps1'):
        p = ROOT / extra
        if p.exists():
            sources[extra] = sha(p)
    record = {
        'delivery': 'v17 local pins + HDMI OSER10 reset repair, 2026-10-21',
        'top': 'top_touch_performance',
        'device': 'GW5AST-LV138PG484AC1/I0',
        'tool': {'path': str(GW), 'sha256': sha(GW) if GW.exists() else None},
        'netlist': {'path': NET.relative_to(ROOT).as_posix(),
                    'sha256': sha(NET) if NET.exists() else None},
        'bitstream': {
            'new': {'path': NEW_FS.relative_to(ROOT).as_posix(),
                    'bytes': NEW_FS.stat().st_size if NEW_FS.exists() else None,
                    'sha256': sha(NEW_FS) if NEW_FS.exists() else None},
            'baseline_v17_localpins': {'path': BASE_FS.relative_to(ROOT).as_posix(),
                                       'bytes': BASE_FS.stat().st_size if BASE_FS.exists() else None,
                                       'sha256': sha(BASE_FS) if BASE_FS.exists() else None},
            'previous_v16_pins': {'path': PREV_FS.relative_to(ROOT).as_posix(),
                                  'bytes': PREV_FS.stat().st_size if PREV_FS.exists() else None,
                                  'sha256': sha(PREV_FS) if PREV_FS.exists() else None},
        },
        'sources': sources,
    }
    pnr_result = HERE / 'pnr-result.json'
    if pnr_result.exists():
        record['physical_build'] = json.loads(pnr_result.read_text(encoding='utf-8'))
        record['physical_build'].pop('source_sha256', None)
    (HERE / 'fingerprints.json').write_text(json.dumps(record, indent=2) + '\n', encoding='utf-8')
    print('new bitstream:', record['bitstream']['new']['sha256'])
    print('netlist      :', record['netlist']['sha256'])
    print('written      :', HERE / 'fingerprints.json')


if __name__ == '__main__':
    sys.exit(main())
