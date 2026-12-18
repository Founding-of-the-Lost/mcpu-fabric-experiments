`timescale 1ns/1ps
module tb_context_notify;
 reg clk=0;always #10 clk=~clk;
 reg valid=0;wire ready,done;reg[7:0]op=0,flags=0;reg[127:0]args=0;wire[7:0]status;wire[1263:0]snapshot;
 fabric_engine dut(clk,valid,ready,op,flags,args,done,status,snapshot);
 reg[191:0]packet,raw_packet;reg[1279:0]expected,raw_expected;reg[1263:0]actual;integer f,r,count=0,engine_count=0,i,bad;reg[63:0] clocks=0,start_clock=0,previous_ticks=0,previous_cycles=0,want=0;
 always@(posedge clk)begin
 clocks=clocks+1;
 if(dut.state==12)begin
  if(!dut.flags_q[1]&&(dut.count+dut.p_flight>16))$fatal(1,"FIFO credit overflow");
  if(dut.p_valid[0]&&dut.p_valid[3]&&dut.p_c0==dut.p_c3)$fatal(1,"same-context operand/commit hazard");
 end
 end
 function[15:0]crc(input[159:0]data);reg[15:0]c;integer j,k;begin c=16'hffff;for(j=0;j<20;j=j+1)begin c=c^{data[j*8+:8],8'd0};for(k=0;k<8;k=k+1)c=c[15]?(c<<1)^16'h1021:c<<1;end crc=c;end endfunction
 initial begin
 f=$fopen("context-notifications.mcpu.txt","r");if(!f)$fatal(1,"fixtures missing");wait(ready);
 while(!$feof(f))begin
 r=$fscanf(f,"%h %h\n",raw_packet,raw_expected);
 if(r==2)begin
 for(i=0;i<24;i=i+1)packet[i*8+:8]=raw_packet[(23-i)*8+:8];
 for(i=0;i<160;i=i+1)expected[i*8+:8]=raw_expected[(159-i)*8+:8];
 if(crc(packet[175:16])==packet[191:176]&&packet[23:16]==10)begin
 engine_count=engine_count+1;wait(ready);@(negedge clk);start_clock=clocks;previous_ticks=snapshot[191:128];previous_cycles=snapshot[1047:984];op=packet[31:24];flags=packet[47:40];args=packet[175:48];valid=1;
 @(negedge clk);valid=0;wait(done);@(negedge clk);
 actual=snapshot;actual[39:32]=packet[39:32];actual[47:40]=packet[31:24];actual[55:48]=status;
 if(actual!==expected[1263:0])begin bad=0;for(i=0;i<158;i=i+1)if(actual[i*8+:8]!==expected[i*8+:8])begin if(bad<12)$display("DIFF command=%0d op=%0d byte=%0d actual=%02x expected=%02x",count,op,i,actual[i*8+:8],expected[i*8+:8]);bad=bad+1;end $fatal(1,"mismatch fields=%0d",bad);end
 if(op==15&&status==0&&clocks-start_clock!=2051)$fatal(1,"fill latency mismatch");
 if(op==7||op==10||op==11)begin want=3+snapshot[1047:984]-previous_cycles;if(clocks-start_clock!==want)$fatal(1,"elapsed clocks command=%0d got=%0d expected=%0d",count,clocks-start_clock,want);$display("TICK_CLOCK_PASS command=%0d ticks=%0d clocks=%0d",count,snapshot[191:128]-previous_ticks,want);end
 end
 count=count+1;
 end
 end
 $display("ALL_CONTEXT_NOTIFICATION_PASS commands=%0d",count);$finish;
 end
 initial begin #(64'd5000000000);$fatal(1,"timeout");end
endmodule