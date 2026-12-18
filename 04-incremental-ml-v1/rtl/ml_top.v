module ml_top(input clk50,input uart_rx,output uart_tx);
 wire rx_valid,tx_ready;wire[7:0] rx_data;
 reg tx_valid=0;reg[7:0] tx_data=0;
 mcpu_uart_rx rx(clk50,uart_rx,rx_valid,rx_data);
 mcpu_uart_tx tx(clk50,tx_valid,tx_data,uart_tx,tx_ready);
 reg start=0,mode=0;reg[11:0] first=0,count=0;
 wire busy,done;wire[63:0] cycles;wire[31:0] mac1,mac2,hits,errors,correct,fingerprint;wire[11:0] completed;
 ml_engine engine(clk50,start,mode,first,count,busy,done,cycles,mac1,mac2,hits,errors,correct,fingerprint,completed);
 reg[7:0] command=255;reg[31:0] run_sequence=0;
 reg[495:0] packet=0;reg sending=0;reg[6:0] pos=0;reg[15:0] crc=16'hffff;
 function[15:0] crc_byte(input[15:0] c,input[7:0] b);
 reg[15:0] v;integer i;begin v=c^{b,8'd0};for(i=0;i<8;i=i+1)v=v[15]?(v<<1)^16'h1021:(v<<1);crc_byte=v;end endfunction
 always @(posedge clk50) begin
 start<=0;tx_valid<=0;
 if(rx_valid&&!sending)begin
 if(rx_data==8'h80)begin
 packet<=0;
 packet[31:0]<=32'h314c434d;packet[39:32]<=command;packet[47:40]<={7'd0,busy};packet[63:48]<={4'd0,completed};
 packet[127:64]<=cycles;packet[159:128]<=mac1;packet[191:160]<=mac2;packet[223:192]<=hits;packet[255:224]<=errors;
 packet[287:256]<=correct;packet[319:288]<=fingerprint;packet[335:320]<={4'd0,count};packet[351:336]<={4'd0,first};
 packet[383:352]<=32'h17290325;packet[415:384]<=run_sequence;
 sending<=1;pos<=0;crc<=16'hffff;
 end else if(rx_data<10&&!busy)begin
 command<=rx_data;run_sequence<=run_sequence+1;mode<=rx_data[0];start<=1;
 case(rx_data[3:1])
 0:begin first<=0;count<=1797;end
 1:begin first<=1797;count<=128;end
 2:begin first<=1925;count<=256;end
 3:begin first<=2181;count<=520;end
 4:begin first<=2701;count<=4;end
 endcase
 end
 end
 if(sending&&tx_ready&&!tx_valid)begin
 tx_valid<=1;
 if(pos<62)begin tx_data<=packet[7:0];crc<=crc_byte(crc,packet[7:0]);packet<=packet>>8;end
 else if(pos==62)tx_data<=crc[7:0];else begin tx_data<=crc[15:8];sending<=0;end
 pos<=pos+1;
 end
 end
endmodule