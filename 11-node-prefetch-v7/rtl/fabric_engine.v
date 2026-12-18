// Original MCPU synchronous programmable graph. All node edges delay one logical tick.
module fabric_engine #(parameter PREFETCH=1)(input clk,input valid,output ready,input[7:0] op,input[7:0] flags,input[127:0] args,output reg done=0,output reg[7:0] status=0,output reg[1263:0] snapshot);
 localparam IDLE=0,DISPATCH=1,CLEAR=2,LOAD=3,CAPTURE=4,EVAL=5,COMMIT_TICK=6,READ_WAIT=7,READ_DONE=8;
 reg[3:0] state=CLEAR;assign ready=state==IDLE;
 reg[7:0] op_q=0,flags_q=0;reg[127:0] args_q=0;
 reg[10:0] clear_row=0,row_offset=0,step=0;
 reg[15:0] remaining=0;reg[31:0] seed=0;reg[3:0] shift=0;
 reg[31:0] epoch=0,generation=0,published=0,stalls=0,read_value=0;
 reg[63:0] ticks=0,evaluations=0,suppressed=0,cycles=0,bulk_ticks=0;
 reg[31:0] source_skips=0;
 reg memory_valid=0,quiescent=0,source_reused=0,temporal=0,shadow_temporal;
 reg[10:0] memory_offset=0,quiet_offset=0;
 reg[4:0] enabled_count=0,shadow_enabled_count;
 reg prefetch_pending=0,prefetch_mode=0,prefetch_valid=0,source_from_q=0,start_q_hit=0,start_reuse=0;reg[10:0] next_offset=0,prefetch_offset=0;
 reg[7:0] code[0:15],sa[0:15],sb[0:15],nf[0:15];
 reg[31:0] mask[0:15],imm[0:15];
 reg[7:0] shadow_code[0:15],shadow_sa[0:15],shadow_sb[0:15],shadow_nf[0:15];
 reg[31:0] shadow_mask[0:15],shadow_imm[0:15];
 reg[10:0] window[0:31],shadow_window[0:31];
 reg[31:0] out[0:15],last_a[0:15],last_b[0:15],a[0:15],b[0:15],candidate[0:15];
 reg[15:0] cache_valid=0,semantic=0,execute=0;
 reg[15:0] held[0:31];wire[15:0] memory_q[0:31];reg[31:0] active=0;reg[31:0] shadow_active;
 reg[591:0] fifo[0:15];reg[3:0] wr=0,rd=0;reg[4:0] count=0;
 wire fast_memory=!flags_q[4]&&!flags_q[2]&&!flags_q[3];
 wire prefetch_hit=fast_memory&&prefetch_valid&&prefetch_offset==args_q[82:72];
 wire reuse_start=fast_memory&&(active==0||(memory_valid&&memory_offset==args_q[82:72])||prefetch_hit);
 wire reuse_next=fast_memory&&(active==0||(memory_valid&&memory_offset==((row_offset+step)&11'h7ff)));
 wire bulk_ok=fast_memory&&!flags_q[0]&&quiescent&&step==0&&quiet_offset==row_offset&&source_reused&&(flags_q[1]||count<16);
 wire prefetch_issue=state==EVAL && prefetch_mode && remaining>1;
 wire next_source_ready=reuse_next||prefetch_pending;
 reg[591:0] popped=0;reg[15:0] emit_mask;reg[511:0] next_values;integer i,j;
 reg legal;reg legal_q=0;wire write_memory=state==DISPATCH&&op_q==5&&legal_q;
 wire read_memory=state==DISPATCH&&op_q==6&&legal_q;
 wire[4:0] command_bank=args_q[4:0];wire[10:0] command_row=args_q[18:8];
 genvar bank;
 generate for(bank=0;bank<32;bank=bank+1)begin: banks
  (* ram_style="block" *)reg[15:0] memory[0:2047];reg[15:0] q;
  wire read_en=((state==LOAD||prefetch_issue)&&active[bank])||(read_memory&&command_bank==bank);
  wire[10:0] address=read_memory?command_row:(window[bank]+(state==LOAD?row_offset:next_offset));
  always@(posedge clk)begin
   if(state==CLEAR)memory[clear_row]<=0;
   else if(write_memory&&command_bank==bank)memory[command_row]<=args_q[39:24];
   if(read_en)q<=memory[address];
  end
  assign memory_q[bank]=q;
 end endgenerate
 function[31:0] source(input[7:0] refid);begin
  if(refid<32)source={16'd0,(source_from_q?memory_q[refid]:held[refid])};
  else if(refid<48)source=out[refid-32];
  else if(refid==49)source=epoch+1;
  else source=0;
 end endfunction
 function[31:0] operate(input[7:0] c,input[31:0] x,input[31:0] y,input[31:0] k,input[31:0] prior);begin
 case(c)
 1:operate=x;2:operate=x&y;3:operate=x|y;4:operate=x^y;
 5:operate=x+y;6:operate=x-y;7:operate=x>y?x-y:y-x;
 8:operate={31'd0,x==y};9:operate={31'd0,x>y};10:operate=x!=0?y:k;
 11:operate=x&k;12:operate=prior+x;13:operate=x<y?x:y;14:operate=x>y?x:y;
 15:operate=prior>=k?0:prior+1;default:operate=prior;
 endcase end endfunction
 reg uses_b;reg[31:0] x,y;reg dirty;reg[5:0] eval_count,skip_count;
 always@*begin
 legal=flags_q==0;
 case(op_q)
 0,1,4,8:begin legal=legal&&(args_q==0);end
 2:legal=legal&&args_q[7:0]<16&&args_q[15:8]>=1&&args_q[15:8]<=15&&args_q[23:16]<=49&&args_q[31:24]<=49&&args_q[39:32]<16&&args_q[127:104]==0&&(!(args_q[15:8]==15)||args_q[34]);
 3:legal=legal&&args_q[7:0]<32&&args_q[23:8]<2048&&args_q[127:24]==0;
 5:legal=legal&&args_q[7:0]<32&&args_q[23:8]<2048&&args_q[127:40]==0;
 6:legal=legal&&args_q[7:0]<32&&args_q[23:8]<2048&&args_q[127:24]==0;
 7:legal=flags_q<32&&!(flags_q[2]&&flags_q[3])&&args_q[15:0]!=0&&args_q[31:16]<2048&&args_q[71:64]<16&&args_q[87:72]<2048&&args_q[127:88]==0;
 9:legal=legal&&args_q[7:0]<16&&args_q[127:8]==0;
 default:legal=0;
 endcase
 end
 always@*begin
 shadow_temporal=0;shadow_enabled_count=0;
 for(integer n=0;n<16;n=n+1)if(shadow_nf[n][0])begin
  shadow_enabled_count=shadow_enabled_count+1;
  shadow_temporal=shadow_temporal|shadow_nf[n][2]|(shadow_sa[n]==49)|
    ((shadow_code[n]!=1&&shadow_code[n]!=11&&shadow_code[n]!=12&&shadow_code[n]!=15)&&shadow_sb[n]==49);
 end
 shadow_active=0;
 for(integer bank_id=0;bank_id<32;bank_id=bank_id+1)begin
  for(integer node_id=0;node_id<16;node_id=node_id+1)begin
   shadow_active[bank_id]=shadow_active[bank_id] | (shadow_nf[node_id][0] &&
    (shadow_sa[node_id]==bank_id ||
     ((shadow_code[node_id]!=1&&shadow_code[node_id]!=11&&shadow_code[node_id]!=12&&shadow_code[node_id]!=15)&&shadow_sb[node_id]==bank_id)));
  end
 end
 end
 always@*begin
 emit_mask=0;next_values=0;eval_count=0;skip_count=0;
 for(integer k=0;k<16;k=k+1)begin
  next_values[k*32+:32]=execute[k]?candidate[k]:out[k];
  if(execute[k])eval_count=eval_count+1;
  if(nf[k][0]&&!semantic[k])skip_count=skip_count+1;
  if(nf[k][0]&&((nf[k][1]&&next_values[k*32+:32]!=out[k])||(nf[k][3]&&semantic[k])))emit_mask[k]=1;
 end
 snapshot=0;snapshot[31:0]=32'h364e434d;snapshot[63:56]=9;
 snapshot[95:64]=epoch;snapshot[127:96]=generation;snapshot[191:128]=ticks;snapshot[255:192]=evaluations;snapshot[319:256]=suppressed;
 snapshot[351:320]=published;snapshot[359:352]={3'd0,count};snapshot[375:360]=popped[15:0];snapshot[407:376]=popped[47:16];snapshot[439:408]=popped[79:48];snapshot[951:440]=popped[591:80];
 snapshot[983:952]=read_value;snapshot[1047:984]=cycles;snapshot[1079:1048]=stalls;snapshot[1111:1080]=active;snapshot[1127:1112]=remaining;snapshot[1143:1128]={5'd0,row_offset};snapshot[1207:1144]=bulk_ticks;snapshot[1239:1208]=source_skips;
 end
 task complete_tick(input is_no_work);begin
  quiescent<=!flags_q[2]&&!flags_q[3]&&step==0&&!temporal&&(is_no_work||(next_values=={out[15],out[14],out[13],out[12],out[11],out[10],out[9],out[8],out[7],out[6],out[5],out[4],out[3],out[2],out[1],out[0]}));
  quiet_offset<=row_offset;
  for(i=0;i<16;i=i+1)begin
   if(!is_no_work&&execute[i])out[i]<=candidate[i];
   if(nf[i][0])begin last_a[i]<=a[i];last_b[i]<=b[i];cache_valid[i]<=1;end
  end
  ticks<=ticks+1;epoch<=epoch+1;evaluations<=evaluations+(is_no_work?0:eval_count);suppressed<=suppressed+(is_no_work?enabled_count:skip_count);
  if(!is_no_work&&emit_mask!=0)begin
   published<=published+1;
   if(!flags_q[1])begin fifo[wr]<={next_values,generation,epoch+32'd1,emit_mask};wr<=wr+1;count<=count+1;end
  end
  remaining<=remaining-1;row_offset<=row_offset+step;next_offset<=next_offset+step;
  if(remaining==1)begin done<=1;state<=IDLE;end
  else if(!flags_q[1]&&(count==16||(count==15&&!is_no_work&&emit_mask!=0)))begin stalls<=stalls+1;status<=5;done<=1;state<=IDLE;end
  else begin
   source_reused<=next_source_ready;source_from_q<=prefetch_pending;state<=next_source_ready?EVAL:LOAD;
  end
  prefetch_pending<=0;
 end endtask
 initial begin
 for(integer k=0;k<16;k=k+1)begin
 code[k]=1;sa[k]=48;sb[k]=48;nf[k]=0;mask[k]=32'hffffffff;imm[k]=0;
 shadow_code[k]=1;shadow_sa[k]=48;shadow_sb[k]=48;shadow_nf[k]=0;shadow_mask[k]=32'hffffffff;shadow_imm[k]=0;
 out[k]=0;last_a[k]=0;last_b[k]=0;a[k]=0;b[k]=0;candidate[k]=0;
 end
 for(integer k=0;k<32;k=k+1)begin window[k]=0;shadow_window[k]=0;held[k]=0;end
 end
 always@(posedge clk)begin
 done<=0;
 if((state>=LOAD&&state<=COMMIT_TICK)||state==9||state==10)cycles<=cycles+1;
 case(state)
 IDLE:if(valid)begin op_q<=op;flags_q<=flags;args_q<=args;state<=11;end
 11:begin legal_q<=legal;start_q_hit<=prefetch_hit;start_reuse<=reuse_start;state<=DISPATCH;end
 DISPATCH:begin
  if(!legal_q)begin status<=2;done<=1;state<=IDLE;end
  else begin status<=0;
   case(op_q)
   0:begin done<=1;state<=IDLE;end
   1:begin
    prefetch_pending<=0;prefetch_mode<=0;prefetch_valid<=0;source_from_q<=0;prefetch_offset<=0;next_offset<=0;epoch<=0;generation<=0;active<=0;memory_valid<=0;quiescent<=0;source_reused<=0;temporal<=0;enabled_count<=0;bulk_ticks<=0;source_skips<=0;published<=0;stalls<=0;read_value<=0;ticks<=0;evaluations<=0;suppressed<=0;cycles<=0;cache_valid<=0;semantic<=0;execute<=0;
    wr<=0;rd<=0;count<=0;popped<=0;remaining<=0;clear_row<=0;row_offset<=0;
    for(i=0;i<16;i=i+1)begin
     code[i]<=1;sa[i]<=48;sb[i]<=48;nf[i]<=0;mask[i]<=32'hffffffff;imm[i]<=0;
     shadow_code[i]<=1;shadow_sa[i]<=48;shadow_sb[i]<=48;shadow_nf[i]<=0;shadow_mask[i]<=32'hffffffff;shadow_imm[i]<=0;
     out[i]<=0;last_a[i]<=0;last_b[i]<=0;a[i]<=0;b[i]<=0;candidate[i]<=0;
    end
    for(i=0;i<32;i=i+1)begin window[i]<=0;shadow_window[i]<=0;held[i]<=0;end
    state<=CLEAR;
   end
   2:begin shadow_code[args_q[3:0]]<=args_q[15:8];shadow_sa[args_q[3:0]]<=args_q[23:16];shadow_sb[args_q[3:0]]<=args_q[31:24];shadow_nf[args_q[3:0]]<=args_q[39:32];shadow_mask[args_q[3:0]]<=args_q[71:40];shadow_imm[args_q[3:0]]<=args_q[103:72];done<=1;state<=IDLE;end
   3:begin shadow_window[args_q[4:0]]<=args_q[18:8];done<=1;state<=IDLE;end
   4:begin
    for(i=0;i<16;i=i+1)begin code[i]<=shadow_code[i];sa[i]<=shadow_sa[i];sb[i]<=shadow_sb[i];nf[i]<=shadow_nf[i];mask[i]<=shadow_mask[i];imm[i]<=shadow_imm[i];end
    for(i=0;i<32;i=i+1)window[i]<=shadow_window[i];
    generation<=generation+1;active<=shadow_active;temporal<=shadow_temporal;enabled_count<=shadow_enabled_count;prefetch_valid<=0;memory_valid<=0;quiescent<=0;cache_valid<=0;done<=1;state<=IDLE;
   end
   5:begin prefetch_valid<=0;memory_valid<=0;quiescent<=0;done<=1;state<=IDLE;end
   6:begin prefetch_valid<=0;state<=READ_WAIT;end
   7:begin
    if(count==16&&!flags_q[1])begin stalls<=stalls+1;status<=5;done<=1;state<=IDLE;end
    else begin prefetch_pending<=0;prefetch_mode<=PREFETCH&&!flags_q[4]&&!flags_q[2]&&!flags_q[3]&&args_q[26:16]!=0&&active!=0;next_offset<=args_q[82:72]+args_q[26:16];remaining<=args_q[15:0];step<=args_q[26:16];row_offset<=args_q[82:72];seed<=args_q[63:32];shift<=args_q[67:64];source_reused<=start_reuse;source_from_q<=start_q_hit;state<=start_reuse?EVAL:LOAD;end
   end
   8:begin
    if(count==0)status<=6;
    else begin popped<=fifo[rd];rd<=rd+1;count<=count-1;end
    done<=1;state<=IDLE;
   end
   9:begin read_value<=out[args_q[3:0]];done<=1;state<=IDLE;end
   endcase
  end
 end
 CLEAR:if(clear_row==2047)begin clear_row<=0;done<=1;state<=IDLE;end else clear_row<=clear_row+1;
 LOAD:begin
  // BRAM data arrive after this edge. Synthetic modes are explicit diagnostic sources.
  quiescent<=0;source_reused<=0;source_from_q<=0;prefetch_valid<=0;state<=CAPTURE;
 end
 CAPTURE:begin
  if(flags_q[2]||flags_q[3])memory_valid<=0;else begin memory_valid<=1;memory_offset<=row_offset;end
  for(i=0;i<32;i=i+1)begin
   if(flags_q[2])held[i]<=seed+i*257+((epoch+1)>>shift);
   else if(flags_q[3])begin if(((epoch+1)&31)==i)held[i]<=seed+i*257+((epoch+1)>>shift);end
   else if(active[i])held[i]<=memory_q[i];
  end
  state<=EVAL;
 end
 EVAL:begin
  prefetch_pending<=prefetch_issue;prefetch_valid<=prefetch_issue;
  if(prefetch_issue)prefetch_offset<=next_offset;
  if(source_from_q)begin
   for(i=0;i<32;i=i+1)if(active[i])held[i]<=memory_q[i];
   memory_valid<=1;memory_offset<=row_offset;
  end
  if(bulk_ok)begin
   ticks<=ticks+remaining;epoch<=epoch+remaining;suppressed<=suppressed+(enabled_count*remaining);
   bulk_ticks<=bulk_ticks+remaining;source_skips<=source_skips+remaining;
   semantic<=0;execute<=0;remaining<=0;done<=1;state<=IDLE;
  end else begin
   if(source_reused)source_skips<=source_skips+1;
   for(i=0;i<16;i=i+1)begin
    a[i]<=(sa[i]==48?imm[i]:source(sa[i]))&mask[i];
    b[i]<=(sb[i]==48?imm[i]:source(sb[i]))&mask[i];
   end
   state<=10;
  end
 end
 10:begin
  for(i=0;i<16;i=i+1)begin
   uses_b=code[i]!=1&&code[i]!=11&&code[i]!=12&&code[i]!=15;
   dirty=!cache_valid[i]||nf[i][2]||a[i]!=last_a[i]||(uses_b&&b[i]!=last_b[i]);
   semantic[i]<=nf[i][0]&&dirty;execute[i]<=nf[i][0]&&(dirty||flags_q[0]);
  end
  state<=9;
 end 9:begin
  if(!flags_q[4]&&execute==0)complete_tick(1);
  else begin
  for(i=0;i<16;i=i+1)if(execute[i])candidate[i]<=(code[i]==12&&!semantic[i])?out[i]:operate(code[i],a[i],b[i],imm[i],out[i]);
  state<=COMMIT_TICK;
  end
 end
 COMMIT_TICK:complete_tick(0);
 READ_WAIT:state<=READ_DONE;
 READ_DONE:begin read_value<={16'd0,memory_q[command_bank]};done<=1;state<=IDLE;end
 endcase
 end
endmodule