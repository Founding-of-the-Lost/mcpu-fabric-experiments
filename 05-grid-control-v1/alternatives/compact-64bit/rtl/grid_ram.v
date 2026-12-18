// Explicit banks prevent synthesis from constructing hard BRAM cascade chains.
// Registered bank selection preserves one synchronous read cycle.
module grid_ram(input clk,input [15:0] read_address,output wire [15:0] read_data,
 input write_enable,input [15:0] write_address,input [15:0] write_data);
 wire [15:0] bank_output[0:31];reg [4:0] bank_q;
 always @(posedge clk)bank_q<=read_address[15:11];
 assign read_data=bank_output[bank_q];
 genvar bank;
 generate for(bank=0;bank<32;bank=bank+1)begin: banks
  grid_ram_bank storage(clk,read_address[10:0],bank_output[bank],write_enable&&(write_address[15:11]==bank),write_address[10:0],write_data);
 end endgenerate
endmodule
module grid_ram_bank(input clk,input [10:0] read_address,output reg [15:0] read_data,
 input write_enable,input [10:0] write_address,input [15:0] write_data);
 (* ram_style="block" *) reg [15:0] words[0:2047];
 always @(posedge clk)begin
  if(write_enable)words[write_address]<=write_data;
  read_data<=words[read_address];
 end
endmodule