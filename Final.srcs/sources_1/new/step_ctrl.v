`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// step_ctrl : 칸 해제마다 스텝모터 회전 (금고 다이얼처럼 방향을 번갈아)
//
//   - 회전량 : 해제한 칸의 7-seg 숫자 d (목표 각도 일의 자리, 0~9)
//              -> 36도 x (d+1)  (0 = 36도 ... 9 = 360도 한 바퀴)
//              스텝 수 = round((d+1) x STEPS_PER_REV / 10)
//   - 방향   : 게임마다 1번째 해제 = 오른쪽, 2번째 = 왼쪽, 3번째 = 오른쪽 ...
//   - 지금 위치에서 그만큼 더 돈다 (상대 회전). 게임이 끝나거나 새 게임이어도
//     되돌리지 않고 그 자리에 둔다.
//   - 이전 회전이 끝나기 전에 또 해제하면 순서대로 이어서 돈다 (최대 8개 대기)
//   - 구동 : 1상 여자 {A,B,/A,/B} (6주차 실습)
//              오른쪽 0001 -> 0010 -> 0100 -> 1000 -> 0001 ...
//              왼쪽   1000 -> 0100 -> 0010 -> 0001 -> 1000 ...
//     STEP_MS 마다 1스텝. 마지막 스텝 뒤 STEP_MS 동안 코일을 유지한 다음 끈다 (발열 방지).
//   - rst(#, 전원 투입) : 회전 중지, 대기 비움, 다음 해제 방향 = 오른쪽.
//     상(phase)은 리셋하지 않는다 (멈춘 자리에서 이어서 1스텝씩 움직이도록).
//------------------------------------------------------------------------------
module step_ctrl #(
    parameter integer STEPS_PER_REV = 200,   // 모터 한 바퀴 스텝 수 (보드에서 확인)
    parameter integer STEP_MS       = 5      // 스텝 간격 (ms)
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_1ms,
    input  wire       new_game,   // 게임 시작 : 다음 해제 방향 = 오른쪽
    input  wire       go,         // 칸 해제 펄스
    input  wire [3:0] digit,      // 해제한 칸의 일의 자리 (go 와 같은 클럭)
    output wire [3:0] step,       // {A, B, /A, /B}
    output wire       busy        // 회전 중 또는 대기 있음
);

    localparam integer CW = 14;   // 스텝 수 비트 (한 바퀴 16383 스텝까지)

    // 숫자 d -> 스텝 수 (상수식이라 조합회로 표)
    function [CW-1:0] steps_for;
        input [3:0] d;
        begin
            case (d)
                4'd0:    steps_for = ( 1 * STEPS_PER_REV + 5) / 10;
                4'd1:    steps_for = ( 2 * STEPS_PER_REV + 5) / 10;
                4'd2:    steps_for = ( 3 * STEPS_PER_REV + 5) / 10;
                4'd3:    steps_for = ( 4 * STEPS_PER_REV + 5) / 10;
                4'd4:    steps_for = ( 5 * STEPS_PER_REV + 5) / 10;
                4'd5:    steps_for = ( 6 * STEPS_PER_REV + 5) / 10;
                4'd6:    steps_for = ( 7 * STEPS_PER_REV + 5) / 10;
                4'd7:    steps_for = ( 8 * STEPS_PER_REV + 5) / 10;
                4'd8:    steps_for = ( 9 * STEPS_PER_REV + 5) / 10;
                default: steps_for = STEPS_PER_REV;
            endcase
        end
    endfunction

    wire [CW-1:0] n_go = steps_for(digit);

    // 대기열 : {방향(1 = 오른쪽), 스텝 수}
    reg [CW:0]    q_mem [0:7];
    reg [2:0]     q_wp, q_rp;
    reg [3:0]     q_cnt;

    reg           next_right;     // 다음 해제의 방향
    reg [CW-1:0]  left_steps;     // 현재 회전의 남은 스텝
    reg           cur_right;
    reg           coil_on;
    reg [7:0]     ms_cnt;
    reg [1:0]     phase = 2'd0;   // 리셋하지 않음

    wire slot   = tick_1ms && (ms_cnt == STEP_MS - 1);   // 스텝 시점
    wire q_full = (q_cnt == 4'd8);
    wire push   = go && !q_full;
    wire pop    = slot && (left_steps == 0) && (q_cnt != 4'd0);

    wire [CW:0] q_head = q_mem[q_rp];

    always @(posedge clk) begin
        if (push) q_mem[q_wp] <= {next_right, n_go};
    end

    // 상 : rst 로 초기화하지 않는다 (rst 중에는 멈춤)
    always @(posedge clk) begin
        if (!rst && slot) begin
            if (left_steps != 0)
                phase <= cur_right ? phase + 2'd1 : phase - 2'd1;
            else if (q_cnt != 4'd0)
                phase <= q_head[CW] ? phase + 2'd1 : phase - 2'd1;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            q_wp       <= 3'd0;
            q_rp       <= 3'd0;
            q_cnt      <= 4'd0;
            next_right <= 1'b1;
            left_steps <= {CW{1'b0}};
            cur_right  <= 1'b1;
            coil_on    <= 1'b0;
            ms_cnt     <= 8'd0;
        end else begin
            if (tick_1ms)
                ms_cnt <= slot ? 8'd0 : ms_cnt + 8'd1;

            // 방향 : 새 게임이면 오른쪽부터, 해제마다 반대로
            if (go)            next_right <= ~next_right;
            else if (new_game) next_right <= 1'b1;

            if (push) q_wp <= q_wp + 3'd1;
            if (pop)  q_rp <= q_rp + 3'd1;
            case ({push, pop})
                2'b10:   q_cnt <= q_cnt + 4'd1;
                2'b01:   q_cnt <= q_cnt - 4'd1;
                default: ;
            endcase

            if (slot) begin
                if (left_steps != 0) begin            // 현재 회전 계속
                    left_steps <= left_steps - 1'b1;
                    coil_on    <= 1'b1;
                end else if (q_cnt != 4'd0) begin     // 다음 회전 시작 (첫 스텝 포함)
                    left_steps <= q_head[CW-1:0] - 1'b1;
                    cur_right  <= q_head[CW];
                    coil_on    <= 1'b1;
                end else begin                        // 마지막 스텝 뒤 한 칸 유지 후 끔
                    coil_on    <= 1'b0;
                end
            end
        end
    end

    assign step = coil_on ? (4'b0001 << phase) : 4'b0000;
    assign busy = coil_on || (left_steps != 0) || (q_cnt != 4'd0);

endmodule
