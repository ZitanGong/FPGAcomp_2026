// Three MPR121s (0x5a..0x5c), one physical bus. No dependency on UART/STM32.
module mpr121_bus_scan #(
    parameter CLK_HZ=52500000, BUS_HZ=100000,
    parameter BOOT_N=5250000, RESET_N=105000, SETTLE_N=1050000,
    parameter RETRY_N=5250000,
    // A full snapshot refreshes all baselines and checks ECR. Stagger it across
    // the three chips instead of putting every maintenance read in one round.
    parameter FAST_READ=1, REFRESH_POLLS=4, BASE_MAX_N=CLK_HZ/20,
    parameter RAW_DEBUG=0,
    parameter [7:0] TOUCH_THRESHOLD=12, RELEASE_THRESHOLD=6
)(
    input clk, input rst, inout scl, inout sda,
    output reg [287:0] delta,
    output reg [35:0] oor,
    output reg [2:0] ready, output reg [2:0] fault,
    // Per chip: 0=healthy/init, 1=transport, 2=configuration, 3=confirmed OVCF.
    output reg [5:0] reason,
    output reg [2:0] fresh,
    // Validated samples only; baseline bytes are exactly those used for delta.
    // No additional I2C reads. Optimized away in normal builds.
    output reg [647:0] raw_debug
);
    localparam BOOT=0, SELECT=1, ISSUE=2, WAIT=3, DELAY=4,
               PROCESS=5, COMMIT=6, NEXT=7, VALIDATE=8;
    reg [3:0] state, after_delay;
    reg [31:0] delay_n;
    reg [31:0] retry [0:2];
    reg [2:0] configured;
    reg [2:0] baseline_valid;
    reg [95:0] baseline_cache [0:2];
    reg [31:0] baseline_age [0:2];
    reg [7:0] refresh_phase;
    reg full_read;
    reg [1:0] failures [0:2];
    reg [1:0] chip;
    reg [5:0] step;
    reg [3:0] electrode;
    reg [7:0] buf_data [0:41];
    reg [95:0] chip_delta;
    reg [215:0] chip_raw;
    reg bad_data, all_zero;
    reg go, rd;
    reg [7:0] reg_addr, wr_data;
    wire busy, done, err, rx_v;
    wire [5:0] rx_idx;
    wire [7:0] rx_data;
    wire [6:0] addr=7'h5a+chip;
    i2c_reg #(.CLK_HZ(CLK_HZ),.BUS_HZ(BUS_HZ),.WAIT_N(CLK_HZ/100)) master(
        .clk(clk),.rst(rst),.go(go),.rd(rd),.addr(addr),
        .reg_addr(reg_addr),.wr_data(wr_data),
        .rd_len(step==45 ? (full_read ? 6'd42 : 6'd28) : 6'd1),
        .scl(scl),.sda(sda),.busy(busy),.done(done),.err(err),
        .rx_v(rx_v),.rx_idx(rx_idx),.rx_data(rx_data));

    // Analog filter/charge settings match the working STM32 firmware.
    // The touch state also selects the chip baseline filter. Film thresholds
    // must match weak touches even though the FPGA uses raw analog samples.
    function [15:0] config_word;
        input [5:0] n;
        begin
            case(n)
                0:config_word=16'h8063; 1:config_word=16'h5e00;
                2:config_word=16'h2b01; 3:config_word=16'h2c01;
                4:config_word=16'h2d00; 5:config_word=16'h2e00;
                6:config_word=16'h2f01; 7:config_word=16'h3001;
                8:config_word=16'h31ff; 9:config_word=16'h3202;
                10:config_word=16'h3300; 11:config_word=16'h3400;
                12:config_word=16'h3501; 13:config_word=16'h3601;
                14:config_word=16'h37ff; 15:config_word=16'h3802;
                40:config_word=16'h5b00;
                41:config_word=16'h5c10;
                42:config_word=16'h5d20;
                43:config_word=16'h5e8f;
                default:config_word={8'h41+(n-6'd16),n[0] ? RELEASE_THRESHOLD : TOUCH_THRESHOLD};
            endcase
        end
    endfunction
    wire [15:0] cfg=config_word(step);
    wire [7:0] baseline_byte=full_read ? buf_data[30+electrode] :
                                             baseline_cache[chip][electrode*8 +: 8];
    wire [9:0] baseline={baseline_byte,2'b00};
    wire [9:0] filtered={buf_data[5+2*electrode][1:0],buf_data[4+2*electrode]};
    wire [9:0] diff=baseline-filtered;
    // A transport error never recalibrates a still-configured sensor. The first
    // two failed polls retain the last sample and show an amber warning; after
    // three, invalidate this chip and retry without disturbing the others.
    task read_failed;
        begin
            reason[chip*2 +: 2]<=2'd1;
            if(!configured[chip] || failures[chip]==2) begin
                ready[chip]<=0; fault[chip]<=1;
                baseline_valid[chip]<=0;
                delta[chip*96 +: 96]<=0; oor[chip*12 +: 12]<=0;
                retry[chip]<=RETRY_N;
            end
            if(failures[chip]<2) failures[chip]<=failures[chip]+1'b1;
            state<=NEXT;
        end
    endtask
    integer i;
    always @(posedge clk) begin
        if(rst) begin
            state<=BOOT; delay_n<=BOOT_N; after_delay<=SELECT;
            chip<=0; step<=0; electrode<=0; chip_delta<=0; chip_raw<=0; raw_debug<=0;
            delta<=0; oor<=0; ready<=0; fault<=0; reason<=0; fresh<=0;
            configured<=0; baseline_valid<=0; bad_data<=0; all_zero<=0;
            refresh_phase<=0; full_read<=1;
            go<=0; rd<=0; reg_addr<=0; wr_data<=0;
            for(i=0;i<3;i=i+1) begin
                retry[i]<=0; failures[i]<=0;
                baseline_cache[i]<=0; baseline_age[i]<=0;
            end
        end else begin
            go<=0; fresh<=0;
            for(i=0;i<3;i=i+1) begin
                if(retry[i]!=0) retry[i]<=retry[i]-1'b1;
                if(baseline_valid[i] && baseline_age[i]<BASE_MAX_N)
                    baseline_age[i]<=baseline_age[i]+1'b1;
            end
            if(rx_v && rx_idx<42) buf_data[rx_idx]<=rx_data;
            case(state)
                BOOT: if(delay_n==0) state<=SELECT; else delay_n<=delay_n-1'b1;
                SELECT: begin
                    if(retry[chip]!=0) state<=NEXT;
                    else begin
                        step<=configured[chip] ? 6'd45 : 6'd0;
                        full_read<=!FAST_READ || !baseline_valid[chip] ||
                                   refresh_phase==0 || baseline_age[chip]>=BASE_MAX_N;
                        state<=ISSUE;
                    end
                end
                ISSUE: if(!busy) begin
                    rd<=(step>=44);
                    reg_addr<=(step==44 || step==46) ? 8'h5e :
                              ((step==45) ? 8'h00 : ((step==47) ? 8'h01 : cfg[15:8]));
                    wr_data<=cfg[7:0]; go<=1; state<=WAIT;
                end
                WAIT: if(done) begin
                    if(err) read_failed();
                    else if((step==44 || step==46) && buf_data[0]!=8'h8f) begin
                        ready[chip]<=0; fault[chip]<=1;
                        reason[chip*2 +: 2]<=2'd2; configured[chip]<=0;
                        baseline_valid[chip]<=0;
                        delta[chip*96 +: 96]<=0; oor[chip*12 +: 12]<=0;
                        retry[chip]<=RETRY_N; state<=NEXT;
                    end else if(step==45) begin
                        // Confirm OVCF separately before labelling a hardware
                        // fault. Invalid reserved status bits mean corrupt data.
                        if(buf_data[1][6:5]!=0) read_failed();
                        else if(buf_data[1][7]) begin step<=47; state<=ISSUE; end
                        else begin
                            electrode<=0; bad_data<=0; all_zero<=1; state<=VALIDATE;
                        end
                    end else if(step==47) begin
                        if(buf_data[0][6:5]!=0 || !buf_data[0][7]) read_failed();
                        else begin
                            configured[chip]<=0; ready[chip]<=0; fault[chip]<=1;
                            baseline_valid[chip]<=0;
                            reason[chip*2 +: 2]<=2'd3;
                            delta[chip*96 +: 96]<=0; oor[chip*12 +: 12]<=0;
                            retry[chip]<=RETRY_N; state<=NEXT;
                        end
                    end else if(step==46) begin electrode<=0; state<=PROCESS;
                    end else if(step==44) begin
                        // A successful ECR alone is insufficient: publish ready
                        // only after a complete, validated data snapshot.
                        configured[chip]<=1; baseline_valid[chip]<=0; state<=NEXT;
                    end else begin
                        step<=step+1'b1;
                        if(step==0 || step==43) begin
                            delay_n<=(step==0) ? RESET_N : SETTLE_N;
                            after_delay<=ISSUE; state<=DELAY;
                        end else state<=ISSUE;
                    end
                end
                DELAY: if(delay_n==0) state<=after_delay; else delay_n<=delay_n-1'b1;
                VALIDATE: begin
                    // All unused bits of each 10-bit filtered high byte are 0.
                    // This catches common floating/noisy reads, not every bit error.
                    if(buf_data[5+2*electrode][7:2]!=0) bad_data<=1;
                    if(filtered!=0) all_zero<=0;
                    if(electrode==11) begin
                        if(bad_data || buf_data[27][7:2]!=0) read_failed();
                        else if(!full_read && (!baseline_valid[chip] || baseline_age[chip]>=BASE_MAX_N)) begin
                            // The cache can expire while a short read is in
                            // flight. Reacquire a full coherent sensor snapshot.
                            full_read<=1; step<=45; state<=ISSUE;
                        end else if(full_read || (all_zero && filtered==0)) begin
                            // A chip reset produces valid-looking all-zero data.
                            // Check ECR immediately rather than publishing a
                            // false all-touched frame against an old baseline.
                            step<=46; state<=ISSUE;
                        end else begin electrode<=0; state<=PROCESS; end
                    end else electrode<=electrode+1'b1;
                end
                PROCESS: begin
                    if(RAW_DEBUG) chip_raw[electrode*18 +: 18]<={filtered,baseline_byte};
                    chip_delta[electrode*8 +: 8] <= (baseline<=filtered) ? 8'd0 :
                        ((diff>255) ? 8'hff : diff[7:0]);
                    if(electrode==11) state<=COMMIT;
                    else electrode<=electrode+1'b1;
                end
                COMMIT: begin
                    // Validation/ECR/processing also consume time. Never publish
                    // a short frame whose cache expired after VALIDATE.
                    if(!full_read && (!baseline_valid[chip] || baseline_age[chip]>=BASE_MAX_N)) begin
                        full_read<=1; step<=45; state<=ISSUE;
                    end else begin
                        delta[chip*96 +: 96]<=chip_delta;
                        if(RAW_DEBUG) raw_debug[chip*216 +: 216]<=chip_raw;
                        oor[chip*12 +: 12]<={buf_data[3][3:0],buf_data[2]};
                        ready[chip]<=1; fault[chip]<=0; fresh[chip]<=1;
                        reason[chip*2 +: 2]<=0; failures[chip]<=0;
                        if(full_read) begin
                            for(i=0;i<12;i=i+1)
                                baseline_cache[chip][i*8 +: 8]<=buf_data[30+i];
                            baseline_valid[chip]<=1; baseline_age[chip]<=0;
                        end
                        state<=NEXT;
                    end
                end
                NEXT: begin
                    chip<=(chip==2) ? 0 : chip+1'b1;
                    refresh_phase<=(refresh_phase==REFRESH_POLLS-1) ? 0 : refresh_phase+1'b1;
                    state<=SELECT;
                end
                default:state<=BOOT;
            endcase
        end
    end
endmodule
