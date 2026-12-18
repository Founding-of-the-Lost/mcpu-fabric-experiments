`timescale 1ns/1ps
module tb_faults;
 reg clk=0;always #10 clk=~clk;reg start=0,mode=0;
 wire busy,done;wire[63:0] cycles;wire[31:0] mac1,mac2,hits,errors,correct,fingerprint;wire[11:0] completed;
 ml_engine dut(clk,start,mode,12'd0,12'd1,busy,done,cycles,mac1,mac2,hits,errors,correct,fingerprint,completed);
 task trial(input integer expected_bad);begin
 @(negedge clk);start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
 if((errors!=0)!=expected_bad)$fatal(1,"fault detect failure expected_bad=%0d errors=%0d",expected_bad,errors);
 $display("FAULT_TRIAL_PASS expected_bad=%0d errors=%0d",expected_bad,errors);
 end endtask
 initial begin
 #100;trial(0);
 dut.gold_acc[0]=dut.gold_acc[0]^1;trial(1);dut.gold_acc[0]=dut.gold_acc[0]^1;
 dut.w1[64]=dut.w1[64]^1;trial(1);dut.w1[64]=dut.w1[64]^1;
 dut.gold_class[0]=dut.gold_class[0]^1;trial(1);dut.gold_class[0]=dut.gold_class[0]^1;
 mode=1;trial(0);$display("ALL_FAULT_TESTS_PASS");$finish;
 end
 initial begin #10000000;$fatal(1,"timeout");end
endmodule