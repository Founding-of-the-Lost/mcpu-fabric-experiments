`timescale 1ns/1ps
module tb_grid;
 reg clk=0;always #10 clk=~clk;
 reg valid=0;wire ready,done;reg[7:0] op=0,flags=0;reg[127:0] args=0;wire[7:0] status;wire[5103:0] snapshot;
 grid_engine dut(clk,valid,ready,op,flags,args,done,status,snapshot);
 reg[191:0] packet;reg[5103:0] expected,mask,actual;integer f,rc,count=0,i,bad;
 initial begin
 f=$fopen("fixtures.txt","r");if(!f)$fatal(1,"missing fixtures");wait(ready);
 while(!$feof(f))begin
 rc=$fscanf(f,"%h %h %h\n",packet,expected,mask);
 if(rc==3)begin
 @(negedge clk);op=packet[31:24];flags=packet[47:40];args=packet[175:48];valid=1;
 @(negedge clk);valid=0;wait(done);@(negedge clk);
 actual=snapshot;actual[39:32]=packet[39:32];actual[47:40]=packet[31:24];
 if((actual&mask)!==(expected&mask))begin
 bad=0;for(i=0;i<638;i=i+1)if(((actual[i*8+:8]^expected[i*8+:8])&mask[i*8+:8])!==0)begin
 if(bad<16)$display("DIFF command=%0d opcode=%0d byte=%0d actual=%02x expected=%02x",count,op,i,actual[i*8+:8],expected[i*8+:8]);bad=bad+1;end
 $fatal(1,"snapshot mismatch count=%0d fields=%0d",count,bad);
 end
 $display("PASS command=%0d opcode=%0d status=%0d epoch=%0d cycles=%0d errors=%0d",count,op,status,dut.epoch,dut.cycles,dut.errors);
 count=count+1;wait(ready);
 end
 end
 if(count!=334)$fatal(1,"fixture count");$display("ALL_GRID_FIXTURES_PASS commands=%0d",count);$finish;
 end
 initial begin #(64'd5000000000);$fatal(1,"timeout");end
endmodule