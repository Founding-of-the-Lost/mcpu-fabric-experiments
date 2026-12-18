`timescale 1ns/1ps
module tb_memory;
 reg clk=0;always #10 clk=~clk;reg valid=0;wire ready,done;reg[7:0]op=0,flags=0;reg[127:0]args=0;wire[7:0]status;wire[1263:0]snapshot;
 fabric_engine dut(clk,valid,ready,op,flags,args,done,status,snapshot);
 integer bank,row,pattern,writes=0,reads=0;reg[15:0]value;
 task command(input[7:0]c,input[4:0]b,input[10:0]r,input[15:0]v);begin wait(ready);@(negedge clk);op=c;args=0;args[4:0]=b;args[18:8]=r;args[39:24]=v;valid=1;@(negedge clk);valid=0;wait(done);@(negedge clk);if(status!==0)$fatal(1,"memory status");end endtask
 initial begin wait(ready);
 for(bank=0;bank<32;bank=bank+1)for(row=0;row<2048;row=row+1)begin command(6,bank,row,0);if(snapshot[983:952]!==32'd0)$fatal(1,"clear bank=%0d row=%0d",bank,row);end
 for(pattern=0;pattern<2;pattern=pattern+1)begin
 for(bank=0;bank<32;bank=bank+1)for(row=0;row<2048;row=row+1)begin value=(bank*1901+row*37)^16'ha55a;if(pattern)value=~value;command(5,bank,row,value);writes=writes+1;end
 for(bank=0;bank<32;bank=bank+1)for(row=0;row<2048;row=row+1)begin value=(bank*1901+row*37)^16'ha55a;if(pattern)value=~value;command(6,bank,row,0);if(snapshot[983:952]!=={16'd0,value})$fatal(1,"pattern=%0d bank=%0d row=%0d got=%h expected=%h",pattern,bank,row,snapshot[983:952],value);reads=reads+1;end
 end
 $display("ALL_FABRIC_MEMORY_PASS initial_clear_reads=65536 patterned_writes=%0d patterned_reads=%0d",writes,reads);$finish;
 end
 initial begin #(64'd1000000000);$fatal(1,"timeout");end
endmodule