module mcpu_top(input wire clk50);
 wire enable, bypass, clear;
 wire [4:0] shift;
 wire [31:0] mask;
 reg [4:0] address=0;
 reg [31:0] visit=0;
 reg [63:0] cycles=0, accepted=0, forwarded=0;
 reg [7:0] last_changed=0;
 wire ready, out_valid;
 wire active=enable && cycles<64'd65536;
 wire [7:0] changed;
 wire [255:0] data;
 wire [255:0] out_data;
 wire [4:0] out_address;
 genvar lane;
 generate for(lane=0;lane<8;lane=lane+1) begin
 assign data[lane*32+:32]=(visit >> shift) + lane;
 end endgenerate
 mcpu_bank bank(.clk(clk50),.reset(clear),.valid(active),.ready(ready),
 .address(address),.data(data),.compare_mask(mask),.bypass(bypass),
 .out_valid(out_valid),.out_ready(1'b1),.out_address(out_address),.out_data(out_data),.changed(changed));
 function [3:0] popcount(input [7:0] bits);
 integer k; begin popcount=0; for(k=0;k<8;k=k+1) popcount=popcount+{3'b0,bits[k]}; end
 endfunction
 always @(posedge clk50) begin
  if(clear) begin address<=0;visit<=0;cycles<=0;accepted<=0;forwarded<=0;last_changed<=0;end
  else begin
   if(active) cycles<=cycles+1;
   if(active && ready) begin
    accepted<=accepted+8;
    address<=address+1;
    if(address==31) visit<=visit+1;
   end
   if(out_valid) begin forwarded<=forwarded+popcount(changed);last_changed<=changed;end
  end
 end
 mcpu_vio control(.clk(clk50),
 .probe_in0(cycles),.probe_in1(accepted),.probe_in2(forwarded),
 .probe_in3(visit),.probe_in4(last_changed),
 .probe_out0(enable),.probe_out1(bypass),.probe_out2(clear),.probe_out3(shift),.probe_out4(mask));
endmodule

