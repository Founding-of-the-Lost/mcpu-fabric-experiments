module mcpu_bank #(parameter LANES=8, ADDR_BITS=5)(
 input wire clk, reset, valid, output wire ready,
 input wire [ADDR_BITS-1:0] address,
 input wire [LANES*32-1:0] data,
 input wire [31:0] compare_mask, input wire bypass,
 output reg out_valid=0, input wire out_ready,
 output reg [ADDR_BITS-1:0] out_address=0,
 output reg [LANES*32-1:0] out_data=0,
 output reg [LANES-1:0] changed=0
);
 localparam DEPTH=1<<ADDR_BITS;
 reg [31:0] state [0:LANES*DEPTH-1];
 reg [DEPTH-1:0] known=0;
 wire [LANES-1:0] difference;
 assign ready=!out_valid || out_ready;
 genvar lane;
 generate for(lane=0;lane<LANES;lane=lane+1) begin
 assign difference[lane]=bypass || !known[address] ||
   (((data[lane*32+:32]^state[lane*DEPTH+address]) & compare_mask)!=0);
 end endgenerate
 integer i;
 always @(posedge clk) begin
  if(reset) begin known<=0; out_valid<=0; changed<=0; end
  else if(ready) begin
   out_valid<=0;
   if(valid) begin
    known[address]<=1;
    for(i=0;i<LANES;i=i+1) state[i*DEPTH+address]<=data[i*32+:32];
    changed<=difference;
    if(|difference) begin out_valid<=1; out_data<=data; out_address<=address; end
   end
  end
 end
endmodule
