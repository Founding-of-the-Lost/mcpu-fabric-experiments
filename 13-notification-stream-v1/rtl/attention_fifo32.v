// Same-clock attention FIFO. Empty queue bypass adds no register stage.
module attention_fifo32 #(parameter DEPTH=16,parameter AW=$clog2(DEPTH))(
 input clk,input reset,input in_valid,output in_ready,
 input[15:0] in_id,input[7:0] in_kind,input[6:0] in_flags,
 output out_valid,input out_ready,output[31:0] out_word,output[AW:0] queued);
 reg[AW-1:0] rd=0,wr=0;reg[AW:0] count=0;
 (* ram_style="distributed" *) reg[30:0] memory[0:DEPTH-1];
 wire stored=count!=0;wire[30:0] payload={in_flags,in_kind,in_id};
 assign in_ready=!reset&&((count<DEPTH)||(stored&&out_ready));
 assign out_valid=!reset&&(stored||in_valid);
 assign out_word=out_valid?{1'b1,(stored?memory[rd]:payload)}:32'd0;
 assign queued=reset?0:count;
 wire store_input=in_valid&&in_ready&&(stored||!out_ready);
 wire pop_stored=!reset&&stored&&out_ready;
 always@(posedge clk)begin
  if(reset)begin rd<=0;wr<=0;count<=0;end
  else begin
   if(store_input)begin memory[wr]<=payload;wr<=wr+1'b1;end
   if(pop_stored)rd<=rd+1'b1;
   case({store_input,pop_stored})
    2'b10:count<=count+1'b1;
    2'b01:count<=count-1'b1;
    default:count<=count;
   endcase
  end
 end
 initial if(DEPTH<2||(DEPTH&(DEPTH-1))!=0)$fatal(1,"DEPTH must be a power of two >=2");
endmodule
