`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// match_dwell : 정답 각도 도달 -> 0.5초 뒤 정답음
//   - 도달 : en (진행 중 + 미해제 칸 1개 선택) 이고 angle == target 이 되는 순간
//            (선택 칸이 바뀌었는데 새 칸의 목표 각도와 이미 같은 경우도 도달)
//   - 도달하면 DELAY_MS(500ms) 뒤에 ok_pulse 1번 (정답음 요청)
//     그 사이 각도에서 벗어나거나 선택이 바뀌어도 소리는 반드시 난다
//   - 기다리는 동안 다시 도달해도 추가로 울리지 않음 (첫 도달 기준 1번)
//   - 소리가 난 뒤 다시 도달하면 또 0.5초 뒤 1번
//------------------------------------------------------------------------------
module match_dwell #(
    parameter integer DELAY_MS = 500
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_1ms,
    input  wire       en,
    input  wire [7:0] angle,
    input  wire [7:0] target,
    input  wire [2:0] sel_idx,
    output reg        ok_pulse
);

    reg [9:0] cnt;
    reg       pending;    // 정답음 대기 중
    reg       match_d;
    reg [2:0] sel_d;

    wire match  = en && (angle == target);
    wire arrive = match && (!match_d || sel_idx != sel_d);

    always @(posedge clk) begin
        if (rst) begin
            cnt      <= 10'd0;
            pending  <= 1'b0;
            match_d  <= 1'b0;
            sel_d    <= 3'd0;
            ok_pulse <= 1'b0;
        end else begin
            ok_pulse <= 1'b0;
            match_d  <= match;
            sel_d    <= sel_idx;
            if (pending) begin
                if (tick_1ms) begin
                    if (cnt == DELAY_MS - 1) begin
                        ok_pulse <= 1'b1;
                        pending  <= 1'b0;
                        cnt      <= 10'd0;
                    end else begin
                        cnt <= cnt + 10'd1;
                    end
                end
            end else if (arrive) begin
                pending <= 1'b1;
                cnt     <= 10'd0;
            end
        end
    end

endmodule
