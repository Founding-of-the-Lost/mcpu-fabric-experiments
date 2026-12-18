`timescale 1ns/1ps
module tb_uart #(parameter DIV=434);

reg clk=0;always #10 clk=~clk;
reg rx=1;wire tx;
mcpu_uart_top #(.UART_DIV(DIV)) dut(clk,rx,tx);
reg [7:0] bytes[0:32];reg [7:0] checkbyte;reg [63:0] got_cycles,got_accepted,got_forwarded;
integer mode,i,k;
task send(input [7:0] value);
integer b;begin
 @(negedge clk);rx=0;repeat(DIV)@(negedge clk);
 for(b=0;b<8;b=b+1)begin rx=value[b];repeat(DIV)@(negedge clk);end
 rx=1;repeat(DIV)@(negedge clk);
end endtask
task receive(output [7:0] value);
integer b;begin
 @(negedge tx);#(DIV*20+DIV*10);
 for(b=0;b<8;b=b+1)begin value[b]=tx;#(DIV*20);end
 if(tx!==1)$fatal(1,"UART stop bit invalid");
end endtask
initial begin
 #50000000;$fatal(1,"UART test timeout");
end
initial begin
 repeat(10)@(negedge clk);
 for(mode=0;mode<3;mode=mode+1)begin
 send(0);send(mode==0?3:2);send(8'h8a);send(mode==2?8'h22:8'h20);send(1);
 for(i=0;i<33;i=i+1)receive(bytes[i]);
 checkbyte=0;for(i=0;i<32;i=i+1)checkbyte=checkbyte^bytes[i];
 if(checkbyte!==bytes[32])$fatal(1,"UART checksum mismatch");
 if(bytes[0]!==8'h4d || bytes[1]!==8'h43 || bytes[2]!==1 || bytes[3]!==((mode==0)?1:0) || bytes[28]!==10)$fatal(1,"UART header/config mismatch");
 got_cycles=0;got_accepted=0;got_forwarded=0;
 for(k=0;k<8;k=k+1)begin got_cycles[k*8+:8]=bytes[4+k];got_accepted[k*8+:8]=bytes[12+k];got_forwarded[k*8+:8]=bytes[20+k];end
 if(got_cycles!==65536 || got_accepted!==524288)$fatal(1,"UART input counters mismatch");
 if(got_forwarded!==((mode==0)?524288:((mode==1)?512:256)))$fatal(1,"UART forwarding mismatch");
 $display("PASS UART mode=%0d cycles=%0d accepted=%0d forwarded=%0d",mode,got_cycles,got_accepted,got_forwarded);
 repeat(20)@(negedge clk);
 end
 $finish;
end
endmodule

