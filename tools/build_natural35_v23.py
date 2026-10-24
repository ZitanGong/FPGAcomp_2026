"""Fresh v23 physical build; never overwrite the v22 qualification evidence."""
import build_natural35 as build
build.OUT=build.ROOT/'sim_out/natural35-v23'
build.BASE='synth_natural35_v23'
if __name__=='__main__':build.main()
