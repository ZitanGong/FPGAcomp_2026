`timescale 1ns/1ps
// Vendor PLL/TMDS models; checks the RGB stream before the serializer.
module tb_touch_hdmi;
    GSR GSR(.GSRI(1'b1));
    reg hdmi_clk=0, touch_clk=0, run=0, sample_toggle=0;
    always #10 hdmi_clk=~hdmi_clk;
    always #9.5238 touch_clk=~touch_clk;
    reg [863:0] delta=0;
    wire [1007:0] touch_data={18'd0,9'd0,9'h1ff,108'd0,delta};
    spectrum_scope_hdmi dut(
        .hdmi_clk(hdmi_clk),.ext_rst(run),.touch_clk(touch_clk),.touch_rst(!run),.touch_data(touch_data),.touch_points(84'd0),
        .keys(21'h1fffff),.amp(8'd80),.sample_toggle(sample_toggle),.timbre(2'd0),
        .auto_mode(1'b1),.song_sel(1'b0),.elapsed_ms(20'd0),.total_ms(20'd19200),.progress_px(11'd200),
        .spec_idx_i(5'd0),.spec_req_i(1'b0),.spec_data_o(),.spec_ack_o(),
        .tmds_clk_n_0(),.tmds_clk_p_0(),.tmds_d_n_0(),.tmds_d_p_0());
    always #5000 sample_toggle=~sample_toggle;
    integer i,fd,count=0,heat_count=0,bar_count=0,blank_count=0;
    reg [13:0] xp[0:7],yp[0:7];
    reg [23:0] rgb;
    reg [1:0] grid[0:230399];
    reg [23:0] grid_rgb;
    integer grid_count=0;
    initial begin
        $readmemh("rom/touch_grid.hex",grid);
        for(i=0;i<108;i=i+1) delta[i*8 +: 8]=(i*47)%256;
        fd=$fopen("sim_out/touch_integration_v11/touch_hdmi.ppm","wb");
        $fwrite(fd,"P6\n1280 720\n255\n");
        #100; run=1;
    end
    always @(posedge dut.pixel_clk) begin
        xp[0]<=dut.pixel_x; yp[0]<=dut.pixel_y;
        for(i=1;i<8;i=i+1) begin xp[i]<=xp[i-1]; yp[i]<=yp[i-1]; end
        if(!dut.hdmi_rst && dut.den_pipe[7]) begin
            rgb=dut.pixel_color;
            if(xp[7]!==count%1280 || yp[7]!==count/1280)
                $fatal(1,"video pipeline misalignment at %0d",count);
            if(xp[7]>=640 && yp[7]<360) begin
                blank_count=blank_count+1;
                case(grid[yp[7]*640+xp[7]-640])
                    1:grid_rgb=24'h142838;2:grid_rgb=24'h365369;3:grid_rgb=24'hb6c8d5;
                    default:grid_rgb=24'h080c12;
                endcase
                if(rgb!==grid_rgb) $fatal(1,"coordinate quadrant ROM/alignment mismatch");
                if(rgb!=24'h080c12) grid_count=grid_count+1;
            end
            if(xp[7]<640 && yp[7]<360 && rgb!=24'h080c12) heat_count=heat_count+1;
            if(yp[7]>=360 && rgb==24'h00d8ff) bar_count=bar_count+1;
            $fwrite(fd,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
            count=count+1;
            if(count==1280*720) begin
                $fclose(fd);
                if(blank_count!=640*360 || heat_count<50000 || bar_count<10000 || grid_count<100000)
                    $fatal(1,"layout missing elements: heat %0d bars %0d",heat_count,bar_count);
                $display("PASS complete 720p frame: aligned sync/RGB, heat=%0d bars=%0d grid=%0d",heat_count,bar_count,grid_count);
                $finish;
            end
        end
    end
    initial begin #30000000; $fatal(1,"HDMI frame timeout"); end
endmodule
