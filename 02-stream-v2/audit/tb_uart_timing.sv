`timescale 1ns/1ps
module tb_uart_timing;
localparam DIV=434;
reg clk=0;always #10 clk=~clk;
reg rx=1;wire rx_valid;wire[7:0] rx_data;
mcpu_uart_rx #(.DIV(DIV)) dut_rx(clk,rx,rx_valid,rx_data);
reg tx_valid=0;reg[7:0] tx_data=0;wire tx,tx_ready;
mcpu_uart_tx #(.DIV(DIV)) dut_tx(clk,tx_valid,tx_data,tx,tx_ready);
integer received=0,transmitted=0;
reg[7:0] expected=0;reg allow_receive=0;
integer rate,phase_index,value,k,peer;
reg[7:0] decoded;
always @(posedge clk)if(rx_valid)begin
 if(!allow_receive || rx_data!==expected)$fatal(1,"RX mismatch actual=%h expected=%h allow=%b",rx_data,expected,allow_receive);
 received=received+1;
end
task inject(input[7:0] v,input integer ticks,input integer offset,input integer bad_stop);
integer bit_index;begin
 @(negedge clk);#(offset);expected=v;allow_receive=!bad_stop;
 rx=0;#(ticks*20);
 for(bit_index=0;bit_index<8;bit_index=bit_index+1)begin rx=v[bit_index];#(ticks*20);end
 rx=!bad_stop;#(ticks*20);rx=1;#(ticks*60);
end endtask
initial begin
 #1000000000;$fatal(1,"UART timing test timeout");
end
initial begin
 repeat(10)@(negedge clk);
 for(rate=0;rate<3;rate=rate+1)begin
 peer=(rate==0)?425:((rate==1)?434:443);
 for(phase_index=0;phase_index<4;phase_index=phase_index+1)for(value=0;value<256;value=value+1)inject(value,peer,phase_index*5,0);
 $display("PASS RX all256 byte values at peer divider=%0d and four start phases",peer);
 end
 if(received!=3072)$fatal(1,"RX count mismatch");
 allow_receive=0;rx=0;#(DIV*5);rx=1;#(DIV*60);
 inject(8'h55,DIV,0,1);
 inject(8'h00,DIV,0,1);
 if(received!=3072)$fatal(1,"framing fault accepted");
 inject(8'had,DIV,7,0);
 if(received!=3073)$fatal(1,"RX recovery failed");
 $display("PASS false-start, bad-stop rejection and recovery");
 fork
 begin
 for(value=0;value<256;value=value+1)begin
 @(negedge clk);while(!tx_ready)@(negedge clk);
 tx_data=value;tx_valid=1;@(negedge clk);tx_valid=0;
 end
 end
 begin
 for(k=0;k<256;k=k+1)begin
 @(negedge tx);#(DIV*30);
 for(phase_index=0;phase_index<8;phase_index=phase_index+1)begin decoded[phase_index]=tx;#(DIV*20);end
 if(decoded!==k[7:0] || tx!==1)$fatal(1,"TX waveform mismatch");transmitted=transmitted+1;
 end
 end
 join
 $display("PASS UART timing: received=%0d transmitted=%0d, nominal and +/-2.1%% input baud, framing faults",received,transmitted);
 $finish;
end
endmodule

