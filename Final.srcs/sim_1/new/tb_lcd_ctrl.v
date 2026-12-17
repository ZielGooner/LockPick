`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_lcd_ctrl : lcd_ctrl + lcd_model
//   - 전원 투입 대기 50ms, 초기화 명령, 쓰기 타이밍
//   - CGRAM 6문자 패턴
//   - 상태별 화면 (S0~S8), 하트 개수, MM:SS, 시간 바 단계, DIP 안내 문구
//   - 이름 입력, 보너스 점수(음수·자릿수), 결과(순위·NO RANK), 랭킹 순환(빈 칸, 5->1 돌아감)
//   기대 화면은 직접 손으로 적은 값 (DUT 로직을 복사하지 않음)
//------------------------------------------------------------------------------
module tb_lcd_ctrl;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg  [3:0] state = 4'd0;
    reg        fail_time = 1'b0;
    reg  [3:0] t_min = 4'd3, t_s10 = 4'd0, t_s1 = 4'd0;
    reg  [1:0] hearts = 2'd3;
    reg  [6:0] bar_level = 7'd80;
    reg  [1:0] dip_msg = 2'd0;
    reg  [14:0] name = 15'd0;
    reg  [1:0]  name_pos = 2'd0;
    reg  [12:0] money = 13'd0;
    reg  [4:0]  rk_valid = 5'd0;
    reg  [74:0] rk_names = 75'd0;
    reg  [64:0] rk_money = 65'd0;
    reg  [2:0]  rank_idx = 3'd0, my_rank = 3'd5;
    wire       lcd_e, lcd_rs, lcd_rw;
    wire [7:0] lcd_d;

    integer  errors = 0;
    integer  k;
    realtime t_rst_release;

    always #500 clk = ~clk;   // 1MHz

    lcd_ctrl #(.CLK_HZ(1_000_000)) dut (
        .clk(clk), .rst(rst),
        .state(state), .fail_time(fail_time),
        .t_min(t_min), .t_s10(t_s10), .t_s1(t_s1),
        .hearts(hearts), .bar_level(bar_level), .dip_msg(dip_msg),
        .name(name), .name_pos(name_pos), .money(money),
        .rk_valid(rk_valid), .rk_names(rk_names), .rk_money(rk_money),
        .rank_idx(rank_idx), .my_rank(my_rank),
        .lcd_e(lcd_e), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_d(lcd_d)
    );

    lcd_model m (.e(lcd_e), .rs(lcd_rs), .rw(lcd_rw), .d(lcd_d));

    localparam [7:0] H = 8'h00;    // 하트
    localparam [7:0] F = 8'h05;    // 꽉 찬 블록

    // 로그용 : 사용자 정의 문자를 읽을 수 있게 바꿈 (하트 'h', 블록 '1'~'5')
    function [127:0] pretty;
        input [127:0] s;
        integer c;
        reg [7:0] ch;
        begin
            for (c = 0; c < 16; c = c + 1) begin
                ch = s[c*8 +: 8];
                if (ch == 8'h00)                    ch = "h";
                else if (ch >= 8'h01 && ch <= 8'h05) ch = "0" + ch;
                pretty[c*8 +: 8] = ch;
            end
        end
    endfunction

    task wait_frames(input integer n);
        integer f0;
        begin
            f0 = m.frames + n;
            wait (m.frames >= f0);
        end
    endtask

    task check_screen(input [127:0] e1, input [127:0] e2, input [8*32-1:0] what);
        begin
            wait_frames(2);
            if (m.line1 !== e1 || m.line2 !== e2) begin
                $display("FAIL %0s", what);
                $display("     got  [%s] [%s]", pretty(m.line1), pretty(m.line2));
                $display("     want [%s] [%s]", pretty(e1), pretty(e2));
                errors = errors + 1;
            end else begin
                $display("PASS %0s : [%s] [%s]", what, pretty(m.line1), pretty(m.line2));
            end
        end
    endtask

    task check_cgram(input integer ch, input [63:0] rows);
        integer r;
        begin
            for (r = 0; r < 8; r = r + 1)
                if (m.cgram[ch*8 + r] !== rows[(7 - r) * 8 +: 8]) begin
                    $display("FAIL CGRAM char %0d row %0d = %h", ch, r, m.cgram[ch*8 + r]);
                    errors = errors + 1;
                end
        end
    endtask

    initial begin
        repeat (20) @(posedge clk);
        rst = 1'b0;
        t_rst_release = $realtime;

        // 전원 투입 대기
        wait (m.first_e_rise >= 0.0);
        if (m.first_e_rise - t_rst_release < 50_000_000.0 - 2000.0) begin
            $display("FAIL power-on wait : first E after %0t", m.first_e_rise - t_rst_release);
            errors = errors + 1;
        end else $display("PASS power-on wait : first E after %0t (sim time)", m.first_e_rise - t_rst_release);

        // S0 대기
        check_screen("LOCKPICK GAME   ", "* START  # RANK ", "S0 idle");

        // 초기화 명령, CGRAM
        if (!(m.seen_38 && m.seen_0C && m.seen_06 && m.seen_01)) begin
            $display("FAIL init commands 38/0C/06/01 = %b%b%b%b", m.seen_38, m.seen_0C, m.seen_06, m.seen_01);
            errors = errors + 1;
        end else $display("PASS init commands 0x38 0x0C 0x06 0x01");

        check_cgram(0, 64'h00_0A_1F_1F_1F_0E_04_00);   // 하트
        check_cgram(1, {8{8'h10}});
        check_cgram(2, {8{8'h18}});
        check_cgram(3, {8{8'h1C}});
        check_cgram(4, {8{8'h1E}});
        check_cgram(5, {8{8'h1F}});
        $display("CGRAM check done (errors so far %0d)", errors);

        // S1, S2
        state = 4'd1;
        check_screen("LOCKPICK GAME   ", "rand setting... ", "S1 rand");
        state = 4'd2;
        check_screen("Game Start!     ", "                ", "S2 start");

        // S3 진행 : 03:00, 하트 3, 바 80
        state = 4'd3;
        check_screen({"03:00", {8{8'h20}}, H, H, H}, {16{F}}, "S3 3:00 hearts3 bar80");

        // 02:15, 하트 2, 바 63 -> 12칸 꽉 + 3열 + 공백 3
        t_min = 4'd2; t_s10 = 4'd1; t_s1 = 4'd5; hearts = 2'd2; bar_level = 7'd63;
        check_screen({"02:15", {9{8'h20}}, H, H}, {{12{F}}, 8'h03, {3{8'h20}}}, "S3 2:15 hearts2 bar63");

        // 01:09, 하트 1, 바 79 -> 15칸 꽉 + 4열
        t_min = 4'd1; t_s10 = 4'd0; t_s1 = 4'd9; hearts = 2'd1; bar_level = 7'd79;
        check_screen({"01:09", {10{8'h20}}, H}, {{15{F}}, 8'h04}, "S3 1:09 hearts1 bar79");

        // 바 40 -> 8칸 꽉 + 공백 8
        bar_level = 7'd40;
        check_screen({"01:09", {10{8'h20}}, H}, {{8{F}}, {8{8'h20}}}, "S3 bar40");

        // 바 1 -> 1열 + 공백 15
        t_min = 4'd0; t_s10 = 4'd0; t_s1 = 4'd2; bar_level = 7'd1;
        check_screen({"00:02", {10{8'h20}}, H}, {8'h01, {15{8'h20}}}, "S3 bar1");

        // 바 0, 하트 0 -> 빈칸
        t_s1 = 4'd0; hearts = 2'd0; bar_level = 7'd0;
        check_screen({"00:00", {11{8'h20}}}, {16{8'h20}}, "S3 0:00 hearts0 bar0");

        // DIP 안내 문구
        t_min = 4'd2; t_s10 = 4'd5; t_s1 = 4'd9; hearts = 2'd3; bar_level = 7'd80;
        dip_msg = 2'd1;
        check_screen({"02:59", {8{8'h20}}, H, H, H}, "SELECT DIP 1-8  ", "S3 DIP none");
        dip_msg = 2'd2;
        check_screen({"02:59", {8{8'h20}}, H, H, H}, "MULTI DIP ERROR ", "S3 DIP multi");
        dip_msg = 2'd3;
        check_screen({"02:59", {8{8'h20}}, H, H, H}, "ALREADY OPEN    ", "S3 already open");
        dip_msg = 2'd0;

        // S6 이름 입력 (글자 코드 0 = A, 25 = Z)
        state = 4'd6; name = {5'd0, 5'd0, 5'd0}; name_pos = 2'd0;
        check_screen("ENTER NAME      ", " >A  _  _   *:OK", "S6 name pos0");
        name = {5'd25, 5'd2, 5'd0}; name_pos = 2'd1;
        check_screen("ENTER NAME      ", "  Z >C  _   *:OK", "S6 name pos1");
        name = {5'd25, 5'd2, 5'd1}; name_pos = 2'd2;
        check_screen("ENTER NAME      ", "  Z  C >B   *:OK", "S6 name pos2");
        name_pos = 2'd3;
        check_screen("ENTER NAME      ", "  Z  C  B   *:OK", "S6 name done");

        // S4 보너스 : 시간 + BONUS!, 점수 (100달러 단위 BCD {음수, 백, 십, 일})
        state = 4'd4; t_min = 4'd3; t_s10 = 4'd1; t_s1 = 4'd2; money = 13'd0;
        check_screen("03:12     BONUS!", "MONEY         $0", "S4 bonus $0");
        money = {1'b0, 12'h003};
        check_screen("03:12     BONUS!", "MONEY       $300", "S4 bonus $300");
        money = {1'b1, 12'h012};
        check_screen("03:12     BONUS!", "MONEY     -$1200", "S4 bonus -$1200");
        money = {1'b0, 12'h105};
        check_screen("03:12     BONUS!", "MONEY     $10500", "S4 bonus $10500");
        money = {1'b1, 12'h999};
        t_min = 4'd0; t_s10 = 4'd0; t_s1 = 4'd7;
        check_screen("00:07     BONUS!", "MONEY    -$99900", "S4 bonus -$99900");

        // S8 결과
        state = 4'd8; name = {5'd25, 5'd2, 5'd1}; money = {1'b0, 12'h005}; my_rank = 3'd0;
        check_screen("ZCB         $500", "RANK 1          ", "S8 result rank1");
        money = {1'b1, 12'h001}; my_rank = 3'd4;
        check_screen("ZCB        -$100", "RANK 5          ", "S8 result rank5");
        money = 13'd0; my_rank = 3'd5;
        check_screen("ZCB           $0", "NO RANK         ", "S8 result no rank");

        // S7 랭킹 : 칸 0 = ABC +1200, 칸 1 = ZZZ -100, 나머지 빈 칸
        state = 4'd7;
        rk_valid = 5'b00011;
        rk_names = 75'd0;
        rk_names[14:0]  = {5'd0, 5'd1, 5'd2};
        rk_names[29:15] = {5'd25, 5'd25, 5'd25};
        rk_money = 65'd0;
        rk_money[12:0]  = {1'b0, 12'h012};
        rk_money[25:13] = {1'b1, 12'h001};
        rank_idx = 3'd0;
        check_screen("1.ABC      $1200", "2.ZZZ      -$100", "S7 rank top 1-2");
        rank_idx = 3'd1;
        check_screen("2.ZZZ      -$100", "3.---           ", "S7 rank 2-3 (empty)");
        rank_idx = 3'd4;
        check_screen("5.---           ", "1.ABC      $1200", "S7 rank 5 -> 1 wrap");
        rk_valid = 5'b00000; rank_idx = 3'd2;
        check_screen("3.---           ", "4.---           ", "S7 rank empty");

        // S5 실패
        state = 4'd5; fail_time = 1'b0;
        check_screen("BLOWED UP!!!    ", "BROKEN          ", "S5 broken");
        fail_time = 1'b1;
        check_screen("BLOWED UP!!!    ", "TIME OVER       ", "S5 time over");

        // 타이밍
        if (m.timing_err != 0) begin
            $display("FAIL LCD timing errors = %0d", m.timing_err);
            errors = errors + 1;
        end else $display("PASS LCD timing (%0d writes, %0d frames)", m.writes, m.frames);

        if (errors == 0) $display("TB_LCD_CTRL: ALL PASS");
        else             $display("TB_LCD_CTRL: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
