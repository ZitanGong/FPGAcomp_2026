`timescale 1ns/1ps
module tb_wave_frame;
    GSR GSR(.GSRI(1'b1));
    reg hc=0,ac=0,run=0,iv=0,toggle=0;
    always #10 hc=~hc;
    always #9.5238 ac=~ac;
    reg signed[15:0]pcm=0;
    reg[863:0]delta=0;
    reg[34:0]keys=(35'd1<<7)|(35'd1<<9)|(35'd1<<11)|(35'd1<<15);
    integer div=0,seq=0;
    real t;
    always @(negedge ac)begin
        if(!run)begin div=0;iv=0;end
        else begin
            iv=div==0;div=(div+1)%1024;
            if(iv)begin
                t=6.283185307179586*seq/(52500000.0/1024.0);
                pcm=$rtoi(7000*$sin(440*t)+4000*$sin(660*t)+3000*$sin(880*t));
                if(seq%128==0)toggle=~toggle;
                seq=seq+1;
            end
        end
    end
    natural35_scope_hdmi #(.MAX_TOUCH(10),.MATRIX_EN(1)) dut(
        .hdmi_clk(hc),.ext_rst(run),.touch_clk(ac),.touch_rst(!run),
        .touch_data({18'd0,9'd0,9'h1ff,108'd0,delta}),.touch_points(210'd0),
        .touch_status(12'h1ff),.matrix_layout(2'd1),.matrix_keys(keys),
        .keys(21'd0),.amp(8'd180),.output_db(6'd12),.sounding_keys(keys),
        .sample_toggle(toggle),.audio_pcm(pcm),.audio_valid(iv),.timbre(2'd0),
        .auto_mode(1'b0),.song_sel(1'b0),.elapsed_ms(20'd0),.total_ms(20'd19200),
        .progress_px(11'd0),.spec_idx_i(5'd0),.spec_req_i(1'b0),
        .spec_data_o(),.spec_ack_o(),.tmds_clk_n_0(),.tmds_clk_p_0(),
        .tmds_d_n_0(),.tmds_d_p_0());
    reg[13:0]xp[0:7],yp[0:7];
    integer i,j,fd,count=0,heat=0,bars=0,waves=0,checks=0,highlight=0;
    integer yy[0:511],a,b,k;
    reg drawing=0,front;
    reg[23:0]rgb;
    reg expected;
    initial begin
        delta[17*8+:8]=24;delta[18*8+:8]=38;delta[28*8+:8]=16;
        delta[54*8+:8]=42;delta[64*8+:8]=27;delta[87*8+:8]=48;
        fd=$fopen("sim_out/waveform/frame.ppm","wb");
        $fwrite(fd,"P6\n1280 720\n255\n");
        #100;run=1;
    end
    always @(posedge dut.pixel_clk)begin
        xp[0]<=dut.pixel_x;yp[0]<=dut.pixel_y;
        for(i=1;i<8;i=i+1)begin xp[i]<=xp[i-1];yp[i]<=yp[i-1];end
        if(!dut.hdmi_rst && dut.den_pipe[7])begin
            if(!drawing && xp[7]==0 && yp[7]==0 && dut.u_wave.capture.ready)begin
                drawing=1;front=dut.u_wave.capture.front;
                for(j=0;j<512;j=j+1)
                    yy[j]=288-($signed(dut.u_wave.capture.mem[front*512+j])>>>dut.u_wave.capture.shift);
            end
            if(drawing)begin
                if(xp[7]!==count%1280 || yp[7]!==count/1280)
                    $fatal(1,"RGB/sync alignment at %0d",count);
                if(front!==dut.u_wave.capture.front)$fatal(1,"waveform buffer swapped within frame");
                rgb=dut.pixel_color;
                if(^rgb===1'bx)$fatal(1,"unknown RGB at %0d,%0d",xp[7],yp[7]);
                if(xp[7]>=684 && xp[7]<1196 && yp[7]>=224 && yp[7]<=352)begin
                    k=xp[7]-684;a=yy[k];b=k==0?a:yy[k-1];
                    expected=(yp[7]>=a && yp[7]<=b)||(yp[7]>=b && yp[7]<=a);
                    if((rgb==24'h58ffce)!==expected)
                        $fatal(1,"waveform pixel %0d,%0d expected %0d rgb %h",xp[7],yp[7],expected,rgb);
                    checks=checks+1;if(expected)waves=waves+1;
                end
                if(xp[7]<640 && yp[7]<360 && rgb!=24'h080c12)heat=heat+1;
                if(yp[7]>=380 && rgb==24'h00d8ff)bars=bars+1;
                if(xp[7]>=660 && yp[7]<190 && rgb==24'hffb74d)highlight=highlight+1;
                $fwrite(fd,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
                count=count+1;
                if(count==1280*720)begin
                    $fclose(fd);
                    if(heat<50000 || bars<10000 || highlight<4000 || waves<700 || checks!=512*129)
                        $fatal(1,"missing display region %0d %0d %0d %0d",heat,bars,highlight,waves);
                    $display("PASS HDMI frame: 921600 RGB pixels, %0d waveform comparisons, %0d trace pixels, heatmap/keys/bars, real PLL/timing, frame-stable buffer",checks,waves);
                    $finish;
                end
            end
        end
    end
    initial begin #60000000;$fatal(1,"frame timeout");end
endmodule
