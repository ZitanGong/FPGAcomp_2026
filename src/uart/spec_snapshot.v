// 把 HDMI 像素域里的 21 根柱高安全地搬到任意时钟域。
//
// HDMI 的像素时钟来自板上的独立晶振（75 MHz），和音频/UART 的 52.5 MHz
// 是异步的，所以不能直接拿地址去读那组寄存器。做法是标准的“数据 + 握手”：
// 请求方给地址并翻转 req，这里同步两拍后再取样，晚一拍把 q 翻回去表示数据
// 已稳定；请求方把 ack 同步回来后取值。
module spec_snapshot (
    input  pixel_clk,
    input  [167:0] levels,      // 像素域，第 i 个音高在 [8*i +: 8]
    input  [4:0]   idx_async,   // 请求方时钟域
    input          req_async,
    output reg [7:0] data_pix,  // 像素域，直接跨回请求方同步
    output reg       ack_pix
);
    reg [4:0] idx_s1, idx_s2;
    reg       req_s1, req_s2, req_s3;

    always @(posedge pixel_clk) begin
        idx_s1 <= idx_async;
        idx_s2 <= idx_s1;
        req_s1 <= req_async;
        req_s2 <= req_s1;
        req_s3 <= req_s2;

        case (idx_s2)
            5'd0:  data_pix <= levels[7:0];
            5'd1:  data_pix <= levels[15:8];
            5'd2:  data_pix <= levels[23:16];
            5'd3:  data_pix <= levels[31:24];
            5'd4:  data_pix <= levels[39:32];
            5'd5:  data_pix <= levels[47:40];
            5'd6:  data_pix <= levels[55:48];
            5'd7:  data_pix <= levels[63:56];
            5'd8:  data_pix <= levels[71:64];
            5'd9:  data_pix <= levels[79:72];
            5'd10: data_pix <= levels[87:80];
            5'd11: data_pix <= levels[95:88];
            5'd12: data_pix <= levels[103:96];
            5'd13: data_pix <= levels[111:104];
            5'd14: data_pix <= levels[119:112];
            5'd15: data_pix <= levels[127:120];
            5'd16: data_pix <= levels[135:128];
            5'd17: data_pix <= levels[143:136];
            5'd18: data_pix <= levels[151:144];
            5'd19: data_pix <= levels[159:152];
            5'd20: data_pix <= levels[167:160];
            default: data_pix <= 8'h00;
        endcase

        // 比 data_pix 晚一拍，保证 ack 翻过去时数据已经稳定至少两个像素时钟。
        ack_pix <= req_s3;
    end
endmodule
