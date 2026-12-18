// Fixed 24-byte commands and 640-byte CRC-protected snapshots; one outstanding request.
module grid_top #(parameter UART_DIV=434,parameter TIMEOUT_CYCLES=1000000)(input clk50,input uart_rx,output uart_tx);
 wire rx_valid,tx_ready;wire [7:0] rx_data;
 reg tx_valid=0;reg [7:0] tx_data=0;
 mcpu_uart_rx #(.DIV(UART_DIV)) rx(clk50,uart_rx,rx_valid,rx_data);
 mcpu_uart_tx #(.DIV(UART_DIV)) tx(clk50,tx_valid,tx_data,uart_tx,tx_ready);
 reg cmd_valid=0;wire cmd_ready,done;reg [7:0] cmd_op=0,cmd_flags=0;reg[127:0] cmd_args=0;
 wire [7:0] status;wire [5103:0] snapshot;
 grid_engine engine(clk50,cmd_valid,cmd_ready,cmd_op,cmd_flags,cmd_args,done,status,snapshot);
 reg [191:0] request=0;reg [1:0] phase=0;reg [4:0] rx_index=0;reg [19:0] timeout_ticks=0;
 reg [15:0] rx_crc=16'hffff,tx_crc=16'hffff;
 reg waiting=0,sending=0;reg [7:0] sequence_q=0,op_q=0;
 reg [9:0] tx_index=0;reg byte_prepared=0,reply_has_state=0;
 reg [7:0] reply_seq=0,reply_op=0,reply_status=0;
 reg [7:0] current_byte;
 always @* begin
 current_byte=reply_has_state?snapshot[tx_index*8+:8]:8'd0;
 case(tx_index)
 0:current_byte=8'h4d;1:current_byte=8'h43;2:current_byte=8'h47;3:current_byte=8'h31;
 4:current_byte=reply_seq;5:current_byte=reply_op;6:current_byte=reply_status;
 638:current_byte=tx_crc[7:0];639:current_byte=tx_crc[15:8];
 endcase
 end
 function [15:0] crc_byte(input[15:0] c,input[7:0] b);reg[15:0] v;integer i;begin
 v=c^{b,8'd0};for(i=0;i<8;i=i+1)v=v[15]?(v<<1)^16'h1021:(v<<1);crc_byte=v;end endfunction
 task reply(input[7:0] result,input[7:0] seq,input[7:0] opcode);begin
 reply_seq<=seq;reply_op<=opcode;reply_status<=result;reply_has_state<=cmd_ready;byte_prepared<=0;
 sending<=1;tx_index<=0;tx_crc<=16'hffff;
 end endtask
 always @(posedge clk50)begin
 cmd_valid<=0;tx_valid<=0;
 if(waiting&&done)begin waiting<=0;reply(status,sequence_q,op_q);end
 if(!waiting&&!sending)begin
 if(phase==2&&!rx_valid)begin
 if(timeout_ticks==TIMEOUT_CYCLES-1)begin phase<=0;timeout_ticks<=0;reply(4,request[39:32],request[31:24]);end
 else timeout_ticks<=timeout_ticks+1;
 end
 if(rx_valid)begin
 timeout_ticks<=0;
 case(phase)
 0:if(rx_data==8'ha5)phase<=1;
 1:if(rx_data==8'h5a)begin phase<=2;rx_index<=2;request<=192'h5aa5;rx_crc<=16'hffff;end
 else if(rx_data!=8'ha5)phase<=0;
 2:begin
 request[rx_index*8+:8]<=rx_data;
 if(rx_index<22)rx_crc<=crc_byte(rx_crc,rx_data);
 if(rx_index==23)begin
 phase<=0;
 if(request[183:176]!=rx_crc[7:0]||rx_data!=rx_crc[15:8])reply(1,request[39:32],request[31:24]);
 else if(request[23:16]!=4)reply(2,request[39:32],request[31:24]);
 else if(!cmd_ready)reply(3,request[39:32],request[31:24]);
 else begin
 cmd_valid<=1;cmd_op<=request[31:24];cmd_flags<=request[47:40];cmd_args<=request[175:48];sequence_q<=request[39:32];op_q<=request[31:24];waiting<=1;
 end
 end else rx_index<=rx_index+1;
 end
 endcase
 end
 end
 if(sending&&tx_ready&&!tx_valid)begin
 if(!byte_prepared)begin tx_data<=current_byte;byte_prepared<=1;end
 else begin
 tx_valid<=1;byte_prepared<=0;
 if(tx_index<638)tx_crc<=crc_byte(tx_crc,tx_data);
 if(tx_index==639)sending<=0;
 tx_index<=tx_index+1;
 end
 end
 end
endmodule