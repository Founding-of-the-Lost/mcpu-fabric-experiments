`timescale 1ns/1ps
module tb_onchip;
localparam DIV=8;
reg clk=0;always #10 clk=~clk;
reg rx=1;wire tx;
mcpu_onchip_top #(.UART_DIV(DIV)) dut(clk,rx,tx);
reg[7:0] message[0:79];reg[15:0] request_crc,response_crc;
reg[7:0] seq=0;integer mode,log_batches,shift,rounds,errors_expected,fd,fields,cases=0,i,k;
reg[31:0] seed,expected_checksum,first_actual,first_expected;
reg[63:0] cycles,batches,inspected,jobs,event_batches,event_words;
function[15:0] crc16(input[15:0] old,input[7:0] value);integer k;reg[15:0] c;begin c=old^{value,8'b0};for(k=0;k<8;k=k+1)c=c[15]?(c<<1)^16'h1021:c<<1;crc16=c;end endfunction
function[63:0] wide(input integer offset);integer k;begin wide=0;for(k=0;k<8;k=k+1)wide[k*8+:8]=message[offset+k];end endfunction
function[31:0] word(input integer offset);integer k;begin word=0;for(k=0;k<4;k=k+1)word[k*8+:8]=message[offset+k];end endfunction
task send(input[7:0] value);integer bit_index;begin
 @(negedge clk);rx=0;repeat(DIV)@(negedge clk);
 for(bit_index=0;bit_index<8;bit_index=bit_index+1)begin rx=value[bit_index];repeat(DIV)@(negedge clk);end
 rx=1;repeat(DIV)@(negedge clk);
end endtask
task send_checked(input[7:0] value);begin request_crc=crc16(request_crc,value);send(value);end endtask
task command(input[7:0] opcode,input integer corrupt);integer j;begin
 send(8'ha5);send(8'h5a);request_crc=16'hffff;
 send_checked(3);send_checked(opcode);send_checked(seq);send_checked(mode);send_checked(log_batches);send_checked(shift);send_checked(rounds);
 for(j=0;j<4;j=j+1)send_checked(seed[j*8+:8]);
 send(request_crc[7:0]);send(request_crc[15:8]^corrupt);
end endtask
task receive(output[7:0] value);integer j;begin
 @(negedge tx);#(DIV*30);for(j=0;j<8;j=j+1)begin value[j]=tx;#(DIV*20);end
 if(tx!==1)$fatal(1,"UART stop");
end endtask
task summary;integer j;begin
 for(j=0;j<80;j=j+1)receive(message[j]);
 response_crc=16'hffff;for(j=2;j<78;j=j+1)response_crc=crc16(response_crc,message[j]);
 if(message[0]!==8'h4d || message[1]!==8'h43 || message[2]!==3 || message[3]!==seq || {message[79],message[78]}!==response_crc)$fatal(1,"summary framing/CRC");
 seq=seq+1;repeat(30)@(negedge clk);
end endtask
task check;begin
 if(message[4]!==0 || message[5]!==mode || message[6]!==log_batches || message[7]!==shift || message[8]!==rounds || word(10)!==seed)$fatal(1,"configuration mismatch case=%0d",cases);
 if(wide(14)!==cycles || wide(22)!==batches || wide(30)!==inspected || wide(38)!==jobs || wide(46)!==event_batches || wide(54)!==event_words)$fatal(1,"counter mismatch case=%0d cycles actual=%0d expected=%0d",cases,wide(14),cycles);
 if(word(62)!==expected_checksum || {message[67],message[66]}!==errors_expected || word(68)!==first_actual || word(72)!==first_expected || message[76]!==0)$fatal(1,"map/checker mismatch case=%0d actual=%h expected=%h",cases,word(62),expected_checksum);
end endtask
initial begin #50000000;$fatal(1,"onchip test timeout");end
initial begin
 repeat(10)@(negedge clk);
 mode=0;log_batches=5;shift=0;rounds=1;seed=0;
 command(2,0);summary;if(message[4]!==3)$fatal(1,"query before result");
 command(1,1);summary;if(message[4]!==1)$fatal(1,"CRC rejection");
 command(2,0);summary;if(message[4]!==3)$fatal(1,"invalid command committed run");
 fd=$fopen("fixtures.txt","r");if(fd==0)$fatal(1,"missing fixtures");
 while(!$feof(fd))begin
 fields=$fscanf(fd,"%d %d %d %d %h %d %d %d %d %d %d %h %d %h %h\n",mode,log_batches,shift,rounds,seed,cycles,batches,inspected,jobs,event_batches,event_words,expected_checksum,errors_expected,first_actual,first_expected);
 if(fields==15)begin
 command(1,0);summary;check;
 command(2,0);summary;check;
 cases=cases+1;$display("PASS onchip fixture=%0d mode=%0d log=%0d shift=%0d rounds=%0d cycles=%0d errors=%0d",cases,mode,log_batches,shift,rounds,cycles,errors_expected);
 end else if(!$feof(fd))$fatal(1,"fixture parse");
 end
 $fclose(fd);if(cases!=11)$fatal(1,"fixture count");
 $display("PASS ONCHIP: exact independent cycle/work/map oracles, stable query snapshots, bad-CRC rejection and injected-result-fault detection");$finish;
end
endmodule

