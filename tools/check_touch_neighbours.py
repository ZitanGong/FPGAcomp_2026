"""v12 integration checks, preserving all v11 historical validation output."""
import argparse
from pathlib import Path
import check_touch_integration as runner
from gen_touch_neighbour_cases import generate

ROOT=Path(__file__).resolve().parents[1]

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--icarus',type=Path,default=runner.ICARUS)
    parser.add_argument('--gowin',type=Path,default=runner.GOWIN)
    parser.add_argument('--mapping-only',action='store_true')
    args=parser.parse_args()
    runner.ICARUS=args.icarus;runner.GOWIN=args.gowin
    runner.RAW=ROOT/'sim_out/touch_integration_v12'
    runner.REPORT=ROOT/'docs/validation/touch-integration-v12'
    generate();runner.run('tb_touch_neighbours')
    if not args.mapping_only:
        runner.run('tb_touch_piano_health')
        prim=runner.GOWIN/'simlib/gw5a/prim_sim.v'
        runner.run('tb_touch_audio_handoff',[prim])
        runner.run('tb_web_audio_top',[prim])

if __name__=='__main__':main()
