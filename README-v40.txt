Latest source: room reverb is integrated; see REVERB.md for controls and validation.
Rebuild fpga_v40.gprj before programming. No reverb bitstream/PnR was generated.
Older APKs do not include the new web reverb controls; web sources are updated.
The resource/timing reports below predate the reverb addition.
Latest resource optimization: see RESOURCE_OPT.md for reports.
The 2026-10-25 optimized isolated physical build passes setup/hold/pulse checks.
Unit equivalence and final actual-UART whole regression pass (1115 samples).
CLS61764/69120, BSRAM239/340, DSP164/298; setup +0.010ns; not hardware tested.
Its FS is under sim_out/resource-audit/physical-20261025/impl/pnr, not impl/pnr.
The notes below describe the historical v40 candidate and are not current results.

v40 independent candidate: physical build completed, NOT timing qualified.
Final result (2026-10-25 08:22 Beijing): setup -1.796ns, hold +0.181ns,
pulse +3.833ns. CLS64282/69120, BSRAM251/340, DSP164/298.
source_unchanged=true, fresh_bitstream=true, qualified=false, hardware_tested=false.
Independent input hash verification:0 mismatches; actual FS SHA256:
fcfe843accf31aa302a1a6910d682e2ee70c307226ce77b6d2ce808a546ae5d3
FS: impl/pnr/synth_natural35_v40.fs (failed candidate, not a qualified release).
2014 setup endpoints violated:129 pixel,1885 audio; hold violations0.
Compared with v39: CLS+338, setup worse by1.146ns, violations340->2014.
Effect-stage physical failures3/6; v37 fallback unchanged. Session22174 ended.
Historical preparation notes below are retained, not the current build state.
Parent v39 snapshot metadata: source-v39-build-result.json.
Copied source/ROM/constraints/sim/tools, simulation model proof trees.
Input hashes differ ONLY in natural35_scope_hdmi.v at this point.
Label change: horizontal constant equality hits compute seven possible glyph
rows per column before draw boundary; registered hits are selected by draw_y
after boundary. No complete glyph decode on pixel_y before register, no new
label/category/colour/sync latency. Must measure resources and both domains.
Actual RTL label equivalence versus v38 launched approved session65870.
Next poll result; do not claim PASS before completion. Test still extracts
the complete label_columns block, including new generate/constant functions.
No whole regression yet. Inherited check_display_v39.py needs updating for
new comment marker and v39 parent before use; do not interpret old proof as new.

Audio inspection (not implemented): natural35_piano_bank E_RUN state0 samples
act_gate/enable/fcw and computes new_note/frame-level scalars; state1 is idle
apart from config ROM read and transition to2. Potential exact partition:
keep external control sampling/disabled exit at state0; move enabled scalar
updates to state1 only when index==0, driven by registered trigger/frame_gate.
State2 first consumes trigger; frame_gain first used state5. Preserve disabled
slot timing, context RAM packing and dynamic input edges, no inserted state.
Requires dedicated original/new bank sample and cycle equivalence including
inputs changing exactly at state0/state1 and all slots. Do not simply register
gate one cycle earlier, which changes event semantics. No audio edits yet.
Failure count remains2/6; v37 qualified fallback unchanged, no flash/push.

06:59 update: label session65870 PASS200226 comparisons. Actual production
bank is natural38_piano_bank (7x6 slots), not the legacy natural35 bank used
in earlier inspection. Tentative legacy edit reverted using apply_patch;
manifest confirms only scope and natural38 bank differ from v39.
Production bank now captures gate/enable/fcw/trigger at original state0;
enabled scalar updates moved to existing state1 when index0, using trigger
and frame_gate. Disabled branch/state schedule unchanged. No inserted cycle.
tools/check_piano_retime40.py comparing actual old/new bank on every clock,
all42 slots with sustained/release/retrigger and randomized state0/1 boundary
inputs, schedule and1024 deadline checks. Approved session46175 running.
Do not claim PASS yet; no physical or whole build started. Next poll test;
then extend dynamic coverage/reset as needed, update display structural proof,
run whole/UART/default/active delay regressions before full synthesis.
Unit test completed46175 exit0:PASS245765 cycles, state0 edges720/state1
edges8608, nonzero245602 cycles,max busy953/1024. Whole regression now
running session7007; no new physical build. Do not edit its inputs.

07:14: whole7007 PASS1100 samples,CE+24,bothDAC exact; proof hash mismatch0.
Updated display structural checker PASS84 cells and label proof hashes,
unchanged downstream colour/sync, ROM and constraints; piano checked separately.
UART-driven active-delay regression running session20829 (fx-live).
Reset test first generated unchanged bench (string replacement did not match);
its PASS at piano-retime40-reset is NOT reset coverage. Corrected generator
with replacement-count assertion and separate output piano-retime40-reset2.
Next inspect corrected reset test session and20829, verify proof hashes;
only then prepare v40 TCL/output wrapper and full build. No Gowin yet.

07:29 final prebuild tests: corrected reset2 session83728 PASS245765 cycles,
state0 edges479/state1 edges4809,nonzero159986,max busy953/1024. Actual bench
contains reset interruptions and FCW changes. UART FX20829 PASS1516 samples,
540 non-dry, exact independent integer reference and final valid CE+24.
Whole/reset2/fx-live proof input hashes independently checked:0 mismatches.
Elevated CIM no Gowin/vvp before launch. Set TCL output base v40 and added
tools/build_v40.py. Started approved complete build session22174.
INPUTS FROZEN. Expected result sim_out/natural35-v40/build-result.json and
FS impl/pnr/synth_natural35_v40.fs. No qualification until final source/fresh,
actual FS hash, ordinary setup/hold/pulse/resources checked. Do not duplicate
build/edit inputs. No hardware testing, flash or push. Failures remain2/6.
