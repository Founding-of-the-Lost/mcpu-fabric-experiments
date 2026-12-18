`timescale 1ns/1ps
module tb_bank_transport;
reg clk=0;always #10 clk=~clk;reg rx=1;wire tx;
bank_top #(.UART_DIV(8),.TIMEOUT_CYCLES(1000)) dut(clk,rx,tx);
wire valid;wire[7:0] data;mcpu_uart_rx #(.DIV(8)) monitor(clk,tx,valid,data);
reg[7:0] response[0:639];integer got=0;reg[7:0] sequence_id=0;reg[191:0] p;
always @(posedge clk)if(valid)begin if(got>=640)$fatal(1,"extra UART byte");response[got]=data;got=got+1;end
function[15:0] crc_byte(input[15:0] c,input[7:0] b);reg[15:0] v;integer k;begin v=c^{b,8'd0};for(k=0;k<8;k=k+1)v=v[15]?(v<<1)^16'h1021:(v<<1);crc_byte=v;end endfunction
function[191:0] command(input[7:0] op,input[127:0] args);
reg[191:0] b;reg[15:0] crc;integer i;begin b=0;b[15:0]=16'h5aa5;b[23:16]=6;b[31:24]=op;b[39:32]=sequence_id;b[175:48]=args;crc=16'hffff;for(i=2;i<22;i=i+1)crc=crc_byte(crc,b[i*8+:8]);b[191:176]=crc;command=b;end endfunction
function[63:0] word64(input integer base);integer k;begin word64=0;for(k=0;k<8;k=k+1)word64[k*8+:8]=response[base+k];end endfunction
task send_byte(input[7:0] b);integer k;begin @(negedge clk);rx=0;repeat(8)@(negedge clk);for(k=0;k<8;k=k+1)begin rx=b[k];repeat(8)@(negedge clk);end rx=1;repeat(9)@(negedge clk);end endtask
task transact(input[191:0] b,input integer length,input[7:0] expected_status);
integer i;reg[15:0] crc;begin got=0;for(i=0;i<length;i=i+1)send_byte(b[i*8+:8]);wait(got==640);repeat(100)@(negedge clk);
for(i=0;i<640;i=i+1)if((^response[i])===1'bx)$fatal(1,"unknown response byte %0d",i);
crc=16'hffff;for(i=0;i<638;i=i+1)crc=crc_byte(crc,response[i]);if(crc!=={response[639],response[638]})$fatal(1,"response CRC");
if(response[0]!==8'h4d||response[1]!==8'h43||response[2]!==8'h44||response[3]!==8'h33||response[4]!==sequence_id||response[5]!==b[31:24]||response[6]!==expected_status)$fatal(1,"metadata seq=%0d status=%0d expected=%0d",sequence_id,response[6],expected_status);
$display("TRANSPORT_PASS seq=%0d op=%0d status=%0d",sequence_id,b[31:24],response[6]);sequence_id=sequence_id+1;
end endtask
reg[127:0] args;integer r;
initial begin
 repeat(20)@(negedge clk);p=command(0,0);transact(p,24,3);
 wait(dut.cmd_ready);p=command(1,0);transact(p,24,0);
 args=0;args[23:8]=16'hffff;p=command(2,args);transact(p,24,0);
 args=0;args[31:16]=16'hffff;p=command(6,args);transact(p,24,0);
 for(r=0;r<16;r=r+1)if(word64(96+r*32)!==65535||word64(104+r*32)!==64'd4294836225)$fatal(1,"region snapshot");
 args=0;args[15:0]=1;args[31:16]=123;p=command(6,args);p[48]=~p[48];transact(p,24,1);
 p=command(0,0);transact(p,24,0);
 for(r=0;r<16;r=r+1)if(word64(96+r*32)!==65535)$fatal(1,"bad CRC mutated summary");
 args=0;args[31:16]=321;p=command(6,args);transact(p,10,4);
 p=command(0,0);transact(p,24,0);
 p=command(255,0);transact(p,24,2);
 send_byte(8'h10);send_byte(8'h20);send_byte(8'ha5);send_byte(8'h11);
 p=command(0,0);transact(p,24,0);
 args=0;args[15:0]=65535;args[31:16]=16'hffff;p=command(6,args);transact(p,24,0);
 args=0;args[7:0]=31;args[23:8]=16'hffff;p=command(2,args);transact(p,24,0);
 for(r=0;r<16;r=r+1)if(word64(96+r*32)!==131070||word64(104+r*32)!==64'd8589672450)$fatal(1,"retained reconfiguration");
  args=65535;p=command(9,args);transact(p,24,0);if(response[80]!==8'hff||response[81]!==8'hff)$fatal(1,"last-bank read");
 args=2047;p=command(9,args);transact(p,24,0);if(response[80]!==0||response[81]!==0)$fatal(1,"first-bank read");
 $display("ALL_BANK_TRANSPORT_PASS transactions=14");$finish;
end
initial begin #(64'd1000000000);$fatal(1,"timeout");end
endmodule