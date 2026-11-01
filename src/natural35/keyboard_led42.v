// LED-2026-10-30 PCB: DATA -> U4 -> U3 -> U2 -> U1 -> U5 -> U6.
// Each 595 uses QB..QH (pins 1..7), QA (pin 15) is unconnected.
// LED1/2 .. LED41/42 are adjacent pairs, in PCB row order.
// Every layout and playback: C5..B5 top, C4..B4 middle, C3..B3 bottom.
// Other octaves are silent on LEDs, never folded onto a wrong octave.
module keyboard_led42 #(
    parameter SPLIT_GUIDE=0, parameter CLK_HZ=52500000, parameter SHIFT_HZ=100000,
    parameter REFRESH_N=CLK_HZ/1000
)(
    input clk, rst,
    input [1:0] layout,
    input [34:0] keys,input practice,input[20:0]guide,actual,
    output data, sclk, lat
);
    wire [47:0] frame;
    genvar i;
    generate for(i=0;i<48;i=i+1)begin: MAP
        if(i%8==0)assign frame[i]=1'b0;
        else begin: LED
            localparam LED_INDEX=(i/8)*7+(i%8)-1;
            localparam KEY_INDEX=21-(LED_INDEX/14)*7+(LED_INDEX%14)/2;
            assign frame[i]=(layout!=2'd0) && ((SPLIT_GUIDE && practice)?((LED_INDEX%2==0)?guide[KEY_INDEX-7]:actual[KEY_INDEX-7]):keys[KEY_INDEX]);
        end
    end endgenerate
    reg [47:0] frame_q;
    always @(posedge clk)if(rst)frame_q<=0;else frame_q<=frame;
    led595 #(.CLK_HZ(CLK_HZ),.SHIFT_HZ(SHIFT_HZ),.WIDTH(48),.REFRESH_N(REFRESH_N))
        serial(.clk(clk),.rst(rst),.leds(frame_q),.data(data),.sclk(sclk),.lat(lat));
endmodule
