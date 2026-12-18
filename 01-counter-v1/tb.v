`timescale 1ns/1ps
module tb;
 reg clk=0; always #10 clk=~clk;
 reg reset=1,valid=0,out_ready=1,bypass=0;
 reg [4:0] address=0;
 reg [255:0] data=0;
 reg [31:0] mask=32'hffffffff;
 wire ready,out_valid;
 wire [4:0] out_address;
 wire [255:0] out_data;
 wire [7:0] changed;
 mcpu_bank dut(clk,reset,valid,ready,address,data,mask,bypass,out_valid,out_ready,out_address,out_data,changed);
 reg [31:0] state[0:255];
 reg [31:0] known=0;
 reg expected_valid=0;
 reg [7:0] expected_changed=0;
 reg [255:0] expected_data=0;
 reg [4:0] expected_address=0;
 reg [31:0] rng=32'h12345678;
 integer step,lane,idx,accepted=0,events=0;
 function [31:0] next_rng(input [31:0] x);
 reg [31:0] v;begin v=x^(x<<13);v=v^(v>>17);next_rng=v^(v<<5);end endfunction
 task check;
 begin
 if(out_valid!==expected_valid) $fatal(1,"valid mismatch");
 if(out_valid && (changed!==expected_changed || out_data!==expected_data || out_address!==expected_address)) $fatal(1,"payload mismatch");
 end endtask
 initial begin
 for(idx=0;idx<256;idx=idx+1) state[idx]=0;
 for(step=0;step<6000;step=step+1) begin
 @(negedge clk);
 reset=(step==0 || step==2000 || step==4000);
 if(step<2000) begin mask=32'hffffffff;bypass=0;end
 else if(step<4000) begin mask=32'h000000ff;bypass=0;end
 else begin mask=0;bypass=1;end
 rng=next_rng(rng);valid=rng[0]|rng[1];out_ready=rng[2];address=rng[7:3];
 for(lane=0;lane<8;lane=lane+1) begin
 rng=next_rng(rng);
 data[lane*32+:32]=rng[0] ? state[lane*32+address] : rng;
 end
 #1;check;
 if(reset) begin known=0;expected_valid=0;end
 else if(!expected_valid || out_ready) begin
 expected_valid=0;
 if(valid) begin
 accepted=accepted+1;expected_changed=0;
 for(lane=0;lane<8;lane=lane+1) begin
 idx=lane*32+address;
 expected_changed[lane]=bypass || !known[address] || (((data[lane*32+:32]^state[idx])&mask)!=0);
 state[idx]=data[lane*32+:32];
 end
 known[address]=1;
 expected_valid=|expected_changed;
 if(expected_valid) begin events=events+1;expected_data=data;expected_address=address;end
 end
 end
 @(posedge clk);#1;check;
 end
 $display("PASS: 6000 cycles, accepted=%0d event_batches=%0d; reset, masks, bypass, backpressure, repeated state",accepted,events);
 $finish;
 end
endmodule
