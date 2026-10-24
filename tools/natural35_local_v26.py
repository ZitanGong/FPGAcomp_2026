from pathlib import Path
def apply(root):
    p=root/'src/natural35/top_natural35.v';s=p.read_text()
    old="wire[34:0]matrix_requests=matrix_active && !matrix_expression_active ? (|matrix_remote ? matrix_remote:(auto_mode && song_sel)?full_song_gate[34:0]:(auto_mode || |remote_gate)?legacy_natural_keys:matrix_touch_keys):35'd0;"
    new="""wire have_matrix_remote=|matrix_remote;
    wire select_remote=matrix_active && have_matrix_remote;
    wire select_local=matrix_active && !have_matrix_remote && !expression_mode;
    wire select_score=select_local && auto_mode && song_sel;
    wire select_legacy=select_local && !(auto_mode && song_sel) && (auto_mode || |remote_gate);
    wire select_touch=select_local && !auto_mode && !(|remote_gate);
    wire[34:0]matrix_requests=({35{select_remote}} & matrix_remote) |
        ({35{select_score}} & full_song_gate[34:0]) |
        ({35{select_legacy}} & legacy_natural_keys) |
        ({35{select_touch}} & matrix_touch_keys);"""
    assert old in s;s=s.replace(old,new)
    old='reg[5:0]matrix_voices;integer mv;always @*begin matrix_voices=0;for(mv=0;mv<35;mv=mv+1)matrix_voices=matrix_voices+matrix_display[mv];end'
    new="""wire[5:0]matrix_count_tree[1:127];
    genvar mc;
    generate for(mc=0;mc<64;mc=mc+1)begin: COUNT_LEAF
      if(mc<35)assign matrix_count_tree[64+mc]={5'd0,matrix_display[mc]};
      else assign matrix_count_tree[64+mc]=6'd0;
    end
    for(mc=1;mc<64;mc=mc+1)begin: COUNT_SUM
      assign matrix_count_tree[mc]=matrix_count_tree[mc*2]+matrix_count_tree[mc*2+1];
    end endgenerate
    wire[5:0]matrix_voices=matrix_count_tree[1];"""
    assert old in s;s=s.replace(old,new);p.write_text(s)
    p=root/'src/hdmi/touch_heatmap.v';s=p.read_text()
    mark='    integer n,b;'
    wires="""    wire[95:0]local_delta[0:8];wire[11:0]local_oor[0:8];
    genvar hb;generate for(hb=0;hb<9;hb=hb+1)begin: LOCAL_CHANNELS
      assign local_delta[hb]=delta[hb*96+:96];
      assign local_oor[hb]=oor[hb*12+:12];
    end endgenerate
"""
    if 'wire[95:0]local_delta' not in s:
        assert mark in s;s=s.replace(mark,wires+mark)
        assert 'delta[b*96+electrode_p5*8 +: 8]' in s
        s=s.replace('delta[b*96+electrode_p5*8 +: 8]','local_delta[b][electrode_p5*8+:8]').replace('oor[b*12+electrode_p5]','local_oor[b][electrode_p5]')
    else:
        assert s.count(wires)==1
        assert 'local_delta[b][electrode_p5*8+:8]' in s
        assert 'local_oor[b][electrode_p5]' in s
        assert 'delta[b*96+electrode_p5*8 +: 8]' not in s
        assert 'oor[b*12+electrode_p5]' not in s
    p.write_text(s)
    p=root/'build_natural35.tcl';s=p.read_text().replace('synth_natural35_v25','synth_natural35_v26').replace('set_option -place_option 3','set_option -place_option 4');p.write_text(s)
