// 256x256 retained grid; CPU-configured overlapping regions and barrier reactions.
module grid_engine(input clk,input cmd_valid,output wire cmd_ready,input [7:0] cmd_op,
 input [7:0] cmd_flags,input [127:0] cmd_args,output reg done,output reg [7:0] status,
 output reg [5103:0] snapshot);
 initial begin done=0;status=0;end
 localparam IDLE=0,CLEAR=1,COPY=2,UADDR=3,UDATA=4,UAPPLY=5,ADV=6,PRE=7,PUB=8,
 SCLEAR=9,SADDR=10,SDATA=11,SACC=12,CHECK=13,AFTER=14,RADDR=15,RDATA=16;
 reg [4:0] state=CLEAR;

 reg [15:0] active_map[0:255],shadow_map[0:255];
 reg [63:0] threshold[0:15],shadow_threshold[0:15];
 reg [1:0] rules[0:15],shadow_rules[0:15];
 reg [63:0] sums[0:15],squares[0:15],last_sum[0:15],last_square[0:15];
 reg [31:0] nz[0:15],cells[0:15],last_nz[0:15];
 reg [63:0] check_sum[0:15],check_square[0:15];
 reg [31:0] check_nz[0:15],check_cells[0:15];
 reg [15:0] last_high=16'hffff,event_mask=0,rising=0,falling=0;
 reg [31:0] epoch=0,version=0,grid_hash=0,trace_hash=0,frame_hash=0;
 reg [63:0] cycles=0,verify_cycles=0,config_cycles=0,accepted=0,changed=0,region_ops=0,emitted=0;
 reg [15:0] errors=0;reg [7:0] first_bad=255;
 reg epoch_open=0,bench=0,configuring=0,clear_all=1;
 reg [7:0] mode=0,pattern=0,change_shift=0;
 reg [31:0] seed=0;reg [15:0] frames_requested=0,updates_requested=0,frame_index=0;
 reg [16:0] source_index=0,source_limit=0;
 reg [15:0] clear_addr=0,work_addr=0,new_q=0,map_q=0,read_value=0,read_address=0;
 reg [7:0] copy_index=0;reg [4:0] region_index=0;
 reg [15:0] scan_addr=0,scan_q=0,scan_map=0;reg [31:0] scan_square=0;
 reg [1:0] scan_kind=0; // 0: timed full recompute; 1: verifier; 2: configuration rebuild
 reg any_changed=0;
 reg signed [16:0] delta=0;reg signed [32:0] delta_square=0;reg signed [1:0] delta_nz=0;
 reg [15:0] manual_value=0;
 wire [15:0] ram_read_data;
 wire [15:0] ram_read_address=state==SADDR?scan_addr:(state==RADDR?read_address:work_addr);
 wire ram_write=state==CLEAR||(state==UAPPLY&&new_q!=ram_read_data);
 wire [15:0] ram_write_address=state==CLEAR?clear_addr:work_addr;
 wire [15:0] ram_write_data=state==CLEAR?16'd0:new_q;
 wire [15:0] old_q=ram_read_data;
 grid_ram memory(clk,ram_read_address,ram_read_data,ram_write,ram_write_address,ram_write_data);
 wire full_mode=bench&&mode[0];
 wire [31:0] linear_index=frame_index*source_limit+source_index;
 wire [15:0] generated_address=mode[1]?source_index[15:0]:(pattern==4?seed[15:0]:(linear_index*32'd40503+seed[15:0]));
 wire [15:0] base_value=(work_addr*16'd17)^seed[15:0];
 wire [31:0] selector_mask=(32'd1<<change_shift)-1;
 wire selected_cell=!mode[1]||((work_addr&selector_mask)==(frame_index&selector_mask));
 reg [15:0] generated_value;
 always @* begin
 case(pattern)
 0:generated_value=base_value;
 1:generated_value=selected_cell?(base_value+(frame_index+16'd1)*16'd31):old_q;
 2:generated_value=frame_index[0]?16'h0000:16'hffff;
 3:generated_value=0;
 4:generated_value=source_index[0]?16'hffff:16'h0000;
 default:generated_value=0;
 endcase
 end
 wire [15:0] candidate=bench?generated_value:manual_value;
 wire [31:0] new_sq=candidate*candidate,old_sq=old_q*old_q;
 wire [31:0] fold_word=sums[region_index[3:0]][31:0]^sums[region_index[3:0]][63:32]^
 squares[region_index[3:0]][31:0]^squares[region_index[3:0]][63:32]^nz[region_index[3:0]]^
 cells[region_index[3:0]]^(region_index*32'h9e3779b9)^epoch;
 wire high_now=sums[region_index[3:0]]>=threshold[region_index[3:0]];
 wire stats_differ=sums[region_index[3:0]]!=last_sum[region_index[3:0]]||squares[region_index[3:0]]!=last_square[region_index[3:0]]||nz[region_index[3:0]]!=last_nz[region_index[3:0]];
 wire publish_event=configuring||(rules[region_index[3:0]][0]&&stats_differ)||(rules[region_index[3:0]][1]&&(high_now!=last_high[region_index[3:0]]));
 wire timed=state==UADDR||state==UDATA||state==UAPPLY||state==ADV||state==PRE||state==PUB||
 ((state==SCLEAR||state==SADDR||state==SDATA||state==SACC)&&scan_kind==0);
 assign cmd_ready=state==IDLE;
 function [4:0] popcount(input [15:0] bits);integer k;begin popcount=0;for(k=0;k<16;k=k+1)popcount=popcount+bits[k];end endfunction
 integer r;
 always @* begin
 snapshot=0;if(state==IDLE)begin snapshot[31:0]=32'h3147434d;snapshot[55:48]=status;snapshot[63:56]={7'd0,epoch_open};
 snapshot[95:64]=epoch;snapshot[127:96]=version;snapshot[191:128]=cycles;snapshot[255:192]=verify_cycles;
 snapshot[319:256]=accepted;snapshot[383:320]=changed;snapshot[447:384]=region_ops;snapshot[479:448]=grid_hash;
 snapshot[511:480]=trace_hash;snapshot[575:512]=emitted;snapshot[591:576]=event_mask;snapshot[607:592]=rising;
 snapshot[623:608]=falling;snapshot[639:624]=errors;snapshot[655:640]=read_value;snapshot[671:656]=read_address;
 snapshot[703:672]=seed;snapshot[719:704]=frames_requested;snapshot[735:720]=updates_requested;
 snapshot[743:736]=pattern;snapshot[751:744]=change_shift;snapshot[759:752]=mode;snapshot[767:760]=first_bad;
 for(integer k=0;k<16;k=k+1)begin
 snapshot[768+k*256+:64]=last_sum[k];snapshot[832+k*256+:64]=last_square[k];
 snapshot[896+k*256+:32]=last_nz[k];snapshot[928+k*256+:32]=cells[k];snapshot[960+k*256+:64]=threshold[k];
 snapshot[4928+k*2+:2]=rules[k];
 end
 snapshot[4927:4864]=config_cycles;snapshot[4975:4960]=last_high;snapshot[5023:4992]=frame_hash;
 end
 end
 always @(posedge clk)begin
 done<=0;
 if(configuring)config_cycles<=config_cycles+1;
 else if(timed)cycles<=cycles+1;
 if((state==SCLEAR||state==SADDR||state==SDATA||state==SACC||state==CHECK)&&scan_kind==1)verify_cycles<=verify_cycles+1;
 case(state)
 IDLE:if(cmd_valid)begin
 status<=0;
 case(cmd_op)
 0:if(cmd_flags!=0||cmd_args!=0)begin status<=2;done<=1;end else done<=1;
 1:if(cmd_flags!=0||cmd_args!=0)begin status<=2;done<=1;end else begin clear_all<=1;clear_addr<=0;state<=CLEAR;epoch_open<=0;bench<=0;configuring<=0;epoch<=0;version<=0;cycles<=0;verify_cycles<=0;config_cycles<=0;accepted<=0;changed<=0;region_ops<=0;emitted<=0;errors<=0;first_bad<=255;trace_hash<=0;frame_hash<=0;grid_hash<=0;event_mask<=0;rising<=0;falling<=0;last_high<=16'hffff;mode<=0;pattern<=0;seed<=0;change_shift<=0;frames_requested<=0;updates_requested<=0;read_value<=0;read_address<=0;end
 2:if(cmd_flags!=0||cmd_args[127:24]!=0)begin status<=2;done<=1;end else if(epoch_open)begin status<=3;done<=1;end else begin shadow_map[cmd_args[7:0]]<=cmd_args[23:8];done<=1;end
 3:if(cmd_flags!=0||cmd_args[7:0]>=16||cmd_args[15:8]>3||cmd_args[127:80]!=0)begin status<=2;done<=1;end else if(epoch_open)begin status<=3;done<=1;end else begin shadow_rules[cmd_args[3:0]]<=cmd_args[9:8];shadow_threshold[cmd_args[3:0]]<=cmd_args[79:16];done<=1;end
 4:if(cmd_flags!=0||cmd_args!=0)begin status<=2;done<=1;end else if(epoch_open)begin status<=3;done<=1;end else begin
 configuring<=1;config_cycles<=0;copy_index<=0;state<=COPY;version<=version+1;cycles<=0;verify_cycles<=0;accepted<=0;changed<=0;region_ops<=0;emitted<=0;errors<=0;first_bad<=255;trace_hash<=0;frame_hash<=0;event_mask<=0;rising<=0;falling<=0;
 for(r=0;r<16;r=r+1)begin cells[r]<=0;sums[r]<=0;squares[r]<=0;nz[r]<=0;end
 end
 5:if(cmd_flags!=0||cmd_args!=0)begin status<=2;done<=1;end else if(epoch_open)begin status<=3;done<=1;end else begin epoch_open<=1;bench<=0;cycles<=0;verify_cycles<=0;config_cycles<=0;accepted<=0;changed<=0;region_ops<=0;emitted<=0;errors<=0;first_bad<=255;trace_hash<=0;frame_hash<=0;event_mask<=0;rising<=0;falling<=0;done<=1;mode<=0;pattern<=0;seed<=0;frames_requested<=0;updates_requested<=0;change_shift<=0;end
 6:if(cmd_flags!=0||cmd_args[127:32]!=0)begin status<=2;done<=1;end else if(!epoch_open)begin status<=3;done<=1;end else begin work_addr<=cmd_args[15:0];manual_value<=cmd_args[31:16];state<=UADDR;end
 7:if(cmd_flags!=0||cmd_args!=0)begin status<=2;done<=1;end else if(!epoch_open)begin status<=3;done<=1;end else begin state<=PRE;bench<=0;end
 8:if(cmd_flags>7||cmd_args[15:0]==0||cmd_args[15:0]>128||cmd_args[39:32]>16||cmd_args[47:40]>4||cmd_args[127:80]!=0)begin status<=2;done<=1;end else if(epoch_open)begin status<=3;done<=1;end else begin
 mode<=cmd_flags;frames_requested<=cmd_args[15:0];updates_requested<=cmd_args[31:16];change_shift<=cmd_args[39:32];pattern<=cmd_args[47:40];seed<=cmd_args[79:48];
 source_limit<=cmd_flags[1]?17'd65536:(cmd_args[31:16]==0?17'd65536:{1'b0,cmd_args[31:16]});
 frame_index<=0;source_index<=0;bench<=1;clear_all<=0;clear_addr<=0;state<=CLEAR;epoch<=0;cycles<=0;verify_cycles<=0;config_cycles<=0;accepted<=0;changed<=0;region_ops<=0;emitted<=0;errors<=0;first_bad<=255;trace_hash<=0;frame_hash<=0;event_mask<=0;rising<=0;falling<=0;any_changed<=0;
 end
 9:if(cmd_flags!=0||cmd_args[127:16]!=0)begin status<=2;done<=1;end else begin read_address<=cmd_args[15:0];state<=RADDR;end
 default:begin status<=2;done<=1;end
 endcase
 end
 CLEAR:begin

 if(clear_addr<16)begin
 sums[clear_addr[3:0]]<=0;squares[clear_addr[3:0]]<=0;nz[clear_addr[3:0]]<=0;last_sum[clear_addr[3:0]]<=0;last_square[clear_addr[3:0]]<=0;last_nz[clear_addr[3:0]]<=0;
 if(clear_all)begin cells[clear_addr[3:0]]<=0;threshold[clear_addr[3:0]]<=0;shadow_threshold[clear_addr[3:0]]<=0;rules[clear_addr[3:0]]<=0;shadow_rules[clear_addr[3:0]]<=0;end
 last_high[clear_addr[3:0]]<=clear_all?1'b1:(threshold[clear_addr[3:0]]==0);
 end
 if(clear_all&&clear_addr<256)begin active_map[clear_addr[7:0]]<=0;shadow_map[clear_addr[7:0]]<=0;end
 if(clear_addr==65535)begin
 if(bench)begin work_addr<=mode[1]?16'd0:seed[15:0];state<=UADDR;end else begin state<=IDLE;done<=1;end
 end else clear_addr<=clear_addr+1;
 end
 COPY:begin
 active_map[copy_index]<=shadow_map[copy_index];
 for(r=0;r<16;r=r+1)if(shadow_map[copy_index][r])cells[r]<=cells[r]+256;
 if(copy_index<16)begin threshold[copy_index[3:0]]<=shadow_threshold[copy_index[3:0]];rules[copy_index[3:0]]<=shadow_rules[copy_index[3:0]];end
 if(copy_index==255)begin scan_kind<=2;state<=SCLEAR;end else copy_index<=copy_index+1;
 end
 UADDR:begin map_q<=active_map[{work_addr[15:12],work_addr[7:4]}];state<=UDATA;end
 UDATA:begin
 new_q<=candidate;delta<=$signed({1'b0,candidate})-$signed({1'b0,old_q});
 delta_square<=$signed({1'b0,new_sq})-$signed({1'b0,old_sq});delta_nz<=$signed({1'b0,(candidate!=0)})-$signed({1'b0,(old_q!=0)});state<=UAPPLY;
 end
 UAPPLY:begin
 accepted<=accepted+1;
 if(new_q!=old_q)begin
 changed<=changed+1;any_changed<=1;
 if(!full_mode)begin
 region_ops<=region_ops+popcount(map_q);
 for(r=0;r<16;r=r+1)if(map_q[r])begin sums[r]<=sums[r]+{{47{delta[16]}},delta};squares[r]<=squares[r]+{{31{delta_square[32]}},delta_square};nz[r]<=nz[r]+{{30{delta_nz[1]}},delta_nz};end
 end
 end
 state<=ADV;
 end
 ADV:if(!bench)begin state<=IDLE;done<=1;end else if(source_index+1==source_limit)begin
 if(full_mode&&any_changed)begin scan_kind<=0;state<=SCLEAR;end else state<=PRE;
 end else begin
 source_index<=source_index+1;
 work_addr<=mode[1]?(source_index[15:0]+16'd1):(pattern==4?seed[15:0]:((frame_index*source_limit+source_index+1)*32'd40503+seed[15:0]));state<=UADDR;
 end
 PRE:begin
 if(!configuring)epoch<=epoch+1;
 if(bench&&mode[2]&&frame_index+1==frames_requested)sums[0]<=sums[0]^64'd1;
 event_mask<=0;rising<=0;falling<=0;frame_hash<=0;region_index<=0;state<=PUB;
 end
 PUB:begin
 trace_hash<={trace_hash[26:0],trace_hash[31:27]}^fold_word;frame_hash<={frame_hash[26:0],frame_hash[31:27]}^fold_word;
 if(publish_event)begin event_mask[region_index[3:0]]<=1;emitted<=emitted+1;end
 if(configuring)begin rising[region_index[3:0]]<=high_now;falling[region_index[3:0]]<=0;end
 else if(rules[region_index[3:0]][1])begin rising[region_index[3:0]]<=high_now&&!last_high[region_index[3:0]];falling[region_index[3:0]]<=!high_now&&last_high[region_index[3:0]];end
 last_sum[region_index[3:0]]<=sums[region_index[3:0]];last_square[region_index[3:0]]<=squares[region_index[3:0]];last_nz[region_index[3:0]]<=nz[region_index[3:0]];last_high[region_index[3:0]]<=high_now;
 if(region_index==15)begin scan_kind<=1;state<=SCLEAR;end else region_index<=region_index+1;
 end
 SCLEAR:begin
 scan_addr<=0;
 for(r=0;r<16;r=r+1)begin
 if(scan_kind==1)begin check_sum[r]<=0;check_square[r]<=0;check_nz[r]<=0;check_cells[r]<=0;end
 else begin sums[r]<=0;squares[r]<=0;nz[r]<=0;end
 end
 if(scan_kind==1)grid_hash<=0;
 state<=SADDR;
 end
 SADDR:begin scan_map<=active_map[{scan_addr[15:12],scan_addr[7:4]}];state<=SDATA;end
 SDATA:begin scan_q<=ram_read_data;scan_square<=ram_read_data*ram_read_data;state<=SACC;end
 SACC:begin
 if(scan_kind==1)begin
 grid_hash<={grid_hash[24:0],grid_hash[31:25]}^{scan_addr,scan_q};
 for(r=0;r<16;r=r+1)if(scan_map[r])begin check_sum[r]<=check_sum[r]+scan_q;check_square[r]<=check_square[r]+scan_square;check_nz[r]<=check_nz[r]+(scan_q!=0);check_cells[r]<=check_cells[r]+1;end
 end else if(scan_q!=0)begin
 if(scan_kind==0)region_ops<=region_ops+popcount(scan_map);
 for(r=0;r<16;r=r+1)if(scan_map[r])begin sums[r]<=sums[r]+scan_q;squares[r]<=squares[r]+scan_square;nz[r]<=nz[r]+1;end
 end
 if(scan_addr==65535)begin if(scan_kind==1)begin region_index<=0;state<=CHECK;end else state<=PRE;end else begin scan_addr<=scan_addr+1;state<=SADDR;end
 end
 CHECK:begin
 if(sums[region_index[3:0]]!=check_sum[region_index[3:0]]||squares[region_index[3:0]]!=check_square[region_index[3:0]]||nz[region_index[3:0]]!=check_nz[region_index[3:0]]||cells[region_index[3:0]]!=check_cells[region_index[3:0]])begin errors<=errors+1;if(first_bad==255)first_bad<={4'd0,region_index[3:0]};end
 if(region_index==15)state<=AFTER;else region_index<=region_index+1;
 end
 AFTER:begin
 if(configuring)begin configuring<=0;state<=IDLE;done<=1;end
 else if(bench&&frame_index+1<frames_requested)begin frame_index<=frame_index+1;source_index<=0;any_changed<=0;work_addr<=mode[1]?16'd0:(pattern==4?seed[15:0]:(((frame_index+1)*source_limit)*32'd40503+seed[15:0]));state<=UADDR;end
 else begin bench<=0;epoch_open<=0;state<=IDLE;done<=1;end
 end
 RADDR:begin state<=RDATA;end
 RDATA:begin read_value<=ram_read_data;state<=IDLE;done<=1;end
 endcase
 end
endmodule