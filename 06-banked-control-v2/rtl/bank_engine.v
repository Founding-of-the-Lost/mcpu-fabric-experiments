// 32 independent memory/update lanes; regions are unions of complete banks.
module bank_lane #(parameter ROWS=2048, parameter AW=11, parameter BANK=0)(
 input clk,input clear,input [AW-1:0] address,input apply,input scan_clear,input scan_acc,
 input inject,input [15:0] candidate,
 output reg [26:0] sum=0,output reg [42:0] square=0,output reg [11:0] nz=0,
 output reg [26:0] check_sum=0,output reg [42:0] check_square=0,output reg [11:0] check_nz=0,
 output wire [15:0] old,output wire changed);
 (* ram_style="block" *) reg [15:0] words[0:ROWS-1];
 reg [15:0] q;
 reg [15:0] candidate_q;reg [31:0] ns_q,os_q;
 assign old=q;assign changed=q!=candidate_q;
 wire [31:0] ns=candidate*candidate,os=q*q;
 always @(posedge clk)begin
  q<=words[address];candidate_q<=candidate;ns_q<=ns;os_q<=os;
  if(clear)begin words[address]<=0;sum<=0;square<=0;nz<=0;end
  else if(apply)begin
   if(changed)begin words[address]<=candidate_q;sum<=sum+candidate_q-q;
    square<=square+{11'd0,ns_q}-{11'd0,os_q};nz<=nz+(candidate_q!=0)-(q!=0);end
  end
  if(scan_clear)begin check_sum<=0;check_square<=0;check_nz<=0;end
  else if(scan_acc)begin check_sum<=check_sum+q;check_square<=check_square+{16'd0,os};check_nz<=check_nz+(q!=0);end
  if(inject)sum<=sum^32'd1;
 end
endmodule
module bank_engine #(parameter ROWS=2048,parameter AW=11)(input clk,input cmd_valid,
 output wire cmd_ready,input [7:0] cmd_op,input [7:0] cmd_flags,input [127:0] cmd_args,
 output reg done=0,output reg [7:0] status=0,output wire [5103:0] snapshot);
 localparam IDLE=0,CLEAR=1,ADDR=2,APPLY=3,REDCLR=4,REDUCE=5,PUB=6,VCLR=7,VADDR=8,VACC=9,VCHECK=10,FINISH=11,RADDR=12,RDATA=13,PREP=14;
 reg [3:0] state=CLEAR;reg [AW-1:0] address=0;reg [16:0] index=0,limit=ROWS;
 reg [15:0] maps[0:31];reg [63:0] thresholds[0:15];reg [1:0] rules[0:15];
 reg [31:0] sums[0:15],last_sum[0:15];reg [47:0] squares[0:15],last_square[0:15];
 reg [16:0] nz[0:15],cells[0:15],last_nz[0:15];
 wire [26:0] local_sum[0:31],check_sum[0:31];wire [42:0] local_square[0:31],check_square[0:31];
 wire [11:0] local_nz[0:31],check_nz[0:31];wire [15:0] old[0:31],candidate[0:31];wire [31:0] changed_bits;
 reg [4:0] reduce_bank=0;reg [3:0] region=0;
 reg [15:0] high=0,events=0,rising=0,falling=0,errors=0;reg [7:0] first_bad=255;
 reg [31:0] epoch=0,generation=0,trace=0;reg [63:0] cycles=0,verify_cycles=0,accepted=0,changed=0,emitted=0;
 reg [15:0] frames=0,frame=0,updates=0;reg [7:0] flags=0,pattern=0,shift=0;
 reg [31:0] seed=0;reg running=0,manual=0,initializing=1,config_publish=0;
 reg [4:0] manual_bank=0;reg [15:0] manual_value=0,read_value=0,read_address=0;
 wire [31:0] mask=(32'd1<<shift)-1;
 wire selected=!flags[1]||((address&mask)==(frame&mask));
 wire timed=running&&(state==ADDR||state==PREP||state==APPLY||state==REDCLR||state==REDUCE||state==PUB);
 assign cmd_ready=state==IDLE;
 function [5:0] pop(input [31:0] bits);integer k;begin pop=0;for(k=0;k<32;k=k+1)pop=pop+bits[k];end endfunction
 wire [31:0] mismatch;
 genvar b,r;
 generate for(b=0;b<32;b=b+1)begin: banks
  wire [15:0] global_address=b*ROWS+address;
  wire [15:0] base=(global_address*16'd17)^seed[15:0];
  wire [15:0] value=pattern==0?base:pattern==1?(selected?(base+(frame+16'd1)*16'd31):old[b]):
   pattern==2?(frame[0]?16'd0:16'hffff):pattern==3?16'd0:(index[0]?16'hffff:16'd0);
  assign candidate[b]=manual?manual_value:value;
  bank_lane #(.ROWS(ROWS),.AW(AW),.BANK(b)) lane(clk,state==CLEAR,address,
   state==APPLY&&(!manual||manual_bank==b),state==VCLR,state==VACC,
   state==VCLR&&flags[2]&&running&&frame==frames-1&&b==0,candidate[b],
   local_sum[b],local_square[b],local_nz[b],check_sum[b],check_square[b],check_nz[b],old[b],changed_bits[b]);
  assign mismatch[b]=(local_sum[b]!=check_sum[b])||(local_square[b]!=check_square[b])||(local_nz[b]!=check_nz[b]);
 end
 for(r=0;r<16;r=r+1)begin: records
  assign snapshot[(96+r*32)*8+:256]={thresholds[r],15'd0,cells[r],15'd0,last_nz[r],16'd0,last_square[r],32'd0,last_sum[r]};
  assign snapshot[616*8+r*2+:2]=rules[r];
 end endgenerate
 assign snapshot[767:0]={first_bad,flags,shift,pattern,updates,frames,seed,read_address,read_value,errors,falling,rising,events,emitted,trace,32'd0,64'd0,changed,accepted,verify_cycles,cycles,generation,epoch,8'd0,status,16'd0,32'h3242434d};
 assign snapshot[608*8+:64]=64'd0;assign snapshot[620*8+:16]=high;
 assign snapshot[622*8+:128]=128'd0;
 wire [31:0] fold=sums[region]^squares[region][31:0]^{16'd0,squares[region][47:32]}^nz[region]^cells[region]^(region*32'h9e3779b9)^epoch;
 wire high_now=sums[region]>=thresholds[region];
 wire stats_changed=sums[region]!=last_sum[region]||squares[region]!=last_square[region]||nz[region]!=last_nz[region];
 wire event_now=config_publish||(rules[region][0]&&stats_changed)||(rules[region][1]&&(high_now!=high[region]));
 integer j;
 initial begin
 for(j=0;j<32;j=j+1)maps[j]=0;
 for(j=0;j<16;j=j+1)begin thresholds[j]=1;rules[j]=0;sums[j]=0;squares[j]=0;nz[j]=0;cells[j]=0;last_sum[j]=0;last_square[j]=0;last_nz[j]=0;end
 end
 always @(posedge clk)begin
 done<=0;if(timed)cycles<=cycles+1;
 if(running&&(state==VCLR||state==VADDR||state==VACC||state==VCHECK))verify_cycles<=verify_cycles+1;
 case(state)
 IDLE:if(cmd_valid)begin
  status<=0;
  case(cmd_op)
  0:begin if(cmd_flags!=0||cmd_args!=0)status<=2;done<=1;end
  1:begin
   if(cmd_flags!=0||cmd_args!=0)begin status<=2;done<=1;end
   else begin state<=CLEAR;address<=0;initializing<=1;running<=0;manual<=0;generation<=0;epoch<=0;cycles<=0;verify_cycles<=0;accepted<=0;changed<=0;emitted<=0;trace<=0;errors<=0;first_bad<=255;high<=0;events<=0;rising<=0;falling<=0;frames<=0;updates<=0;flags<=0;pattern<=0;shift<=0;seed<=0;read_value<=0;read_address<=0;
    for(j=0;j<32;j=j+1)maps[j]<=0;
    for(j=0;j<16;j=j+1)begin thresholds[j]<=1;rules[j]<=0;sums[j]<=0;squares[j]<=0;nz[j]<=0;cells[j]<=0;last_sum[j]<=0;last_square[j]<=0;last_nz[j]<=0;end
   end
  end
  2:if(cmd_flags!=0||cmd_args[7:0]>=32||cmd_args[127:24]!=0)begin status<=2;done<=1;end
   else begin maps[cmd_args[4:0]]<=cmd_args[23:8];generation<=generation+1;config_publish<=1;state<=REDCLR;end
  3:if(cmd_flags!=0||cmd_args[7:0]>=16||cmd_args[15:8]>3||cmd_args[127:80]!=0)begin status<=2;done<=1;end
   else begin thresholds[cmd_args[3:0]]<=cmd_args[79:16];rules[cmd_args[3:0]]<=cmd_args[9:8];generation<=generation+1;config_publish<=1;state<=REDCLR;end
  6:if(cmd_flags!=0||cmd_args[127:32]!=0)begin status<=2;done<=1;end
   else begin manual<=1;manual_bank<=cmd_args[15:AW];manual_value<=cmd_args[31:16];address<=cmd_args[AW-1:0];read_address<=cmd_args[15:0];accepted<=0;changed<=0;cycles<=0;verify_cycles<=0;state<=ADDR;end
  8:if((cmd_flags&8'hf9)!=0||cmd_args[15:0]==0||cmd_args[15:0]>128||cmd_args[31:16]>ROWS||cmd_args[39:32]>16||cmd_args[47:40]>4||cmd_args[127:80]!=0)begin status<=2;done<=1;end
   else begin flags<=cmd_flags;frames<=cmd_args[15:0];updates<=cmd_args[31:16];shift<=cmd_args[39:32];pattern<=cmd_args[47:40];seed<=cmd_args[79:48];limit<=cmd_args[31:16]==0?ROWS:cmd_args[31:16];
    state<=CLEAR;address<=0;index<=0;frame<=0;running<=1;manual<=0;initializing<=0;epoch<=0;cycles<=0;verify_cycles<=0;accepted<=0;changed<=0;emitted<=0;trace<=0;errors<=0;first_bad<=255;high<=0;
    for(j=0;j<16;j=j+1)begin last_sum[j]<=0;last_square[j]<=0;last_nz[j]<=0;end
   end
  9:if(cmd_flags!=0||cmd_args[127:16]!=0)begin status<=2;done<=1;end
   else begin address<=cmd_args[AW-1:0];manual_bank<=cmd_args[15:AW];read_address<=cmd_args[15:0];state<=RADDR;end
  default:begin status<=2;done<=1;end
  endcase
 end
 CLEAR:if(address==ROWS-1)begin address<=0;
  if(initializing)begin state<=IDLE;initializing<=0;done<=1;end
  else begin address<=flags[1]?0:seed[AW-1:0];state<=ADDR;end
 end else address<=address+1;
 ADDR:state<=PREP;
 PREP:state<=APPLY;
 APPLY:begin
  if(manual)begin accepted<=1;changed<=changed+changed_bits[manual_bank];read_value<=manual_value;state<=REDCLR;end
  else begin accepted<=accepted+32;changed<=changed+pop(changed_bits);
   if(index==limit-1)begin state<=REDCLR;index<=0;end
   else begin index<=index+1;address<=pattern==4&&!flags[1]?seed[AW-1:0]:(flags[1]?address+1:address+16'd40503);state<=ADDR;end
  end
 end
 REDCLR:begin
  for(j=0;j<16;j=j+1)begin sums[j]<=0;squares[j]<=0;nz[j]<=0;cells[j]<=0;end
  reduce_bank<=0;events<=0;rising<=0;falling<=0;state<=REDUCE;epoch<=epoch+1;
 end
 REDUCE:begin
  for(j=0;j<16;j=j+1)if(maps[reduce_bank][j])begin sums[j]<=sums[j]+local_sum[reduce_bank];squares[j]<=squares[j]+local_square[reduce_bank];nz[j]<=nz[j]+local_nz[reduce_bank];cells[j]<=cells[j]+ROWS;end
  if(reduce_bank==31)begin region<=0;state<=PUB;end else reduce_bank<=reduce_bank+1;
 end
 PUB:begin
  last_sum[region]<=sums[region];last_square[region]<=squares[region];last_nz[region]<=nz[region];
  if(event_now)begin events[region]<=1;emitted<=emitted+1;end
  rising[region]<=high_now&&!high[region];falling[region]<=!high_now&&high[region];high[region]<=high_now;
  trace<={trace[26:0],trace[31:27]}^fold;
  if(region==15)begin state<=VCLR;address<=0;end else region<=region+1;
 end
 VCLR:begin config_publish<=0;state<=VADDR;end
 VADDR:state<=VACC;
 VACC:if(address==ROWS-1)state<=VCHECK;else begin address<=address+1;state<=VADDR;end
 VCHECK:begin errors<=errors+pop(mismatch);if(mismatch!=0&&first_bad==255)first_bad<=0;state<=FINISH;end
 FINISH:if(running&&frame!=frames-1)begin frame<=frame+1;
  address<=flags[1]?0:(pattern==4?seed[AW-1:0]:seed[AW-1:0]+(frame+1)*limit*16'd40503);state<=ADDR;
 end else begin state<=IDLE;running<=0;manual<=0;done<=1;end
 RADDR:state<=RDATA;
 RDATA:begin read_value<=old[manual_bank];state<=IDLE;done<=1;end
 default:state<=IDLE;
 endcase
 end
endmodule