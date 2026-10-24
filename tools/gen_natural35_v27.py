from gen_natural35_v25 import main as base,ROOT
from natural35_local_v26 import apply as local
from natural35_telemetry_v27 import apply
if __name__=='__main__':
    base();local(ROOT);apply(ROOT)
