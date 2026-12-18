`timescale 1ns/1ps
module mcpu_vio(input clk,input [63:0] probe_in0,probe_in1,probe_in2,input [31:0] probe_in3,input [7:0] probe_in4,
output reg probe_out0=0,probe_out1=0,probe_out2=1,output reg [4:0] probe_out3=10,output reg [31:0] probe_out4=32'hffffffff);
endmodule
module tb_top;
reg clk=0;always #10 clk=~clk;
mcpu_top dut(clk);
integer mode,i;
initial begin
for(mode=0;mode<3;mode=mode+1) begin
 @(negedge clk);dut.control.probe_out0=0;dut.control.probe_out2=1;
 dut.control.probe_out1=(mode==0);
 dut.control.probe_out4=(mode==2)?0:32'hffffffff;
 repeat(3) @(negedge clk);
 dut.control.probe_out2=0;dut.control.probe_out0=1;
 repeat(65556) @(negedge clk);
 dut.control.probe_out0=0;
 repeat(3) @(negedge clk);
 if(dut.accepted!==64'd524288 || dut.cycles!==64'd65536) $fatal(1,"input/cycle counter mismatch");
 if(mode==0 && dut.forwarded!==64'd524288) $fatal(1,"bypass counter mismatch");
 if(mode==1 && dut.forwarded!==64'd512) $fatal(1,"sparse counter mismatch");
 if(mode==2 && dut.forwarded!==64'd256) $fatal(1,"zero-mask initialization mismatch");
 $display("PASS mode=%0d cycles=%0d accepted=%0d forwarded=%0d",mode,dut.cycles,dut.accepted,dut.forwarded);
end
$finish;
end
endmodule

