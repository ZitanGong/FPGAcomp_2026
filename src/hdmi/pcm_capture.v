module pcm_capture(
    input aclk,arst,input signed[15:0]pcm,input valid,
    input pclk,prst,commit,input[8:0]addr,
    output reg signed[15:0]q,output reg ready,output reg[3:0]shift
);
    (* syn_preserve=1 *) reg[15:0]held;
    reg tick;
    (* syn_preserve=1 *) reg[1:0]sync;
    reg seen,strobe;
    (* syn_preserve=1 *) reg signed[15:0]samp;
    reg signed[15:0]mem[0:1023] /* synthesis syn_ramstyle="block_ram" */;
    reg front,full,run,armed;
    reg[8:0]idx,wait_n;
    reg[15:0]peak;
    wire[15:0]mag=samp[15] ? -samp:samp;
    wire fire=(armed && !samp[15]) || wait_n==511;
    wire save=strobe && !full && (run || fire);
    wire[8:0]wr_addr=run ? idx:9'd0;
    function[3:0]gain_shift;
        input[15:0]v;
        begin gain_shift=v>=16384?9:v>=8192?8:v>=4096?7:v>=2048?6:v>=1024?5:4;end
    endfunction
    always @(posedge aclk)begin
        if(arst)begin held<=0;tick<=0;end
        else if(valid)begin held<=pcm;tick<=~tick;end
    end
    // held changes once per sample; sample it after the two-stage event sync.
    always @(posedge pclk)begin
        if(prst)begin sync<=0;seen<=0;samp<=0;strobe<=0;end
        else begin
            sync<={sync[0],tick};seen<=sync[1];
            strobe<=sync[1]!=seen;
            if(sync[1]!=seen)samp<=held;
        end
    end
    always @(posedge pclk)begin
        if(save && !prst)mem[{~front,wr_addr}]<=samp;
        q<=mem[{front,addr}];
        if(prst)begin
            front<=0;ready<=0;full<=0;run<=0;armed<=0;
            idx<=0;wait_n<=0;peak<=0;shift<=9;
        end else if(commit && full)begin
            front<=~front;ready<=1;full<=0;run<=0;armed<=0;
            idx<=0;wait_n<=0;shift<=gain_shift(peak);peak<=0;
        end else if(strobe && !full)begin
            if(!run)begin
                if(samp< -16'sd32)armed<=1;
                if(fire)begin run<=1;idx<=1;peak<=mag;end
                else wait_n<=wait_n+1'b1;
            end else begin
                if(mag>peak)peak<=mag;
                if(idx==511)begin full<=1;run<=0;end
                else idx<=idx+1'b1;
            end
        end
    end
endmodule
