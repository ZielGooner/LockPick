`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// angle_ctrl : 다이얼 각도 레지스터 (0~180도, 1도 단위)
//   - inc / dec 펄스마다 ±1, 0도·180도에서 더 이상 변하지 않음
//   - inc 와 dec 가 동시에 오면 무시
//   - load90 펄스 : 90도로 복귀 (게임 시작, 칸 해제 직후)
//------------------------------------------------------------------------------
module angle_ctrl #(
    parameter [7:0] ANGLE_MAX  = 8'd180,
    parameter [7:0] ANGLE_INIT = 8'd90
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       inc,
    input  wire       dec,
    input  wire       load90,
    output reg  [7:0] angle
);

    always @(posedge clk) begin
        if (rst) begin
            angle <= ANGLE_INIT;
        end else if (load90) begin
            angle <= ANGLE_INIT;
        end else if (inc && !dec) begin
            if (angle < ANGLE_MAX) angle <= angle + 8'd1;
        end else if (dec && !inc) begin
            if (angle > 8'd0) angle <= angle - 8'd1;
        end
    end

endmodule
