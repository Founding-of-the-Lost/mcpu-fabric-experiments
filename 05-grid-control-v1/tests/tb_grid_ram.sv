`timescale 1ns/1ps
module tb_grid_ram;
 reg clk=0;always #10 clk=~clk;reg[15:0] read_addr=0,write_addr=0,write_data=0;reg we=0;wire[15:0] q;
 grid_ram dut(clk,read_addr,q,we,write_addr,write_data);
 function[15:0] value(input integer address,input integer phase);begin value=phase?~address:((address*17)^16'h55aa);end endfunction
 integer phase,a;
 initial begin
 for(phase=0;phase<2;phase=phase+1)begin
 for(a=0;a<65536;a=a+1)begin @(negedge clk);we=1;write_addr=a;write_data=value(a,phase);end
 @(negedge clk);we=0;
 for(a=0;a<65536;a=a+1)begin @(negedge clk);read_addr=a;@(posedge clk);#1;if(q!==value(a,phase))$fatal(1,"RAM address=%0d actual=%04x expected=%04x",a,q,value(a,phase));end
 $display("RAM_FULL_PATTERN_PASS phase=%0d words=65536",phase);
 end
 @(negedge clk);read_addr=65535;write_addr=65535;write_data=123;we=1;
 @(posedge clk);#1;if(q!==value(65535,1))$fatal(1,"read-first");
 @(negedge clk);we=0;@(posedge clk);#1;if(q!==16'd123)$fatal(1,"write/read follow-up");
 $display("ALL_GRID_RAM_PASS writes=131073 reads=131074");$finish;
 end
endmodule