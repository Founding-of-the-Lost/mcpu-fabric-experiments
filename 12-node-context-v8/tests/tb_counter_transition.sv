`timescale 1ns/1ps
module tb_counter_transition;
reg clk=0;always #10 clk=~clk;
reg valid=0;wire ready,done;reg[7:0]op=0,flags=0;reg[127:0]args=0;wire[7:0]status;wire[1263:0]snapshot;
fabric_engine dut(clk,valid,ready,op,flags,args,done,status,snapshot);
task command(input[7:0]o,input[7:0]f,input[127:0]a);
begin wait(ready);@(negedge clk);op=o;flags=f;args=a;valid=1;@(negedge clk);valid=0;wait(done);@(negedge clk);if(status!==0)$fatal(1,"command status %d",status);end endtask
integer checked_rows=0,observed_evals,observed_skips,j;
always@(posedge clk)if(dut.state==12&&dut.p_valid[3])begin
 observed_evals=0;observed_skips=0;
 for(j=0;j<16;j=j+1)begin
  if(dut.p_execute3[j])observed_evals=observed_evals+1;
  if(dut.nf[j][0]&&!dut.p_semantic3[j])observed_skips=observed_skips+1;
 end
 if(dut.p_evals!==observed_evals[5:0]||dut.p_skips!==observed_skips[5:0])$fatal(1,"metadata alignment eval=%0d/%0d skip=%0d/%0d",dut.p_evals,observed_evals,dut.p_skips,observed_skips);
 checked_rows=checked_rows+1;
end
integer ai,active,f,mode,ni,n,ctx,node,cases=0;reg[127:0]v;reg[63:0]want_eval,want_skip,want_cycles;
initial begin
wait(ready);
for(ai=0;ai<7;ai=ai+1)begin
 case(ai)0:active=1;1:active=2;2:active=4;3:active=8;4:active=12;5:active=15;default:active=16;endcase
 for(f=2;f<4;f=f+1)for(mode=10;mode<12;mode=mode+1)for(ni=0;ni<4;ni=ni+1)begin
  case(ni)0:n=5;1:n=8;2:n=16;default:n=128;endcase
  command(1,0,0);
  for(node=0;node<active;node=node+1)begin v=0;v[7:0]=node;v[15:8]=1;v[23:16]=48;v[31:24]=48;v[39:32]=3;v[71:40]=32'hffffffff;v[103:72]=7;command(2,0,v);end
  command(4,0,0);command(14,0,0);
  v=0;v[15:0]=n;v[31:16]=1;v[55:48]=1;command(mode,f,v);
  want_eval=active*((f&1)?n:4);want_skip=active*(n-4);want_cycles=mode==10?n+4:4*n+1;
  if(snapshot[191:128]!==n||snapshot[255:192]!==want_eval||snapshot[319:256]!==want_skip||snapshot[351:320]!==4||snapshot[1047:984]!==want_cycles)$fatal(1,"first transition active=%0d flags=%0d mode=%0d n=%0d eval=%0d/%0d skip=%0d/%0d cycles=%0d/%0d",active,f,mode,n,snapshot[255:192],want_eval,snapshot[319:256],want_skip,snapshot[1047:984],want_cycles);
  command(mode,f,v);want_eval=active*((f&1)?2*n:4);want_skip=active*(2*n-4);want_cycles=2*want_cycles;
  if(snapshot[191:128]!==2*n||snapshot[255:192]!==want_eval||snapshot[319:256]!==want_skip||snapshot[351:320]!==4||snapshot[1047:984]!==want_cycles)$fatal(1,"resume transition metadata mismatch");
  for(ctx=0;ctx<4;ctx=ctx+1)for(node=0;node<16;node=node+1)begin v=0;v[7:0]=ctx;v[15:8]=node;command(12,0,v);if(snapshot[983:952]!==((node<active)?32'd7:32'd0))$fatal(1,"retained result changed");end
  cases=cases+1;
 end
end
$display("ALL_COUNTER_TRANSITION_PASS cases=%0d",cases);$finish;
end
initial begin #100000000;$fatal(1,"timeout");end
endmodule
