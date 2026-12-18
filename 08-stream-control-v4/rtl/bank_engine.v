// 32 independent memory/update lanes; regions are unions of complete banks.
module bank_lane #(parameter ROWS=2048, parameter AW=11, parameter BANK=0)(
 input clk,input clear,input [AW-1:0] address,input apply,input scan_clear,input scan_acc,
 input inject,input [15:0] candidate,
 output reg [26:0] sum=0,output reg [42:0] square=0,output reg [11:0] nz=0,
 output reg [26:0] check_sum=0,output reg [42:0] check_square=0,output reg [11:0] check_nz=0,
 output wire [15:0] old,output wire changed,
 input read_enable,input capture,input clear_dirty,output reg dirty=0,input [AW-1:0] write_address);
 (* ram_style="block" *) reg [15:0] words[0:ROWS-1];
 reg [15:0] q;
 reg [15:0] old_q;reg [15:0] candidate_q;reg [31:0] ns_q,os_q;
 assign old=q;assign changed=old_q!=candidate_q;
 wire [31:0] ns=candidate*candidate,os=q*q;
 wire memory_write=clear||(apply&&changed);
 wire [AW-1:0] memory_write_address=clear?address:write_address;
 wire [15:0] memory_write_data=clear?16'd0:candidate_q;
 always @(posedge clk)begin
  if(read_enable)q<=words[address];
  if(memory_write)words[memory_write_address]<=memory_write_data;
  if(capture)begin candidate_q<=candidate;old_q<=q;ns_q<=ns;os_q<=os;end
  if(clear||clear_dirty)dirty<=0;else if(apply&&changed)dirty<=1;
  if(clear)begin sum<=0;square<=0;nz<=0;end
  else if(apply)begin
   if(changed)begin sum<=sum+candidate_q-old_q;
    square<=square+{11'd0,ns_q}-{11'd0,os_q};nz<=nz+(candidate_q!=0)-(old_q!=0);end
  end
  if(scan_clear)begin check_sum<=0;check_square<=0;check_nz<=0;end
  else if(scan_acc)begin check_sum<=check_sum+q;check_square<=check_square+{16'd0,os};check_nz<=check_nz+(q!=0);end
  if(inject)sum<=sum^32'd1;
 end
endmodule
module bank_engine #(parameter ROWS=2048,parameter AW=11)(input clk,input cmd_valid,
 output wire cmd_ready,input [7:0] cmd_op,input [7:0] cmd_flags,input [127:0] cmd_args,
 output reg done=0,output reg [7:0] status=0,output wire [5103:0] snapshot);
 localparam IDLE=0,CLEAR=1,ADDR=2,APPLY=3,REDCLR=4,REDUCE=5,PUB=6,VCLR=7,VADDR=8,VACC=9,VCHECK=10,FINISH=11,RADDR=12,RDATA=13,PREP=14,DISPATCH=15,STREAM=16,VERIFY=17;
 reg [7:0] op_q=255,flags_q=0;reg [127:0] args_q=0;
 function valid_request(input [7:0] op,input [7:0] fl,input [127:0] a);
 begin case(op)
  0,1:valid_request=fl==0&&a==0;
  2:valid_request=fl==0&&a[7:0]<32&&a[127:24]==0;
  3:valid_request=fl==0&&a[7:0]<16&&a[15:8]<4&&a[127:80]==0;
  6:valid_request=fl==0&&a[127:32]==0;
  8:valid_request=(fl&8'he0)==0&&(!fl[4]||fl[1])&&a[15:0]!=0&&a[15:0]<=128&&a[31:16]<=ROWS&&a[39:32]<=16&&a[47:40]<=4&&a[127:112]==0;
  9:valid_request=fl==0&&a[127:16]==0;
  default:valid_request=0;
 endcase end endfunction
 reg [4:0] state=CLEAR;reg [AW-1:0] address=0;reg [16:0] index=0,limit=ROWS;
 reg [15:0] maps[0:31];reg [63:0] thresholds[0:15];reg [1:0] rules[0:15];
 reg [31:0] sums[0:15],last_sum[0:15];reg [47:0] squares[0:15],last_square[0:15];
 reg [16:0] nz[0:15],cells[0:15],last_nz[0:15];
 wire [26:0] local_sum[0:31],check_sum[0:31];wire [42:0] local_square[0:31],check_square[0:31];
 wire [11:0] local_nz[0:31],check_nz[0:31];wire [15:0] old[0:31],candidate[0:31];wire [31:0] changed_bits;
 reg [4:0] reduce_bank=0;reg [3:0] region=0;
 reg [31:0] pending=0,active_lanes=32'hffffffff;reg config_rebuild=0;
 reg [26:0] cached_sum[0:31];reg [42:0] cached_square[0:31];reg [11:0] cached_nz[0:31];
 wire [31:0] dirty_bits,mapped_banks;reg [63:0] reductions=0;reg [31:0] compute_reads=0;
 function [4:0] first(input [31:0] bits);integer k;begin first=0;for(k=31;k>=0;k=k-1)if(bits[k])first=k;end endfunction
 reg [15:0] high=0,events=0,rising=0,falling=0,errors=0;reg [7:0] first_bad=255;
 reg [31:0] epoch=0,generation=0,trace=0;reg [63:0] cycles=0,verify_cycles=0,accepted=0,changed=0,emitted=0;
 reg [15:0] frames=0,frame=0,updates=0;reg [7:0] flags=0,pattern=0,shift=0;
 reg [31:0] seed=0;reg running=0,manual=0,initializing=1,config_publish=0;
 reg [4:0] manual_bank=0;reg [15:0] manual_value=0,read_value=0,read_address=0;
 reg verify_tail=0;
 reg capture_valid=0,apply_valid=0;reg [AW-1:0] capture_address=0,apply_address=0;
 reg [16:0] completed=0;
 wire stream_mode=flags[1]&&!flags[4];
 wire slow_check=running&&flags[4];
 wire verify_issue=state==VERIFY&&!verify_tail;
 wire issue=(state==STREAM)&&(index<limit);
 wire [AW-1:0] value_address=state==STREAM?capture_address:address;
 wire [AW-1:0] write_address=state==STREAM?apply_address:address;
 wire applying=state==APPLY||(state==STREAM&&apply_valid);
 wire capturing=state==PREP||(state==STREAM&&capture_valid);
 wire full_rebuild=config_rebuild||(running&&flags[0]);
 wire [31:0] target_banks=full_rebuild?32'hffffffff:(dirty_bits&mapped_banks);
 wire [31:0] remaining=pending&~(32'd1<<reduce_bank);
 wire [31:0] mask=(32'd1<<shift)-1;
 wire selected=!flags[1]||((value_address&mask)==(frame&mask));
 wire timed=running&&(state==ADDR||state==PREP||state==APPLY||state==STREAM||state==REDCLR||state==REDUCE||state==PUB);
 assign cmd_ready=state==IDLE;
 function [5:0] pop(input [31:0] bits);integer k;begin pop=0;for(k=0;k<32;k=k+1)pop=pop+bits[k];end endfunction
 wire [31:0] mismatch;
 genvar b,r;
 generate for(b=0;b<32;b=b+1)begin: banks
  wire [15:0] global_address=b*ROWS+value_address;
  wire [15:0] base=(global_address*16'd17)^seed[15:0];
  wire [15:0] value=pattern==0?base:pattern==1?(selected?(base+(frame+16'd1)*16'd31):old[b]):
   pattern==2?(frame[0]?16'd0:16'hffff):pattern==3?16'd0:((state==STREAM?capture_address[0]:index[0])?16'hffff:16'd0);
  assign candidate[b]=manual?manual_value:value;
  bank_lane #(.ROWS(ROWS),.AW(AW),.BANK(b)) lane(clk,state==CLEAR,address,
   applying&&(manual?manual_bank==b:active_lanes[b]),state==VCLR,(state==VACC||state==VERIFY),
   state==VCLR&&flags[2]&&running&&frame==frames-1&&b==0,candidate[b],
   local_sum[b],local_square[b],local_nz[b],check_sum[b],check_square[b],check_nz[b],old[b],changed_bits[b],
   flags[3]||state==VADDR||(state==VCLR&&!slow_check)||verify_issue||((state==ADDR||issue)&&(manual?manual_bank==b:active_lanes[b]))||(state==RADDR&&manual_bank==b),
   flags[3]||(capturing&&(manual?manual_bank==b:active_lanes[b])),state==VCLR,dirty_bits[b],write_address);
  assign mapped_banks[b]=maps[b]!=0;
  assign mismatch[b]=(local_sum[b]!=check_sum[b])||(local_square[b]!=check_square[b])||(local_nz[b]!=check_nz[b]);
 end
 for(r=0;r<16;r=r+1)begin: records
  assign snapshot[(96+r*32)*8+:256]={thresholds[r],15'd0,cells[r],15'd0,last_nz[r],16'd0,last_square[r],32'd0,last_sum[r]};
  assign snapshot[616*8+r*2+:2]=rules[r];
 end endgenerate
 assign snapshot[767:0]={first_bad,flags,shift,pattern,updates,frames,seed,read_address,read_value,errors,falling,rising,events,emitted,trace,compute_reads,reductions,changed,accepted,verify_cycles,cycles,generation,epoch,8'd0,status,16'd0,32'h3450434d};
 assign snapshot[608*8+:64]=64'd0;assign snapshot[620*8+:16]=high;
 assign snapshot[622*8+:16]=16'd0;assign snapshot[624*8+:32]=active_lanes;assign snapshot[628*8+:80]=80'd0;
 wire [31:0] fold=sums[region]^squares[region][31:0]^{16'd0,squares[region][47:32]}^nz[region]^cells[region]^(region*32'h9e3779b9)^epoch;
 wire high_now=sums[region]>=thresholds[region];
 wire stats_changed=sums[region]!=last_sum[region]||squares[region]!=last_square[region]||nz[region]!=last_nz[region];
 wire event_now=config_publish||(rules[region][0]&&stats_changed)||(rules[region][1]&&(high_now!=high[region]));
 integer j;
 initial begin
 for(j=0;j<32;j=j+1)begin maps[j]=0;cached_sum[j]=0;cached_square[j]=0;cached_nz[j]=0;end
 for(j=0;j<16;j=j+1)begin thresholds[j]=1;rules[j]=0;sums[j]=0;squares[j]=0;nz[j]=0;cells[j]=0;last_sum[j]=0;last_square[j]=0;last_nz[j]=0;end
 end
 always @(posedge clk)begin
 done<=0;if(timed)begin cycles<=cycles+1;compute_reads<=compute_reads+(flags[3]?32:((state==ADDR||issue)?pop(active_lanes):0));end
 if(running&&(state==VCLR||state==VADDR||state==VACC||state==VERIFY||state==VCHECK))verify_cycles<=verify_cycles+1;
 case(state)
 IDLE:if(cmd_valid)begin
  args_q<=cmd_args;flags_q<=cmd_flags;op_q<=valid_request(cmd_op,cmd_flags,cmd_args)?cmd_op:8'hff;state<=DISPATCH;
 end
 DISPATCH:begin
  status<=0;
  state<=IDLE;
  case(op_q)
  0:begin done<=1;end
  1:begin
   begin state<=CLEAR;address<=0;initializing<=1;running<=0;manual<=0;generation<=0;reductions<=0;compute_reads<=0;active_lanes<=32'hffffffff;config_rebuild<=0;epoch<=0;cycles<=0;verify_cycles<=0;accepted<=0;changed<=0;emitted<=0;trace<=0;errors<=0;first_bad<=255;high<=0;events<=0;rising<=0;falling<=0;frames<=0;updates<=0;flags<=0;pattern<=0;shift<=0;seed<=0;read_value<=0;read_address<=0;
    for(j=0;j<32;j=j+1)begin maps[j]<=0;cached_sum[j]<=0;cached_square[j]<=0;cached_nz[j]<=0;end
    for(j=0;j<16;j=j+1)begin thresholds[j]<=1;rules[j]<=0;sums[j]<=0;squares[j]<=0;nz[j]<=0;cells[j]<=0;last_sum[j]<=0;last_square[j]<=0;last_nz[j]<=0;end
   end
  end
  2:begin maps[args_q[4:0]]<=args_q[23:8];generation<=generation+1;config_publish<=1;config_rebuild<=1;reductions<=0;compute_reads<=0;state<=REDCLR;end
  3:begin thresholds[args_q[3:0]]<=args_q[79:16];rules[args_q[3:0]]<=args_q[9:8];generation<=generation+1;config_publish<=1;config_rebuild<=0;reductions<=0;compute_reads<=0;state<=REDCLR;end
  6:begin manual<=1;manual_bank<=args_q[15:AW];manual_value<=args_q[31:16];address<=args_q[AW-1:0];read_address<=args_q[15:0];accepted<=0;changed<=0;cycles<=0;verify_cycles<=0;reductions<=0;compute_reads<=0;state<=ADDR;end
  8:begin flags<=flags_q;frames<=args_q[15:0];updates<=args_q[31:16];shift<=args_q[39:32];pattern<=args_q[47:40];seed<=args_q[79:48];limit<=args_q[31:16]==0?ROWS:args_q[31:16];
    active_lanes<=args_q[111:80]==0?32'hffffffff:args_q[111:80];reductions<=0;compute_reads<=0;config_rebuild<=0;
    for(j=0;j<32;j=j+1)begin cached_sum[j]<=0;cached_square[j]<=0;cached_nz[j]<=0;end
    capture_valid<=0;apply_valid<=0;completed<=0;
    state<=CLEAR;address<=0;index<=0;frame<=0;running<=1;manual<=0;initializing<=0;epoch<=0;cycles<=0;verify_cycles<=0;accepted<=0;changed<=0;emitted<=0;trace<=0;errors<=0;first_bad<=255;high<=0;
    for(j=0;j<16;j=j+1)begin last_sum[j]<=0;last_square[j]<=0;last_nz[j]<=0;sums[j]<=0;squares[j]<=0;nz[j]<=0;end
   end
  9:begin address<=args_q[AW-1:0];manual_bank<=args_q[15:AW];read_address<=args_q[15:0];state<=RADDR;end
  default:begin status<=2;done<=1;end
  endcase
 end
 CLEAR:if(address==ROWS-1)begin address<=0;
  if(initializing)begin state<=IDLE;initializing<=0;done<=1;end
  else begin address<=flags[1]?0:seed[AW-1:0];state<=stream_mode?STREAM:ADDR;capture_valid<=0;apply_valid<=0;completed<=0;end
 end else address<=address+1;
 ADDR:state<=PREP;
 PREP:state<=APPLY;
 APPLY:begin
  if(manual)begin accepted<=1;changed<=changed+changed_bits[manual_bank];read_value<=manual_value;state<=REDCLR;end
  else begin accepted<=accepted+pop(active_lanes);changed<=changed+pop(changed_bits&active_lanes);
   if(index==limit-1)begin state<=REDCLR;index<=0;end
   else begin index<=index+1;address<=pattern==4&&!flags[1]?seed[AW-1:0]:(flags[1]?address+1:address+16'd40503);state<=ADDR;end
  end
 end
 STREAM:begin
  capture_valid<=issue;apply_valid<=capture_valid;
  if(issue)begin capture_address<=address;address<=address+1;index<=index+1;end
  if(capture_valid)apply_address<=capture_address;
  if(apply_valid)begin
   accepted<=accepted+pop(active_lanes);changed<=changed+pop(changed_bits&active_lanes);
   completed<=completed+1;
   if(completed==limit-1)begin state<=REDCLR;index<=0;capture_valid<=0;apply_valid<=0;end
  end
 end
 REDCLR:begin
  if(full_rebuild)for(j=0;j<16;j=j+1)begin sums[j]<=0;squares[j]<=0;nz[j]<=0;cells[j]<=0;end
  pending<=target_banks;reduce_bank<=first(target_banks);events<=0;rising<=0;falling<=0;epoch<=epoch+1;
  region<=0;state<=target_banks==0?PUB:REDUCE;
 end
 REDUCE:begin
  for(j=0;j<16;j=j+1)if(maps[reduce_bank][j])begin
   sums[j]<=sums[j]+local_sum[reduce_bank]-(full_rebuild?27'd0:cached_sum[reduce_bank]);
   squares[j]<=squares[j]+local_square[reduce_bank]-(full_rebuild?43'd0:cached_square[reduce_bank]);
   nz[j]<=nz[j]+local_nz[reduce_bank]-(full_rebuild?12'd0:cached_nz[reduce_bank]);
   if(full_rebuild)cells[j]<=cells[j]+ROWS;
  end
  cached_sum[reduce_bank]<=local_sum[reduce_bank];cached_square[reduce_bank]<=local_square[reduce_bank];cached_nz[reduce_bank]<=local_nz[reduce_bank];
  reductions<=reductions+1;pending<=remaining;reduce_bank<=first(remaining);
  if(remaining==0)begin region<=0;state<=PUB;end
 end
 PUB:begin
  last_sum[region]<=sums[region];last_square[region]<=squares[region];last_nz[region]<=nz[region];
  if(event_now)begin events[region]<=1;emitted<=emitted+1;end
  rising[region]<=high_now&&!high[region];falling[region]<=!high_now&&high[region];high[region]<=high_now;
  trace<={trace[26:0],trace[31:27]}^fold;
  if(region==15)begin state<=VCLR;address<=0;end else region<=region+1;
 end
 VCLR:begin config_publish<=0;config_rebuild<=0;
  if(slow_check)state<=VADDR;else begin state<=VERIFY;address<=ROWS==1?0:1;verify_tail<=ROWS==1;end
 end
 VERIFY:if(verify_tail)state<=VCHECK;else if(address==ROWS-1)verify_tail<=1;else address<=address+1;
 VADDR:state<=VACC;
 VACC:if(address==ROWS-1)state<=VCHECK;else begin address<=address+1;state<=VADDR;end
 VCHECK:begin errors<=errors+pop(mismatch);if(mismatch!=0&&first_bad==255)first_bad<=0;state<=FINISH;end
 FINISH:if(running&&frame!=frames-1)begin frame<=frame+1;
  address<=flags[1]?0:(pattern==4?seed[AW-1:0]:seed[AW-1:0]+(frame+1)*limit*16'd40503);state<=stream_mode?STREAM:ADDR;capture_valid<=0;apply_valid<=0;completed<=0;
 end else begin state<=IDLE;running<=0;manual<=0;done<=1;end
 RADDR:state<=RDATA;
 RDATA:begin read_value<=old[manual_bank];state<=IDLE;done<=1;end
 default:state<=IDLE;
 endcase
 end
endmodule