`timescale 1ns/1ps
// Independent serial-bit check: all RGB lanes must retain one common word phase
// after reset is asserted/released at different phases of the two clocks.
module tb_tmds_reset;
    GSR GSR(.GSRI(1'b1));
    reg pclk=0,fclk=0,rst=1;
    always #6.6665 pclk=~pclk;
    always #1.3333 fclk=~fclk;
    wire [1:0] lane0,lane1,lane2;
    localparam [9:0] D0=10'b1000010011,D1=10'b0110011100,D2=10'b1011100001;
    dvi_tx_tmds_phy a(pclk,fclk,rst,D0,lane0);
    dvi_tx_tmds_phy b(pclk,fclk,rst,D1,lane1);
    dvi_tx_tmds_phy c(pclk,fclk,rst,D2,lane2);
    function [9:0] serial_word;
        input [9:0] data;
        input integer start;
        integer j;
        begin
            serial_word=0;
            for(j=0;j<10;j=j+1) serial_word={serial_word[8:0],data[(start+j)%10]};
        end
    endfunction
    reg [9:0] rx0,rx1,rx2;
    integer cycle,word,j,phase,k;
    initial begin
        for(cycle=0;cycle<24;cycle=cycle+1) begin
            rst=1; #80;
            #(0.137*cycle); rst=0;
            repeat(100) @(posedge fclk);
            phase=-1;
            for(word=0;word<32;word=word+1) begin
                rx0=0; rx1=0; rx2=0;
                for(j=0;j<10;j=j+1) begin
                    @(fclk); #0.010;
                    rx0={rx0[8:0],lane0[1]}; rx1={rx1[8:0],lane1[1]}; rx2={rx2[8:0],lane2[1]};
                    if(lane0[0]!==~lane0[1] || lane1[0]!==~lane1[1] || lane2[0]!==~lane2[1])
                        $fatal(1,"differential polarity");
                end
                if(phase<0) for(k=0;k<10;k=k+1) if(rx0==serial_word(D0,k)) phase=k;
                if(phase<0 || rx0!==serial_word(D0,phase) || rx1!==serial_word(D1,phase) || rx2!==serial_word(D2,phase))
                    $fatal(1,"TMDS lane/word misalignment cycle=%0d word=%0d phase=%0d rx=%b/%b/%b",cycle,word,phase,rx0,rx1,rx2);
            end
        end
        $display("PASS TMDS serial decoder: 24 reset phases, 768 words, all three lanes aligned"); $finish;
    end
endmodule
