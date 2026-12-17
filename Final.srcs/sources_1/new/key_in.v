`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// key_in : 키 1개 입력 정리
//   1) 2단 플립플롭 동기화
//   2) 디바운스 : 입력이 DEBOUNCE_MS 동안 같은 값이면 확정
//   3) key_press : 눌린 순간 1클럭 펄스
//   4) key_rep   : 눌린 순간 1번 + HOLD_MS 이상 누르면 REP_MS 마다 1번
//                  (키패드 1·2 길게 누름 : 0.3초 후 0.05초마다 1도)
// 키는 누르면 1 (HBE-Combo II-DLD KEY01~12)
//------------------------------------------------------------------------------
module key_in #(
    parameter integer DEBOUNCE_MS = 10,
    parameter integer HOLD_MS     = 300,
    parameter integer REP_MS      = 50
)(
    input  wire clk,
    input  wire rst,
    input  wire tick_1ms,
    input  wire key_raw,
    output reg  key_level,   // 디바운스된 레벨
    output wire key_press,   // 누름 순간 펄스
    output wire key_rep      // 누름 + 길게 누름 반복 펄스
);

    reg [1:0]  sync;
    reg [7:0]  db_cnt;
    reg        level_d;
    reg [15:0] hold_cnt;
    reg        rep_pulse;

    // 동기화 + 디바운스
    always @(posedge clk) begin
        if (rst) begin
            sync      <= 2'b00;
            db_cnt    <= 8'd0;
            key_level <= 1'b0;
            level_d   <= 1'b0;
        end else begin
            sync    <= {sync[0], key_raw};
            level_d <= key_level;
            if (sync[1] == key_level) begin
                db_cnt <= 8'd0;
            end else if (tick_1ms) begin
                if (db_cnt == DEBOUNCE_MS - 1) begin
                    key_level <= sync[1];
                    db_cnt    <= 8'd0;
                end else begin
                    db_cnt <= db_cnt + 8'd1;
                end
            end
        end
    end

    assign key_press = key_level & ~level_d;

    // 길게 누름 반복
    always @(posedge clk) begin
        if (rst) begin
            hold_cnt  <= 16'd0;
            rep_pulse <= 1'b0;
        end else begin
            rep_pulse <= 1'b0;
            if (!key_level) begin
                hold_cnt <= 16'd0;
            end else if (tick_1ms) begin
                if (hold_cnt == HOLD_MS - 1) begin
                    rep_pulse <= 1'b1;
                    hold_cnt  <= HOLD_MS - REP_MS;   // 다음 펄스는 REP_MS 뒤
                end else begin
                    hold_cnt <= hold_cnt + 16'd1;
                end
            end
        end
    end

    assign key_rep = key_press | rep_pulse;

endmodule
