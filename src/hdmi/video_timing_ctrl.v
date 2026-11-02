

module video_timing_ctrl #(
	parameter OUTPUT_PIPELINE = 0,
	parameter video_hlength		= 1650,
	parameter video_vlength		= 750,
	parameter video_hsync_pol	= 1,
	parameter video_hsync_len	= 40,
	parameter video_hbp_len		= 220,
	
	parameter video_h_visible	= 1280,
	parameter video_vsync_pol	= 1,
	parameter video_vsync_len	= 5,
	parameter video_vbp_len		= 20,
	parameter video_v_visible	= 720,
	
	parameter sync_v_pos		= 132,
	parameter sync_h_pos		= 1079
)
(
	input				pixel_clock,
	input				reset,
	input				ext_sync,
	
	output	[13 : 0]	timing_h_pos,
	output	[13 : 0]	timing_v_pos,
	output	[13 : 0]	pixel_x,
	output	[13 : 0]	pixel_y,
	
	output				video_vsync,
	output				video_hsync,
	output				video_den,
	output				video_line_start
);
	
	localparam [13:0] t_hsync_end = video_hsync_len - 1;
	localparam [13:0] t_hvis_begin = video_hsync_len + video_hbp_len;
	localparam [13:0] t_hvis_end = t_hvis_begin + video_h_visible - 1;
	
	localparam [13:0] t_vsync_end = video_vsync_len - 1;
	localparam [13:0] t_vvis_begin = video_vsync_len + video_vbp_len;
	localparam [13:0] t_vvis_end = t_vvis_begin + video_v_visible - 1;
	// Only visible offsets enter the renderer. Narrow those offsets before
	// the preserved output register, then zero-extend at the 14-bit ports.
	// Timing counters and external-sync behavior keep their original width.
	localparam integer PIXEL_X_BITS = (video_h_visible <= 0 || video_h_visible >= 16384) ? 14 :
	                                  (video_h_visible < 2 ? 1 : $clog2(video_h_visible));
	localparam integer PIXEL_Y_BITS = (video_v_visible <= 0 || video_v_visible >= 16384) ? 14 :
	                                  (video_v_visible < 2 ? 1 : $clog2(video_v_visible));
	wire [PIXEL_X_BITS-1:0] visible_x = h_pos - t_hvis_begin;
	wire [PIXEL_Y_BITS-1:0] visible_y = v_pos - t_vvis_begin;
	
	reg		[13 : 0]	h_pos;
	reg		[13 : 0]	v_pos;
	
	wire	[13 : 0]	x_int;
	wire	[13 : 0]	y_int;
	
	wire				v_visible;
	wire				h_visible;
	
	wire				hsync_pos;
	wire				vsync_pos;
	
	reg					ext_sync_last;
	reg					ext_sync_curr;
	
	always@(posedge pixel_clock)begin
		
		if(reset)begin
			
			h_pos <= 0;
			v_pos <= 0;
			
		end else begin
			
			if(ext_sync_curr & !ext_sync_last)begin
				
				h_pos <= sync_h_pos;
				v_pos <= sync_v_pos;
				
			end else begin
				
				if(h_pos == (video_hlength-1))begin
					
					h_pos <= 0;
					
					if(v_pos == (video_vlength-1))begin
						v_pos <= 0;
					end else begin
						v_pos <= v_pos + 1'b1;
					end
					
				end else begin
					h_pos <= h_pos + 1'b1;
				end
			end
			
			ext_sync_curr <= ext_sync;
			ext_sync_last <= ext_sync_curr;
		end
	end
	
	assign v_visible = ((v_pos >= t_vvis_begin) & (v_pos <= t_vvis_end)) ? 1'b1 : 1'b0;
	assign h_visible = ((h_pos >= t_hvis_begin) & (h_pos <= t_hvis_end)) ? 1'b1 : 1'b0;
	
	assign x_int = (h_visible & v_visible) ? visible_x : 14'd0;
	assign y_int = (v_visible) ? visible_y : 14'd0;
	
	wire den_int = (h_visible & v_visible);
	assign video_line_start = (v_visible & (h_pos == 0)) ? 1'b1 : 1'b0;
	
	assign vsync_pos = (v_pos <= t_vsync_end) ? 1'b1 : 1'b0;
	assign hsync_pos = (h_pos <= t_hsync_end) ? 1'b1 : 1'b0;
	
	wire vsync_int = (video_vsync_pol) ? vsync_pos : ~vsync_pos;
	wire hsync_int = (video_hsync_pol) ? hsync_pos : ~hsync_pos;
	
	assign timing_h_pos = h_pos;
	assign timing_v_pos = v_pos;
	// Keep coordinates and all output sync signals in the same stage. This
	// separates counter/range/subtraction logic from the pixel classifiers.
	generate if(OUTPUT_PIPELINE)begin: REGISTERED
		(* syn_preserve=1 *) reg[PIXEL_X_BITS+PIXEL_Y_BITS+2:0] raster;
		wire [PIXEL_X_BITS-1:0] registered_x;
		wire [PIXEL_Y_BITS-1:0] registered_y;
		always @(posedge pixel_clock)
			if(reset)raster<=0;else raster<={x_int[PIXEL_X_BITS-1:0],y_int[PIXEL_Y_BITS-1:0],vsync_int,hsync_int,den_int};
		assign {registered_x,registered_y,video_vsync,video_hsync,video_den}=raster;
		assign pixel_x=registered_x;
		assign pixel_y=registered_y;
	end else begin
		assign {pixel_x,pixel_y,video_vsync,video_hsync,video_den}={x_int,y_int,vsync_int,hsync_int,den_int};
	end endgenerate
	
endmodule
