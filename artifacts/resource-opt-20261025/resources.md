# Resource comparison

Synthesis hierarchy counts are compared with the same Gowin mapping stage. Bsram is the synthesis primitive count, not physical 18Kb block usage. CLS, routed timing and physical RAM/DSP utilization require PnR.

| Synthesis resource | Baseline | Candidate | Change |
| --- | ---: | ---: | ---: |
| Register | 57571 | 51891 | -5680 |
| Lut | 88088 | 82951 | -5137 |
| Alu | 14305 | 13076 | -1229 |
| Bsram | 181 | 184 | +3 |
| MULT12X12 | 18 | 18 | +0 |
| MULT27X36 | 31 | 31 | +0 |
| MULTALU27X18 | 93 | 93 | +0 |
| Logic | 102393 | 96027 | -6366 |

Largest local logic users (children excluded):

| Module | Logic | FF |
| --- | ---: | ---: |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank | 14057 | 5242 |
| top_natural35_board/u_top/patch_visual.frontend/tracks | 7375 | 2709 |
| top_natural35_board/u_top/patch_visual.frontend/detector | 5021 | 3455 |
| top_natural35_board/u_top/u_scope | 3075 | 791 |
| top_natural35_board/u_top/patch_visual.frontend/input_stage | 2904 | 3268 |
| top_natural35_board/u_top/u_core/u_synth/SHARED_BEND.bend_bank | 2471 | 2500 |
| top_natural35_board/u_top/touch_bus[2].scanner | 2029 | 2302 |
| top_natural35_board/u_top/touch_bus[0].scanner | 2027 | 2302 |
| top_natural35_board/u_top/touch_bus[1].scanner | 2027 | 2302 |
| top_natural35_board/u_top/continuous_touch.stable_mapping.mapper | 1897 | 1024 |
| top_natural35_board/u_top/performance_link.u_ble | 1452 | 1100 |
| top_natural35_board/u_top/patch_visual.frontend/detector/core | 1371 | 209 |
| top_natural35_board/u_top/u_core/u_synth/u_mix | 1186 | 345 |
| top_natural35_board/u_top/u_song0 | 1015 | 421 |
| top_natural35_board/u_top/u_core/u_synth/divs | 947 | 1197 |
| top_natural35_board/u_top/matrix_performance.keymap | 934 | 1074 |
| top_natural35_board/u_top/u_scope/u_touch_heatmap | 906 | 207 |
| top_natural35_board/u_top/u_scope/u_touch_xy_view | 879 | 436 |
| top_natural35_board/u_top/u_core/u_synth/V[34].u_voice | 699 | 282 |
| top_natural35_board/u_top/u_core/u_synth/V[27].u_voice | 698 | 305 |

Changes by module (local counts):

| Module | Logic change | FF change |
| --- | ---: | ---: |
| top_natural35_board/u_top/u_scope | -949 | -229 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[2].config_rom | -818 | -91 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[0].config_rom | -800 | -89 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[1].config_rom | -800 | -89 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[3].config_rom | -773 | -65 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[6].config_rom | -728 | -81 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[5].config_rom | -692 | -77 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank/ENG[4].config_rom | -503 | -56 |
| top_natural35_board/u_top/u_core/u_synth/u_piano_bank | +282 | +0 |
| top_natural35_board/u_top/patch_visual.frontend/tracks | +261 | -1 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[3].rom | +75 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[0].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[10].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[11].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[12].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[13].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[14].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[15].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[16].rom | +74 | +2 |
| top_natural35_board/u_top/u_core/u_synth/WAVE_PAIRS.P[1].rom | +74 | +2 |

baseline_physical: `E:\FPGA\comp_2026\proj1\fpga_project1\sim_out\resource-opt-base\impl\pnr\synth_natural35_v40.rpt.txt`

| Physical resource | Used | Capacity | % |
| --- | ---: | ---: | ---: |
| Logic | 102616 | 138240 | 74.23 |
| Register | 57571 | 139095 | 41.39 |
| CLS | 63617 | 69120 | 92.04 |
| BSRAM | 250 | 340 | 73.53 |
| DSP | 164 | 298 | 55.03 |
| LW | 8 | 8 | 100.0 |

current_physical: `sim_out\resource-audit\physical-20261025\impl\pnr\synth_natural35_v40.rpt.txt`

| Physical resource | Used | Capacity | % |
| --- | ---: | ---: | ---: |
| Logic | 96266 | 138240 | 69.64 |
| Register | 51891 | 139095 | 37.31 |
| CLS | 61764 | 69120 | 89.36 |
| BSRAM | 239 | 340 | 70.29 |
| DSP | 164 | 298 | 55.03 |
| LW | 8 | 8 | 100.0 |

No hardware verification is implied by this report.
