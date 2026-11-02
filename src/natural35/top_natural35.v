module top_natural35 #(
    parameter GAIN=3, parameter SHIFT=6, parameter TOUCH_CAPTURE=0, TOUCH_PATCH=0, TOUCH_AUDIO=0, TOUCH_VELOCITY=1,
    parameter DB_N=3, parameter MATRIX32=0, parameter TOUCH_MENU=0, parameter TOUCH_FILM=0,
    parameter A_N=51, parameter D_N=2563,
    parameter S_LV=32768, parameter R_N=5127,
    parameter TOUCH_ON=12, TOUCH_OFF=7,
    parameter TOUCH_NOISE=4, TOUCH_XY_SHIFT=2, TOUCH_XY_DEAD=2, TOUCH_XY_FAST=32,
    parameter TOUCH_XY_LOCK=12, TOUCH_XY_CONFIRM=3, TOUCH_XY_STILL=6, TOUCH_XY_STILL_DEAD=2,
    parameter TOUCH_XY_WEAK=32, TOUCH_XY_WEAK_SUM=40
)(
    input key0_n, input key1_n, input key2_n,
    inout [2:0] touch_scl, inout [2:0] touch_sda,
    input uart_rx_pin, output uart_tx_pin,
    output led_data, output led_clk, output led_lat,
    output hp_bclk, output hp_ws, output hp_sd, output pa_n,
    output ext_i2s_bclk, output ext_i2s_lrck, output ext_i2s_din, output ext_i2s_mclk,
    output dbg_key, output dbg_err,
    output dbg_ref, output dbg_lock, output dbg_rst,
    output dvi_dir_sel,
    input hdmi_clk,
    output tmds_clk_n_0, output tmds_clk_p_0,
    output [2:0] tmds_d_n_0, output [2:0] tmds_d_p_0
);
    wire practice_valid,practice_changed,practice_active,practice_paused,practice_finished,practice_ready;
    wire[7:0]practice_cmd,practice_len,practice_bpm;wire[95:0]practice_data;wire[159:0]practice_status;
    wire[1:0]practice_song,practice_beat;wire[19:0]practice_elapsed;
    wire practice_flash;wire[2:0]practice_feedback,practice_count;
    wire[15:0]practice_hits,practice_misses;wire[20:0]practice_guide,practice_expected;
    wire[20:0]practice_actual=ui_block?21'd0:matrix_touch_keys[27:7];
    wire ui_valid,ui_ready,ui_block;wire[7:0]ui_cmd,ui_selected_cmd;
    wire[15:0]ui_value,ui_edit_value;wire[1:0]ui_page;wire[2:0]ui_category,ui_item;
    wire[5:0]ui_note;wire[9:0]ui_x,ui_y;
    wire note_we;wire[5:0]note_index,note_query;wire signed[15:0]note_cents,note_read;
    wire[314:0]note_offsets;
    wire signed[15:0]ui_note_cents;
    wire[15:0]ui_display_value;
    wire[1:0]note_snapshot;
    wire[15:0]note_revision;
    reg remote_present,matrix_remote_present;
    always @(posedge clk)begin
      if(rst)begin remote_present<=0;matrix_remote_present<=0;end
      else begin remote_present<=|remote_gate;matrix_remote_present<=|matrix_remote;end
    end
    localparam EV=MATRIX32?10:4;
    wire [20:0] play_gate,remote_gate;
    wire expression_mode;
    reg auto_mode=0;
    reg song_sel=0;
    reg[37:0]full_song_gate=0;
    wire clk,ce,valid,fault,rst;
    wire [20:0] keys;
    wire signed [15:0] pcm;
    wire signed[15:0]dry_pcm;
    wire dry_valid,fx_overrun,rv_overrun,gesture_overrun;
    wire signed[15:0]delay_pcm;
    wire delay_valid,rv_enable,rv_active;
    wire[15:0]rv_wet,rv_current_wet;
    wire[1:0]rv_decay,rv_damping,rv_current_decay,rv_current_damping;
    wire fx_enable,fx_active;
    wire[13:0]fx_delay,fx_active_delay;
    wire[15:0]fx_feedback,fx_wet,fx_current_wet;
    short_delay u_fx(.clk(clk),.rst(rst),.in_valid(dry_valid),.in_pcm(dry_pcm),
        .enable(fx_enable),.delay_samples(fx_delay),.feedback(fx_feedback),.wet(fx_wet),
        .out_pcm(delay_pcm),.out_valid(delay_valid),.overrun(fx_overrun),
        .active(fx_active),.active_delay(fx_active_delay),.wet_current(fx_current_wet));
    room_reverb u_room(.clk(clk),.rst(rst),.in_valid(delay_valid),.in_pcm(delay_pcm),
        .enable(rv_enable),.wet(rv_wet),.out_pcm(pcm),.out_valid(valid),
        .busy(),.overrun(rv_overrun),.active(rv_active),.wet_current(rv_current_wet),
        .decay(rv_decay),.damping(rv_damping),.decay_current(rv_current_decay),.damping_current(rv_current_damping));
    wire signed[15:0]legacy_pcm,matrix_pcm;
    wire legacy_valid,matrix_valid,matrix_fault,legacy_fault;
    wire[1:0]matrix_layout;
    wire[34:0]matrix_remote,matrix_touch_keys,matrix_playing_keys,matrix_expr_keys;
    wire[279:0]matrix_touch_gain;
    wire[31:0]matrix_alloc_gate,matrix_gate,matrix_audible;
    wire[1023:0]matrix_alloc_fcw,matrix_pitch;
    wire[255:0]matrix_alloc_gain,matrix_gain;
    wire[191:0]matrix_note_ids;
wire[34:0]legacy_natural_keys;
    wire[34:0]recent_activity;wire[EV*6-1:0]expression_note_ids;reg[34:0]expression_activity;integer ai;
    always @*begin
        expression_activity=0;
        for(ai=0;ai<EV;ai=ai+1)if(matrix_audible[ai] && expression_note_ids[ai*6+:6]<35)
            expression_activity[expression_note_ids[ai*6+:6]]=1;
    end
assign legacy_natural_keys[0]=1'b0;
assign legacy_natural_keys[1]=1'b0;
assign legacy_natural_keys[2]=1'b0;
assign legacy_natural_keys[3]=1'b0;
assign legacy_natural_keys[4]=1'b0;
assign legacy_natural_keys[5]=1'b0;
assign legacy_natural_keys[6]=1'b0;
assign legacy_natural_keys[7]=play_gate[4];
assign legacy_natural_keys[8]=play_gate[5];
assign legacy_natural_keys[9]=play_gate[6];
assign legacy_natural_keys[10]=play_gate[0];
assign legacy_natural_keys[11]=play_gate[1];
assign legacy_natural_keys[12]=play_gate[2];
assign legacy_natural_keys[13]=play_gate[3];
assign legacy_natural_keys[14]=play_gate[11];
assign legacy_natural_keys[15]=play_gate[12];
assign legacy_natural_keys[16]=play_gate[13];
assign legacy_natural_keys[17]=play_gate[7];
assign legacy_natural_keys[18]=play_gate[8];
assign legacy_natural_keys[19]=play_gate[9];
assign legacy_natural_keys[20]=play_gate[10];
assign legacy_natural_keys[21]=play_gate[18];
assign legacy_natural_keys[22]=play_gate[19];
assign legacy_natural_keys[23]=play_gate[20];
assign legacy_natural_keys[24]=play_gate[14];
assign legacy_natural_keys[25]=play_gate[15];
assign legacy_natural_keys[26]=play_gate[16];
assign legacy_natural_keys[27]=play_gate[17];
assign legacy_natural_keys[28]=1'b0;
assign legacy_natural_keys[29]=1'b0;
assign legacy_natural_keys[30]=1'b0;
assign legacy_natural_keys[31]=1'b0;
assign legacy_natural_keys[32]=1'b0;
assign legacy_natural_keys[33]=1'b0;
assign legacy_natural_keys[34]=1'b0;
    wire[5:0]matrix_waiting;
    wire matrix_active=MATRIX32 && !TOUCH_CAPTURE; // Layout is reset to 1; only 1..3 are accepted.
    reg matrix_expression_active;
    always @(posedge clk)if(rst)matrix_expression_active<=0;else matrix_expression_active<=matrix_active && expression_mode && !matrix_remote_present && !practice_active;
    wire have_matrix_remote=matrix_remote_present;
    // Preselect local data independently of the remote-key reduction.
    // remote & (|remote) == remote: no reduction is needed on that data arm.
    wire[34:0]local_requests=(auto_mode && song_sel)?full_song_gate[34:0]:
        (auto_mode || remote_present)?legacy_natural_keys:matrix_touch_keys;
    wire allow_local=!have_matrix_remote && !expression_mode;
    wire[34:0]matrix_requests={35{matrix_active && !ui_block}} &
        (matrix_remote | ({35{allow_local}} & local_requests));
    wire[34:0]matrix_display=matrix_expression_active?matrix_expr_keys:matrix_active?matrix_playing_keys:35'd0;
    keyboard_led42 #(.SPLIT_GUIDE(TOUCH_MENU)) u_keyboard_led(.clk(clk),.rst(rst),.layout(matrix_layout),
        .keys(matrix_display),.practice(practice_active),.guide(practice_guide),.actual(practice_actual),.data(led_data),.sclk(led_clk),.lat(led_lat));
    function[5:0]pop32;input[31:0]bits;integer pb;begin pop32=0;for(pb=0;pb<32;pb=pb+1)pop32=pop32+bits[pb];end endfunction
    wire[5:0]matrix_count_tree[1:127];
    genvar mc;
    generate for(mc=0;mc<64;mc=mc+1)begin: COUNT_LEAF
      if(mc<35)assign matrix_count_tree[64+mc]={5'd0,matrix_display[mc]};
      else assign matrix_count_tree[64+mc]=6'd0;
    end
    for(mc=1;mc<64;mc=mc+1)begin: COUNT_SUM
      assign matrix_count_tree[mc]=matrix_count_tree[mc*2]+matrix_count_tree[mc*2+1];
    end endgenerate
    wire[5:0]matrix_voices=matrix_count_tree[1];
    reg[1:0]matrix_previous_layout=0;
    generate if(MATRIX32)begin: framed_audio_source
      sample_source_mux mux(.clk(clk),.rst(rst),.ce(ce),.select_matrix(1'b0),
        .legacy_pcm(legacy_pcm),.legacy_valid(legacy_valid),.matrix_pcm(matrix_pcm),.matrix_valid(matrix_valid),.pcm(dry_pcm),.valid(dry_valid));
    end else begin: direct_audio_source
      assign dry_pcm=legacy_pcm;assign dry_valid=legacy_valid;
    end endgenerate
    assign fault=legacy_fault | (MATRIX32 && matrix_fault) | fx_overrun | rv_overrun | gesture_overrun;
    // 蓝牙/串口链路的命令与遥测连线
    wire        set_timbre_w, set_volume_w, set_song_w, song_val_w;
    wire        cmd_play_w, cmd_pause_w, cmd_stop_w;
    wire [1:0]  timbre_val_w;
    wire [2:0]  volume_val_w;
    wire [7:0]  ble_cmd;
    wire [15:0] ble_bad;
    wire demo_enable;
    wire signed[15:0] demo_bend;
    wire[15:0] demo_a,demo_d,demo_s,demo_r;
    wire set_expression_w,expression_val_w;
    reg expression_enabled=0,expression_active_q=0,expression_chord_used=0;
    reg [2:0] expression_chord_release=0;
    wire key1_held,key2_held;
    reg [20:0] engine_gate=0;
    // 频谱遥测握手（跨到 HDMI 像素域）
    wire [4:0]  spec_idx_w;
    wire        spec_req_w, spec_ack_w;
    wire [7:0]  spec_data_w;
    reg [9:0] ref_div=0;
    reg [1:0] timbre;
    reg [2:0] volume;
    reg scope_toggle=0;
    reg [20:0] scope_keys=0;
    reg [7:0]  scope_amp=0;
    reg [15:0] scope_peak=0;
    reg [7:0]  scope_div=0;
    reg [15:0] por=16'hffff;
    // Register the reset reduction once instead of placing a 16-bit OR tree
    // ahead of every synth state/RAM-enable path. Hold counter at zero.
    reg reset_q=1'b1;
    always @(posedge clk)reset_q<=!audio_lock_sync[2] || (por!=0);
    assign rst=reset_q;
    wire key0_short,key0_long,key1_short,key1_long,key2_short,key2_long;
    reg paused=0;
    wire [20:0] song_gate_raw;
    wire [19:0] song_elapsed;
    // Progress in display pixels, computed once per audio clock in the audio
    // domain so the HDMI pixel path only sees a plain compare.
    reg [10:0] progress_px=0;
    wire [32:0] prog_scaled = song_sel ? (song_elapsed * 32'd411)
                                       : (song_elapsed * 32'd4369);
    // Keyboard and score player share the same gate inputs to the engine.
    // 暂停时不推进曲谱时钟，也不放音：run 拉低会把播放器复位，所以只掐 ce。
    // 掩码后必须再打一拍：paused 直连 21 个声部的门控会变成新的一条长组合路径
    // （实测 setup 负余量 0.088 ns），寄存一级多花 19 ns，对演奏毫无影响。
    reg  [20:0] song_gate_r = 21'd0;
    reg         song_ce_r   = 1'b0;
    wire [20:0] song_gate = song_gate_r;
    wire        song_ce   = song_ce_r;
    always @(posedge clk) begin
        song_gate_r <= paused ? 21'd0 : song_gate_raw;
        song_ce_r   <= paused ? 1'b0 : ce;
    end
    wire [20:0] touch_gate;
    wire [167:0] touch_vel;
    wire [83:0] touch_points;
    wire [127:0] touch_target, touch_fcw;
    wire [20:0] touch_notes;
    wire [20:0] patch_notes,patch_audio_gate;
    wire [167:0] patch_velocity,patch_audio_velocity;
    wire [79:0] patch_track_velocity;
    wire patch_done;
    wire [EV-1:0] expression_gate;
    reg [EV-1:0] expression_sampled_gate=0;
    wire [EV*32-1:0] expression_target,expression_fcw;
    wire[EV*6-1:0]expression_chromatic;
    wire[EV*32-1:0]expression_smoothed;
    assign expression_fcw=timbre[1]?expression_target:expression_smoothed;
    wire[EV*32-1:0]expression_base;
    wire[EV*21-1:0]expression_points;
    wire expression_done;
    wire [EV*8-1:0] expression_velocity;
    localparam DISPLAY_TOUCHES=TOUCH_PATCH ? 10 : 4;
    wire [DISPLAY_TOUCHES*21-1:0] display_points;
    generate if(TOUCH_MENU)begin: offline_practice
     practice_engine engine(.clk(clk),.rst(rst),.menu_block(ui_block),.actual(practice_actual),
      .cmd_valid(practice_valid),.cmd(practice_cmd),.cmd_len(practice_len),.cmd_data(practice_data),
      .status_changed(practice_changed),.status(practice_status),.active(practice_active),.paused(practice_paused),
      .finished(practice_finished),.song(practice_song),.bpm(practice_bpm),.elapsed(practice_elapsed),
      .beat(practice_beat),.beat_flash(practice_flash),.feedback(practice_feedback),.hits(practice_hits),.misses(practice_misses),
      .guide(practice_guide),.expected(practice_expected),.count_in(practice_count),.uploaded_ready(practice_ready));
    end else begin
     assign practice_changed=0;assign practice_status=0;assign practice_active=0;assign practice_paused=0;
     assign practice_finished=0;assign practice_song=0;assign practice_bpm=120;assign practice_elapsed=0;
     assign practice_beat=0;assign practice_flash=0;assign practice_feedback=0;assign practice_hits=0;assign practice_misses=0;
     assign practice_guide=0;assign practice_expected=0;assign practice_count=0;assign practice_ready=0;
    end endgenerate
    wire test_valid,test_changed;wire[1:0]test_selection,test_mode;
    wire[34:0]test_gate;wire[63:0]test_status;
    key_test_controller all_keys_test(.clk(clk),.rst(rst),.start(test_valid),.selection(test_selection),
     .mode(test_mode),.gate(test_gate),.status(test_status),.changed(test_changed));
    generate if(TOUCH_MENU)begin: local_controls
      touch_menu menu(.clk(clk),.rst(rst),.update(patch_done),.points(display_points),
       .cfg_ready(ui_ready),.cfg_valid(ui_valid),.cfg_cmd(ui_cmd),.cfg_value(ui_value),.cfg_note(),
       .page(ui_page),.category(ui_category),.item(ui_item),.note(ui_note),.blocked(ui_block),
       .a_n(demo_a),.d_n(demo_d),.s_lv(demo_s),.r_n(demo_r),.cursor_x(ui_x),.cursor_y(ui_y),
       .selected_cmd(ui_selected_cmd),.edit_value(ui_edit_value));
      natural35_note_tuning tuning(.clk(clk),.rst(rst),.we(note_we),.index(note_index),.cents(note_cents),
       .read_index(note_query),.read_cents(note_read),.offsets(note_offsets),.ui_index(ui_note),.ui_cents(ui_note_cents),.snapshot_action(note_snapshot),.revision(note_revision));
      menu_value values(.clk(clk),.rst(rst),.category(ui_category),.item(ui_item),.note(ui_note),
       .timbre(timbre),.layout(matrix_layout),.volume(volume),.expression(expression_enabled),.enabled(demo_enable),
       .a(demo_a),.d(demo_d),.s(demo_s),.r(demo_r),.bend(demo_bend),.note_cents(ui_note_cents),
       .fx_enable(fx_enable),.delay_n(fx_delay),.feedback(fx_feedback),.fx_wet(fx_wet),
       .rv_enable(rv_enable),.rv_wet(rv_wet),.decay(rv_decay),.damping(rv_damping),.test_mode(test_mode),.value(ui_display_value));
    end else begin
      assign ui_valid=0;assign ui_cmd=0;assign ui_value=0;assign ui_page=0;assign ui_category=0;assign ui_item=0;
      assign ui_note=14;assign ui_block=0;assign ui_x=0;assign ui_y=0;assign ui_selected_cmd=0;assign ui_edit_value=0;
      assign note_read=0;assign note_offsets=0;assign ui_note_cents=0;assign ui_display_value=0;assign note_revision=0;
    end endgenerate

    // Fixed-key performance uses the same physical voice and modal parameters
    // as the web keyboard. Legacy four-slot continuous FCWs remain isolated.
    wire touch_mode=(TOUCH_AUDIO || (!TOUCH_PATCH && timbre==2'd3)) && !auto_mode && !remote_present;
    assign expression_mode=TOUCH_AUDIO && TOUCH_PATCH && expression_enabled && touch_mode && !ui_block && !practice_active;
    reg touch_active_q=0;
    reg owner_changed_q=0;
    reg [20:0] touch_gate_r=0;
    reg [4:0] pitch_idx=21;
    reg [31:0] base_fcw [0:20];
    initial $readmemh("rom/notes.hex",base_fcw);
    wire [31:0] live_fcw=expression_active_q && pitch_idx<EV ? expression_fcw[pitch_idx*32 +: 32] :
        !TOUCH_AUDIO && touch_active_q && pitch_idx<4 ? touch_fcw[pitch_idx*32 +: 32] : base_fcw[pitch_idx];
    assign play_gate = engine_gate;
    wire [20:0] all_keys = keys | song_gate | remote_gate | (touch_active_q ? (TOUCH_AUDIO ? patch_audio_gate : touch_notes) : 21'd0);
    // Existing strike_gain latches this relative touch intensity at note-on.
    // Remote/autoplay retain unity; capacitance is not calibrated physical force.
    wire [167:0] key_vel = touch_active_q
        ? (TOUCH_AUDIO ? (expression_active_q ? {{(21-EV){8'd128}},expression_velocity} :
            (TOUCH_VELOCITY ? patch_audio_velocity : {21{8'd128}})) : touch_vel)
        : {21{8'd128}};
    wire [15:0] pcm_abs = pcm[15] ? (~pcm + 1'b1) : pcm;
    always @(posedge clk) begin
        // A source handoff holds gates low across one complete audio sample.
        // The first four FCWs are restored before the new source can trigger.
        engine_gate <= (rst || owner_changed_q || touch_active_q!=touch_mode || expression_active_q!=expression_mode)
                     ? 21'd0 : (song_gate | remote_gate | touch_gate_r);
    end
    integer tp;
    always @(posedge clk) begin
        if(rst) begin pitch_idx<=21;touch_gate_r<=0;touch_active_q<=0;owner_changed_q<=0;expression_active_q<=0;expression_sampled_gate<=0;end
        else begin
            if(ce) begin
                pitch_idx<=0;touch_active_q<=touch_mode;
                expression_active_q<=expression_mode;
                expression_sampled_gate<=expression_gate;
                owner_changed_q<=(touch_mode!=touch_active_q) || (expression_mode!=expression_active_q);
            end
            else if(pitch_idx<21) pitch_idx<=pitch_idx+1'b1;
            if(!touch_mode || !touch_active_q) touch_gate_r<=0;
            else if(expression_active_q)begin
                // Match the gate sampled by the smoother on CE: a mapper
                // completion just after CE must wait for its first FCW load.
                if(pitch_idx==EV)touch_gate_r<={{(21-EV){1'b0}},expression_gate & expression_sampled_gate};
            end
            else if(TOUCH_AUDIO) touch_gate_r<=patch_audio_gate;
            else if(pitch_idx==20) begin
                for(tp=0;tp<4;tp=tp+1)
                    touch_gate_r[tp]<=touch_gate[tp] && touch_fcw[tp*32 +: 32]!=0;
            end
        end
    end
    generate if(!TOUCH_AUDIO)begin: legacy_glide
        touch_glide u_touch_glide(.clk(clk),.rst(rst),.ce(ce),.gate(touch_gate[3:0]),
            .target(touch_target),.fcw(touch_fcw));
    end else begin: fixed_key_pitch
        assign touch_fcw=0;
    end endgenerate
    wire[209:0] layout_points,screen_points;
    wire[79:0] layout_velocity;
    wire layout_done;
    wire layout_changed=matrix_layout!=matrix_previous_layout;
    natural35_layout_adapter u_layout(.clk(clk),.rst(rst),.layout(matrix_layout),
        .update(patch_done),.points(display_points),.velocity(patch_track_velocity),
        .mapped(layout_points),.screen(screen_points),.gains(layout_velocity),.done(layout_done));
    generate if(TOUCH_AUDIO && TOUCH_PATCH)begin: continuous_touch
      if(MATRIX32)begin: stable_mapping
        natural35_expression #(.VOICES(EV)) mapper(.clk(clk),.rst(rst || layout_changed || ui_block),.enable(expression_mode),.ce(ce),.update(layout_done),
            .points(layout_points),.track_velocity(layout_velocity),.gate(expression_gate),
            .target(expression_target),.velocity(expression_velocity),.busy(),.done(expression_done),.overrun(),
            .layout(matrix_active?2'd1:2'd0),.display_keys(matrix_expr_keys),.voice_notes(expression_note_ids),
            .voice_points(expression_points),.stepped(timbre[1]),.chromatic_notes(expression_chromatic));
        organ_rub #(.VOICES(EV)) gesture(.clk(clk),.rst(rst || layout_changed || ui_block),.ce(ce),
            .enable(matrix_expression_active && timbre==1),.update(expression_done),
            .gate(expression_gate),.points(expression_points),.target(expression_target),
            .base(expression_base),.overrun(gesture_overrun));
      end else begin: original_mapping
        touch_expression mapper(.clk(clk),.rst(rst),.enable(expression_mode),.ce(ce),.update(patch_done),
            .points(display_points),.track_velocity(patch_track_velocity),.gate(expression_gate),
            .target(expression_target),.velocity(expression_velocity),.busy(),.done(),.overrun());
        assign matrix_expr_keys=0;assign expression_note_ids=0;
        assign expression_base=expression_target;
        assign expression_chromatic=0;
        assign expression_points=0;assign expression_done=0;assign gesture_overrun=0;
      end
        touch_glide #(.VOICES(EV)) smoothing(.clk(clk),.rst(rst),.ce(ce),.gate(expression_gate),
            .target(expression_base),.fcw(expression_smoothed));
    end else begin: no_continuous_touch
        assign expression_gate=0;assign expression_target=0;assign expression_smoothed=0;assign expression_chromatic=0;
        assign expression_velocity={EV{8'd128}};
        assign matrix_expr_keys=0;assign expression_note_ids=0;
        assign expression_base=0;
        assign expression_points=0;assign expression_done=0;assign gesture_overrun=0;
    end endgenerate
    generate if(MATRIX32)begin: matrix_performance
        natural35_keymap keymap(.clk(clk),.rst(rst || layout_changed || ui_block),.layout(matrix_active?2'd1:2'd0),.update(layout_done),
            .points(layout_points),.velocity(layout_velocity),.keys(matrix_touch_keys),.gains(matrix_touch_gain),.done());
        assign matrix_alloc_gate=0;assign matrix_alloc_fcw=0;assign matrix_alloc_gain=0;
        assign matrix_note_ids=0;assign matrix_waiting=0;assign matrix_playing_keys=test_mode!=0?test_gate:matrix_requests;
        assign matrix_gate=matrix_active?(matrix_expression_active?{{(32-EV){1'b0}},expression_gate & expression_sampled_gate}:matrix_alloc_gate):32'd0;
        assign matrix_pitch=matrix_expression_active?{{((32-EV)*32){1'b0}},expression_fcw}:matrix_alloc_fcw;
        assign matrix_gain=matrix_expression_active?{{(32-EV){8'd128}},expression_velocity}:matrix_alloc_gain;
        // Continuous pitch uses the same voice ROM, ADSR and mixer as fixed keys.
        // The first four voice slots receive the four existing legato FCWs.
        assign matrix_pcm=0;assign matrix_valid=0;assign matrix_fault=0;
        assign matrix_audible=matrix_expression_active?{{(32-EV){1'b0}},recent_activity[EV-1:0]}:32'd0;
    end else begin: no_matrix
        assign matrix_touch_keys=0;assign matrix_touch_gain=0;assign matrix_playing_keys=0;
        assign matrix_alloc_gate=0;assign matrix_alloc_fcw=0;assign matrix_alloc_gain=0;
        assign matrix_gate=0;assign matrix_pitch=0;assign matrix_gain=0;assign matrix_waiting=0;
        assign matrix_pcm=0;assign matrix_valid=0;assign matrix_fault=0;assign matrix_audible=0;
        assign matrix_note_ids=0;
    end endgenerate

    wire [5:0] output_db;
    natural35_peak_meter u_output_meter(.clk(clk),.rst(rst),.valid(valid),.pcm(pcm),.level(output_db));
    // 16-bit sample magnitude -> 8-bit display level, saturating at 255.
    function [7:0] peak_level;
        input [15:0] mag;
        begin
            if(mag >= 16'd1020) peak_level = 8'hFF;   // Display only: 255 * 4
            else peak_level = mag[9:2];
        end
    endfunction

    // Use the existing 50 MHz board crystal for musical pitch, rather than
    // the uncalibrated on-chip OSC. 50 * 21 / 20 = 52.5 MHz: all sample
    // counts, ROM frequencies and I2S divisions retain their nominal values.
    wire audio_pll_lock;
    Gowin_PLL_HDMI #(.MDIV(21),.ODIV0(20),.OUTPUT1_ENABLE("FALSE")) u_audio_pll(
        .clkin(hdmi_clk),.clkout0(clk),.clkout1(),.lock(audio_pll_lock));
    reg [2:0] audio_lock_sync=0;
    always @(posedge clk or negedge audio_pll_lock)
        if(!audio_pll_lock) audio_lock_sync<=0;
        else audio_lock_sync<={audio_lock_sync[1:0],1'b1};
    // Short press keeps the previous function, holding a key for one second
    // switches mode (KEY0) or song (KEY1/KEY2 while playing).
    key_long #(.CLK_HZ(52500000),.LONG_MS(1000)) u_key0(
        .clk(clk),.rst(rst),.key_n(key0_n),.level(),.press(key0_short),.long_press(key0_long));
    key_long #(.CLK_HZ(52500000),.LONG_MS(1000)) u_key1(
        .clk(clk),.rst(rst),.key_n(key1_n),.level(key1_held),.press(key1_short),.long_press(key1_long));
    key_long #(.CLK_HZ(52500000),.LONG_MS(1000)) u_key2(
        .clk(clk),.rst(rst),.key_n(key2_n),.level(key2_held),.press(key2_short),.long_press(key2_long));

    // Offline score players: song 0 = little star, song 1 = normal no more.
    wire[37:0]full_song_raw;
    always @(posedge clk)full_song_gate<=(rst || paused || !auto_mode || !song_sel)?38'd0:full_song_raw;
    wire [20:0] gate_s0,gate_s1;
    wire [19:0] el_s0,el_s1;
    wire done_s0,done_s1;
    song_player #(.DEPTH(64),.FILE("rom/song_little_star.hex")) u_song0(
        .clk(clk),.rst(rst),.ce(song_ce),.run(auto_mode && !song_sel),
        .gate(gate_s0),.elapsed_ms(el_s0),.done(done_s0));
    natural35_score_player #(.EVENTS(2019),.DEPTH(2048)) u_song1(
        .clk(clk),.rst(rst),.ce(song_ce),.run(auto_mode && song_sel),
        .gate(full_song_raw),.elapsed_ms(el_s1),.done(done_s1));
    assign gate_s1[4]=full_song_raw[7];
    assign gate_s1[5]=full_song_raw[8];
    assign gate_s1[6]=full_song_raw[9];
    assign gate_s1[0]=full_song_raw[10];
    assign gate_s1[1]=full_song_raw[11];
    assign gate_s1[2]=full_song_raw[12];
    assign gate_s1[3]=full_song_raw[13];
    assign gate_s1[11]=full_song_raw[14];
    assign gate_s1[12]=full_song_raw[15];
    assign gate_s1[13]=full_song_raw[16];
    assign gate_s1[7]=full_song_raw[17];
    assign gate_s1[8]=full_song_raw[18];
    assign gate_s1[9]=full_song_raw[19];
    assign gate_s1[10]=full_song_raw[20];
    assign gate_s1[18]=full_song_raw[21];
    assign gate_s1[19]=full_song_raw[22];
    assign gate_s1[20]=full_song_raw[23];
    assign gate_s1[14]=full_song_raw[24];
    assign gate_s1[15]=full_song_raw[25];
    assign gate_s1[16]=full_song_raw[26];
    assign gate_s1[17]=full_song_raw[27];
    assign song_gate_raw = song_sel ? gate_s1 : gate_s0;
    assign song_elapsed = song_sel ? el_s1 : el_s0;
    always @(posedge clk) begin
        if(!audio_lock_sync[2]) por<=16'hffff;
        else if(por!=0) por<=por-1'b1;
        if(rst) begin
            matrix_previous_layout<=0;
            expression_enabled<=0;expression_chord_used<=0;expression_chord_release<=0;
            timbre<=3; volume<=3'd5; ref_div<=0; auto_mode<=0; song_sel<=0; paused<=0;
            scope_keys<=0; scope_amp<=0; scope_peak<=0; scope_toggle<=0; scope_div<=0;
        end
        else begin
            matrix_previous_layout<=matrix_layout;
            if(MATRIX32 && matrix_layout!=matrix_previous_layout && matrix_layout!=0)begin
                auto_mode<=0;paused<=0;expression_enabled<=0;
            end
            if(key1_held || key2_held)expression_chord_release<=0;
            else if(expression_chord_used)begin
                if(expression_chord_release==3)expression_chord_used<=0;
                else expression_chord_release<=expression_chord_release+1'b1;
            end
            if(TOUCH_AUDIO && TOUCH_PATCH && !auto_mode && !expression_chord_used && ((key1_long && key2_held) || (key2_long && key1_held)))begin
                expression_chord_used<=1;expression_enabled<=~expression_enabled;
            end
            // Short presses keep the old behaviour.
            if(key0_short) timbre<=timbre+1'b1;
            if(key1_short && !expression_chord_used && volume!=0) volume<=volume-1'b1;
            else if(key2_short && !expression_chord_used && volume!=7) volume<=volume+1'b1;
            // Long presses: KEY0 toggles solo/auto, KEY1/KEY2 pick the song.
            if(key0_long) begin auto_mode<=~auto_mode; paused<=1'b0; end
            if(auto_mode) begin
                if(key1_long) song_sel<=~song_sel;
                if(key2_long) song_sel<=~song_sel;
                // Returning to solo when the score runs out keeps the keyboard live.
                if(song_sel ? done_s1 : done_s0) auto_mode<=1'b0;
            end
            // 链路命令优先级高于按键，网页端和面板最终落到同一组状态里。
            if(set_timbre_w) timbre<=timbre_val_w;
            if(set_volume_w) volume<=volume_val_w;
            if(set_expression_w)begin
                expression_enabled<=expression_val_w;
            end
            if(set_song_w)   song_sel<=song_val_w;
            if(cmd_play_w)   begin auto_mode<=1'b1; paused<=1'b0; end
            if(cmd_pause_w)  paused<=1'b1;
            if(cmd_stop_w)   begin auto_mode<=1'b0; paused<=1'b0; end
            progress_px <= prog_scaled[26:16];      // x1280/total, >>16
            ref_div<=ref_div+1'b1;
            // One display update every 128 audio samples (~2.7 ms at 48 kHz).
            if(valid) begin
                if(scope_div==8'd127) begin
                    scope_keys <= all_keys;
                    // Display-only 8x sensitivity relative to v29; saturate
                    // before narrowing. PCM, audio gain and sample timing
                    // are unchanged. Keep the 128-sample peak window.
                    scope_amp  <= (scope_peak > pcm_abs) ? peak_level(scope_peak)
                                                         : peak_level(pcm_abs);
                    scope_peak <= pcm_abs;
                    scope_toggle <= ~scope_toggle;
                    scope_div <= 8'd0;
                end else begin
                    if(pcm_abs > scope_peak) scope_peak <= pcm_abs;
                    scope_div <= scope_div + 1'b1;
                end
            end
        end
    end
    // Cut menu/source arbitration before the high-fanout voice controls.
    // One fabric clock (19 ns); the audio sample schedule is unchanged.
    wire[34:0]core_gate_next=test_mode!=0?test_gate:ui_block?35'd0:practice_active?matrix_touch_keys:matrix_expression_active?
        {{(35-EV){1'b0}},expression_gate & expression_sampled_gate}:matrix_requests;
    wire[2:0]extra_gate_next=(ui_block || practice_active || test_mode!=0)?3'd0:full_song_gate[37:35];
    (* syn_preserve=1 *) reg[34:0]core_gate_q;
    (* syn_preserve=1 *) reg[2:0]extra_gate_q;
    always @(posedge clk)begin
        if(rst)begin core_gate_q<=0;extra_gate_q<=0;end
        else begin core_gate_q<=core_gate_next;extra_gate_q<=extra_gate_next;end
    end
    natural35_audio_core #(.NOTE_TUNING(TOUCH_MENU),.CLK_HZ(52500000),.PT_MODE(1),.NOTES("rom/natural35_fcw.hex"),.VEL_EN(1),.WAVE_COMPACT(TOUCH_AUDIO),
        .GAIN(GAIN),.SHIFT(SHIFT),.DB_N(DB_N),.FCW_WRITABLE(0),.PIANO_FIXED_FCW(TOUCH_AUDIO),.TX_OVERRIDE(1),.EXPR_VOICES(EV),.EXPRESSION(MATRIX32),
        .A_N(A_N),.D_N(D_N),.S_LV(S_LV),.R_N(R_N)) u_core(
        .clk(clk),.rst(rst),.key_in(3'b111),.timbre(timbre),.volume(volume),.test_en(1'b0),
        .note_offsets(note_offsets),.note_revision(note_revision),.extra_gate(TOUCH_MENU?extra_gate_q:extra_gate_next),.ext_gate(TOUCH_MENU?core_gate_q:core_gate_next),
        .key_vel(matrix_expression_active?{{(35-EV){8'd128}},expression_velocity}:
            (test_mode!=0 || matrix_remote_present || auto_mode || remote_present)?{35{8'd128}}:matrix_touch_gain),
        .expression_active(matrix_expression_active),.expression_fcw(expression_fcw),.expression_notes(expression_note_ids),.expression_chromatic(expression_chromatic),
        .pitch_bend(demo_enable && timbre<2 ? demo_bend : 16'sd0),
        .demo_enable(demo_enable),.demo_a(demo_a),.demo_d(demo_d),.demo_s(demo_s),.demo_r(demo_r),
        .cfg_we(pitch_idx<(TOUCH_AUDIO ? 4 : 21)),.cfg_idx(pitch_idx),.cfg_fcw(live_fcw),
        .shld(),.key_clk(),.bclk(hp_bclk),.lrck(hp_ws),.sd(hp_sd),
        .mclk(),.keys(keys),.pcm(legacy_pcm),.valid(legacy_valid),.ce(ce),.fault(legacy_fault),
        .tx_override(1'b1),.tx_pcm(pcm),.tx_valid(valid),.recent_activity(recent_activity));
    wire [863:0] touch_delta;
    wire [1943:0] touch_raw_debug;
    wire [83:0] touch_raw_points;
    wire touch_update;
    wire [107:0] touch_oor;
    wire [8:0] touch_ready, touch_fault, touch_fresh;
    wire [17:0] touch_reason;
    genvar bus;
    generate for(bus=0;bus<3;bus=bus+1) begin: touch_bus
        mpr121_bus_scan #(.BUS_HZ(200000),.RAW_DEBUG(TOUCH_CAPTURE || TOUCH_PATCH),
            .TOUCH_THRESHOLD(TOUCH_FILM ? 7 : 12),
            .RELEASE_THRESHOLD(TOUCH_FILM ? 4 : 6)) scanner(
            .clk(clk),.rst(rst),.scl(touch_scl[bus]),.sda(touch_sda[bus]),
            .delta(touch_delta[bus*288 +: 288]),.oor(touch_oor[bus*36 +: 36]),
            .ready(touch_ready[bus*3 +: 3]),.fault(touch_fault[bus*3 +: 3]),
            .reason(touch_reason[bus*6 +: 6]),.fresh(touch_fresh[bus*3 +: 3]),
            .raw_debug(touch_raw_debug[bus*648 +: 648]));
    end endgenerate
    generate if(!TOUCH_AUDIO)begin: legacy_mapper
    touch_piano #(.ON_TH(TOUCH_ON),.OFF_TH(TOUCH_OFF),.NOISE(TOUCH_NOISE),
        .XY_SHIFT(TOUCH_XY_SHIFT),.XY_DEAD(TOUCH_XY_DEAD),.XY_FAST(TOUCH_XY_FAST),
        .XY_LOCK(TOUCH_XY_LOCK),.XY_CONFIRM(TOUCH_XY_CONFIRM),
        .XY_STILL(TOUCH_XY_STILL),.XY_STILL_DEAD(TOUCH_XY_STILL_DEAD),
        .XY_WEAK(TOUCH_XY_WEAK),.XY_WEAK_SUM(TOUCH_XY_WEAK_SUM)) u_touch_piano(
        .clk(clk),.rst(rst),.enable(1'b1),
        .delta(touch_delta),.oor(touch_oor),.ready(touch_ready),.fault(touch_fault),
        .fresh(touch_fresh),.gate(touch_gate),.velocity(touch_vel),.selected(),.update(touch_update),
        .points(touch_points),.target(touch_target),.note_mask(touch_notes),.debug_raw_points(touch_raw_points));
    end else begin: no_legacy_mapper
        assign touch_gate=0;assign touch_vel=0;assign touch_points=0;
        assign touch_target=0;assign touch_notes=0;assign touch_raw_points=0;assign touch_update=0;
    end endgenerate
    wire [8:0] patch_calibrated;
    wire [2:0] patch_error;
    generate if(TOUCH_PATCH)begin: patch_visual
        touch_patch_frontend #(.FILM(TOUCH_FILM),.PIPELINED_READ(TOUCH_AUDIO),.VELOCITY_EN(TOUCH_AUDIO && TOUCH_VELOCITY)) frontend(.clk(clk),.rst(rst),.raw(touch_raw_debug),
            .ready(touch_ready),.fault(touch_fault),.fresh(touch_fresh),.oor(touch_oor),
            .calibrated(patch_calibrated),.error(patch_error),.points(display_points),
            .strength(),.owners(),.notes(patch_notes),.done(patch_done),.velocity(patch_velocity),.track_velocity(patch_track_velocity));
    end else begin: legacy_visual
        assign display_points=touch_points;
        assign patch_calibrated=9'd0;
        assign patch_error=3'd0;
        assign patch_notes=0;
        assign patch_velocity={21{8'd128}};
        assign patch_track_velocity={10{8'd128}};assign patch_done=0;
    end endgenerate
    // Geometry order C3 D3 E3 F3 G3 A3 B3; engine order follows the old
    // physical scan wiring. Each key keeps its own existing voice parameters.
    generate for(bus=0;bus<3;bus=bus+1)begin: patch_key_order
        assign patch_audio_gate[bus*7 +: 7]={patch_notes[bus*7+2:bus*7],patch_notes[bus*7+6:bus*7+3]};
        assign patch_audio_velocity[bus*56 +: 56]={patch_velocity[bus*56 +: 24],patch_velocity[bus*56+24 +: 32]};
    end endgenerate
    natural35_scope_hdmi #(.MENU_EN(TOUCH_MENU),.MAX_TOUCH(DISPLAY_TOUCHES),.MATRIX_EN(MATRIX32)) u_scope(
        .practice_data({practice_status,practice_count,practice_flash,practice_expected,practice_actual}),
        .ui_data({demo_r,demo_s,demo_d,demo_a,ui_y,ui_x,(ui_category==6?(ui_item==0?{14'd0,practice_song}:{8'd0,practice_bpm}):ui_display_value),ui_note,ui_item,ui_category,ui_page}),
        .touch_clk(clk),.touch_rst(rst),
        .touch_data({touch_reason,touch_fault,touch_ready,touch_oor,touch_delta}),
        .touch_points(screen_points),
        .touch_status({patch_error,patch_calibrated}),
        .matrix_layout(matrix_active?matrix_layout:2'd0),.matrix_keys(matrix_display),.sounding_keys(matrix_expression_active?expression_activity:recent_activity),
        .hdmi_clk(hdmi_clk),
        .ext_rst(~rst),
        .keys(scope_keys),
        .amp(scope_amp),.output_db(output_db),
        .sample_toggle(scope_toggle),
        .audio_pcm(pcm),.audio_valid(valid),
        .timbre(timbre),
        .auto_mode(auto_mode),
        .song_sel(song_sel),
        .elapsed_ms(song_elapsed),
        .total_ms(song_sel ? 20'd204060 : 20'd19200),
        .progress_px(progress_px),
        .spec_idx_i(spec_idx_w),
        .spec_req_i(spec_req_w),
        .spec_data_o(spec_data_w),
        .spec_ack_o(spec_ack_w),
        .tmds_clk_n_0(tmds_clk_n_0),
        .tmds_clk_p_0(tmds_clk_p_0),
        .tmds_d_n_0(tmds_d_n_0),
        .tmds_d_p_0(tmds_d_p_0)
    );
    assign pa_n=rst;
    assign dbg_key=|all_keys;
    assign dbg_err=fault;
    assign dbg_ref=ref_div[9];
    assign dbg_lock=audio_lock_sync[2];
    assign dbg_rst=rst;
    // External DAC on J13. The onboard PT8211 takes a left-justified (MSB on
    // the WS edge) stream, but PCM5102A-class parts default to standard
    // Philips I2S, so drive the header from a second transmitter in that
    // format, together with 52.5 MHz / 4 = 13.125 MHz = 256 x 51.27 kHz MCLK.
    // See constraints/neo31005.cst for the pin map.
    wire ext_bclk, ext_lrck, ext_sd, ext_mclk, ext_ce;
    i2s_tx u_ext_i2s(
        .clk(clk), .rst(rst), .pcm(pcm), .valid(valid), .ce(ext_ce),
        .bclk(ext_bclk), .lrck(ext_lrck), .sd(ext_sd), .mclk(ext_mclk),
        .underrun(), .overrun()
    );
    assign ext_i2s_bclk = ext_bclk;
    assign ext_i2s_lrck = ext_lrck;
    assign ext_i2s_din  = ext_sd;
    assign ext_i2s_mclk = ext_mclk;
    // 1 = DVI/HDMI TX, 0 = RX (Tang Mega NEO Dock schematic note).
    assign dvi_dir_sel=1'b1;

    // 蓝牙串口链路：ATK-BLE02 默认 115200 8N1 透传，帧格式见 src/uart/ble_link.v。
    // 接在 J13 上，TX/RX 与模块的 RXD/TXD 交叉对接。
    generate if(TOUCH_CAPTURE) begin: capture_link
        assign {set_timbre_w,set_volume_w,set_song_w,song_val_w,cmd_play_w,cmd_pause_w,cmd_stop_w}=0;
        assign timbre_val_w=0;
        assign practice_valid=0;assign practice_cmd=0;assign practice_len=0;assign practice_data=0;
        assign volume_val_w=0;
        assign remote_gate=0;
        assign set_expression_w=0;assign expression_val_w=0;
        assign matrix_layout=0;assign matrix_remote=0;
        assign demo_enable=0;assign demo_bend=0;
        assign fx_enable=0;assign fx_delay=5127;assign fx_feedback=8192;assign fx_wet=8192;
        assign rv_enable=0;assign rv_wet=8192;
        assign rv_decay=2;assign rv_damping=1;
        assign demo_a=0;assign demo_d=0;assign demo_s=0;assign demo_r=0;
        assign spec_idx_w=0;
        assign spec_req_w=0;
        assign ble_cmd=0;
        assign ble_bad=0;
        touch_capture_uart u_capture(.clk(clk),.rst(rst),.rx(uart_rx_pin),.tx(uart_tx_pin),
            .raw(touch_raw_debug),.oor(touch_oor),.ready(touch_ready),.fault(touch_fault),
            .reason(touch_reason),.fresh(touch_fresh),.points(touch_points),
            .raw_points(touch_raw_points),.notes(touch_notes),.mapping_update(touch_update));
    end else begin: performance_link
    natural35_ble_link #(.PRACTICE_EN(TOUCH_MENU),.LIVE_TOOLS(TOUCH_MENU),.LOCAL_UI(TOUCH_MENU),.CLK_HZ(52500000), .BAUD(115200),.EXPRESSION_EN(TOUCH_AUDIO && TOUCH_PATCH),.PHYSICAL_SEMITONES(TOUCH_AUDIO && TOUCH_PATCH && MATRIX32),.MATRIX_EN(MATRIX32),.SPLIT_MATRIX_TELEMETRY(1),.FX_EN(1),.REVERB_EN(1)) u_ble(
        .practice_valid(practice_valid),.practice_cmd(practice_cmd),.practice_len(practice_len),.practice_data(practice_data),
        .test_valid(test_valid),.test_selection(test_selection),.test_changed(test_changed),.test_status(test_status),.live_pcm(pcm),.live_valid(valid),
        .practice_changed(practice_changed),.practice_status(practice_status),
        .local_valid(ui_valid),.local_ready(ui_ready),.local_cmd(ui_cmd),.local_value(ui_value),.local_note(ui_note),
        .note_we(note_we),.note_index(note_index),.note_cents(note_cents),.note_query(note_query),.note_read(note_read),.note_snapshot(note_snapshot),
        .menu_page(ui_page),.menu_category(ui_category),.menu_item(ui_item),.menu_note(ui_note),
        .rv_enable(rv_enable),.rv_wet(rv_wet),.stat_rv_active(rv_active),
        .rv_decay(rv_decay),.rv_damping(rv_damping),.stat_rv_decay(rv_current_decay),.stat_rv_damping(rv_current_damping),
        .stat_rv_wet(rv_current_wet),.stat_rv_overrun(rv_overrun),
        .fx_enable(fx_enable),.fx_delay(fx_delay),.fx_feedback(fx_feedback),.fx_wet(fx_wet),
        .stat_fx_active(fx_active),.stat_fx_delay(fx_active_delay),.stat_fx_wet(fx_current_wet),.stat_fx_overrun(fx_overrun),
        .clk(clk), .rst(rst),
        .uart_rx_i(uart_rx_pin), .uart_tx_o(uart_tx_pin),
        .set_timbre(set_timbre_w), .timbre_val(timbre_val_w),
        .set_volume(set_volume_w), .volume_val(volume_val_w),
        .cmd_play(cmd_play_w), .cmd_pause(cmd_pause_w), .cmd_stop(cmd_stop_w),
        .set_song(set_song_w), .song_val(song_val_w),
        .remote_gate(remote_gate),
        .demo_enable(demo_enable),.demo_bend(demo_bend),
        .demo_a(demo_a),.demo_d(demo_d),.demo_s(demo_s),.demo_r(demo_r),
        .stat_timbre(timbre), .stat_volume(volume),
        .stat_auto(auto_mode), .stat_paused(paused), .stat_song(song_sel),
        .stat_keys(all_keys), .stat_elapsed(song_elapsed),
        .spec_idx(spec_idx_w), .spec_req(spec_req_w),
        .spec_ack(spec_ack_w), .spec_data(spec_data_w),
        .dbg_cmd(ble_cmd), .dbg_bad_frames(ble_bad),
        .set_expression(set_expression_w),.expression_val(expression_val_w),
        .stat_expression(expression_enabled),.stat_expression_active(matrix_active?matrix_expression_active:expression_mode),
        .matrix_layout(matrix_layout),.matrix_remote(matrix_remote),.stat_matrix_layout(matrix_layout),
        .stat_matrix_active(matrix_active),.stat_matrix_keys(matrix_display),
        .stat_matrix_playing(matrix_playing_keys),.stat_matrix_expression_keys(matrix_expr_keys),
        .stat_matrix_voices(matrix_voices),.stat_matrix_waiting(matrix_waiting)
    );
    end endgenerate
endmodule
