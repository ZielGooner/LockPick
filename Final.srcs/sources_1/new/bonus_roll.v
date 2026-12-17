`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// bonus_roll : 8칸을 다 푼 뒤 남은 시간 동안 돈 얻기 (Full Color LED 룰렛)
//
//   - active 동안 Full Color LED 색이 ROLL_MS(0.1초)마다 빨강·노랑·초록 중 무작위로 바뀐다
//     (16비트 LFSR 하위 8비트 : 0~84 빨강, 85~169 노랑, 170~255 초록 -> 거의 1/3씩)
//   - stop(*) : 그 순간 색으로 점수 계산
//        초록 +100달러 (gain 펄스), 노랑 0, 빨강 -100달러 (loss 펄스)
//     그 색을 HOLD_MS(0.5초) 동안 멈춰 보여 주고 (그동안 * 무시) 다시 돌기 시작
//   - 점수는 100달러 단위 정수 n (-999 ~ +999, 넘으면 그대로)
//        score_n   : 2의 보수 (랭킹 비교용)
//        score_bcd : {음수, 백, 십, 일} (LCD 표시용, 실제 금액 = n x 100)
//   - clear(새 게임) : 점수 0
//   - active 가 아니면 LED 꺼짐
//   - color : 0 꺼짐, 1 빨강, 2 노랑, 3 초록
//------------------------------------------------------------------------------
module bonus_roll #(
    parameter integer ROLL_MS = 100,
    parameter integer HOLD_MS = 500
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        tick_1ms,
    input  wire        clear,
    input  wire        active,
    input  wire        stop,
    output reg  [1:0]  color,
    output reg         gain,
    output reg         loss,
    output reg  signed [10:0] score_n,
    output reg  [12:0] score_bcd
);

    localparam [1:0] C_OFF = 2'd0, C_RED = 2'd1, C_YEL = 2'd2, C_GRN = 2'd3;

    // 무작위 : 매 클럭 도는 LFSR (x^16 + x^14 + x^13 + x^11 + 1)
    reg  [15:0] lfsr;
    wire        fb = lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];
    always @(posedge clk) begin
        if (rst) lfsr <= 16'hACE1;
        else     lfsr <= {lfsr[14:0], fb};
    end

    wire [1:0] pick = (lfsr[7:0] < 8'd85)  ? C_RED :
                      (lfsr[7:0] < 8'd170) ? C_YEL : C_GRN;

    reg  [9:0] ms_cnt;
    reg        hold;
    reg        active_d;

    // BCD +1 / -1 (크기만, 0~999)
    wire [3:0] b2 = score_bcd[11:8], b1 = score_bcd[7:4], b0 = score_bcd[3:0];
    wire       neg = score_bcd[12];
    wire       mag_zero = (score_bcd[11:0] == 12'h000);
    wire       mag_max  = (score_bcd[11:0] == 12'h999);

    function [11:0] bcd_inc;
        input [3:0] h, t, o;
        begin
            if (o != 4'd9)      bcd_inc = {h, t, o + 4'd1};
            else if (t != 4'd9) bcd_inc = {h, t + 4'd1, 4'd0};
            else                bcd_inc = {h + 4'd1, 4'd0, 4'd0};
        end
    endfunction

    function [11:0] bcd_dec;
        input [3:0] h, t, o;
        begin
            if (o != 4'd0)      bcd_dec = {h, t, o - 4'd1};
            else if (t != 4'd0) bcd_dec = {h, t - 4'd1, 4'd9};
            else                bcd_dec = {h - 4'd1, 4'd9, 4'd9};
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            color     <= C_OFF;
            gain      <= 1'b0;
            loss      <= 1'b0;
            score_n   <= 11'sd0;
            score_bcd <= 13'd0;
            ms_cnt    <= 10'd0;
            hold      <= 1'b0;
            active_d  <= 1'b0;
        end else begin
            gain     <= 1'b0;
            loss     <= 1'b0;
            active_d <= active;

            if (clear) begin
                score_n   <= 11'sd0;
                score_bcd <= 13'd0;
            end

            if (!active) begin
                color  <= C_OFF;
                hold   <= 1'b0;
                ms_cnt <= 10'd0;
            end else if (!active_d) begin               // 보너스 시작 : 바로 첫 색
                color  <= pick;
                ms_cnt <= 10'd0;
            end else if (hold) begin                    // 결과 색 보여 주기
                if (tick_1ms) begin
                    if (ms_cnt == HOLD_MS - 1) begin
                        hold   <= 1'b0;
                        ms_cnt <= 10'd0;
                        color  <= pick;
                    end else begin
                        ms_cnt <= ms_cnt + 10'd1;
                    end
                end
            end else if (stop) begin                    // * : 지금 색으로 점수
                hold   <= 1'b1;
                ms_cnt <= 10'd0;
                if (color == C_GRN) begin
                    gain <= 1'b1;
                    if (score_n != 11'sd999) score_n <= score_n + 11'sd1;
                    if (neg) begin
                        score_bcd[11:0] <= bcd_dec(b2, b1, b0);
                        if (score_bcd[11:0] == 12'h001) score_bcd[12] <= 1'b0;
                    end else if (!mag_max) begin
                        score_bcd[11:0] <= bcd_inc(b2, b1, b0);
                    end
                end else if (color == C_RED) begin
                    loss <= 1'b1;
                    if (score_n != -11'sd999) score_n <= score_n - 11'sd1;
                    if (neg) begin
                        if (!mag_max) score_bcd[11:0] <= bcd_inc(b2, b1, b0);
                    end else if (mag_zero) begin
                        score_bcd <= {1'b1, 12'h001};
                    end else begin
                        score_bcd[11:0] <= bcd_dec(b2, b1, b0);
                    end
                end
            end else if (tick_1ms) begin                // 0.1초마다 새 색
                if (ms_cnt == ROLL_MS - 1) begin
                    ms_cnt <= 10'd0;
                    color  <= pick;
                end else begin
                    ms_cnt <= ms_cnt + 10'd1;
                end
            end
        end
    end

endmodule
