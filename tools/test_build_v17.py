"""Fast regression for cache invalidation; no vendor programs are launched."""
import contextlib,io,json,tempfile,unittest,sys,types,os,time
from pathlib import Path
from unittest.mock import patch
import build_v17 as build

class CacheTests(unittest.TestCase):
    def setUp(self):
        scratch=Path(__file__).resolve().parents[1]/'sim_out/cache-tests'
        scratch.mkdir(parents=True,exist_ok=True)
        self.temp=tempfile.TemporaryDirectory(dir=scratch);self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name);self.raw=self.root/'sim_out/v17-physical'
        self.net=self.root/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
        self.proof=self.root/'sim_out/v17-synthesis-proof.json'
        for name in ['build.tcl','build_opt_syn.tcl','src/top.v','rom/table.hex','constraints/top.sdc','gw_sh.exe']:
            p=self.root/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text('original')
        self.net.parent.mkdir(parents=True);self.raw.mkdir(parents=True)
        self.gw=self.root/'gw_sh.exe';self.synth=0;self.pnr=0
        for name,value in [('ROOT',self.root),('RAW',self.raw),('NET',self.net),('PROOF',self.proof)]:
            p=patch.object(build,name,value);p.start();self.addCleanup(p.stop)
        driver=types.SimpleNamespace(main=self.route)
        p=patch.dict(sys.modules,{'build_touch_performance_pnr':driver});p.start();self.addCleanup(p.stop)
        p=patch.object(build.subprocess,'run',side_effect=self.command);p.start();self.addCleanup(p.stop)
    def route(self):
        self.pnr+=1
        return dict(returncode=0,fresh_bitstream=True,timing=dict(ordinary_data_timing_pass=True),directory='sim_out/mock')
    def command(self,args,**kwargs):
        if str(args[0])==str(self.gw):
            self.synth+=1;self.net.write_text('net '+str(self.synth))
            # The mock finishes within a Windows clock tick, unlike synthesis.
            stamp=time.time()+0.1;os.utime(self.net,(stamp,stamp))
    def run_build(self,*args):
        with patch.object(sys,'argv',['build_v17','--gowin',str(self.gw),*args]),contextlib.redirect_stdout(io.StringIO()):build.main()
    def test_unchanged_reuses_synthesis(self):
        self.run_build('--synth-only');self.run_build('--synth-only');self.assertEqual(self.synth,1)
    def test_each_input_invalidates(self):
        self.run_build('--synth-only')
        for name in ['src/top.v','rom/table.hex','constraints/top.sdc','build.tcl','build_opt_syn.tcl','gw_sh.exe']:
            p=self.root/name;p.write_text(p.read_text()+' changed');before=self.synth
            self.run_build('--synth-only');self.assertEqual(self.synth,before+1,name)
    def test_netlist_edit_invalidates(self):
        self.run_build('--synth-only');self.net.write_text('changed')
        self.run_build('--synth-only');self.assertEqual(self.synth,2)
    def test_pnr_only_without_proof_refuses(self):
        with self.assertRaises(SystemExit):self.run_build('--pnr-only')
        self.assertEqual((self.synth,self.pnr),(0,0))
    def test_pnr_only_after_source_edit_refuses(self):
        self.run_build('--synth-only');(self.root/'src/top.v').write_text('new')
        with self.assertRaises(SystemExit):self.run_build('--pnr-only')
        self.assertEqual((self.synth,self.pnr),(1,0))
    def test_force_synthesis(self):
        self.run_build('--synth-only');self.run_build('--synth-only','--force-synthesis');self.assertEqual(self.synth,2)
    def cached_result(self):
        self.run_build('--synth-only');out=self.raw/'pnr-test';pnr=out/'impl/pnr';pnr.mkdir(parents=True)
        fs=pnr/(build.BASE+'.fs');fs.write_text('bitstream')
        script=out/'physical.tcl';script.write_text('physical')
        result=dict(source_sha256=build.inputs(),returncode=0,fresh_bitstream=True,timing_driven=True,
                    netlist_sha256=build.sha(self.net),bitstream_sha256=build.sha(fs),script_sha256=build.sha(script),
                    place_option=3,route_option=0,timing=dict(ordinary_data_timing_pass=True))
        path=out/'pnr-result.json';path.write_text(json.dumps(result));return path,result,fs
    def test_physical_reuse_and_reroute(self):
        self.cached_result();self.run_build();self.assertEqual(self.pnr,0)
        self.run_build('--reroute');self.assertEqual(self.pnr,1);self.assertEqual(self.synth,1)
    def test_missing_input_rejects_physical_cache(self):
        path,result,_=self.cached_result();del result['source_sha256']['constraints/top.sdc'];path.write_text(json.dumps(result))
        self.run_build();self.assertEqual(self.pnr,1)
    def test_changed_bitstream_rejects_physical_cache(self):
        _,_,fs=self.cached_result();fs.write_text('different');self.run_build();self.assertEqual(self.pnr,1)
    def test_parameter_change_reuses_synthesis_not_route(self):
        self.cached_result();self.run_build('--place','4');self.assertEqual((self.synth,self.pnr),(1,1))
    def test_failed_route_is_not_reported_as_success(self):
        self.run_build('--synth-only')
        bad=dict(returncode=0,fresh_bitstream=True,timing=dict(ordinary_data_timing_pass=False))
        with patch.object(sys.modules['build_touch_performance_pnr'],'main',return_value=bad):
            with self.assertRaises(SystemExit):self.run_build('--reroute')

if __name__=='__main__':unittest.main(verbosity=2)
