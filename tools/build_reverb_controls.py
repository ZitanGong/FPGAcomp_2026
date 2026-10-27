"""Build the current reverb release without programming hardware."""
import os
from pathlib import Path
import shutil
import build_natural35 as build

gw=os.environ.get('GW_SH') or shutil.which('gw_sh')
if not gw or not Path(gw).is_file():
    raise SystemExit('Set GW_SH to the installed Gowin V1.9.12.03 gw_sh executable.')
build.GW=Path(gw)
build.OUT=build.ROOT/os.environ.get('REVERB_BUILD_OUT','sim_out/reverb-controls-build')
build.BASE='synth_natural35_v40'
if __name__=='__main__':build.main()
