"""Only matrix telemetry gains two clock stages; audio/HDMI are untouched."""
BLOCK='''    // V27_TELEMETRY_BEGIN
    reg[46:0]matrix_meta_s1,matrix_meta_s2;
    reg[5:0]matrix_count_s2;
    wire[34:0]matrix_keys_s1=matrix_meta_s1[46:12];
    wire[5:0]tele_count[1:127];
    genvar tc;
    generate for(tc=0;tc<64;tc=tc+1)begin: TELE_LEAF
      if(tc<35)assign tele_count[64+tc]={5'd0,matrix_keys_s1[tc]};
      else assign tele_count[64+tc]=6'd0;
    end
    for(tc=1;tc<64;tc=tc+1)begin: TELE_SUM
      assign tele_count[tc]=tele_count[tc*2]+tele_count[tc*2+1];
    end endgenerate
    always @(posedge clk)begin
      if(rst)begin matrix_meta_s1<=0;matrix_meta_s2<=0;matrix_count_s2<=0;end
      else begin
        matrix_meta_s1<={stat_matrix_keys,stat_matrix_waiting,stat_timbre,
                        stat_expression_active,stat_matrix_active,stat_matrix_layout};
        matrix_meta_s2<=matrix_meta_s1;matrix_count_s2<=tele_count[1];
      end
    end
    wire[34:0]tele_keys=matrix_meta_s2[46:12];
    wire[5:0]tele_waiting=matrix_meta_s2[11:6];
    wire[1:0]tele_timbre=matrix_meta_s2[5:4];
    wire tele_expression=matrix_meta_s2[3],tele_active=matrix_meta_s2[2];
    wire[1:0]tele_layout=matrix_meta_s2[1:0];
    // V27_TELEMETRY_END
'''
def apply(root):
    p=root/'src/natural35/natural35_ble_link.v';s=p.read_text()
    assert 'V27_TELEMETRY_BEGIN' not in s
    mark='    // ---------------------------------------------------------------- CRC8'
    assert mark in s;s=s.replace(mark,BLOCK+mark)
    for old,new in [('matrix_prev!=stat_matrix_keys','matrix_prev!=tele_keys'),('matrix_prev<=stat_matrix_keys','matrix_prev<=tele_keys'),('{stat_matrix_active,stat_matrix_layout}','{tele_active,tele_layout}')]:
        assert old in s;s=s.replace(old,new)
    start=s.index('                        matrix_snapshot<=');end=s.index(';',start)+1
    snap=s[start:end]
    for old,new in [('stat_matrix_keys','tele_keys'),('stat_matrix_waiting','tele_waiting'),('stat_matrix_voices','matrix_count_s2'),('stat_timbre','tele_timbre'),('stat_expression_active','tele_expression'),('stat_matrix_active','tele_active'),('stat_matrix_layout','tele_layout')]:snap=snap.replace(old,new)
    s=s[:start]+snap+s[end:];p.write_text(s)
    p=root/'build_natural35.tcl';p.write_text(p.read_text().replace('synth_natural35_v26','synth_natural35_v27'))
