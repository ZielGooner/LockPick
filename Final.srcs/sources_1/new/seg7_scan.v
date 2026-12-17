`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// seg7_scan : 8 ARRAY 7-segment 순차 스캔
//   - 1ms 마다 다음 자리 (8자리 전체 8ms, 125Hz)
//   - digits[4k+3:4k] : k번째 자리(S_k)에 표시할 값
//        0~9 : 숫자,  4'hA : '-',  그 외 : 꺼짐
//   - en[k] = 0 이면 k번째 자리 꺼짐
//   - seg_data[0..7] = a,b,c,d,e,f,g,dp (1 = 켜짐)
//   - seg_com[0..7]  = S0..S7            (0 = 선택)
//------------------------------------------------------------------------------
module seg7_scan (
    input  wire        clk,
    input  wire        rst,
    input  wire        tick_1ms,
    input  wire [31:0] digits,
    input  wire [7:0]  en,
    output reg  [7:0]  seg_data,
    output reg  [7:0]  seg_com
);

    reg  [2:0] pos;
    wire [3:0] val = digits[pos*4 +: 4];

    function [6:0] decode;      // {g,f,e,d,c,b,a}
        input [3:0] v;
        begin
            case (v)
                4'd0: decode = 7'h3F;
                4'd1: decode = 7'h06;
                4'd2: decode = 7'h5B;
                4'd3: decode = 7'h4F;
                4'd4: decode = 7'h66;
                4'd5: decode = 7'h6D;
                4'd6: decode = 7'h7D;
                4'd7: decode = 7'h07;
                4'd8: decode = 7'h7F;
                4'd9: decode = 7'h6F;
                4'hA: decode = 7'h40;   // '-'
                default: decode = 7'h00;
            endcase
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            pos      <= 3'd0;
            seg_data <= 8'h00;
            seg_com  <= 8'hFF;
        end else begin
            if (tick_1ms) pos <= pos + 3'd1;
            seg_com  <= ~(8'b0000_0001 << pos);
            seg_data <= en[pos] ? {1'b0, decode(val)} : 8'h00;
        end
    end

endmodule
