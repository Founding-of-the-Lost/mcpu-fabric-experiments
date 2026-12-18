`timescale 1ns/1ps
module tb_context_fill;
 reg clk=0;always #10 clk=~clk;
 reg valid=0;wire ready,done;reg[7:0]op=0,flags=0;reg[127:0]args=0;wire[7:0]status;wire[1263:0]snapshot;
 fabric_engine dut(clk,valid,ready,op,flags,args,done,status,snapshot);
 integer bank,row,pattern,reads=0;reg[15:0]seed,stride,want;reg[63:0]clocks=0,start;
 always@(posedge clk)clocks=clocks+1;
 task send(input[7:0]command,input[127:0]arguments);begin
  wait(ready);@(negedge clk);op=command;args=arguments;valid=1;start=clocks;
  @(negedge clk);valid=0;wait(done);@(negedge clk);if(status!=0)$fatal(1,"unexpected fill/read status");
  if(command==15&&clocks-start!=2051)$fatal(1,"fill did not write2048rows");
 end endtask
 reg[127:0]a;
 initial begin
 wait(ready);
 for(pattern=0;pattern<3;pattern=pattern+1)begin
  if(pattern==0)begin seed=0;stride=0;end
  else if(pattern==1)begin seed=65535;stride=16381;end
  else begin seed=17;stride=37;end
  a=0;a[15:0]=seed;a[31:16]=stride;send(15,a);
  for(bank=0;bank<32;bank=bank+1)for(row=0;row<2048;row=row+1)begin
   a=0;a[7:0]=bank;a[23:8]=row;send(6,a);
   want=((seed+row*stride)%65536)^((bank*1237)%65536);
   if(snapshot[983:952]!=={16'd0,want})$fatal(1,"fill mismatch pattern=%0d bank=%0d row=%0d",pattern,bank,row);
   reads=reads+1;
  end
 end
 if(snapshot[1047:984]!=0||snapshot[191:128]!=0)$fatal(1,"fill counted as tick work");
 $display("ALL_CONTEXT_FILL_PASS patterns=3 reads=%0d",reads);$finish;
 end
 initial begin #(64'd10000000000);$fatal(1,"timeout");end
endmodule
