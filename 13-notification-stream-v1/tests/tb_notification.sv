`timescale 1ns/1ps
module tb_notification;
 reg clk=0;always #10 clk=~clk;
 reg reset=1,in_valid=0,out_ready=0;reg[15:0]in_id=0;reg[7:0]in_kind=0;reg[6:0]in_flags=0;
 wire in_ready,out_valid;wire[31:0]out_word;wire[4:0]queued;
 attention_fifo32 dut(clk,reset,in_valid,in_ready,in_id,in_kind,in_flags,out_valid,out_ready,out_word,queued);
 integer f,r,n=0,rr,vv,ready,er,ev,ec,accepted=0,delivered=0;reg[15:0]ident;reg[7:0]kind;reg[6:0]flags;reg[31:0]ew;
 reg stalled=0;reg[31:0]previous_word=0;
 initial begin
  f=$fopen("notification-vectors.txt","r");if(!f)$fatal(1,"missing vectors");
  while(!$feof(f))begin
   r=$fscanf(f,"%d %d %h %h %h %d %d %d %h %d\n",rr,vv,ident,kind,flags,ready,er,ev,ew,ec);
   if(r==10)begin
    @(negedge clk);reset=rr;in_valid=vv;in_id=ident;in_kind=kind;in_flags=flags;out_ready=ready;
    #1;if(in_ready!==er[0]||out_valid!==ev[0]||out_word!==ew||queued!==ec[4:0])$fatal(1,"oracle mismatch cycle=%0d ready=%b/%b valid=%b/%b word=%h/%h queued=%d/%d",n,in_ready,er[0],out_valid,ev[0],out_word,ew,queued,ec);
    if(stalled&&!reset&&(!out_valid||out_word!==previous_word))$fatal(1,"stalled output changed");
    stalled=out_valid&&!out_ready;previous_word=out_word;
    if(in_valid&&in_ready)accepted=accepted+1;if(out_valid&&out_ready)delivered=delivered+1;
    @(posedge clk);#1;n=n+1;
   end
  end
  $display("ALL_NOTIFICATION_FIFO_PASS cycles=%0d accepted=%0d delivered=%0d",n,accepted,delivered);$finish;
 end
 initial begin #10000000;$fatal(1,"timeout");end
endmodule
