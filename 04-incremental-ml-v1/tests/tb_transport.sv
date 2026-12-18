`timescale 1ns/1ps
module tb_transport;
 reg clk=0;always #10 clk=~clk;reg rx=1;wire tx;
 ml_top dut(clk,rx,tx);
 wire valid;wire[7:0] data;mcpu_uart_rx monitor(clk,tx,valid,data);
 reg[7:0] received[0:63];integer n=0;
 always @(posedge clk)if(valid)begin if(n>=64)$fatal(1,"extra response byte");received[n]=data;n=n+1;end
 task send(input[7:0] v);integer k;begin
 @(negedge clk);rx=0;repeat(434)@(negedge clk);
 for(k=0;k<8;k=k+1)begin rx=v[k];repeat(434)@(negedge clk);end
 rx=1;repeat(435)@(negedge clk);
 end endtask
 function[15:0] crc_byte(input[15:0] c,input[7:0] b);reg[15:0] v;integer i;begin
 v=c^{b,8'd0};for(i=0;i<8;i=i+1)v=v[15]?(v<<1)^16'h1021:(v<<1);crc_byte=v;end endfunction
 function[31:0] word(input integer p);begin word={received[p+3],received[p+2],received[p+1],received[p]};end endfunction
 reg[15:0] crc;integer i,m;
 initial begin
 repeat(20)@(negedge clk);
 for(m=0;m<2;m=m+1)begin
 send(4+m);wait(dut.busy);wait(!dut.busy);
 n=0;send(8'h80);wait(n==64);repeat(500)@(negedge clk);
 crc=16'hffff;for(i=0;i<62;i=i+1)crc=crc_byte(crc,received[i]);
 if(crc!={received[63],received[62]})$fatal(1,"CRC mismatch");
 if(word(0)!=32'h314c434d||received[4]!=4+m||received[5]!=0||word(28)!=0||word(36)!=32'h7aae14ce)$fatal(1,"bad summary");
 if(word(8)!=(m?191984:1028276)||word(16)!=(m?9120:414560)||word(20)!=(m?52440:61050))$fatal(1,"bad measured counts");
 if(word(48)!=m+1)$fatal(1,"sequence mismatch");
 $display("TRANSPORT_PASS mode=%0d cycles=%0d crc=%04x",m,word(8),crc);
 end
 $finish;
 end
 initial begin #500000000;$fatal(1,"timeout");end
endmodule