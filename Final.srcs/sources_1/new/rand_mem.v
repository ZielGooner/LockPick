`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// rand_mem : 비밀 각도 8칸 레지스터 배열 (8칸 x 8비트)
//   - we 일 때 mem[waddr] <= wdata, 같은 순간 일의 자리(wdata mod 10)도 저장
//   - rdata : 선택 칸(raddr)의 목표 각도
//   - ones  : 8칸의 일의 자리 (7-segment 용, ones[4k+3:4k] = k번 칸)
//------------------------------------------------------------------------------
module rand_mem (
    input  wire        clk,
    input  wire        rst,
    input  wire        we,
    input  wire [2:0]  waddr,
    input  wire [7:0]  wdata,
    input  wire [2:0]  raddr,
    output wire [7:0]  rdata,
    output wire [31:0] ones
);

    reg [7:0] mem    [0:7];
    reg [3:0] ones_r [0:7];
    integer   i;

    // 0~255 의 일의 자리 (나머지 연산을 비교·뺄셈으로)
    function [3:0] mod10;
        input [7:0] x;
        reg   [7:0] r;
        begin
            r = x;
            if (r >= 8'd160) r = r - 8'd160;
            if (r >= 8'd80)  r = r - 8'd80;
            if (r >= 8'd40)  r = r - 8'd40;
            if (r >= 8'd20)  r = r - 8'd20;
            if (r >= 8'd10)  r = r - 8'd10;
            mod10 = r[3:0];
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 8; i = i + 1) begin
                mem[i]    <= 8'd0;
                ones_r[i] <= 4'd0;
            end
        end else if (we) begin
            mem[waddr]    <= wdata;
            ones_r[waddr] <= mod10(wdata);
        end
    end

    assign rdata = mem[raddr];
    assign ones  = {ones_r[7], ones_r[6], ones_r[5], ones_r[4],
                    ones_r[3], ones_r[2], ones_r[1], ones_r[0]};

endmodule
