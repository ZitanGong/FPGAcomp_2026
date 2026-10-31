// Raw MPR data -> normalized levels. Calibrate from distinct chip commits only.
// Per chip: discard 32 valid untouched commits, average the next 32. Touching
// during calibration pauses it; it is not learned as the idle zero point.
module touch_patch_input #(
    parameter CLK_HZ=52500000,COHERENT_RAW=0,PIPELINED_READ=0,CAL_TOUCH=8
)(
    input clk,input rst,input accept,
    input [1943:0] raw,input [8:0] ready,fault,fresh,input [107:0] oor,
    output reg busy,output reg done,output reg valid_frame,
    output reg [863:0] level,output reg [107:0] healthy,
    output reg [8:0] calibrated
);
    `include "src/touch/touch_patch_tables.vh"
    reg [1943:0] latest,job;
    reg [8:0] pending,job_fresh,bad;
    reg [8:0] previous_ready,previous_fault;
    reg [107:0] previous_oor,job_healthy;
    reg health_dirty,was_calibrated;
    reg [31:0] ms_div;
    reg [4:0] age[0:8];
    reg [5:0] warm[0:8],samples[0:8];
    reg signed [15:0] sums[0:107] /* synthesis syn_ramstyle="block_ram" */;
    reg signed [5:0] offset[0:107] /* synthesis syn_ramstyle="block_ram" */;
    reg signed [15:0] sum_read;
    reg signed [5:0] offset_read;
    reg read_wait;
    reg [6:0] ch;
    reg [3:0] electrode,chip;
    reg [1:0] state;
    wire ms_tick=ms_div==CLK_HZ/1000-1;
    wire [17:0] raw_cell[0:107];
    genvar g;
    generate for(g=0;g<108;g=g+1)begin: raw_records
        assign raw_cell[g]=job[g*18 +: 18];
    end endgenerate
    wire [17:0] sample=raw_cell[ch];
    // Reuse the existing RAM preread cycle: isolate the 108-way raw mux
    // from normalization/writeback without adding a cycle to the algorithm.
    reg [17:0] sample_q;
    always @(posedge clk)if(state==2 && !read_wait)sample_q<=sample;
    wire [17:0] compute_sample=PIPELINED_READ ? sample_q : sample;
    wire signed [10:0] difference=$signed({1'b0,sample[7:0],2'b00})-$signed({1'b0,sample[17:8]});
    wire signed [10:0] compute_difference=$signed({1'b0,compute_sample[7:0],2'b00})-$signed({1'b0,compute_sample[17:8]});
    wire signed [16:0] total=(samples[chip]==0 ? 17'sd0 : $signed(sum_read))+$signed(compute_difference);
    // Exactly the same ties-away-from-zero rounding, one signed addition.
    wire signed [16:0] rounded=(total+(total<0 ? 17'sd15 : 17'sd16))>>>5;
    wire signed [11:0] normalized=$signed(compute_difference)-$signed(offset_read);
    wire learn=!rst && state==2 && read_wait && job_fresh[chip] && !bad[chip] && !calibrated[chip] && warm[chip]==32;
    // No reset on RAM. The first sample starts each sum from zero; offsets
    // become visible only after all chips have completed calibration.
    always @(posedge clk)begin
        // Explicit write-through: GW5AST SP RAM cannot use read-before-write
        // WRITE_MODE=2. Read-during-write is outside the calculation phase.
        if(learn)begin sums[ch]<=total;sum_read<=total;end
        else sum_read<=sums[ch];
        if(learn && samples[chip]==31)begin offset[ch]<=rounded[5:0];offset_read<=rounded[5:0];end
        else offset_read<=offset[ch];
    end
    wire status_changed=ready!=previous_ready || fault!=previous_fault || oor!=previous_oor;
    reg stale_changed;
    integer i;
    always @*begin
        stale_changed=0;
        for(i=0;i<9;i=i+1)if(ms_tick && age[i]==19 && !fresh[i])stale_changed=1;
    end
    integer k;
    always @(posedge clk)begin
        if(rst)begin
            latest<=0;job<=0;pending<=0;job_fresh<=0;bad<=0;health_dirty<=0;
            previous_ready<=0;previous_fault<=0;previous_oor<=0;job_healthy<=0;
            busy<=0;done<=0;valid_frame<=0;level<=0;healthy<=0;calibrated<=0;
            ms_div<=0;ch<=0;chip<=0;electrode<=0;state<=0;was_calibrated<=0;read_wait<=0;
            for(k=0;k<9;k=k+1)begin age[k]<=20;warm[k]<=0;samples[k]<=0;end
        end else begin
            done<=0;
            ms_div<=ms_tick ? 0 : ms_div+1'b1;
            previous_ready<=ready;previous_fault<=fault;previous_oor<=oor;
            pending<=pending|fresh;
            if(status_changed || stale_changed)health_dirty<=1;
            for(k=0;k<9;k=k+1)begin
                if(fresh[k])begin
                    if(!COHERENT_RAW)latest[k*216 +: 216]<=raw[k*216 +: 216];
                    age[k]<=0;
                end
                else if(ms_tick && age[k]<20)age[k]<=age[k]+1'b1;
            end
            case(state)
                0:if(accept && (|pending || health_dirty))begin
                    // MPR scanner raw_debug is already a per-chip commit bank.
                    // Consume current fresh flags too when capturing that bank,
                    // so a simultaneous commit is never counted twice later.
                    job<=COHERENT_RAW ? raw : latest;
                    job_fresh<=COHERENT_RAW ? pending|fresh : pending;
                    pending<=COHERENT_RAW ? 9'd0 : fresh;
                    health_dirty<=status_changed || stale_changed;
                    for(k=0;k<108;k=k+1)
                        job_healthy[k]<=PATCH_VALID[k] && ready[k/12] && !fault[k/12] && age[k/12]<20 && !oor[k];
                    bad<=0;ch<=0;chip<=0;electrode<=0;busy<=1;
                    was_calibrated<=&calibrated;state<=1;
                end
                1:begin
                    if(PATCH_VALID[ch] && (!job_healthy[ch] || difference>CAL_TOUCH || difference< -16))bad[chip]<=1;
                    if(ch==107)begin ch<=0;chip<=0;electrode<=0;read_wait<=0;state<=2;end
                    else begin
                        ch<=ch+1'b1;
                        if(electrode==11)begin electrode<=0;chip<=chip+1'b1;end else electrode<=electrode+1'b1;
                    end
                end
                2:begin
                    if(!read_wait)read_wait<=1;
                    else begin
                    read_wait<=0;
                    healthy[ch]<=job_healthy[ch];
                    for(k=0;k<108;k=k+1)if(ch==k)
                        level[k*8 +: 8]<=!job_healthy[ch] || normalized<=0 ? 8'd0 : normalized>255 ? 8'd255 : normalized[7:0];
                    if(job_fresh[chip] && !bad[chip] && !calibrated[chip])begin
                        if(electrode==11)begin
                            if(warm[chip]<32)warm[chip]<=warm[chip]+1'b1;
                            else if(samples[chip]==31)calibrated[chip]<=1;
                            else samples[chip]<=samples[chip]+1'b1;
                        end
                    end
                    if(ch==107)state<=3;
                    else begin
                        ch<=ch+1'b1;
                        if(electrode==11)begin electrode<=0;chip<=chip+1'b1;end else electrode<=electrode+1'b1;
                    end
                    end
                end
                3:begin valid_frame<=was_calibrated;done<=1;busy<=0;state<=0;end
            endcase
        end
    end
endmodule
