`timescale 1ns/1ps
module tb_bank;
 reg clk=0;always #10 clk=~clk;
 reg [63:0] clock_count=0,start_clock=0,want_cycles=0;always @(posedge clk)clock_count=clock_count+1;
 reg valid=0;wire ready,done;reg[7:0]op=0,flags=0;reg[127:0]args=0;wire[7:0]status;wire[5103:0]snapshot;
 bank_engine dut(clk,valid,ready,op,flags,args,done,status,snapshot);
 reg[191:0]packet;reg[5103:0]expected,actual;integer f,rc,count=0,i,bad;
 initial begin
 f=$fopen("fixtures.txt","r");if(!f)$fatal(1,"missing fixtures");wait(ready);
 while(!$feof(f))begin
 rc=$fscanf(f,"%h %h\n",packet,expected);
 if(rc==2)begin
 // CRC rejection is transport-owned; engine-only fixture skips that one case.
 if(packet[191:176]==16'h0000)$fatal(1,"unexpected empty CRC");
 if(expected[55:48]!=8'd1)begin
 @(negedge clk);start_clock=clock_count;op=packet[31:24];flags=packet[47:40];args=packet[175:48];valid=1;
 @(negedge clk);valid=0;wait(done);@(negedge clk);
 if(op==8&&status==0)begin
 want_cycles=64'd2050+expected[88*8+:16]+expected[16*8+:64]+expected[24*8+:64];
 if(clock_count-start_clock!==want_cycles)$fatal(1,"engine clocks cmd=%0d got=%0d expected=%0d",count,clock_count-start_clock,want_cycles);
 $display("ENGINE_CLOCK_PASS cmd=%0d mode=%0d frames=%0d clocks=%0d",count,flags,expected[88*8+:16],clock_count-start_clock);
 end
 actual=snapshot;actual[39:32]=packet[39:32];actual[47:40]=packet[31:24];
 if(actual!==expected)begin
 bad=0;for(i=0;i<638;i=i+1)if(actual[i*8+:8]!==expected[i*8+:8])begin if(bad<16)$display("DIFF cmd=%0d op=%0d byte=%0d actual=%02x expected=%02x",count,op,i,actual[i*8+:8],expected[i*8+:8]);bad=bad+1;end
 $fatal(1,"mismatch fields=%0d",bad);end
 wait(ready);
 end
 count=count+1;
 end
 end
 if(count!=744)$fatal(1,"fixture count %0d",count);$display("ALL_BANK_FIXTURES_PASS commands=%0d engine=743",count);$finish;
 end
 initial begin #(64'd5000000000);$fatal(1,"timeout");end
endmodule