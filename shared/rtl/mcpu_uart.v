// 50 MHz / 434 = 115207 baud, 8N1. Input synchronized before sampling.
module mcpu_uart_rx #(parameter DIV=434)(input clk,input rx,output reg valid=0,output reg [7:0] data=0);
 reg sync1=1,sync2=1;always @(posedge clk) begin sync1<=rx;sync2<=sync1;end
 reg [15:0] ticks=0;reg [3:0] bitpos=0;reg [1:0] phase=0;reg [7:0] bits=0;
 always @(posedge clk) begin
 valid<=0;
 case(phase)
 0:if(!sync2) begin ticks<=DIV/2-1;phase<=1;end
 1:if(ticks!=0) ticks<=ticks-1;else if(!sync2) begin ticks<=DIV-1;bitpos<=0;phase<=2;end else phase<=0;
 2:if(ticks!=0) ticks<=ticks-1;else begin bits[bitpos]<=sync2;ticks<=DIV-1;if(bitpos==7)phase<=3;else bitpos<=bitpos+1;end
 3:if(ticks!=0) ticks<=ticks-1;else begin phase<=0;if(sync2) begin data<=bits;valid<=1;end end
 endcase
 end
endmodule
module mcpu_uart_tx #(parameter DIV=434)(input clk,input valid,input [7:0] data,output reg tx=1,output wire ready);
 reg [15:0] ticks=0;reg [3:0] left=0;reg [9:0] frame=10'h3ff;
 assign ready=left==0;
 always @(posedge clk) begin
 if(ready) begin
 if(valid) begin frame<={1'b1,data,1'b0};tx<=0;ticks<=DIV-1;left<=10;end
 end else if(ticks!=0) ticks<=ticks-1;
 else begin ticks<=DIV-1;frame<={1'b1,frame[9:1]};tx<=frame[1];left<=left-1;end
 end
endmodule
