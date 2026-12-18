`timescale 1ns/1ps
module tb_transport;
 reg clk=0;always #10 clk=~clk;reg rx=1;wire tx;
 bank_top #(.UART_DIV(8),.TIMEOUT_CYCLES(2000))dut(clk,rx,tx);
 wire got;wire[7:0]data;mcpu_uart_rx #(.DIV(8))monitor(clk,tx,got,data);
 reg[7:0]received[0:159];integer seen=0,f,r,i,j,count=0;reg[191:0]p;reg[1279:0]q;reg[15:0]c;
 always@(posedge clk)if(got)begin if(seen>=160)$fatal(1,"extra UART byte");received[seen]<=data;seen<=seen+1;end
 task send_byte(input[7:0]b);integer k;begin
 @(negedge clk);rx=0;repeat(8)@(negedge clk);
 for(k=0;k<8;k=k+1)begin rx=b[k];repeat(8)@(negedge clk);end
 rx=1;repeat(8)@(negedge clk);
 end endtask
 task check_reply;begin
 wait(seen==160);repeat(20)@(negedge clk);
 for(j=0;j<160;j=j+1)if(received[j]!==q[(159-j)*8+:8])$fatal(1,"UART command=%0d byte=%0d actual=%02x expected=%02x",count,j,received[j],q[(159-j)*8+:8]);
 $display("UART_REPLY_PASS command=%0d",count);seen=0;
 end endtask
 function[15:0]cb(input[15:0]old,input[7:0]b);reg[15:0]v;integer k;begin v=old^{b,8'd0};for(k=0;k<8;k=k+1)v=v[15]?(v<<1)^16'h1021:v<<1;cb=v;end endfunction
 initial begin
 repeat(2200)@(negedge clk);f=$fopen("transport.txt","r");if(!f)$fatal(1,"missing fixtures");
 while(!$feof(f))begin r=$fscanf(f,"%h %h\n",p,q);if(r==2)begin for(i=0;i<24;i=i+1)send_byte(p[(23-i)*8+:8]);check_reply();count=count+1;end end
 if(count!=31)$fatal(1,"count=%0d",count);
 // Truncated packet times out, replies with status4, then parser recovers.
 q[(159-4)*8+:8]=8'ha7;q[(159-5)*8+:8]=0;q[(159-6)*8+:8]=4;c=16'hffff;for(i=0;i<158;i=i+1)c=cb(c,q[(159-i)*8+:8]);q[15:8]=c[7:0];q[7:0]=c[15:8];
 send_byte(8'ha5);send_byte(8'h5a);send_byte(8'h08);send_byte(0);send_byte(8'ha7);send_byte(0);check_reply();
 q[(159-6)*8+:8]=0;c=16'hffff;for(i=0;i<158;i=i+1)c=cb(c,q[(159-i)*8+:8]);q[15:8]=c[7:0];q[7:0]=c[15:8];
 p=0;p[191:184]=8'ha5;p[183:176]=8'h5a;p[175:168]=8'h08;p[159:152]=8'ha7;c=16'hffff;for(i=2;i<22;i=i+1)c=cb(c,p[(23-i)*8+:8]);p[15:8]=c[7:0];p[7:0]=c[15:8];for(i=0;i<24;i=i+1)send_byte(p[(23-i)*8+:8]);check_reply();
 $display("ALL_NODE_UART_PASS transactions=33 timeout_recovery=1");$finish;
 end
 initial begin #(64'd100000000);$fatal(1,"timeout");end
endmodule