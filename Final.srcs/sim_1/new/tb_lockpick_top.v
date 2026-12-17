`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_lockpick_top : 최종 구성 전체 게임 시나리오
//   시뮬레이션 시간을 줄이려고 TICK_CYC = 10 (1ms 틱을 10클럭 = 10us 로 축소)
//   아래의 "ms" 는 축소된 ms 단위 (게임 시간). LCD 타이밍·서보·피에조 주파수는 실제 시간.
//
//   게임 1 : 대기 화면 -> * -> 이름 입력 (1 로 A->Z, 2 로 다음 글자, * 확정 : "ZCB")
//            -> 난수 3초 -> 시작 3초 -> 진행
//            DIP 안내, 오답(하트 -1, 경고음), 도달 0.5초 뒤 정답음(벗어나도 울림), 정답 해제,
//            이미 해제한 칸, 8칸 해제 -> 보너스, 7-seg 일의 자리
//            (스텝모터 : 해제마다 36도 x (일의 자리+1), 오른쪽/왼쪽 번갈아, 최종 위치 확인)
//            보너스 : Full Color LED 룰렛, * 마다 누른 순간 색으로 점수 (초록 +100, 노랑 0, 빨강 -100)
//            4:00 이 다 되면 결과 화면 (이름, 점수, RANK 1) -> * -> 대기
//   게임 2 : 오답 3번 -> BLOWED UP!!! / BROKEN (랭킹에 안 들어감)
//   게임 3 : 240초 경과 -> BLOWED UP!!! / TIME OVER (랭킹에 안 들어감)
//   # -> 랭킹 화면 (게임 1 기록 남아 있음, 1초마다 한 칸 아래로) -> * -> 대기
//   0 리셋 : 진행 중·랭킹 화면에서 -> 대기 화면, 랭킹 기록 유지
//------------------------------------------------------------------------------
module tb_lockpick_top;

    localparam integer TICK_CYC = 10;

    reg        clk = 1'b0;
    reg        key_1 = 1'b0, key_2 = 1'b0, key_star = 1'b0, key_sharp = 1'b0, key_zero = 1'b0;
    reg  [7:0] dip = 8'h00;
    wire [7:0] led, seg_data, seg_com, lcd_d;
    wire       lcd_e, lcd_rs, lcd_rw, piezo, servo;
    wire [3:0] step, fled_r, fled_g, fled_b;

    integer errors = 0;
    integer i, a;
    integer t_state;

    always #500 clk = ~clk;   // 1MHz

    lockpick_top #(.CLK_HZ(1_000_000), .TICK_CYC(TICK_CYC)) dut (
        .clk(clk), .key_1(key_1), .key_2(key_2), .key_star(key_star), .key_sharp(key_sharp), .key_zero(key_zero),
        .dip(dip), .led(led), .seg_data(seg_data), .seg_com(seg_com),
        .lcd_e(lcd_e), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_d(lcd_d),
        .piezo(piezo), .servo(servo), .step(step),
        .fled_r(fled_r), .fled_g(fled_g), .fled_b(fled_b)
    );

    wire [7:0] angle  = dut.angle;
    wire [3:0] state  = dut.state;
    wire [1:0] hearts = dut.hearts;

    lcd_model lcd (.e(lcd_e), .rs(lcd_rs), .rw(lcd_rw), .d(lcd_d));

    // 사건 횟수
    integer n_ok = 0, n_wrong = 0, n_unlock = 0;
    integer ms_now = 0;
    // 상태에 들어간 시각 (게임 ms)
    // (상태가 바뀌는 즉시 기록 : 같은 클럭에 확인하는 코드보다 먼저 실행되도록 @(state))
    integer   enter_ms [0:15];
    always @(state) if (state !== 4'bxxxx) enter_ms[state] = ms_now;

    // 보너스 : * 가 받아들여진 순간의 색으로 기대 점수 (100달러 단위)
    integer exp_n = 0, n_bonus = 0;
    always @(posedge clk) begin
        if (dut.enter_play) exp_n = 0;
        if (dut.ks_press && dut.bonus && !dut.u_bonus_roll.hold) begin
            n_bonus = n_bonus + 1;
            if (dut.u_bonus_roll.color == 2'd3 && exp_n < 999)  exp_n = exp_n + 1;
            if (dut.u_bonus_roll.color == 2'd1 && exp_n > -999) exp_n = exp_n - 1;
        end
    end

    // 점수 7칸 오른쪽 정렬 : "     $0", "   $300", "  -$100"
    function [55:0] money7(input integer n);
        reg [55:0] t;
        integer a, j;
        begin
            if (n == 0) money7 = "     $0";
            else begin
                a = (n < 0) ? -n : n;
                t = 56'd0;
                if (n < 0) $sformat(t, "-$%0d00", a);
                else       $sformat(t, "$%0d00", a);
                for (j = 0; j < 7; j = j + 1) if (t[j*8 +: 8] == 8'h00) t[j*8 +: 8] = " ";
                money7 = t;
            end
        end
    endfunction

    always @(posedge clk) begin
        if (dut.ok_pulse) n_ok     = n_ok + 1;
        if (dut.wrong)    n_wrong  = n_wrong + 1;
        if (dut.unlock)   n_unlock = n_unlock + 1;
        if (dut.tick_1ms) ms_now   = ms_now + 1;
    end

    // 스텝모터 위치 (스텝, 오른쪽 +) : 출력 상의 변화를 따라감 (STEPS_PER_REV = 200 기본값)
    integer   step_pos = 0, step_bad = 0;
    reg [1:0] sp_ph, sp_up, sp_dn;
    reg [1:0] sp_last = 2'd0;
    always @(posedge clk) begin
        #1;
        if (step !== 4'b0000) begin
            case (step)
                4'b0001: sp_ph = 2'd0;
                4'b0010: sp_ph = 2'd1;
                4'b0100: sp_ph = 2'd2;
                4'b1000: sp_ph = 2'd3;
                default: begin sp_ph = sp_last; step_bad = step_bad + 1; end
            endcase
            sp_up = sp_last + 2'd1;
            sp_dn = sp_last - 2'd1;
            if (sp_ph == sp_up)                           step_pos = step_pos + 1;
            else if (sp_ph == sp_dn)                      step_pos = step_pos - 1;
            else if (sp_ph != sp_last)                    step_bad = step_bad + 1;
            sp_last = sp_ph;
        end
    end

    task wait_step_idle;
        integer t;
        begin
            t = 0;
            while (dut.u_step_ctrl.busy && t < 20000) begin wait_ms(1); t = t + 1; end
            if (dut.u_step_ctrl.busy) begin $display("FAIL step motor still busy"); errors = errors + 1; end
        end
    endtask

    function [7:0] target_of(input integer k);
        target_of = dut.u_rand_mem.mem[k];
    endfunction

    //--------------------------------------------------------------------------
    // 공통 태스크
    //--------------------------------------------------------------------------
    task wait_ms(input integer n);
        repeat (n * TICK_CYC) @(posedge clk);
    endtask

    localparam K1 = 0, K2 = 1, KS = 2;
    task press(input integer which);
        begin
            case (which)
                K1: key_1    = 1;
                K2: key_2    = 1;
                KS: key_star = 1;
            endcase
            wait_ms(50);
            key_1 = 0; key_2 = 0; key_star = 0;
            wait_ms(30);
        end
    endtask

    task set_dip(input [7:0] v);
        begin dip = v; wait_ms(20); end
    endtask

    // 서보를 t 도로 : 멀면 길게 누르고, 가까우면 짧게
    task go_to(input integer t);
        begin
            a = angle;
            if (a < t - 3) begin
                key_2 = 1; while (angle < t - 2) @(posedge clk); key_2 = 0; wait_ms(30);
            end else if (a > t + 3) begin
                key_1 = 1; while (angle > t + 2) @(posedge clk); key_1 = 0; wait_ms(30);
            end
            while (angle < t) press(K2);
            while (angle > t) press(K1);
        end
    endtask

    task wait_state(input [3:0] s, input integer max_ms);
        integer t0;
        begin
            t0 = ms_now;
            while (state !== s && ms_now - t0 < max_ms) @(posedge clk);
            if (state !== s) begin
                $display("FAIL wait_state %0d timeout (state=%0d)", s, state);
                errors = errors + 1;
            end
        end
    endtask

    task check(input cond, input [8*48-1:0] what);
        begin
            if (cond !== 1'b1) begin          // x 도 실패로 처리
                $display("FAIL %0s (state=%0d angle=%0d hearts=%0d led=%b)", what, state, angle, hearts, led);
                errors = errors + 1;
            end else $display("PASS %0s", what);
        end
    endtask

    //--------------------------------------------------------------------------
    // LCD
    //--------------------------------------------------------------------------
    function [127:0] pretty;   // 하트 'h', 블록 '1'~'5'
        input [127:0] s;
        integer c;
        reg [7:0] ch;
        begin
            for (c = 0; c < 16; c = c + 1) begin
                ch = s[c*8 +: 8];
                if (ch == 8'h00)                     ch = "h";
                else if (ch >= 8'h01 && ch <= 8'h05) ch = "0" + ch;
                pretty[c*8 +: 8] = ch;
            end
        end
    endfunction

    task wait_frames(input integer n);
        integer f0;
        begin
            f0 = lcd.frames + n;
            wait (lcd.frames >= f0);
        end
    endtask

    task check_screen(input [127:0] e1, input [127:0] e2, input [8*32-1:0] what);
        begin
            wait_frames(2);
            if (lcd.line1 !== e1 || lcd.line2 !== e2) begin
                $display("FAIL %0s : got [%s] [%s] want [%s] [%s]", what,
                         pretty(lcd.line1), pretty(lcd.line2), pretty(e1), pretty(e2));
                errors = errors + 1;
            end else begin
                $display("PASS %0s : [%s] [%s]", what, pretty(lcd.line1), pretty(lcd.line2));
            end
        end
    endtask

    task check_line2(input [127:0] e2, input [8*32-1:0] what);
        begin
            wait_frames(2);
            if (lcd.line2 !== e2) begin
                $display("FAIL %0s : got [%s] want [%s]", what, pretty(lcd.line2), pretty(e2));
                errors = errors + 1;
            end else $display("PASS %0s : [%s]", what, pretty(lcd.line2));
        end
    endtask

    // 1줄 오른쪽 끝 하트 개수
    task check_hearts_lcd(input integer n, input [8*32-1:0] what);
        reg [23:0] exp3;
        begin
            exp3 = (n == 3) ? 24'h000000 : (n == 2) ? 24'h200000 : (n == 1) ? 24'h202000 : 24'h202020;
            wait_frames(2);
            if (lcd.line1[23:0] !== exp3) begin
                $display("FAIL %0s : got [%s]", what, pretty(lcd.line1));
                errors = errors + 1;
            end else $display("PASS %0s : [%s]", what, pretty(lcd.line1));
        end
    endtask

    //--------------------------------------------------------------------------
    // 7-segment
    //--------------------------------------------------------------------------
    function [7:0] seg_pat(input [3:0] v);
        case (v)
            4'd0: seg_pat = 8'h3F; 4'd1: seg_pat = 8'h06; 4'd2: seg_pat = 8'h5B;
            4'd3: seg_pat = 8'h4F; 4'd4: seg_pat = 8'h66; 4'd5: seg_pat = 8'h6D;
            4'd6: seg_pat = 8'h7D; 4'd7: seg_pat = 8'h07; 4'd8: seg_pat = 8'h7F;
            4'd9: seg_pat = 8'h6F; default: seg_pat = 8'h00;
        endcase
    endfunction

    task expect_seg(input integer k, input [7:0] exp, input [8*24-1:0] what);
        integer t;
        begin
            t = 0;
            while (seg_com !== ~(8'b1 << k) && t < 100000) begin
                @(posedge clk); t = t + 1;
            end
            repeat (2) @(posedge clk);
            if (seg_data !== exp) begin
                $display("FAIL %0s S%0d : seg_data=%h (expected %h)", what, k, seg_data, exp);
                errors = errors + 1;
            end
        end
    endtask

    // 해제 칸 k 를 정답으로 여는 과정 전체
    task unlock_cell(input integer k);
        integer u0;
        begin
            set_dip(8'b1 << k);
            go_to(target_of(k));
            u0 = n_unlock;
            press(KS);
            if (n_unlock != u0 + 1 || !led[k]) begin
                $display("FAIL unlock cell %0d (target %0d, angle %0d)", k + 1, target_of(k), angle);
                errors = errors + 1;
            end else $display("PASS unlock cell %0d (target %0d)", k + 1, target_of(k));
        end
    endtask

    // 진행 화면까지 : S0 에서 * -> 이름 AAA (* 3번) -> S1 3초 -> S2 3초 -> S3
    task start_game;
        begin
            press(KS);
            wait_state(4'd6, 200);
            press(KS); press(KS); press(KS);
            wait_state(4'd1, 200);
            wait_state(4'd3, 7000);
        end
    endtask

    reg [7:0] game1_targets [0:7];
    integer   same;
    integer   exp_pos, game1_pos;

    //--------------------------------------------------------------------------
    // 시나리오
    //--------------------------------------------------------------------------
    initial begin
        //================ 대기 화면 ================
        wait_ms(5);
        check(state == 3'd0 && angle == 90 && led == 8'h00, "reset -> S0, 90deg, LED off");
        check_screen("LOCKPICK GAME   ", "* START  # RANK ", "LCD S0");

        press(K2);
        check(angle == 90, "keys ignored in S0");

        //================ 게임 1 ================
        // 이름 입력 : A 에서 1 -> Z, 확정 / 2 두 번 -> C, 확정 / 2 한 번 -> B, 확정
        press(KS);
        wait_state(4'd6, 200);
        check(state == 4'd6, "* -> S6 name entry");
        check_screen("ENTER NAME      ", " >A  _  _   *:OK", "LCD S6 name start");
        press(K1);
        check_line2(" >Z  _  _   *:OK", "LCD name 1 -> Z (wrap)");
        press(KS);
        press(K2); press(K2);
        check_line2("  Z >C  _   *:OK", "LCD name 2nd = C");
        press(KS);
        press(K2);
        check_line2("  Z  C >B   *:OK", "LCD name 3rd = B");
        check(angle == 90 && state == 4'd6, "name keys do not move servo");
        press(KS);
        wait_state(3'd1, 200);
        check(state == 3'd1, "* -> S1 rand");
        check_screen("LOCKPICK GAME   ", "rand setting... ", "LCD S1");
        check(dut.gen_done === 1'b1, "8 targets generated");
        for (i = 0; i < 8; i = i + 1) begin
            game1_targets[i] = target_of(i);
            if (target_of(i) > 180) begin
                $display("FAIL target %0d = %0d > 180", i, target_of(i)); errors = errors + 1;
            end
        end
        $display("INFO game1 targets: %0d %0d %0d %0d %0d %0d %0d %0d",
                 target_of(0), target_of(1), target_of(2), target_of(3),
                 target_of(4), target_of(5), target_of(6), target_of(7));

        wait_state(3'd2, 4000);
        $display("INFO S1 lasted %0d ms", enter_ms[2] - enter_ms[1]);
        check(enter_ms[2] - enter_ms[1] >= 2999 && enter_ms[2] - enter_ms[1] <= 3001, "S1 shown 3s");
        check_screen("Game Start!     ", "                ", "LCD S2");

        wait_state(3'd3, 4000);
        $display("INFO S2 lasted %0d ms", enter_ms[3] - enter_ms[2]);
        check(enter_ms[3] - enter_ms[2] >= 2999 && enter_ms[3] - enter_ms[2] <= 3001, "S2 shown 3s");
        check(angle == 90 && hearts == 3, "S3 start: 90deg, 3 hearts");
        check_screen({"04:00", {8{8'h20}}, 8'h00, 8'h00, 8'h00}, "SELECT DIP 1-8  ", "LCD S3 04:00");

        // 진행 중에는 키가 동작
        press(K2);
        check(angle == 91, "key2 works in S3");

        // DIP 2개 이상 : * 무시, 하트 그대로
        set_dip(8'b0000_0011);
        check_line2("MULTI DIP ERROR ", "LCD multi DIP");
        press(KS);
        check(hearts == 3 && n_wrong == 0, "multi DIP * ignored");
        set_dip(8'h00);
        press(KS);
        check(hearts == 3 && n_wrong == 0, "no DIP * ignored");

        // 칸 1 : 오답 -> 하트 2, 경고음
        set_dip(8'b0000_0001);
        go_to((target_of(0) == 0) ? 1 : target_of(0) - 1);
        press(KS);
        check(hearts == 2 && n_wrong == 1 && led == 8'h00, "wrong * -> hearts 2, cell stays closed");
        check(dut.u_piezo_tone.mode == 2'd2, "warning tone playing");
        check_hearts_lcd(2, "LCD 2 hearts");

        // 정답 각도 도달 -> 0.5초 뒤 정답음 1번
        i = n_ok;
        go_to(target_of(0));
        wait_ms(400);
        check(n_ok == i, "no ok tone before 0.5s");
        wait_ms(200);
        check(n_ok == i + 1, "ok tone 0.5s after arrival");
        wait_ms(1000);
        check(n_ok == i + 1, "ok tone only once per arrival");

        // 도달 후 바로 벗어나도 0.5초 뒤 정답음
        if (target_of(0) == 180) press(K1); else press(K2);     // 벗어남
        wait_ms(700);
        i = n_ok;
        go_to(target_of(0));                                     // 다시 도달 (약 70ms 전)
        if (target_of(0) == 180) press(K1); else press(K2);     // 바로 벗어남
        check(n_ok == i && angle != target_of(0), "left right after arrival: no tone yet");
        wait_ms(500);
        check(n_ok == i + 1, "tone 0.5s after arrival even after leaving");
        go_to(target_of(0));
        wait_ms(700);

        // * -> 칸 1 해제
        press(KS);
        check(led == 8'b0000_0001 && angle == 90 && hearts == 2, "unlock cell 1 -> LED1, 90deg");
        expect_seg(0, seg_pat(target_of(0) % 10), "cell1 digit");
        $display("PASS 7-seg S0 = %0d (target %0d)", target_of(0) % 10, target_of(0));

        // 이미 해제한 칸 : * 무시, 정답음도 없음
        check_line2("ALREADY OPEN    ", "LCD already open");
        i = n_ok;
        go_to(target_of(0)); wait_ms(700);
        press(KS);
        check(hearts == 2 && n_ok == i, "already open: * ignored, no tone");

        // 나머지 7칸 해제 -> 성공
        for (i = 1; i < 8; i = i + 1) unlock_cell(i);
        wait_ms(5);
        check(state == 4'd4 && led == 8'hFF, "all 8 unlocked -> S4 bonus");
        check_line2({"MONEY", "    ", "     $0"}, "LCD S4 bonus $0");
        check(lcd.line1[87:0] == "     BONUS!", "LCD S4 bonus title");
        check(fled_b == 4'b0000 && (fled_r != 4'b0000 || fled_g != 4'b0000)
              && (fled_r == 4'b0000 || fled_r == 4'b1111) && (fled_g == 4'b0000 || fled_g == 4'b1111),
              "full color LED on (all 4 same color)");
        for (i = 0; i < 8; i = i + 1)
            expect_seg(i, seg_pat(target_of(i) % 10), "success digits");
        $display("INFO 7-seg checked for all 8 digits (errors so far %0d)", errors);

        // 스텝모터 : 칸 1~8 순서로 해제 -> 오른쪽(+), 왼쪽(-) 번갈아, (일의 자리+1) x 20스텝
        wait_step_idle;
        exp_pos = 0;
        for (i = 0; i < 8; i = i + 1)
            exp_pos = exp_pos + ((i % 2 == 0) ? 1 : -1) * ((target_of(i) % 10) + 1) * 20;
        $display("INFO step motor position %0d steps (expected %0d)", step_pos, exp_pos);
        check(step_pos == exp_pos && step_bad == 0, "step motor: 8 moves, alternating R/L");
        check(step == 4'b0000, "step motor coils off when idle");
        game1_pos = step_pos;

        // 보너스 룰렛 : * 8번 (0.7초 간격) -> 누른 순간 색으로 점수
        same = 0;                                   // LED 색 = 내부 색 확인 횟수
        for (i = 0; i < 8; i = i + 1) begin
            wait_ms(700 + i * 37);
            if ((fled_r == {4{dut.u_bonus_roll.color == 2'd1 || dut.u_bonus_roll.color == 2'd2}}) &&
                (fled_g == {4{dut.u_bonus_roll.color == 2'd2 || dut.u_bonus_roll.color == 2'd3}}))
                same = same + 1;
            press(KS);
        end
        $display("INFO bonus : %0d presses, score %0d x100 dollars", n_bonus, exp_n);
        check(n_bonus == 8 && dut.score_n == exp_n, "bonus score = colors at * presses");
        check(same == 8, "LED shows red/yellow/green as R / R+G / G");
        check_line2({"MONEY", "    ", money7(exp_n)}, "LCD bonus money");

        // 4:00 이 다 되면 결과 -> 랭킹 1등
        wait_state(4'd8, 250000);
        $display("INFO play+bonus lasted %0d ms", enter_ms[8] - enter_ms[3]);
        check(enter_ms[8] - enter_ms[3] >= 239_999 && enter_ms[8] - enter_ms[3] <= 240_002,
              "bonus ends at 0:00 (240s after start)");
        wait_ms(1);
        check(fled_r == 4'b0000 && fled_g == 4'b0000, "full color LED off after bonus");
        check(dut.rk_valid == 5'b00001, "game 1 saved to ranking");
        check_screen({"ZCB", "      ", money7(exp_n)}, "RANK 1          ", "LCD S8 result");

        // * -> S0, LED·7-seg 초기화
        press(KS);
        check(state == 3'd0 && led == 8'h00, "S8 * -> S0, LED off");
        expect_seg(3, 8'h00, "S0 seg off");
        check_screen("LOCKPICK GAME   ", "* START  # RANK ", "LCD back to S0");

        //================ 게임 2 : 하트 소진 ================
        set_dip(8'h00);
        wait_ms(777);               // 시드가 달라지도록 다른 시점에 *
        start_game;
        same = 0;
        for (i = 0; i < 8; i = i + 1) if (target_of(i) == game1_targets[i]) same = same + 1;
        $display("INFO game2 targets: %0d %0d %0d %0d %0d %0d %0d %0d (same as game1: %0d)",
                 target_of(0), target_of(1), target_of(2), target_of(3),
                 target_of(4), target_of(5), target_of(6), target_of(7), same);
        check(same < 8, "new targets each game");
        check(hearts == 3 && led == 8'h00, "game2 starts: 3 hearts");

        set_dip(8'b0000_0100);
        if (target_of(2) == angle) press(K2);
        i = n_wrong;
        press(KS); check(hearts == 2, "wrong 1 -> 2 hearts");
        press(KS); check(hearts == 1, "wrong 2 -> 1 heart");
        check_hearts_lcd(1, "LCD 1 heart");
        press(KS);
        wait_ms(5);
        check(state == 3'd5 && n_wrong == i + 3, "wrong 3 -> S5");
        check_screen("BLOWED UP!!!    ", "BROKEN          ", "LCD S5 broken");
        check(dut.rk_valid == 5'b00001, "failed game not ranked");
        press(K2);
        check(state == 3'd5, "S5 keys ignored");
        press(KS);
        check(state == 3'd0, "S5 * -> S0");

        //================ 게임 3 : 시간 초과 ================
        set_dip(8'b0000_0001);
        wait_ms(333);
        start_game;
        check_line2({16{8'h05}}, "LCD full time bar");
        wait_state(3'd5, 241_000);
        $display("INFO S3 lasted %0d ms", enter_ms[5] - enter_ms[3]);
        check(enter_ms[5] - enter_ms[3] >= 239_999 && enter_ms[5] - enter_ms[3] <= 240_002, "time over after 240s");
        check(dut.fail_time == 1'b1, "fail reason = time");
        check_screen("BLOWED UP!!!    ", "TIME OVER       ", "LCD S5 time over");

        check(dut.rk_valid == 5'b00001, "time-over game not ranked");

        //================ # -> 랭킹 화면 ================
        key_sharp = 1; wait_ms(1); key_sharp = 0; wait_ms(5);
        check(state == 4'd7 && angle == 90 && led == 8'h00 && hearts == 3, "# -> S7 ranking (game reset)");
        check(dut.rk_valid == 5'b00001, "ranking kept after #");
        check_screen({"1.ZCB", "    ", money7(exp_n)}, "2.---           ", "LCD ranking 1-2");
        // 순환 간격 : rank_idx 가 바뀌는 시각 (LCD 확인은 실제 시간이라 게임 시간으로 약 0.7초 걸림)
        wait (dut.rank_idx == 3'd1); t_state = ms_now;
        check_screen("2.---           ", "3.---           ", "LCD ranking scroll 2-3");
        wait (dut.rank_idx == 3'd2);
        $display("INFO ranking scroll step %0d ms", ms_now - t_state);
        check(ms_now - t_state >= 999 && ms_now - t_state <= 1001, "ranking scrolls every 1s");
        wait (dut.rank_idx == 3'd4);
        check_screen("5.---           ", {"1.ZCB", "    ", money7(exp_n)}, "LCD ranking 5 -> 1 wrap");
        wait (dut.rank_idx == 3'd0);
        check_screen({"1.ZCB", "    ", money7(exp_n)}, "2.---           ", "LCD ranking back to top");
        press(KS);
        check(state == 4'd0, "ranking * -> S0");
        check_screen("LOCKPICK GAME   ", "* START  # RANK ", "LCD back to S0 from ranking");

        // # 중 게임 진행 -> 랭킹 화면
        start_game;
        key_sharp = 1; wait_ms(1); key_sharp = 0; wait_ms(5);
        check(state == 4'd7 && dut.rk_valid == 5'b00001, "# during play -> ranking, record kept");

        //================ 0 리셋 ================
        // 랭킹 화면에서 0 -> 대기
        key_zero = 1; wait_ms(1); key_zero = 0; wait_ms(5);
        check(state == 4'd0 && dut.rk_valid == 5'b00001, "0 on ranking -> S0, record kept");
        check_screen("LOCKPICK GAME   ", "* START  # RANK ", "LCD after 0 reset");
        // 진행 중 0 -> 대기, 서보 90도, LED·하트 초기화
        start_game;
        set_dip(8'b0000_0001);
        press(K2); press(K2);
        if (target_of(0) == angle) press(K2);
        press(KS);
        check(state == 4'd3 && hearts == 2 && angle != 90, "game in progress (hearts 2)");
        key_zero = 1; wait_ms(1); key_zero = 0; wait_ms(5);
        check(state == 4'd0 && angle == 90 && led == 8'h00 && hearts == 3 && dut.rk_valid == 5'b00001,
              "0 during play -> S0 (game reset, record kept)");
        check_screen("LOCKPICK GAME   ", "* START  # RANK ", "LCD after 0 during play");
        // 0 과 # 를 같이 누르면 0 우선
        key_zero = 1; key_sharp = 1; wait_ms(1); key_zero = 0; key_sharp = 0; wait_ms(5);
        check(state == 4'd0, "0 + # together -> S0 (0 wins)");
        set_dip(8'h00);

        check(step_pos == game1_pos && step_bad == 0, "step motor: no move in games 2/3, stays put");
        check(lcd.timing_err == 0, "LCD timing (no violations)");

        if (errors == 0) $display("TB_LOCKPICK_TOP: ALL PASS");
        else             $display("TB_LOCKPICK_TOP: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
