`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// game_fsm : 게임 상태 9개 + 해제 기록
//
//   S0 대기   : * -> S6 이름 입력
//   S6 이름   : 1/2 로 글자, * 로 확정 (name_entry). 3글자 확정 -> 시드 저장·난수 생성 -> S1
//   S1 난수   : 3초 표시 + 생성 완료 -> S2
//   S2 시작   : 3초 표시 -> S3 (하트 3, 5분, 서보 90도, 해제 기록 0, 점수 0)
//   S3 진행   : DIP 1개 ON + 미해제 칸에서 *
//                 각도 == 목표 : 해제 기록 i = 1, 서보 90도
//                 각도 != 목표 : 하트 -1, 경고음
//               DIP 0개 / 2개 이상 / 이미 해제한 칸 : * 무시 (LCD 2줄 안내)
//               8칸 해제 -> S4 보너스,  하트 0 -> S5 (BROKEN),  0:00 -> S5 (TIME OVER)
//   S4 보너스 : 남은 시간 동안 * 로 Full Color LED 룰렛 (bonus_roll)
//               0:00 -> 랭킹 저장 (save_rank 펄스) -> S8 결과
//   S8 결과   : 이름·점수·순위,  * -> S0
//   S5 실패   : * -> S0 (랭킹에 넣지 않음)
//   S7 랭킹   : Top 5 를 1초마다 한 칸씩 아래로 순환 (rank_idx),  * -> S0
//
//   0 (KEY11) · # (KEY12) : rst 로 들어옴. 전원 투입·0 이면 S0, # 이면 S7 랭킹 화면으로
//   출력 펄스(start_game, enter_play ...)는 현재 상태와 입력으로 만든 1클럭 신호다.
//------------------------------------------------------------------------------
module game_fsm #(
    parameter integer SHOW_MS = 3000,
    parameter integer RANK_MS = 1000
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       rst_to_rank, // rst 가 # 때문이면 1 (끝나면 랭킹 화면), 전원 투입·0 이면 0
    input  wire       tick_1ms,
    input  wire       star,        // * 누름 펄스
    input  wire       name_done,   // 이름 3글자 확정
    input  wire       dip_none,
    input  wire       dip_one,
    input  wire       dip_multi,
    input  wire [2:0] sel_idx,
    input  wire [7:0] angle,
    input  wire [7:0] target,      // rand_mem[sel_idx]
    input  wire       gen_done,
    input  wire       time_zero,
    input  wire       heart_zero,

    output reg  [3:0] state,
    output reg        fail_time,   // 1 = TIME OVER, 0 = BROKEN
    output reg  [7:0] solved,      // 해제 기록
    output wire       enter_name,  // 이름 입력 시작 (이름 초기화)
    output wire       naming,      // 이름 입력 중
    output wire       start_game,  // 시드 저장 + 난수 생성 시작
    output wire       enter_play,  // 타이머·하트·점수 초기화, 서보 90도
    output wire       playing,     // S3
    output wire       timer_run,   // S3, S4 (보너스 중에도 시간이 줄어듦)
    output wire       bonus,       // S4
    output wire       save_rank,   // 보너스 끝 : 랭킹 저장
    output wire       unlock,      // 정답 *
    output wire       wrong,       // 오답 *
    output wire       sel_open,    // 선택 칸이 이미 해제됨
    output wire       match_en,    // 정답음 검출 허용
    output wire [1:0] dip_msg,     // LCD 2줄 : 0 시간 바, 1 DIP 0개, 2 DIP 2개 이상, 3 이미 해제
    output reg  [2:0] rank_idx     // 랭킹 화면 맨 위 칸 (0~4)
);

    localparam [3:0] S_IDLE  = 4'd0, S_RAND = 4'd1, S_START = 4'd2,
                     S_PLAY  = 4'd3, S_BONUS = 4'd4, S_FAIL = 4'd5,
                     S_NAME  = 4'd6, S_RANK = 4'd7, S_RESULT = 4'd8;

    reg  [11:0] ms_cnt;
    wire        show_done = (ms_cnt == SHOW_MS);

    assign naming     = (state == S_NAME);
    assign playing    = (state == S_PLAY);
    assign bonus      = (state == S_BONUS);
    assign timer_run  = playing | bonus;
    assign sel_open   = solved[sel_idx];
    assign enter_name = (state == S_IDLE) & star;
    assign start_game = naming & name_done;
    assign enter_play = (state == S_START) & show_done;
    assign save_rank  = bonus & time_zero;

    wire   try_open   = playing & star & dip_one & ~sel_open;
    assign unlock     = try_open & (angle == target);
    assign wrong      = try_open & (angle != target);
    assign match_en   = playing & dip_one & ~sel_open;

    assign dip_msg    = dip_none  ? 2'd1 :
                        dip_multi ? 2'd2 :
                        sel_open  ? 2'd3 : 2'd0;

    always @(posedge clk) begin
        if (rst) begin
            state     <= rst_to_rank ? S_RANK : S_IDLE;
            fail_time <= 1'b0;
            solved    <= 8'h00;
            ms_cnt    <= 12'd0;
            rank_idx  <= 3'd0;
        end else begin
            // S1·S2 표시 시간
            if ((state == S_RAND || state == S_START) && tick_1ms && !show_done)
                ms_cnt <= ms_cnt + 12'd1;

            case (state)
                S_IDLE: begin
                    if (star) state <= S_NAME;
                end

                S_NAME: begin
                    if (name_done) begin
                        state  <= S_RAND;
                        ms_cnt <= 12'd0;
                    end
                end

                S_RAND: begin
                    if (show_done && gen_done) begin
                        state  <= S_START;
                        ms_cnt <= 12'd0;
                    end
                end

                S_START: begin
                    if (show_done) begin
                        state     <= S_PLAY;
                        ms_cnt    <= 12'd0;
                        solved    <= 8'h00;
                        fail_time <= 1'b0;
                    end
                end

                S_PLAY: begin
                    if (unlock) solved[sel_idx] <= 1'b1;

                    if (solved == 8'hFF) begin
                        state <= S_BONUS;
                    end else if (heart_zero) begin
                        state     <= S_FAIL;
                        fail_time <= 1'b0;
                    end else if (time_zero) begin
                        state     <= S_FAIL;
                        fail_time <= 1'b1;
                    end
                end

                S_BONUS: begin
                    if (time_zero) state <= S_RESULT;
                end

                S_RESULT, S_FAIL: begin
                    if (star) begin
                        state  <= S_IDLE;
                        solved <= 8'h00;
                    end
                end

                S_RANK: begin
                    if (star) begin
                        state    <= S_IDLE;
                        ms_cnt   <= 12'd0;
                        rank_idx <= 3'd0;
                    end else if (tick_1ms) begin
                        if (ms_cnt == RANK_MS - 1) begin
                            ms_cnt   <= 12'd0;
                            rank_idx <= (rank_idx == 3'd4) ? 3'd0 : rank_idx + 3'd1;
                        end else begin
                            ms_cnt <= ms_cnt + 12'd1;
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
