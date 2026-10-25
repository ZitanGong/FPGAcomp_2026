from pathlib import Path
import sys
import check_natural35 as test
import fast_natural38_config
from toolchain import BIN
test.BIN=BIN
test.OUT=test.ROOT/'sim_out/natural35-v32'
test.SIM_MODELS={'natural38_config_rom.v':fast_natural38_config.verified_model()}
if __name__=='__main__':test.main()
