`timescale 1ns/1ps
module tb_lanes;
 reg clk=0;always #10 clk=~clk;
 reg clear=0,apply=0;reg[10:0]address=0;reg phase=0;
 wire[15:0]old[0:31];wire[15:0]candidate[0:31];genvar bank;
 generate for(bank=0;bank<32;bank=bank+1)begin: all_banks
  wire[26:0]s,cs;wire[42:0]sq,csq;wire[11:0]nz,cnz;wire changed,dirty;
  assign candidate[bank]=phase?~((address*16'd17)^(bank*16'd997)):((address*16'd17)^(bank*16'd997));
  bank_lane lane(clk,clear,address,apply,1'b0,1'b0,1'b0,candidate[bank],s,sq,nz,cs,csq,cnz,old[bank],changed,1'b1,1'b1,1'b0,dirty,address);
 end endgenerate
 integer a,b,p;reg[15:0]expected;integer checks=0;
 initial begin
 @(negedge clk);clear=1;
 for(a=0;a<2048;a=a+1)begin address=a;@(negedge clk);end
 clear=0;
 for(p=0;p<2;p=p+1)begin
 phase=p;
 for(a=0;a<2048;a=a+1)begin address=a;apply=0;@(negedge clk);@(negedge clk);apply=1;@(negedge clk);apply=0;end
 for(a=0;a<2048;a=a+1)begin address=a;@(negedge clk);
  for(b=0;b<32;b=b+1)begin expected=(a*16'd17)^(b*16'd997);if(p)expected=~expected;
  if(old[b]!==expected)$fatal(1,"bank RAM mismatch phase=%0d bank=%0d address=%0d",p,b,a);checks=checks+1;end
 end
 end
 $display("ALL_LANE_MEMORY_PASS banks=32 words_per_bank=2048 patterned_writes=131072 raw_read_checks=%0d",checks);$finish;
 end
 initial begin #(64'd10000000);$fatal(1,"timeout");end
endmodule