// One synchronous read port and one write port; no reset on the RAM output.
// The controller initializes contents with ordinary writes before exposing ready.
module grid_ram(input clk,input [15:0] read_address,output reg [15:0] read_data,
 input write_enable,input [15:0] write_address,input [15:0] write_data);
 (* ram_style="block" *) reg [15:0] words[0:65535];
 always @(posedge clk)begin
  if(write_enable)words[write_address]<=write_data;
  read_data<=words[read_address];
 end
endmodule