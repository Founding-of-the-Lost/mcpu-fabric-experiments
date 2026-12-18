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
    for(i=0;i<LANES;i=i+1) if(difference[i]) state[i*DEPTH+address]<=data[i*32+:32];
    changed<=difference;
    if(|difference) begin out_valid<=1; out_data<=data; out_address<=address; end
   end
  end
 end

// Arbitrary-address ghost state and interface properties, inserted in an audit-only copy.
(* anyconst *) reg [ADDR_BITS-1:0] f_address;
reg f_known=0;
reg [LANES*32-1:0] f_state;
reg f_past=0,f_check=0,f_expected_valid;
reg [LANES-1:0] f_expected_changed;
reg [LANES*32-1:0] f_expected_data;
reg [ADDR_BITS-1:0] f_expected_address;
wire [LANES-1:0] f_diff;
genvar f_lane;
generate for(f_lane=0;f_lane<LANES;f_lane=f_lane+1) begin
assign f_diff[f_lane]=bypass || !f_known || (((data[f_lane*32+:32]^f_state[f_lane*32+:32]) & compare_mask)!=0);
always @(posedge clk) if(f_known) assert(state[f_lane*DEPTH+f_address]==f_state[f_lane*32+:32]);
end endgenerate
always @(posedge clk) begin
 assert(ready==(!out_valid || out_ready));
 assert(f_known==known[f_address]);
 if(f_check) begin
  assert(out_valid==f_expected_valid);
  assert(changed==f_expected_changed);
  if(f_expected_valid) begin assert(out_data==f_expected_data);assert(out_address==f_expected_address);end
 end
 if(f_past) begin
  if($past(reset)) begin assert(!out_valid);assert(changed==0);end
  else if(!$past(ready)) begin assert(out_valid);assert($stable(out_data));assert($stable(out_address));assert($stable(changed));end
  else if(!$past(valid))assert(!out_valid);
 end
 f_past<=1;
 f_check<=!reset && ready && valid && address==f_address;
 f_expected_valid<=|f_diff;f_expected_changed<=f_diff;f_expected_data<=data;f_expected_address<=address;
 if(reset)f_known<=0;
 else if(valid && ready && address==f_address)begin f_known<=1;f_state<=data;end
 cover(f_check && f_expected_valid);
 cover(f_check && !f_expected_valid);
 cover(f_past && $past(out_valid && !out_ready) && out_valid && !out_ready);
 cover(f_past && $past(out_valid && out_ready && valid && !reset) && out_valid);
 cover(f_past && $past(reset && out_valid) && !out_valid);
end


endmodule

