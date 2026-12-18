`timescale 1ns/1ps
module tb_prefetch_stop;
 reg clk=0;always #10 clk=~clk;
 reg v0=0,v1=0;wire r0,r1,d0,d1;reg[7:0]op=0,flags=0;reg[127:0]args=0;wire[7:0]s0,s1;wire[1263:0]q0,q1;
 fabric_engine #(.PREFETCH(1)) fast(clk,v0,r0,op,flags,args,d0,s0,q0);
 fabric_engine #(.PREFETCH(0)) base(clk,v1,r1,op,flags,args,d1,s1,q1);
 reg[191:0]packet,raw;reg[1279:0]expected,rawexpected;reg[1263:0]a,b;integer f,n,i,total=0,runs=0,prefetches=0;reg[63:0]clocks=0,start,c0,c1,sumfast=0,sumbase=0;
 always@(posedge clk)begin clocks=clocks+1;if(fast.prefetch_issue)prefetches=prefetches+1;end
 initial begin
 f=$fopen("prefetch-stop-safety.mcpu.txt","r");if(!f)$fatal(1,"fixture missing");wait(r0&&r1);
 while(!$feof(f))begin
 n=$fscanf(f,"%h %h\n",raw,rawexpected);
 if(n==2)begin
 for(i=0;i<24;i=i+1)packet[i*8+:8]=raw[(23-i)*8+:8];
 for(i=0;i<160;i=i+1)expected[i*8+:8]=rawexpected[(159-i)*8+:8];
 wait(r0&&r1);@(negedge clk);op=packet[31:24];flags=packet[47:40];args=packet[175:48];c0=q0[1047:984];c1=q1[1047:984];start=clocks;v0=1;
 @(negedge clk);v0=0;wait(d0);@(negedge clk);a=q0;a[39:32]=packet[39:32];a[47:40]=op;a[55:48]=s0;
 if(a!==expected[1263:0])$fatal(1,"oracle mismatch command=%0d",total);
 if(op==7)begin
 if(clocks-start!=3+q0[1047:984]-c0)$fatal(1,"fast clock mismatch");
 sumfast=sumfast+q0[1047:984]-c0;
 end
 start=clocks;v1=1;@(negedge clk);v1=0;wait(d1);@(negedge clk);b=q1;b[39:32]=packet[39:32];b[47:40]=op;b[55:48]=s1;
 if(op==7)begin
 if(clocks-start!=3+q1[1047:984]-c1)$fatal(1,"baseline clock mismatch");
 sumbase=sumbase+q1[1047:984]-c1;runs=runs+1;
 end
 a[1047:984]=0;b[1047:984]=0;a[1239:1208]=0;b[1239:1208]=0;
 if(a!==b)$fatal(1,"differential mismatch command=%0d",total);
 total=total+1;
 end end
 if(prefetches<10||sumfast>=sumbase)$fatal(1,"no useful prefetch speedup");
 $display("ALL_PREFETCH_STOP_SAFETY_PASS commands=%0d runs=%0d reads=%0d fast=%0d baseline=%0d",total,runs,prefetches,sumfast,sumbase);$finish;
 end
 initial begin #(64'd10000000000);$fatal(1,"timeout");end
endmodule
