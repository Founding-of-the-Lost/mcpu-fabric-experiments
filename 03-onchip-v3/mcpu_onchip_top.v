// Synthetic on-chip source -> optional parallel filter -> cached serial worker.
// UART is configuration and post-run summary only. No serial traffic in timed path.
module mcpu_onchip_top #(parameter UART_DIV=434)(input clk50,input uart_rx,output uart_tx);
 localparam IDLE=0,MAGIC=1,COMMAND=2,CRC0=3,CRC1=4,CLEAR=5,PREP=6,RUN=7,CHECK_INIT=8,CHECK_HASH=9,CHECK_COMPARE=10,REPORT=11,REPORT_DONE=12;
 localparam W_IDLE=0,W_SELECT=1,W_COMPARE=2,W_HASH=3;
 reg[3:0] phase=IDLE;reg[1:0] worker_phase=W_IDLE;
 wire rx_valid;wire[7:0] rx_byte;
 mcpu_uart_rx #(.DIV(UART_DIV)) rx(clk50,uart_rx,rx_valid,rx_byte);
 function[15:0] crc16(input[15:0] old,input[7:0] value);
 integer k;reg[15:0] c;begin c=old^{value,8'b0};for(k=0;k<8;k=k+1)c=c[15]?(c<<1)^16'h1021:c<<1;crc16=c;end endfunction
 function[31:0] make_value(input[31:0] index,input[2:0] lane,input[4:0] shift,input[31:0] seed);
 reg[31:0] epoch;reg[4:0] address;begin address=index[4:0];epoch=(index>>5)+lane*13+address*7;
 make_value=(epoch>>shift)^seed^(32'h9e3779b9*(lane+1))^{4{3'b0,address}};end endfunction
 function[31:0] kernel_step(input[31:0] state);
 begin kernel_step=((state<<5)|(state>>27))+(state^32'ha5a5a5a5);end endfunction
 function[2:0] first_lane(input[7:0] bits);
 integer k;begin first_lane=0;for(k=7;k>=0;k=k-1)if(bits[k])first_lane=k[2:0];end endfunction
 function[3:0] popcount(input[7:0] bits);
 integer k;begin popcount=0;for(k=0;k<8;k=k+1)popcount=popcount+{3'b0,bits[k]};end endfunction
 reg[7:0] command_bytes[0:10];reg[3:0] command_index=0;reg[15:0] request_crc=16'hffff;reg[7:0] crc_low=0;
 reg[31:0] silent=0;reg[7:0] seq=0,status=0;reg result_valid=0;
 reg[1:0] mode=0;reg[4:0] log_batches=5,change_shift=0,rounds=1;reg[31:0] seed=0;
 wire[31:0] limit=32'b1<<log_batches;
 reg[31:0] source_index=0;reg[255:0] source_data=0;
 wire bank_ready,out_valid;wire[255:0] out_data;wire[4:0] out_address;wire[7:0] changed;
 wire out_ready=phase==RUN && worker_phase==W_IDLE;
 mcpu_bank bank(clk50,phase==CLEAR,phase==RUN && source_index<limit,bank_ready,source_index[4:0],source_data,32'hffffffff,mode[0],out_valid,out_ready,out_address,out_data,changed);
 reg[63:0] cycles=0,accepted=0,inspected=0,jobs=0,event_batches=0,event_words=0;
 reg[255:0] worker_data=0;reg[4:0] worker_address=0;reg[7:0] pending=0,current_cell=0;reg[2:0] current_lane=0;
 reg[31:0] current_value=0,hash_state=0;reg[4:0] hash_round=0;
 reg[255:0] worker_known=0;reg[31:0] observed[0:255];reg[31:0] results[0:255];
 reg[7:0] check_cell=0;reg[31:0] check_hash=0,checksum=0;reg[4:0] check_round=0;
 reg[15:0] errors=0;reg[31:0] first_actual=0,first_expected=0;reg[7:0] first_cell=0;
 reg[6:0] report_index=0;reg[15:0] report_crc=16'hffff;
 wire tx_ready;wire tx_valid=phase==REPORT;reg[7:0] tx_byte;
 always @* begin
 tx_byte=0;
 if(report_index<14)case(report_index)
 0:tx_byte=8'h4d;1:tx_byte=8'h43;2:tx_byte=3;3:tx_byte=seq;4:tx_byte=status;5:tx_byte={6'b0,mode};
 6:tx_byte={3'b0,log_batches};7:tx_byte={3'b0,change_shift};8:tx_byte={3'b0,rounds};9:tx_byte=0;
 10:tx_byte=seed[7:0];11:tx_byte=seed[15:8];12:tx_byte=seed[23:16];13:tx_byte=seed[31:24];
 default:tx_byte=0;endcase
 else if(report_index<22)tx_byte=cycles[(report_index-14)*8+:8];
 else if(report_index<30)tx_byte=accepted[(report_index-22)*8+:8];
 else if(report_index<38)tx_byte=inspected[(report_index-30)*8+:8];
 else if(report_index<46)tx_byte=jobs[(report_index-38)*8+:8];
 else if(report_index<54)tx_byte=event_batches[(report_index-46)*8+:8];
 else if(report_index<62)tx_byte=event_words[(report_index-54)*8+:8];
 else if(report_index<66)tx_byte=checksum[(report_index-62)*8+:8];
 else if(report_index==66)tx_byte=errors[7:0];else if(report_index==67)tx_byte=errors[15:8];
 else if(report_index<72)tx_byte=first_actual[(report_index-68)*8+:8];
 else if(report_index<76)tx_byte=first_expected[(report_index-72)*8+:8];
 else if(report_index==76)tx_byte=first_cell;else if(report_index==77)tx_byte=0;
 else if(report_index==78)tx_byte=report_crc[7:0];else tx_byte=report_crc[15:8];
 end
 mcpu_uart_tx #(.DIV(UART_DIV)) tx(clk50,tx_valid,tx_byte,uart_tx,tx_ready);
 integer lane;
 always @(posedge clk50)begin
 if(phase==COMMAND || phase==CRC0 || phase==CRC1)begin if(rx_valid)silent<=0;else silent<=silent+1;end else silent<=0;
 if(rx_valid)case(phase)
 IDLE:if(rx_byte==8'ha5)phase<=MAGIC;
 MAGIC:if(rx_byte==8'h5a)begin phase<=COMMAND;command_index<=0;request_crc<=16'hffff;end else if(rx_byte!=8'ha5)phase<=IDLE;
 COMMAND:begin command_bytes[command_index]<=rx_byte;request_crc<=crc16(request_crc,rx_byte);if(command_index==10)phase<=CRC0;else command_index<=command_index+1;end
 CRC0:begin crc_low<=rx_byte;phase<=CRC1;end
 CRC1:begin
 seq<=command_bytes[2];report_index<=0;report_crc<=16'hffff;
 if({rx_byte,crc_low}!=request_crc)begin status<=1;phase<=REPORT;end
 else if(command_bytes[0]!=3 || (command_bytes[1]!=1 && command_bytes[1]!=2))begin status<=2;phase<=REPORT;end
 else if(command_bytes[1]==2)begin status<=result_valid?0:3;phase<=REPORT;end
 else if(command_bytes[3]>3 || command_bytes[4]<5 || command_bytes[4]>24 || command_bytes[5]>24 || command_bytes[6]<1 || command_bytes[6]>16)begin status<=2;phase<=REPORT;end
 else begin
 mode<=command_bytes[3][1:0];log_batches<=command_bytes[4][4:0];change_shift<=command_bytes[5][4:0];rounds<=command_bytes[6][4:0];
 seed<={command_bytes[10],command_bytes[9],command_bytes[8],command_bytes[7]};status<=0;result_valid<=0;phase<=CLEAR;
 end
 end
 default:begin end
 endcase
 if((phase==COMMAND || phase==CRC0 || phase==CRC1) && !rx_valid && silent==999999)begin status<=2;report_index<=0;report_crc<=16'hffff;phase<=REPORT;end
 case(phase)
 CLEAR:begin
 source_index<=0;worker_known<=0;worker_phase<=W_IDLE;cycles<=0;accepted<=0;inspected<=0;jobs<=0;event_batches<=0;event_words<=0;
 checksum<=0;errors<=0;first_actual<=0;first_expected<=0;first_cell<=0;phase<=PREP;
 end
 PREP:begin for(lane=0;lane<8;lane=lane+1)source_data[lane*32+:32]<=make_value(0,lane[2:0],change_shift,seed);phase<=RUN;end
 RUN:begin
 cycles<=cycles+1;
 if(source_index<limit && bank_ready)begin
 source_index<=source_index+1;accepted<=accepted+1;
 for(lane=0;lane<8;lane=lane+1)source_data[lane*32+:32]<=make_value(source_index+1,lane[2:0],change_shift,seed);
 end
 case(worker_phase)
 W_IDLE:if(out_valid)begin worker_data<=out_data;worker_address<=out_address;pending<=changed;worker_phase<=W_SELECT;event_batches<=event_batches+1;event_words<=event_words+popcount(changed);end
 W_SELECT:if(pending==0)worker_phase<=W_IDLE;else begin current_lane<=first_lane(pending);current_cell<={first_lane(pending),worker_address};current_value<=worker_data[first_lane(pending)*32+:32];worker_phase<=W_COMPARE;end
 W_COMPARE:begin
 inspected<=inspected+1;
 if(worker_known[current_cell] && observed[current_cell]==current_value)begin pending[current_lane]<=0;worker_phase<=W_SELECT;end
 else begin observed[current_cell]<=current_value;worker_known[current_cell]<=1;hash_state<=current_value^{24'b0,current_cell}^32'hd1b54a35;hash_round<=0;worker_phase<=W_HASH;end
 end
 W_HASH:begin
 hash_state<=kernel_step(hash_state);
 if(hash_round+1==rounds)begin results[current_cell]<=kernel_step(hash_state)^((mode[1] && current_cell==0)?32'b1:32'b0);jobs<=jobs+1;pending[current_lane]<=0;worker_phase<=W_SELECT;end
 else hash_round<=hash_round+1;
 end
 endcase
 if(source_index==limit && !out_valid && worker_phase==W_IDLE)begin check_cell<=0;phase<=CHECK_INIT;end
 end
 CHECK_INIT:begin check_hash<=make_value(limit-32+{27'b0,check_cell[4:0]},check_cell[7:5],change_shift,seed)^{24'b0,check_cell}^32'hd1b54a35;check_round<=0;phase<=CHECK_HASH;end
 CHECK_HASH:begin
 // Separate golden computation reads only the analytical final source value.
 check_hash<={check_hash[26:0],check_hash[31:27]}+(check_hash^32'ha5a5a5a5);
 if(check_round+1==rounds)phase<=CHECK_COMPARE;else check_round<=check_round+1;
 end
 CHECK_COMPARE:begin
 checksum<={checksum[30:0],checksum[31]}^results[check_cell]^{24'b0,check_cell};
 if(!worker_known[check_cell] || results[check_cell]!=check_hash)begin errors<=errors+1;if(errors==0)begin first_actual<=results[check_cell];first_expected<=check_hash;first_cell<=check_cell;end end
 if(check_cell==255)begin result_valid<=1;report_index<=0;report_crc<=16'hffff;phase<=REPORT;end
 else begin check_cell<=check_cell+1;phase<=CHECK_INIT;end
 end
 REPORT:if(tx_ready)begin
 if(report_index>=2 && report_index<78)report_crc<=crc16(report_crc,tx_byte);
 if(report_index==79)phase<=REPORT_DONE;else report_index<=report_index+1;
 end
 REPORT_DONE:if(tx_ready)phase<=IDLE;
 default:begin end
 endcase
 end
endmodule
