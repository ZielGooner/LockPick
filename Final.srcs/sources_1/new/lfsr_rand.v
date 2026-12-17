`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// lfsr_rand : 비밀 각도 8개 생성
//   - free_cnt : 클럭마다 1 증가하는 자유 카운터
//   - seed_load : 그 순간의 free_cnt 를 LFSR 시드로 저장 (0 이면 1 로 대체)
//                 -> 사람이 * 를 누르는 시점(1us 단위)에 따라 매 게임 다른 값
//   - LFSR : 16비트, x^16 + x^14 + x^13 + x^11 + 1 (최대 주기 65535)
//            fb = q[15] ^ q[13] ^ q[12] ^ q[10],  q <= {q[14:0], fb}
//   - gen_start : SHIFTS 번 시프트할 때마다 하위 8비트를 하나 뽑아
//                 180 이하면 저장(wr_en), 181 이상이면 버리고 다시 SHIFTS 번 시프트
//                 -> 8개를 채우면 gen_done = 1
//     (1번씩만 시프트하면 이웃한 값끼리 7비트가 겹쳐 비슷한 수가 나오므로 8번 시프트)
//------------------------------------------------------------------------------
module lfsr_rand #(
    parameter integer SHIFTS = 8,
    parameter [7:0]   MAX_VAL = 8'd180
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       seed_load,
    input  wire       gen_start,
    output reg        wr_en,
    output reg  [2:0] wr_idx,
    output reg  [7:0] wr_data,
    output reg        gen_done
);

    reg  [15:0] free_cnt;
    reg  [15:0] lfsr;
    reg         busy;
    reg  [3:0]  sh_cnt;
    reg  [2:0]  idx;

    wire        fb        = lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];
    wire [15:0] lfsr_next = {lfsr[14:0], fb};

    always @(posedge clk) begin
        if (rst) begin
            free_cnt <= 16'd0;
            lfsr     <= 16'h0001;
            busy     <= 1'b0;
            sh_cnt   <= 4'd0;
            idx      <= 3'd0;
            wr_en    <= 1'b0;
            wr_idx   <= 3'd0;
            wr_data  <= 8'd0;
            gen_done <= 1'b0;
        end else begin
            free_cnt <= free_cnt + 16'd1;
            wr_en    <= 1'b0;

            if (seed_load) begin
                lfsr <= (free_cnt == 16'd0) ? 16'h0001 : free_cnt;
            end else if (busy) begin
                lfsr <= lfsr_next;
            end

            if (gen_start) begin
                busy     <= 1'b1;
                sh_cnt   <= 4'd0;
                idx      <= 3'd0;
                gen_done <= 1'b0;
            end else if (busy && !seed_load) begin
                if (sh_cnt == SHIFTS - 1) begin
                    sh_cnt <= 4'd0;
                    if (lfsr_next[7:0] <= MAX_VAL) begin      // 0~180 만 사용
                        wr_en   <= 1'b1;
                        wr_idx  <= idx;
                        wr_data <= lfsr_next[7:0];
                        if (idx == 3'd7) begin
                            busy     <= 1'b0;
                            gen_done <= 1'b1;
                        end else begin
                            idx <= idx + 3'd1;
                        end
                    end
                end else begin
                    sh_cnt <= sh_cnt + 4'd1;
                end
            end
        end
    end

endmodule
