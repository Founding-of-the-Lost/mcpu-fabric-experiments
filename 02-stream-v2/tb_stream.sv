`timescale 1ns/1ps
module tb_stream;
localparam DIV=8;
reg clk=0;always #10 clk=~clk;
reg rx=1;wire tx;
mcpu_stream_top #(.UART_DIV(DIV),.TIMEOUT(2000)) dut(clk,rx,tx);
reg [7:0] addresses[0:31];reg [31:0] values[0:31][0:7];
reg [31:0] observed[0:31][0:7];reg [31:0] known=0;
reg [7:0] expected[0:31];reg [7:0] seqnum=0;
reg [15:0] request_crc,response_crc;
reg [7:0] header[0:7],b,checklow,checkhigh;
reg [31:0] value;
integer tests=0,checked=0,events,i,j,k,m,n,idx,ln,cycle;
reg [31:0] seed=32'h547123ab;
function [31:0] random(input [31:0] s);reg [31:0] v;begin v=s^(s<<13);v=v^(v>>17);random=v^(v<<5);end endfunction
function [15:0] crc16(input [15:0] old,input [7:0] v);reg [15:0] c;integer k;begin c=old^{v,8'b0};for(k=0;k<8;k=k+1)c=c[15]?(c<<1)^16'h1021:c<<1;crc16=c;end endfunction
task send(input [7:0] v);integer k;begin
 @(negedge clk);rx=0;repeat(DIV)@(negedge clk);
 for(k=0;k<8;k=k+1)begin rx=v[k];repeat(DIV)@(negedge clk);end
 rx=1;repeat(DIV)@(negedge clk);
end endtask
task send_checked(input [7:0] v);begin request_crc=crc16(request_crc,v);send(v);end endtask
task receive(output [7:0] v);integer k;begin
 @(negedge tx);#(DIV*30);for(k=0;k<8;k=k+1)begin v[k]=tx;#(DIV*20);end
 if(tx!==1)$fatal(1,"stop bit");
end endtask
task receive_checked(output [7:0] v);begin receive(v);response_crc=crc16(response_crc,v);end endtask
task packet(input integer count,input [7:0] flags,input [31:0] mask,input integer status,input integer truncate);
integer x,y,z,event_total;reg [7:0] v;reg [31:0] dataword;begin
 event_total=0;
 if(status==0)begin
 if(flags[0])known=0;
 for(x=0;x<count;x=x+1)begin
 expected[x]=0;
 for(y=0;y<8;y=y+1)begin
 expected[x][y]=flags[1] || !known[addresses[x]] || (((observed[addresses[x]][y]^values[x][y])&mask)!=0);
 observed[addresses[x]][y]=values[x][y];
 end
 known[addresses[x]]=1;if(expected[x]!=0)event_total=event_total+1;
 end
 end
 send(8'ha5);send(8'h5a);request_crc=16'hffff;
 send_checked(2);send_checked(1);send_checked(seqnum);send_checked(flags);
 for(x=0;x<4;x=x+1)send_checked(mask[x*8+:8]);send_checked(count);
 if(!truncate)begin
 for(x=0;x<count;x=x+1)begin
 send_checked(addresses[x]);for(y=0;y<8;y=y+1)for(z=0;z<4;z=z+1)send_checked(values[x][y][z*8+:8]);
 end
 send(request_crc[7:0]);send(request_crc[15:8]^(status==1?8'h01:8'h00));
 end
 for(x=0;x<8;x=x+1)receive(header[x]);
 if(header[0]!==8'h4d || header[1]!==8'h43 || header[2]!==2 || header[3]!==seqnum || header[4]!==status || header[5]!==((status==0)?count:0) || header[6]!==event_total || header[7]!==0)$fatal(1,"header/status/count mismatch test=%0d",tests);
 response_crc=16'hffff;for(x=2;x<8;x=x+1)response_crc=crc16(response_crc,header[x]);
 if(status==0)for(x=0;x<count;x=x+1)if(expected[x]!=0)begin
 receive_checked(v);if(v!==x)$fatal(1,"event index");
 receive_checked(v);if(v!==addresses[x])$fatal(1,"event address");
 receive_checked(v);if(v!==expected[x])$fatal(1,"lane bitmap");
 for(y=0;y<8;y=y+1)if(expected[x][y])begin
 dataword=0;for(z=0;z<4;z=z+1)begin receive_checked(v);dataword[z*8+:8]=v;end
 if(dataword!==values[x][y])$fatal(1,"actual changed value");checked=checked+1;
 end
 end
 receive(checklow);receive(checkhigh);if({checkhigh,checklow}!==response_crc)$fatal(1,"reply checksum");
 seqnum=seqnum+1;tests=tests+1;repeat(30)@(negedge clk);
end endtask
initial begin #500000000;$fatal(1,"timeout");end
initial begin
 for(i=0;i<32;i=i+1)begin addresses[i]=i;for(j=0;j<8;j=j+1)values[i][j]=0;end
 repeat(10)@(negedge clk);
 packet(32,1,32'hffffffff,0,0);packet(32,0,32'hffffffff,0,0);
 values[0][7]=32'h80000000;packet(1,0,32'hffffffff,0,0);
 values[0][7]=0;packet(1,0,32'hffffffff,0,0);
 packet(32,0,0,0,0);packet(32,1,0,0,0);packet(32,2,0,0,0);
 values[0][0]=32'hffffffff;packet(1,1,32'hffffffff,1,0);
 values[0][0]=0;packet(1,0,32'hffffffff,0,0);
 addresses[0]=32;packet(1,1,32'hffffffff,2,0);addresses[0]=0;
 packet(1,1,32'hffffffff,3,1);packet(1,0,32'hffffffff,0,0);
 for(cycle=0;cycle<48;cycle=cycle+1)begin
 for(i=0;i<32;i=i+1)begin seed=random(seed);addresses[i]=seed[4:0];for(j=0;j<8;j=j+1)begin seed=random(seed);values[i][j]=seed;end end
 packet(32,(cycle%7==0)?1:0,(cycle%3==0)?32'h000000ff:32'hffffffff,0,0);
 end
 $display("PASS stream protocol: requests=%0d changed_values_checked=%0d, actual data, masks, reset, CRC rejection, invalid address, truncation, seeded random",tests,checked);
 $finish;
end
endmodule

