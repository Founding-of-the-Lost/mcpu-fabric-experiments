// Exact integer MLP. One serialized weight MAC, shared by both execution modes.
// Inputs and teacher states are embedded ROMs. Teacher reads are outside cycles.
`include "config.vh"
module ml_engine(input clk,input start,input incremental,input [11:0] first,input [11:0] count,
 output reg busy,output reg done,output reg [63:0] cycles,
 output reg [31:0] mac1,mac2,hits,errors,correct,fingerprint,
 output reg [11:0] completed);
 initial begin busy=0;done=0;cycles=0;mac1=0;mac2=0;hits=0;errors=0;correct=0;fingerprint=0;completed=0;end
 localparam H=`ML_HIDDEN,N=`ML_FRAMES;
 reg signed [7:0] w1[0:2047],w2[0:319];
 reg signed [31:0] b1[0:31],b2[0:9];
 reg [7:0] frames[0:N*64-1],labels[0:N-1],gold_class[0:N-1];
 reg signed [31:0] gold_acc[0:N*32-1],gold_logits[0:N*10-1];
 reg [7:0] gold_hidden[0:N*32-1];
 initial begin
 $readmemh("w1.hex",w1);$readmemh("w2.hex",w2);$readmemh("b1.hex",b1);$readmemh("b2.hex",b2);
 $readmemh("frames.hex",frames);$readmemh("labels.hex",labels);$readmemh("gold_class.hex",gold_class);
 $readmemh("gold_acc.hex",gold_acc);$readmemh("gold_hidden.hex",gold_hidden);$readmemh("gold_logits.hex",gold_logits);
 end
 localparam IDLE=0,INIT=1,FADDR=2,FDATA=3,DECIDE=4,BASEINIT=5,PICK1=6,W1READ=7,MAC1=8,
 QUANT=9,PICK2=10,W2READ=11,MAC2=12,ARGINIT=13,ARG=14,CHECKADDR=15,CHECKDATA=16,NEXT=17;
 reg [4:0] state=IDLE;
 reg mode=0,known=0,changed=0;
 reg [11:0] frame=0,remaining=0;
 reg [6:0] i=0;reg [5:0] j=0;reg [3:0] k=0;
 reg [4:0] old_pixel[0:63];
 reg signed [8:0] pixel_operand[0:63],hidden_operand[0:31];
 reg signed [31:0] acc[0:31],logit[0:9];
 reg [7:0] hidden[0:31];
 reg [7:0] pixel_q=0;
 reg signed [7:0] weight_q=0;
 reg signed [8:0] operand=0;
 wire signed [16:0] product=operand*weight_q;
 wire [31:0] positive=acc[j[4:0]][31]?32'd0:($unsigned(acc[j[4:0]])>>`ML_SHIFT);
 wire [7:0] quantized=positive>255?8'd255:positive[7:0];
 reg [3:0] best=0;
 reg signed [31:0] best_value=0;
 reg signed [31:0] ga_q=0,gy_q=0;
 reg [7:0] gh_q=0,label_q=0,class_q=0;
 wire timed=state>=FADDR && state<=ARG;
 always @(posedge clk) begin
 done<=0;
 if(busy && timed) cycles<=cycles+1;
 case(state)
 IDLE:if(start && count!=0 && first+{1'b0,count}<=N) begin
 busy<=1;mode<=incremental;frame<=first;remaining<=count;
 completed<=0;cycles<=0;mac1<=0;mac2<=0;hits<=0;errors<=0;correct<=0;fingerprint<=0;
 known<=0;changed<=0;i<=0;j<=0;state<=INIT;
 end
 INIT:begin
 old_pixel[i[5:0]]<=0;
 if(i<32)begin acc[i[4:0]]<=b1[i[4:0]];hidden[i[4:0]]<=0;end
 if(i<10)logit[i[3:0]]<=b2[i[3:0]];
 if(i==63)begin i<=0;state<=FADDR;end else i<=i+1;
 end
 FADDR:begin pixel_q<=frames[{frame,i[5:0]}];state<=FDATA;end
 FDATA:begin
 if(pixel_q!=old_pixel[i[5:0]])changed<=1;
 pixel_operand[i[5:0]]<=mode?($signed({1'b0,pixel_q})-$signed({4'b0,old_pixel[i[5:0]]})):$signed({1'b0,pixel_q});
 old_pixel[i[5:0]]<=pixel_q[4:0];
 if(i==63)begin i<=0;state<=DECIDE;end else begin i<=i+1;state<=FADDR;end
 end
 DECIDE:if(known&&!changed)begin hits<=hits+1;state<=ARGINIT;end
 else if(mode)begin i<=0;state<=PICK1;end
 else begin j<=0;state<=BASEINIT;end
 BASEINIT:begin
 acc[j[4:0]]<=b1[j[4:0]];
 if(j<10)logit[j[3:0]]<=b2[j[3:0]];
 if(j==31)begin i<=0;state<=PICK1;end else j<=j+1;
 end
 PICK1:if(i==64)begin j<=0;state<=QUANT;end
 else if(pixel_operand[i[5:0]]==0)i<=i+1;
 else begin operand<=pixel_operand[i[5:0]];j<=0;state<=W1READ;end
 W1READ:begin weight_q<=w1[{i[5:0],j[4:0]}];state<=MAC1;end
 MAC1:begin
 acc[j[4:0]]<=acc[j[4:0]]+{{15{product[16]}},product};mac1<=mac1+1;
 if(j==31)begin i<=i+1;state<=PICK1;end else begin j<=j+1;state<=W1READ;end
 end
 QUANT:begin
 hidden_operand[j[4:0]]<=mode?($signed({1'b0,quantized})-$signed({1'b0,hidden[j[4:0]]})):$signed({1'b0,quantized});
 hidden[j[4:0]]<=quantized;
 if(j==31)begin j<=0;state<=PICK2;end else j<=j+1;
 end
 PICK2:if(j==32)state<=ARGINIT;
 else if(hidden_operand[j[4:0]]==0)j<=j+1;
 else begin operand<=hidden_operand[j[4:0]];k<=0;state<=W2READ;end
 W2READ:begin weight_q<=w2[j*10+k];state<=MAC2;end
 MAC2:begin
 logit[k]<=logit[k]+{{15{product[16]}},product};mac2<=mac2+1;
 if(k==9)begin j<=j+1;state<=PICK2;end else begin k<=k+1;state<=W2READ;end
 end
 ARGINIT:begin best<=0;best_value<=logit[0];k<=1;state<=ARG;end
 ARG:begin
 if(logit[k]>best_value)begin best<=k;best_value<=logit[k];end
 if(k==9)begin j<=0;state<=CHECKADDR;end else k<=k+1;
 end
 CHECKADDR:begin
 ga_q<=gold_acc[{frame,j[4:0]}];gh_q<=gold_hidden[{frame,j[4:0]}];
 gy_q<=gold_logits[frame*10+j[3:0]];label_q<=labels[frame];class_q<=gold_class[frame];state<=CHECKDATA;
 end
 CHECKDATA:begin
 if(acc[j[4:0]]!=ga_q || hidden[j[4:0]]!=gh_q || (j<10&&logit[j[3:0]]!=gy_q) || (j==0&&best!=class_q))errors<=errors+1;
 fingerprint<={fingerprint[26:0],fingerprint[31:27]} ^ acc[j[4:0]] ^ {24'd0,hidden[j[4:0]]} ^ (j<10?logit[j[3:0]]:32'd0);
 if(j==0 && best==label_q)correct<=correct+1;
 if(j==31)state<=NEXT;else begin j<=j+1;state<=CHECKADDR;end
 end
 NEXT:begin
 completed<=completed+1;known<=1;changed<=0;
 if(remaining==1)begin busy<=0;done<=1;state<=IDLE;end
 else begin remaining<=remaining-1;frame<=frame+1;i<=0;state<=FADDR;end
 end
 endcase
 end
endmodule