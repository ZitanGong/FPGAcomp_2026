from pathlib import Path
import sys
import check_natural35 as test
import fast_natural38_config
test.BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
test.OUT=test.ROOT/'sim_out/natural35-v32'
test.SIM_MODELS={'natural38_config_rom.v':fast_natural38_config.verified_model()}
if __name__=='__main__':test.main()
