// About 30 seconds of final PCM, CIC2 /4 then IMA 4-bit, in three 64 KiB banks.
// Capture continues without Bluetooth. Readback is immutable and request-paced.
module performance_recorder #(parameter MAX_SAMPLES=384512,parameter SAMPLE_RATE=12817)(
 input clk,rst,input signed[15:0]pcm,input valid,
 input start,stop,input[15:0]token,
 input read_request,input[15:0]read_id,input[17:0]read_offset,
 input take,input[6:0]read_index,output[7:0]read_data,
 output reg chunk_ready,output reg[15:0]chunk_id,output reg[17:0]chunk_offset,output reg[6:0]chunk_count,
 output[191:0]status,output reg changed
);
 localparam[31:0]LIMIT=MAX_SAMPLES;
 localparam[15:0]RATE=SAMPLE_RATE;
 reg[1:0]state;reg[15:0]id;
 reg[18:0]sample_count;reg[17:0]byte_count;
 reg[31:0]crc;reg[3:0]crc_bits;
 reg[7:0]write_byte;reg write_valid;
 reg half;reg[3:0]low_code;
 wire accept_start=start && state!=1 && state!=3 && !chunk_ready;
 wire[3:0]code;wire code_valid,encoder_busy;
 reg[1:0]decimate;reg signed[23:0]int1,int2,delay1,delay2,comb;
 reg filter_pending,encode_valid;reg signed[15:0]encode_sample;
 // CIC integrators deliberately wrap modulo 2^24. Comb difference cancels
 // that wrap; 16x DC gain is removed before encoding. No audio-path stall.
 always @(posedge clk)begin
  encode_valid<=0;filter_pending<=0;
  if(rst || accept_start)begin decimate<=0;int1<=0;int2<=0;delay1<=0;delay2<=0;comb<=0;encode_sample<=0;end
  else begin
   if(valid && state==1 && sample_count<MAX_SAMPLES)begin
    int1<=int1+{{8{pcm[15]}},pcm};int2<=int2+int1;decimate<=decimate+1'b1;
    if(decimate==3)begin comb<=int2-delay1;delay1<=int2;filter_pending<=1;end
   end
   if(filter_pending)begin encode_sample<=(comb-delay2)>>>4;delay2<=comb;encode_valid<=1;end
  end
 end
 ima_record_encoder encoder(.clk(clk),.rst(rst || accept_start),.valid(encode_valid),.sample(encode_sample),
  .code(code),.code_valid(code_valid),.busy(encoder_busy));
 wire[17:0]address=chunk_offset+read_index;
 wire[7:0]bank_q[0:2];reg[1:0]bank_select;
 always @(posedge clk)bank_select<=address[17:16];
 assign read_data=bank_select==0?bank_q[0]:bank_select==1?bank_q[1]:bank_q[2];
 genvar b;
 generate for(b=0;b<3;b=b+1)begin: recording_bank
  reg[7:0]memory[0:65535] /* synthesis syn_ramstyle="block_ram" */;
  reg[7:0]q;
  always @(posedge clk)begin
   if(write_valid && byte_count[17:16]==b && !rst)memory[byte_count[15:0]]<=write_byte;
   q<=memory[address[15:0]];
  end
  assign bank_q[b]=q;
 end endgenerate
 // Header: version, capability, state, codec, id, Hz, samples, bytes, CRC32, limit.
 assign status={LIMIT,~crc,14'd0,byte_count,13'd0,sample_count,RATE,id,8'd1,{6'd0,state},8'd1,8'd1};
 always @(posedge clk)begin
  changed<=0;write_valid<=0;
  if(rst)begin state<=0;id<=0;sample_count<=0;byte_count<=0;crc<=32'hffffffff;crc_bits<=0;
   half<=0;low_code<=0;write_byte<=0;chunk_ready<=0;chunk_id<=0;chunk_offset<=0;chunk_count<=0;end
  else begin
   if(take)chunk_ready<=0;
   if(read_request && !chunk_ready && state==2 && read_id==id && read_offset<byte_count)begin
    chunk_ready<=1;chunk_id<=id;chunk_offset<=read_offset;
    chunk_count<=byte_count-read_offset>=64?64:byte_count-read_offset;
   end
   if(write_valid)begin byte_count<=byte_count+1'b1;crc<=crc^{24'd0,write_byte};crc_bits<=8;end
   else if(crc_bits!=0)begin crc<=(crc>>1)^(crc[0]?32'hedb88320:0);crc_bits<=crc_bits-1'b1;end
   if(code_valid && (state==1 || state==3))begin
    sample_count<=sample_count+1'b1;
    if(half)begin write_byte<={code,low_code};write_valid<=1;half<=0;end
    else begin low_code<=code;half<=1;end
    if(sample_count==MAX_SAMPLES-1)begin state<=3;changed<=1;end
   end
   if(stop && state==1)begin state<=3;changed<=1;end
   if(state==3 && !filter_pending && !encode_valid && !encoder_busy && !code_valid && !write_valid && crc_bits==0)begin
    if(half)begin write_byte<={4'd0,low_code};write_valid<=1;half<=0;end
    else begin state<=sample_count==0?0:2;changed<=1;end
   end
   if(accept_start && (state==0 || token!=id))begin
    state<=1;id<=token;sample_count<=0;byte_count<=0;crc<=32'hffffffff;crc_bits<=0;half<=0;changed<=1;
   end
  end
 end
endmodule
