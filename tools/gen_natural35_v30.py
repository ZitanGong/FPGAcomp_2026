from gen_natural35_v25 import main as base, ROOT
from natural35_local_v26 import apply as local
from natural35_telemetry_v27 import apply as telemetry
from natural35_ce_v28 import apply as ce
from natural35_layout_v29 import apply as layout
from display_gain_v30 import apply as display
if __name__ == '__main__':
    base(); local(ROOT); telemetry(ROOT); ce(ROOT); layout(ROOT); display(ROOT)
