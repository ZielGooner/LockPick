`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// lockpick_top : LockPick 최상위 모듈 (최종 구성, 모듈 19개)
//
//   입력  : 키패드 1·2·* (0 = 리셋, # = 게임 중단 + 랭킹 화면), DIP 스위치 8개
//   출력  : 서보모터, 스텝모터, 피에조, Text LCD, 8 ARRAY 7-segment, LED1~8, Full Color LED 4개
//
//   clk_div ─ tick_1ms ─> 모든 순차 모듈 (enable)
//   key_in x3, dip_sel ─> game_fsm ─> game_timer, heart_cnt, angle_ctrl
//   lfsr_rand ─> rand_mem ─> game_fsm(목표 각도), seg7_scan(일의 자리)
//   angle_ctrl ─> servo_pwm, match_dwell ─> piezo_tone
//   game_fsm·game_timer·heart_cnt ─> lcd_ctrl,  solved ─> led_out, seg7_scan
//   game_fsm(unlock) + rand_mem(일의 자리) ─> step_ctrl ─> 스텝모터
//   name_entry(이름) ─> game_fsm,  bonus_roll(Full Color LED, 점수) ─> rank_mem(Top 5) ─> lcd_ctrl
//
// 보드 설정 : 클럭 선택기 1MHz, 키패드는 KEYPAD SWITCH(개별 버튼) 모드, PIEZO ENABLE ON
//------------------------------------------------------------------------------
module lockpick_top #(
    parameter integer CLK_HZ       = 1_000_000,
    parameter integer TICK_CYC     = CLK_HZ / 1000,
    parameter integer SERVO_MIN_US = 700,
    parameter integer SERVO_MAX_US = 2300,
    parameter integer STEPS_PER_REV = 200,   // 스텝모터 한 바퀴 스텝 수
    parameter integer STEP_MS       = 5      // 스텝 간격 (ms)
)(
    input  wire       clk,
    input  wire       key_1,      // KEY01
    input  wire       key_2,      // KEY02
    input  wire       key_star,   // KEY10 (*)
    input  wire       key_sharp,  // KEY12 (#) : 게임 중단 + 랭킹 화면
    input  wire       key_zero,   // KEY11 (0) : 리셋 (게임 중단 + 대기 화면)
    input  wire [7:0] dip,        // DIP_SW1 = dip[0] ... DIP_SW8 = dip[7]
    output wire [7:0] led,        // LED_D1 = led[0] ... LED_D8 = led[7]
    output wire [7:0] seg_data,   // [0]=a [1]=b ... [6]=g [7]=dp, 1 = 켜짐
    output wire [7:0] seg_com,    // [0]=S0 ... [7]=S7, 0 = 자리 선택
    output wire       lcd_e,
    output wire       lcd_rs,
    output wire       lcd_rw,
    output wire [7:0] lcd_d,
    output wire       piezo,
    output wire       servo,
    output wire [3:0] step,       // 스텝모터 {A, B, /A, /B}
    output wire [3:0] fled_r,     // Full Color LED 1~4 빨강
    output wire [3:0] fled_g,     //                    초록
    output wire [3:0] fled_b      //                    파랑 (쓰지 않음, 0)
);

    //--------------------------------------------------------------------------
    // 리셋 : 전원 투입 후 자동 리셋 + 0 키 + # 키 (동기화)
    //   rst_por : 전원 투입 리셋만 (랭킹 기록, LCD 초기화)
    //   rst     : 전원 투입, 0 또는 # (게임 중단)
    //             0 이면 리셋이 끝난 뒤 대기 화면, # 이면 랭킹 화면 (둘 다 누르면 0 우선)
    //   0 · # 모두 랭킹 기록은 지우지 않는다
    //--------------------------------------------------------------------------
    reg [3:0] por_cnt = 4'd0;
    reg [1:0] rank_sync = 2'b11;      // #
    reg [1:0] zero_sync = 2'b00;      // 0
    wire      rst_por = (por_cnt != 4'hF);
    wire      rst     = rst_por | rank_sync[1] | zero_sync[1];
    wire      to_rank = ~rst_por & rank_sync[1] & ~zero_sync[1];

    always @(posedge clk) begin
        if (por_cnt != 4'hF) por_cnt <= por_cnt + 4'd1;
        rank_sync <= {rank_sync[0], key_sharp};
        zero_sync <= {zero_sync[0], key_zero};
    end

    //--------------------------------------------------------------------------
    // 1ms 틱
    //--------------------------------------------------------------------------
    wire tick_1ms;

    clk_div #(.CLK_HZ(CLK_HZ), .TICK_CYC(TICK_CYC)) u_clk_div (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms)
    );

    //--------------------------------------------------------------------------
    // 키 입력
    //--------------------------------------------------------------------------
    wire k1_level, k1_press, k1_rep;
    wire k2_level, k2_press, k2_rep;
    wire ks_level, ks_press, ks_rep;

    key_in u_key_1 (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms), .key_raw(key_1),
        .key_level(k1_level), .key_press(k1_press), .key_rep(k1_rep)
    );

    key_in u_key_2 (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms), .key_raw(key_2),
        .key_level(k2_level), .key_press(k2_press), .key_rep(k2_rep)
    );

    key_in u_key_star (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms), .key_raw(key_star),
        .key_level(ks_level), .key_press(ks_press), .key_rep(ks_rep)
    );

    //--------------------------------------------------------------------------
    // DIP 칸 선택
    //--------------------------------------------------------------------------
    wire [7:0] dip_db;
    wire       dip_none, dip_one, dip_multi;
    wire [2:0] sel_idx;

    dip_sel u_dip_sel (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms), .dip_raw(dip),
        .dip(dip_db), .none(dip_none), .one(dip_one), .multi(dip_multi),
        .sel_idx(sel_idx)
    );

    //--------------------------------------------------------------------------
    // 난수 생성 · 비밀 각도 저장
    //--------------------------------------------------------------------------
    wire        start_game;
    wire        rnd_we, gen_done;
    wire [2:0]  rnd_idx;
    wire [7:0]  rnd_data;
    wire [7:0]  target;
    wire [31:0] target_ones;

    lfsr_rand u_lfsr_rand (
        .clk(clk), .rst(rst),
        .seed_load(start_game), .gen_start(start_game),
        .wr_en(rnd_we), .wr_idx(rnd_idx), .wr_data(rnd_data), .gen_done(gen_done)
    );

    rand_mem u_rand_mem (
        .clk(clk), .rst(rst),
        .we(rnd_we), .waddr(rnd_idx), .wdata(rnd_data),
        .raddr(sel_idx), .rdata(target), .ones(target_ones)
    );

    //--------------------------------------------------------------------------
    // 게임 상태
    //--------------------------------------------------------------------------
    wire [7:0] angle;
    wire [3:0] state;
    wire       fail_time;
    wire [7:0] solved;
    wire       enter_name, naming, name_done;
    wire       enter_play, playing, timer_run, bonus, save_rank;
    wire       unlock, wrong, sel_open, match_en;
    wire [1:0] dip_msg;
    wire [2:0] rank_idx;
    wire       time_zero, heart_zero;

    game_fsm u_game_fsm (
        .clk(clk), .rst(rst), .rst_to_rank(to_rank), .tick_1ms(tick_1ms),
        .star(ks_press), .name_done(name_done),
        .dip_none(dip_none), .dip_one(dip_one), .dip_multi(dip_multi), .sel_idx(sel_idx),
        .angle(angle), .target(target), .gen_done(gen_done),
        .time_zero(time_zero), .heart_zero(heart_zero),
        .state(state), .fail_time(fail_time), .solved(solved),
        .enter_name(enter_name), .naming(naming),
        .start_game(start_game), .enter_play(enter_play), .playing(playing),
        .timer_run(timer_run), .bonus(bonus), .save_rank(save_rank),
        .unlock(unlock), .wrong(wrong), .sel_open(sel_open), .match_en(match_en),
        .dip_msg(dip_msg), .rank_idx(rank_idx)
    );

    //--------------------------------------------------------------------------
    // 이름 입력 (키패드 2 = 다음 글자, 1 = 이전 글자, * = 확정)
    //--------------------------------------------------------------------------
    wire [14:0] name;
    wire [1:0]  name_pos;

    name_entry u_name_entry (
        .clk(clk), .rst(rst), .clear(enter_name),
        .inc(k2_rep & naming), .dec(k1_rep & naming), .ok(ks_press & naming),
        .name(name), .pos(name_pos), .done(name_done)
    );

    //--------------------------------------------------------------------------
    // 4분 타이머 · 하트
    //--------------------------------------------------------------------------
    wire [3:0] t_min, t_s10, t_s1;
    wire [6:0] bar_level;
    wire [1:0] hearts;

    game_timer u_game_timer (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .start(enter_play), .run(timer_run),
        .t_min(t_min), .t_s10(t_s10), .t_s1(t_s1),
        .bar_level(bar_level), .time_zero(time_zero)
    );

    heart_cnt u_heart_cnt (
        .clk(clk), .rst(rst), .load3(enter_play), .dec(wrong),
        .hearts(hearts), .zero(heart_zero)
    );

    //--------------------------------------------------------------------------
    // 다이얼 각도 + 서보
    //--------------------------------------------------------------------------
    angle_ctrl u_angle_ctrl (
        .clk(clk), .rst(rst),
        .inc(k2_rep & playing), .dec(k1_rep & playing),
        .load90(enter_play | unlock),          // 게임 시작·칸 해제 직후 90도
        .angle(angle)
    );

    servo_pwm #(
        .CLK_HZ(CLK_HZ), .MIN_US(SERVO_MIN_US), .MAX_US(SERVO_MAX_US)
    ) u_servo_pwm (
        .clk(clk), .rst(rst), .angle(angle), .servo(servo)
    );

    //--------------------------------------------------------------------------
    // 스텝모터 : 해제마다 36도 x (일의 자리 + 1), 오른쪽/왼쪽 번갈아
    //--------------------------------------------------------------------------
    step_ctrl #(.STEPS_PER_REV(STEPS_PER_REV), .STEP_MS(STEP_MS)) u_step_ctrl (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .new_game(enter_play), .go(unlock),
        .digit(target_ones[sel_idx*4 +: 4]),
        .step(step), .busy()
    );

    //--------------------------------------------------------------------------
    // 정답 감지 · 소리
    //--------------------------------------------------------------------------
    wire ok_pulse;

    match_dwell u_match_dwell (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .en(match_en), .angle(angle), .target(target), .sel_idx(sel_idx),
        .ok_pulse(ok_pulse)
    );

    //--------------------------------------------------------------------------
    // 보너스 룰렛 (Full Color LED) · 랭킹
    //--------------------------------------------------------------------------
    wire [1:0]         fc_color;
    wire               b_gain, b_loss;
    wire signed [10:0] score_n;
    wire [12:0]        score_bcd;

    bonus_roll u_bonus_roll (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .clear(enter_play), .active(bonus), .stop(ks_press & bonus),
        .color(fc_color), .gain(b_gain), .loss(b_loss),
        .score_n(score_n), .score_bcd(score_bcd)
    );

    // 색 : 1 빨강 (R), 2 노랑 (R+G), 3 초록 (G). 4개 모두 같은 색
    wire fc_r = (fc_color == 2'd1) | (fc_color == 2'd2);
    wire fc_g = (fc_color == 2'd2) | (fc_color == 2'd3);
    assign fled_r = {4{fc_r}};
    assign fled_g = {4{fc_g}};
    assign fled_b = 4'b0000;

    wire [4:0]  rk_valid;
    wire [74:0] rk_names;
    wire [64:0] rk_money;
    wire [2:0]  my_rank;

    rank_mem u_rank_mem (
        .clk(clk), .rst(rst_por), .save(save_rank),
        .name(name), .score_n(score_n), .score_bcd(score_bcd),
        .valid(rk_valid), .names(rk_names), .bcds(rk_money), .new_rank(my_rank)
    );

    piezo_tone #(.CLK_HZ(CLK_HZ)) u_piezo_tone (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .ok_req(ok_pulse | b_gain), .bad_req(wrong | b_loss), .piezo(piezo)
    );

    //--------------------------------------------------------------------------
    // LED / 7-segment / Text LCD
    //--------------------------------------------------------------------------
    led_out u_led_out (
        .clk(clk), .rst(rst), .solved(solved), .led(led)
    );

    seg7_scan u_seg7_scan (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .digits(target_ones), .en(solved),
        .seg_data(seg_data), .seg_com(seg_com)
    );

    lcd_ctrl #(.CLK_HZ(CLK_HZ)) u_lcd_ctrl (
        .clk(clk), .rst(rst_por),
        .state(state), .fail_time(fail_time),
        .t_min(t_min), .t_s10(t_s10), .t_s1(t_s1),
        .hearts(hearts), .bar_level(bar_level), .dip_msg(dip_msg),
        .name(name), .name_pos(name_pos), .money(score_bcd),
        .rk_valid(rk_valid), .rk_names(rk_names), .rk_money(rk_money),
        .rank_idx(rank_idx), .my_rank(my_rank),
        .lcd_e(lcd_e), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_d(lcd_d)
    );

endmodule
