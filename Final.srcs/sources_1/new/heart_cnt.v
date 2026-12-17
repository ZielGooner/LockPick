`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// heart_cnt : 하트(목숨) 3개
//   - load3 : 3개로 채움 (게임 시작)
//   - dec   : 오답마다 1개 감소 (0 에서 멈춤)
//   - zero  : 하트 0개
//------------------------------------------------------------------------------
module heart_cnt (
    input  wire       clk,
    input  wire       rst,
    input  wire       load3,
    input  wire       dec,
    output reg  [1:0] hearts,
    output wire       zero
);

    assign zero = (hearts == 2'd0);

    always @(posedge clk) begin
        if (rst || load3)           hearts <= 2'd3;
        else if (dec && !zero)      hearts <= hearts - 2'd1;
    end

endmodule
