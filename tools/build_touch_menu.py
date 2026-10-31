"""Full synthesis/place/route; preserves input hashes and checks fresh output."""
import build_natural35 as build
build.OUT=build.ROOT/'sim_out/touch-menu-build'
build.BASE='synth_natural35_v40'
if __name__=='__main__':build.main()
