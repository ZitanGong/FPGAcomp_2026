"""Run unchanged audio/control regressions into a separate v23 result tree."""
import sys
import check_natural35 as engine
import check_natural35_control as control
if __name__=='__main__':
    engine.OUT=engine.ROOT/'sim_out/natural35-v23'
    control.OUT=control.ROOT/'sim_out/natural35-v23/control'
    if '--control' in sys.argv:
        sys.argv.remove('--control')
        control.main()
    else:engine.main()
