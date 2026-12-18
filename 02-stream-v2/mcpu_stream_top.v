// Bounded stop-and-wait protocol. Requests commit only after full CRC validation.
module mcpu_stream_top #(parameter UART_DIV=434, TIMEOUT=1000000)(input clk50,input uart_rx,output uart_tx);
 localparam FIND0=0,FIND1=1,HEADER=2,PAYLOAD=3,CRC0=4,CRC1=5,RESET=6,APPLY=7,WAIT_RESULT=8,
 TX_HEADER=9,TX_SELECT=10,TX_RECORD=11,TX_LANE=12,TX_WORD=13,TX_CRC0=14,TX_CRC1=15,TX_DONE=16;
 reg [4:0] phase=FIND0;
 wire rx_valid;wire [7:0] rx_byte;
 mcpu_uart_rx #(.DIV(UART_DIV)) receiver(clk50,uart_rx,rx_valid,rx_byte);
 function [15:0] crc16(input [15:0] previous,input [7:0] value);
 integer k;reg [15:0] c;begin c=previous^{value,8'b0};for(k=0;k<8;k=k+1)c=c[15]?(c<<1)^16'h1021:c<<1;crc16=c;end
 endfunction
 reg [15:0] rx_crc=16'hffff,tx_crc=16'hffff;
 reg [7:0] crc_low=0,seq=0,flags=0,status=0;
 reg [31:0] mask=32'hffffffff;
 reg [5:0] count=0,item_index=0,byte_index=0,event_count=0,scan=0;
 reg [3:0] header_index=0,lane=0;
 reg [1:0] record_index=0,word_byte=0;
 reg bad=0;
 reg [263:0] accumulator=0;
 reg [263:0] items[0:31];reg [7:0] changes[0:31];
 reg [31:0] silent=0;
 wire bank_ready,bank_out_valid;wire [7:0] bank_changed;
 wire [4:0] ignored_address;wire [255:0] ignored_data;
 wire [263:0] current_item=items[item_index[4:0]];
 mcpu_bank bank(clk50,phase==RESET,phase==APPLY,bank_ready,current_item[4:0],current_item[263:8],mask,flags[1],bank_out_valid,1'b1,ignored_address,ignored_data,bank_changed);
 wire tx_ready;
 wire tx_valid=phase==TX_HEADER || phase==TX_RECORD || phase==TX_WORD || phase==TX_CRC0 || phase==TX_CRC1;
 reg [7:0] tx_byte;
 always @* begin
 tx_byte=0;
 case(phase)
 TX_HEADER:case(header_index)
 0:tx_byte=8'h4d;1:tx_byte=8'h43;2:tx_byte=2;3:tx_byte=seq;4:tx_byte=status;
 5:tx_byte=status==0?{2'b0,count}:0;6:tx_byte=status==0?{2'b0,event_count}:0;default:tx_byte=0;
 endcase
 TX_RECORD:case(record_index)
 0:tx_byte={2'b0,scan};1:tx_byte=items[scan[4:0]][7:0];default:tx_byte=changes[scan[4:0]];
 endcase
 TX_WORD:tx_byte=items[scan[4:0]][8+lane*32+word_byte*8+:8];
 TX_CRC0:tx_byte=tx_crc[7:0];TX_CRC1:tx_byte=tx_crc[15:8];
 default:tx_byte=0;
 endcase
 end
 mcpu_uart_tx #(.DIV(UART_DIV)) transmitter(clk50,tx_valid,tx_byte,uart_tx,tx_ready);
 always @(posedge clk50) begin
 if(phase>=HEADER && phase<=CRC1) begin
 if(rx_valid)silent<=0;else silent<=silent+1;
 end else silent<=0;
 if(rx_valid)case(phase)
 FIND0:if(rx_byte==8'ha5)phase<=FIND1;
 FIND1:if(rx_byte==8'h5a)begin phase<=HEADER;header_index<=0;rx_crc<=16'hffff;bad<=0;seq<=0;end else if(rx_byte!=8'ha5)phase<=FIND0;
 HEADER:begin
 rx_crc<=crc16(rx_crc,rx_byte);header_index<=header_index+1;
 case(header_index)
 0:if(rx_byte!=2)bad<=1;
 1:if(rx_byte!=1)bad<=1;
 2:seq<=rx_byte;
 3:begin flags<=rx_byte;if((rx_byte&8'hfc)!=0)bad<=1;end
 4:mask[7:0]<=rx_byte;5:mask[15:8]<=rx_byte;6:mask[23:16]<=rx_byte;7:mask[31:24]<=rx_byte;
 8:begin
 count<=rx_byte[5:0];item_index<=0;byte_index<=0;
 if(rx_byte==0 || rx_byte>32)begin status<=2;event_count<=0;header_index<=0;tx_crc<=16'hffff;phase<=TX_HEADER;end
 else phase<=PAYLOAD;
 end
 endcase
 end
 PAYLOAD:begin
 rx_crc<=crc16(rx_crc,rx_byte);accumulator<={rx_byte,accumulator[263:8]};
 if(byte_index==0 && rx_byte>31)bad<=1;
 if(byte_index==32)begin
 items[item_index[4:0]]<={rx_byte,accumulator[263:8]};byte_index<=0;
 if(item_index+1==count)phase<=CRC0;else item_index<=item_index+1;
 end else byte_index<=byte_index+1;
 end
 CRC0:begin crc_low<=rx_byte;phase<=CRC1;end
 CRC1:begin
 item_index<=0;event_count<=0;scan<=0;header_index<=0;tx_crc<=16'hffff;
 if({rx_byte,crc_low}!=rx_crc)begin status<=1;phase<=TX_HEADER;end
 else if(bad)begin status<=2;phase<=TX_HEADER;end
 else begin status<=0;phase<=flags[0]?RESET:APPLY;end
 end
 default:begin end
 endcase
 if(phase>=HEADER && phase<=CRC1 && !rx_valid && silent==TIMEOUT-1)begin
 status<=3;event_count<=0;header_index<=0;tx_crc<=16'hffff;phase<=TX_HEADER;
 end
 case(phase)
 RESET:phase<=APPLY;
 APPLY:if(bank_ready)phase<=WAIT_RESULT;
 WAIT_RESULT:begin
 changes[item_index[4:0]]<=bank_out_valid?bank_changed:0;
 if(bank_out_valid)event_count<=event_count+1;
 if(item_index+1==count)begin phase<=TX_HEADER;header_index<=0;tx_crc<=16'hffff;scan<=0;end
 else begin item_index<=item_index+1;phase<=APPLY;end
 end
 TX_HEADER:if(tx_ready)begin
 if(header_index>=2)tx_crc<=crc16(tx_crc,tx_byte);
 if(header_index==7)begin phase<=TX_SELECT;scan<=0;end else header_index<=header_index+1;
 end
 TX_SELECT:if(status!=0 || scan==count)phase<=TX_CRC0;
 else if(changes[scan[4:0]]!=0)begin record_index<=0;phase<=TX_RECORD;end else scan<=scan+1;
 TX_RECORD:if(tx_ready)begin
 tx_crc<=crc16(tx_crc,tx_byte);
 if(record_index==2)begin lane<=0;phase<=TX_LANE;end else record_index<=record_index+1;
 end
 TX_LANE:if(lane==8)begin scan<=scan+1;phase<=TX_SELECT;end
 else if(changes[scan[4:0]][lane])begin word_byte<=0;phase<=TX_WORD;end else lane<=lane+1;
 TX_WORD:if(tx_ready)begin
 tx_crc<=crc16(tx_crc,tx_byte);
 if(word_byte==3)begin lane<=lane+1;phase<=TX_LANE;end else word_byte<=word_byte+1;
 end
 TX_CRC0:if(tx_ready)phase<=TX_CRC1;
 TX_CRC1:if(tx_ready)phase<=TX_DONE;
 TX_DONE:if(tx_ready)phase<=FIND0;
 default:begin end
 endcase
 end
endmodule
