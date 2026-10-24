"""Add explicit, read-back performance controls without altering instrument defaults."""
def apply(root):
    def edit(name, pairs):
        p=root/name;s=p.read_text(encoding='utf-8')
        for old,new in pairs:
            assert s.count(old)==1,(name,old[:80],s.count(old))
            s=s.replace(old,new)
        p.write_text(s,encoding='utf-8')
    edit('src/natural35/natural35_ble_link.v',[
      ('output reg[1:0]matrix_layout,', '''output reg demo_enable,
    output reg signed[15:0] demo_bend,
    output reg[15:0] demo_a,demo_d,demo_s,demo_r,
    output reg[1:0]matrix_layout,'''),
      ('matrix_layout<=1;matrix_remote<=0;matrix_lease<=0;matrix_pulse<=0;',
       "matrix_layout<=1;matrix_remote<=0;matrix_lease<=0;matrix_pulse<=0;\n            demo_enable<=0;demo_bend<=0;demo_a<=256;demo_d<=5127;demo_s<=32768;demo_r<=10254;"),
      ("8'h43:if(MATRIX_EN && rx_len==0)matrix_pulse<=1;", """8'h43:if(MATRIX_EN && rx_len==0)matrix_pulse<=1;
                    // Explicit demo controls, little-endian 16-bit payloads.
                    // Durations are samples at 52.5 MHz / 1024, not milliseconds.
                    8'h22:if(MATRIX_EN && rx_len==1 && d0<2)begin
                        demo_enable<=d0[0];matrix_pulse<=1;
                        if(!d0[0])demo_bend<=0;
                    end
                    8'h23:if(MATRIX_EN && rx_len==2 &&
                        $signed({rx_data[7:0],rx_data[15:8]})>=-16'sd3575 &&
                        $signed({rx_data[7:0],rx_data[15:8]})<=16'sd4013)begin
                        demo_bend<={rx_data[7:0],rx_data[15:8]};matrix_pulse<=1;
                    end
                    8'h24:if(MATRIX_EN && rx_len==2)begin demo_a<={rx_data[7:0],rx_data[15:8]};matrix_pulse<=1;end
                    8'h25:if(MATRIX_EN && rx_len==2)begin demo_d<={rx_data[7:0],rx_data[15:8]};matrix_pulse<=1;end
                    8'h26:if(MATRIX_EN && rx_len==2)begin demo_s<={rx_data[7:0],rx_data[15:8]};matrix_pulse<=1;end
                    8'h27:if(MATRIX_EN && rx_len==2)begin demo_r<={rx_data[7:0],rx_data[15:8]};matrix_pulse<=1;end"""),
      ('reg[87:0]matrix_snapshot;', 'reg[175:0]matrix_snapshot;'),
      ('tx_len_r<=11;take_matrix<=1;', 'tx_len_r<=22;take_matrix<=1;'),
      ("matrix_snapshot<={5'd0,tele_keys", "matrix_snapshot<={demo_r,demo_s,demo_d,demo_a,demo_bend,7'd0,demo_enable,5'd0,tele_keys"),
      ("tele_active,6'd0,tele_layout,8'd3};", "tele_active,6'd0,tele_layout,8'd4};")])
    edit('src/natural35/natural35_audio_core.v',[
      ('input signed [15:0] pitch_bend,', 'input signed [15:0] pitch_bend,\n    input demo_enable,input[15:0] demo_a,demo_d,demo_s,demo_r,'),
      ('        endcase\n    end', '''        endcase
        if(demo_enable && timbre<2)begin
            a_cfg=demo_a;d_cfg=demo_d;s_cfg=demo_s;r_cfg=demo_r;
        end
    end''')])
    edit('src/natural35/top_natural35.v',[
      ('wire [20:0] remote_gate;', '''wire [20:0] remote_gate;
    wire demo_enable;
    wire signed[15:0] demo_bend;
    wire[15:0] demo_a,demo_d,demo_s,demo_r;'''),
      (".pitch_bend(16'sd0),", '''.pitch_bend(demo_enable && timbre<2 ? demo_bend : 16'sd0),
        .demo_enable(demo_enable),.demo_a(demo_a),.demo_d(demo_d),.demo_s(demo_s),.demo_r(demo_r),'''),
      ('assign matrix_layout=0;assign matrix_remote=0;', '''assign matrix_layout=0;assign matrix_remote=0;
        assign demo_enable=0;assign demo_bend=0;
        assign demo_a=0;assign demo_d=0;assign demo_s=0;assign demo_r=0;'''),
      ('.remote_gate(remote_gate),', '''.remote_gate(remote_gate),
        .demo_enable(demo_enable),.demo_bend(demo_bend),
        .demo_a(demo_a),.demo_d(demo_d),.demo_s(demo_s),.demo_r(demo_r),''')])
    edit('src/natural35/natural35_voice.v',[
      ("wire [31:0] fcw_eff=(timbre==2'd1) ?", "wire [31:0] fcw_eff=(timbre<2) ?")])
    edit('build_natural35.tcl',[('synth_natural35_v30','synth_natural35_v31')])

if __name__=='__main__':
    from pathlib import Path
    apply(Path(__file__).resolve().parents[1])
