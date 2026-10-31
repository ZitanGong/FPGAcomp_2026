// Independent ten-point visual/debug path; intentionally no audio engine ports.
module touch_patch_frontend #(
    parameter CLK_HZ=52500000,PIPELINED_READ=0,VELOCITY_EN=0,FILM=0
)(
    input clk,input rst,input [1943:0] raw,
    input [8:0] ready,fault,fresh,input [107:0] oor,
    output [8:0] calibrated,output reg [2:0] error,
    output [209:0] points,output [159:0] strength,output [209:0] owners,
    output [20:0] notes,output done,output [167:0] velocity,output [79:0] track_velocity
);
    wire input_busy,input_done,valid_frame;
    wire [863:0] level;
    wire [107:0] healthy;
    reg [1:0] state;
    // accept remains low from dispatch until tracks.done, so the input bank
    // itself is the immutable transaction snapshot for all following stages.
    wire [863:0] job_level=level;
    wire [107:0] job_healthy=healthy;
    reg detect_start,track_start;
    wire detect_done,track_done,track_error;
    wire [1:0] detect_error;
    wire [3:0] count;
    wire [1079:0] patches;
    // mpr121_bus_scan publishes raw_debug only on complete chip commits.
    touch_patch_input #(.CAL_TOUCH(FILM?5:8),.CLK_HZ(CLK_HZ),.COHERENT_RAW(1),.PIPELINED_READ(PIPELINED_READ)) input_stage(.clk(clk),.rst(rst),
        .accept(state==0 && !input_done),.raw(raw),.ready(ready),.fault(fault),.fresh(fresh),.oor(oor),
        .busy(input_busy),.done(input_done),.valid_frame(valid_frame),.level(level),.healthy(healthy),.calibrated(calibrated));
    // The cover penalty must follow the evidence thresholds: 7^2 < 56 < 8^2.
    touch_patch_detector #(.PATCH_COST(FILM?56:128),.ACTIVE_LEVEL(FILM?5:7),.STRONG_LEVEL(FILM?8:12),.BRIDGE_LEVEL(FILM?3:4),.SNAPSHOT(0),.OUTPUT_SNAPSHOT(0),.PRENORMALIZED(1)) detector(.clk(clk),.rst(rst),.start(detect_start),
        .delta(job_level),.healthy(job_healthy),.busy(),.done(detect_done),.error(detect_error),.count(count),.patches(patches),.cycles());
    touch_patch_tracks #(.FILM(FILM),.SNAPSHOT(0),.PIPELINED(PIPELINED_READ),.VELOCITY_EN(VELOCITY_EN)) tracks(.clk(clk),.rst(rst),.start(track_start),.count(detect_error==0 ? count : 4'd0),
        .delta(job_level),.patches(patches),.busy(),.done(track_done),.error(track_error),
        .points(points),.strength(strength),.owners(owners),.notes(notes),.note_on(),.note_off(),.cycles(),.velocity(velocity),.track_velocity_all(track_velocity));
    assign done=track_done;
    always @(posedge clk)begin
        if(rst)begin state<=0;detect_start<=0;track_start<=0;error<=0;end
        else begin
            detect_start<=0;track_start<=0;
            case(state)
                0:if(input_done && valid_frame)begin
                    detect_start<=1;state<=1;
                end
                1:if(detect_done)begin error<={1'b0,detect_error};track_start<=1;state<=2;end
                2:if(track_done)begin if(track_error)error<=4;state<=0;end
                default:state<=0;
            endcase
        end
    end
endmodule
