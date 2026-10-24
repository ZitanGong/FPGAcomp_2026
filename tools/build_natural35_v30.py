import build_natural35 as build
build.OUT = build.ROOT / 'sim_out/natural35-v30'
build.BASE = 'synth_natural35_v30'
if __name__ == '__main__':
    build.main()
