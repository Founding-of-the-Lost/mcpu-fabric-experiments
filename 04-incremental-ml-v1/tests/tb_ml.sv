`timescale 1ns/1ps
module tb_ml;
 reg clk=0;always #10 clk=~clk;
 reg start=0,mode=0;reg[11:0] first=0,count=0;
 wire busy,done;wire[63:0] cycles;wire[31:0] mac1,mac2,hits,errors,correct,fingerprint;wire[11:0] completed;
 ml_engine dut(clk,start,mode,first,count,busy,done,cycles,mac1,mac2,hits,errors,correct,fingerprint,completed);
 reg[31:0] fp0;integer scenario,m;
 task run_case(input integer f,n,bmode);
 begin
 @(negedge clk);first=f;count=n;mode=bmode;start=1;
 @(negedge clk);start=0;
 wait(done);@(negedge clk);
 if(errors!=0||completed!=n)$fatal(1,"Mismatch f=%0d n=%0d mode=%0d errors=%0d",f,n,bmode,errors);
 $display("PASS f=%0d n=%0d mode=%0d cycles=%0d mac1=%0d mac2=%0d hits=%0d correct=%0d fingerprint=%08x",f,n,bmode,cycles,mac1,mac2,hits,correct,fingerprint);
 if(bmode==0)fp0=fingerprint;else if(fp0!=fingerprint)$fatal(1,"mode fingerprint mismatch");
 end endtask
 initial begin
 #100;
 for(m=0;m<2;m=m+1) run_case(0,1797,m);
 for(m=0;m<2;m=m+1) run_case(1797,128,m);
 for(m=0;m<2;m=m+1) run_case(1925,256,m);
 for(m=0;m<2;m=m+1) run_case(2181,520,m);
 for(m=0;m<2;m=m+1) run_case(2701,4,m);
 $display("ALL_SCENARIOS_PASS");$finish;
 end
 initial begin #2000000000;$fatal(1,"timeout");end
endmodule