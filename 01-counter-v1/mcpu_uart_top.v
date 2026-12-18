module mcpu_uart_top #(parameter UART_DIV=434)(input clk50,input uart_rx,output uart_tx);
 wire rx_valid;wire [7:0] rx_data;
 mcpu_uart_rx #(.DIV(UART_DIV)) receiver(clk50,uart_rx,rx_valid,rx_data);
 reg clear=1,running=0,bypass=0;
 reg [4:0] shift=10,address=0;
 reg [31:0] mask=32'hffffffff,visit=0;
 reg [63:0] cycles=0,accepted=0,forwarded=0;
 reg [7:0] last_changed=0;
 wire active=running && cycles<65536;
 wire ready,out_valid;wire [7:0] changed;wire [255:0] data,out_data;wire [4:0] out_address;
 genvar lane;generate for(lane=0;lane<8;lane=lane+1) begin
 assign data[lane*32+:32]=(visit>>shift)+lane;
 end endgenerate
 mcpu_bank bank(clk50,clear,active,ready,address,data,mask,bypass,out_valid,1'b1,out_address,out_data,changed);
 function [3:0] popcount(input [7:0] bits);
 integer k;begin popcount=0;for(k=0;k<8;k=k+1)popcount=popcount+{3'b0,bits[k]};end
 endfunction
 reg sending=0,reported=0;reg [5:0] byte_index=0;
 reg [255:0] packet=0;reg [7:0] checksum=0;
 wire tx_ready;wire [7:0] tx_data=(byte_index==32)?checksum:packet[byte_index*8+:8];
 mcpu_uart_tx #(.DIV(UART_DIV)) transmitter(clk50,sending,tx_data,uart_tx,tx_ready);
 always @(posedge clk50) begin
 clear<=0;
 if(clear) begin running<=0;address<=0;visit<=0;cycles<=0;accepted<=0;forwarded<=0;last_changed<=0;reported<=0;end
 else begin
 if(active) cycles<=cycles+1;
 if(active && ready) begin accepted<=accepted+8;address<=address+1;if(address==31)visit<=visit+1;end
 if(out_valid) begin forwarded<=forwarded+popcount(changed);last_changed<=changed;end
 if(cycles==65536)running<=0;
 // Settings change only between runs. Reset starts a fresh retained-state epoch.
 if(rx_valid && !running && !sending) begin
 case(rx_data)
 8'h00:clear<=1;
 8'h01:if(cycles==0)running<=1;
 8'h02:bypass<=0;
 8'h03:bypass<=1;
 8'h20:mask<=32'hffffffff;
 8'h21:mask<=32'h000000ff;
 8'h22:mask<=0;
 default:if(rx_data[7:5]==3'b100)shift<=rx_data[4:0];
 endcase
 end
 end
 if(!clear && !running && cycles==65536 && !reported && !out_valid) begin
 // Little endian 32-byte payload plus XOR checksum, version 1.
 packet<={16'b0,last_changed,3'b0,shift,forwarded,accepted,cycles,7'b0,bypass,8'h01,8'h43,8'h4d};
 sending<=1;reported<=1;byte_index<=0;checksum<=0;
 end
 if(sending && tx_ready) begin
 if(byte_index==32)sending<=0;
 else begin checksum<=checksum^tx_data;byte_index<=byte_index+1;end
 end
 end
endmodule
