`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// game_timer : 4분(240초) 카운트다운 + 시간 바 단계
//   - 남은 시간을 BCD 자리(분, 초 십의 자리, 초 일의 자리)로 바로 센다
//     -> LCD 에 MM:SS 로 표시할 때 2진->10진 변환이 필요 없음
//   - 시간 바 : 80단계, MS_PER_BAR(3000ms) 마다 1단계 감소  (80 x 3s = 240s)
//   - start : 4:00, 바 80 으로 다시 채움
//   - run   : 1 일 때만 감소, 0:00 에서 멈추고 time_zero = 1
//------------------------------------------------------------------------------
module game_timer #(
    parameter integer MS_PER_SEC = 1000,
    parameter integer MS_PER_BAR = 3000,
    parameter [3:0]   START_MIN  = 4'd4,
    parameter [6:0]   BAR_FULL   = 7'd80
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_1ms,
    input  wire       start,
    input  wire       run,
    output reg  [3:0] t_min,
    output reg  [3:0] t_s10,
    output reg  [3:0] t_s1,
    output reg  [6:0] bar_level,
    output wire       time_zero
);

    reg [9:0]  ms_cnt;
    reg [11:0] bar_cnt;

    assign time_zero = (t_min == 4'd0) && (t_s10 == 4'd0) && (t_s1 == 4'd0);

    always @(posedge clk) begin
        if (rst || start) begin
            t_min     <= START_MIN;
            t_s10     <= 4'd0;
            t_s1      <= 4'd0;
            bar_level <= BAR_FULL;
            ms_cnt    <= 10'd0;
            bar_cnt   <= 12'd0;
        end else if (run && !time_zero && tick_1ms) begin
            // 1초
            if (ms_cnt == MS_PER_SEC - 1) begin
                ms_cnt <= 10'd0;
                if (t_s1 != 4'd0) begin
                    t_s1 <= t_s1 - 4'd1;
                end else begin
                    t_s1 <= 4'd9;
                    if (t_s10 != 4'd0) begin
                        t_s10 <= t_s10 - 4'd1;
                    end else begin
                        t_s10 <= 4'd5;
                        t_min <= t_min - 4'd1;
                    end
                end
            end else begin
                ms_cnt <= ms_cnt + 10'd1;
            end
            // 시간 바
            if (bar_cnt == MS_PER_BAR - 1) begin
                bar_cnt <= 12'd0;
                if (bar_level != 7'd0) bar_level <= bar_level - 7'd1;
            end else begin
                bar_cnt <= bar_cnt + 12'd1;
            end
        end
    end

endmodule
