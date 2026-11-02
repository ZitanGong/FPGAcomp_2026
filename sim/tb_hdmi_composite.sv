`timescale 1ns/1ps
// Exercise the production RGB compositor, timing, CDC, live portrait, keyboard,
// wave and spectrum together. Only the PLL and output serializer are abstracted;
// this test does not qualify TMDS electrical signaling or PLL behavior.
module Gowin_PLL_HDMI(output lock,clkout0,clkout1,input clkin);
 assign lock=1'b1;assign clkout0=clkin;assign clkout1=clkin;
endmodule
module dvi_tx_top(input pixel_clock,ddr_bit_clock,reset,den,hsync,vsync,
 input[23:0]pixel_data,output[1:0]tmds_clk,tmds_d0,tmds_d1,tmds_d2);
 assign tmds_clk=0;assign tmds_d0=0;assign tmds_d1=0;assign tmds_d2=0;
endmodule

module tb_hdmi_composite;
 parameter CAPTURES=3;
 reg clk=0,aclk=0,run=0,toggle=0;
 always #6.6667 clk=~clk;always #9.5238 aclk=~aclk;
 reg[1:0]layout=1;reg[34:0]keys=35'h7ffffffff;
 reg[5:0]phase=0;reg[9:0]audio_div=0;reg signed[15:0]pcm=0;
 reg signed[15:0]sine[0:63];integer s;
 wire valid=audio_div==0;
 always @(negedge aclk)begin
  if(!run)begin audio_div=0;phase=0;pcm=0;toggle=0;end
  else begin
   audio_div=audio_div+1'b1;
   if(audio_div==0)begin pcm=sine[phase];phase=phase+1'b1;toggle=~toggle;end
  end
 end
 natural35_scope_hdmi #(.MAX_TOUCH(10),.MATRIX_EN(1),.MENU_EN(1)) dut(
  .hdmi_clk(clk),.ui_data(114'd0),.practice_data(206'd0),.touch_clk(aclk),.touch_rst(!run),
  .touch_data(1008'd0),.touch_points(210'd0),.touch_status(12'd0),.matrix_layout(layout),.matrix_keys(keys),
  .ext_rst(run),.keys(21'd0),.amp(8'd224),.output_db(6'd32),.sounding_keys(keys),.sample_toggle(toggle),
  .audio_pcm(pcm),.audio_valid(valid),.timbre(2'd0),.auto_mode(1'b0),.song_sel(1'b0),
  .elapsed_ms(20'd0),.total_ms(20'd19200),.progress_px(11'd0),.spec_idx_i(5'd0),.spec_req_i(1'b0),
  .spec_data_o(),.spec_ack_o(),.tmds_clk_n_0(),.tmds_clk_p_0(),.tmds_d_n_0(),.tmds_d_p_0());
 reg[13:0]xp[0:7],yp[0:7];
 integer i,frame=0,count=0,fd=0,captured=0,overlaps=0,displaced=0,checked=0;
 integer left_bars=0,right_bars=0,labels=0,key_pixels=0,wave_pixels=0,portrait_pixels=0;
 integer bars[0:34],idx,active_bars=0;
 reg[23:0]rgb;string filename;
 wire capture=frame>=4 && (frame%2)==0;
 initial begin
  for(s=0;s<64;s=s+1)sine[s]=$rtoi(3000.0*$sin(s*6.283185307179586/64.0));
  repeat(10)@(negedge clk);run=1;
 end
 always @(posedge dut.pixel_clk)begin
  xp[0]<=dut.pixel_x;yp[0]<=dut.pixel_y;
  for(i=1;i<8;i=i+1)begin xp[i]<=xp[i-1];yp[i]<=yp[i-1];end
  if(!dut.hdmi_rst && dut.den_pipe[7])begin
   if(xp[7]!==count%1280 || yp[7]!==count/1280)$fatal(1,"RGB/DE coordinate alignment at %0d",count);
   if(capture)begin
    if(count==0)begin
     filename=$sformatf("sim_out/hdmi-composite/hdmi-composite-%0dx7.ppm",6-layout);
     fd=$fopen(filename,"wb");if(!fd)$fatal(1,"Cannot open frame");$fwrite(fd,"P6\n1280 720\n255\n");
     overlaps=0;displaced=0;left_bars=0;right_bars=0;labels=0;key_pixels=0;wave_pixels=0;portrait_pixels=0;
     for(i=0;i<35;i=i+1)bars[i]=0;
    end
    rgb=dut.pixel_color;if(^rgb===1'bx)$fatal(1,"Unknown RGB at %0d",count);
    // Compare every spectrum pixel with the real unoccluded spectrum path.
    if(xp[7]>=20 && xp[7]<1260 && yp[7]>=380 && yp[7]<710)begin
     checked=checked+1;
     if(dut.ui_region || dut.wave_region || dut.matrix_region || rgb!==dut.bar_delay[8])overlaps=overlaps+1;
     if(yp[7]>=400 && yp[7]<656 && rgb==24'h00d8ff)begin
      if(xp[7]<640)left_bars=left_bars+1;else right_bars=right_bars+1;
      idx=(xp[7]-44)/34;if(idx>=0 && idx<35)bars[idx]=bars[idx]+1;
     end
     if(yp[7]>=676 && yp[7]<683 && rgb==24'hc8d8e8)labels=labels+1;
    end
    if(xp[7]>=660 && xp[7]<1220 && yp[7]>=36 && yp[7]<176)begin
     if(dut.ui_region || !dut.matrix_region || rgb!==dut.matrix_color)displaced=displaced+1;
     if(rgb==24'hffb74d)key_pixels=key_pixels+1;
    end
    if(xp[7]>=640 && yp[7]>=190 && yp[7]<360)begin
     if(dut.ui_region || !dut.wave_region || rgb!==dut.wave_color)displaced=displaced+1;
     if(rgb==24'h58ffce)wave_pixels=wave_pixels+1;
    end
    if(xp[7]>=64 && xp[7]<576 && yp[7]>=96 && yp[7]<352 && rgb==24'h80e4db)portrait_pixels=portrait_pixels+1;
    $fwrite(fd,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
   end
   if(count==1280*720-1)begin
    if(capture)begin
     $fclose(fd);captured=captured+1;active_bars=0;
     for(i=0;i<35;i=i+1)if(bars[i]>0)active_bars=active_bars+1;
     $display("COMPOSITE %0dx7 spectrum=%0d/%0d bars=%0d labels=%0d keyboard=%0d wave=%0d portrait=%0d overlay_errors=%0d other_errors=%0d",6-layout,left_bars,right_bars,active_bars,labels,key_pixels,wave_pixels,portrait_pixels,overlaps,displaced);
     if(overlaps)$fatal(1,"spectrum overlay: %0d original frequency pixels obscured",overlaps);
     if(displaced)$fatal(1,"keyboard/wave overlay mismatch: %0d",displaced);
     if(left_bars<10000 || right_bars<10000 || active_bars!=(6-layout)*7 || labels<1000 || key_pixels<20000 || wave_pixels<300 || portrait_pixels<100)$fatal(1,"missing real compositor elements");
     if(captured==CAPTURES)begin $display("PASS full HDMI composition: %0d rasters, %0d unoccluded spectrum pixels, all active keys, waveform and actual PCM portrait",captured,checked);$finish;end
     layout=layout+1'b1;keys=layout==2?35'h7ffffff80:35'h00fffff80;
    end
    count=0;frame=frame+1;
   end else count=count+1;
  end
 end
 initial begin #200000000;$fatal(1,"composite frame timeout");end
endmodule
