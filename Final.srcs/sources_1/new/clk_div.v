`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// clk_div : 보드 클럭(CLK_HZ)에서 1ms 틱(1클럭 폭 enable 펄스)을 만든다.
//   - 분주한 신호를 클럭으로 쓰지 않고, 모든 순차 모듈은 clk 하나로 동작하며
//     tick_1ms 를 enable 로 사용한다.
//   - 시뮬레이션에서는 TICK_CYC 를 작게 덮어써서 시간을 줄인다.
//------------------------------------------------------------------------------
module clk_div #(
    parameter integer CLK_HZ   = 1_000_000,       // 보드 클럭 선택기 1MHz
    parameter integer TICK_CYC = CLK_HZ / 1000    // 1ms 당 클럭 수
)(
    input  wire clk,
    input  wire rst,
    output reg  tick_1ms
);

    reg [19:0] cnt;

    always @(posedge clk) begin
        if (rst) begin
            cnt      <= 20'd0;
            tick_1ms <= 1'b0;
        end else if (cnt == TICK_CYC - 1) begin
            cnt      <= 20'd0;
            tick_1ms <= 1'b1;
        end else begin
            cnt      <= cnt + 20'd1;
            tick_1ms <= 1'b0;
        end
    end

endmodule
