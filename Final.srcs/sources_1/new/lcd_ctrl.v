`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// lcd_ctrl : 16x2 Text LCD (HD44780 호환, 8비트 모드, 쓰기 전용)
//
//   전원 투입 대기(50ms)
//   -> 초기화 : 0x38 x3 (8비트, 2줄, 5x8), 0x08 (표시 끔), 0x01 (지우기),
//               0x06 (주소 자동 증가), 0x0C (표시 켬, 커서 끔)
//   -> CGRAM 6문자 등록 : 0x40 + 48바이트
//        문자 0 = 하트, 문자 1~5 = 왼쪽부터 1~5열 채운 블록
//   -> 무한 반복 : 0x80 + 1줄 16문자, 0xC0 + 2줄 16문자  (약 3.4ms 마다 전체 갱신)
//
//   표시할 글자는 입력(state, 시간, 하트, 시간 바, DIP 안내, 이름, 점수, 랭킹)에서
//   조합회로로 만든다.
//   FSM 과 주고받는 신호(handshake) 없이 화면이 계속 최신 상태로 다시 그려진다.
//
//   쓰기 타이밍 (1MHz 기준) : RS·D 설정 -> 1us 뒤 E=1 (2us 유지) -> E=0
//                            -> 다음 바이트까지 BYTE_US (0x38·0x01 뒤에는 LONG_US)
//------------------------------------------------------------------------------
module lcd_ctrl #(
    parameter integer CLK_HZ  = 1_000_000,
    parameter integer PWR_US  = 50_000,     // 전원 투입 후 대기
    parameter integer LONG_US = 5_000,      // 기능 설정·지우기 뒤 대기
    parameter integer BYTE_US = 100         // 일반 바이트 뒤 대기 (실행 시간 37us 이상)
)(
    input  wire       clk,
    input  wire       rst,
    // 화면 내용
    input  wire [3:0] state,       // 0 대기, 1 난수, 2 시작, 3 진행, 4 보너스, 5 실패,
                                   // 6 이름, 7 랭킹, 8 결과
    input  wire       fail_time,   // 실패 원인 : 1 = TIME OVER, 0 = BROKEN
    input  wire [3:0] t_min,       // 남은 시간 M
    input  wire [3:0] t_s10,       // 남은 시간 S 십의 자리
    input  wire [3:0] t_s1,        // 남은 시간 S 일의 자리
    input  wire [1:0] hearts,      // 0~3
    input  wire [6:0] bar_level,   // 0~80
    input  wire [1:0] dip_msg,     // 0 시간 바, 1 SELECT DIP 1-8, 2 MULTI DIP ERROR, 3 ALREADY OPEN
    input  wire [14:0] name,       // 입력 중인 이름 {1, 2, 3번째}, 0 = A
    input  wire [1:0]  name_pos,   // 고르는 글자 0~2 (3 = 끝)
    input  wire [12:0] money,      // 이번 판 점수 {음수, 백, 십, 일} x 100달러
    input  wire [4:0]  rk_valid,   // 랭킹 칸 k 기록 있음
    input  wire [74:0] rk_names,   // 칸 k 이름 [15k +: 15]
    input  wire [64:0] rk_money,   // 칸 k 점수 [13k +: 13]
    input  wire [2:0]  rank_idx,   // 랭킹 화면 1줄에 보일 칸
    input  wire [2:0]  my_rank,    // 결과 화면 순위 0~4 (5 = Top 5 밖)
    // LCD 핀
    output reg        lcd_e,
    output reg        lcd_rs,
    output wire       lcd_rw,
    output reg  [7:0] lcd_d
);

    assign lcd_rw = 1'b0;

    localparam integer CYC_US   = CLK_HZ / 1_000_000;
    localparam integer PWR_CYC  = PWR_US  * CYC_US;
    localparam integer LONG_CYC = LONG_US * CYC_US;
    localparam integer BYTE_CYC = BYTE_US * CYC_US;
    localparam integer EH_CYC   = 2 * CYC_US;          // E high 2us

    localparam [3:0] S_IDLE  = 4'd0, S_RAND = 4'd1, S_START = 4'd2,
                     S_PLAY  = 4'd3, S_BONUS = 4'd4, S_FAIL = 4'd5,
                     S_NAME  = 4'd6, S_RANK = 4'd7, S_RESULT = 4'd8;

    localparam [7:0] CH_HEART = 8'h00;    // CGRAM 문자 0
    localparam [7:0] CH_SPACE = 8'h20;

    //--------------------------------------------------------------------------
    // 문구 (16칸)
    //--------------------------------------------------------------------------
    localparam [127:0] STR_TITLE  = "LOCKPICK GAME   ";
    localparam [127:0] STR_PRESS  = "* START  # RANK ";
    localparam [127:0] STR_NAME   = "ENTER NAME      ";
    localparam [127:0] STR_NORANK = "NO RANK         ";
    localparam [127:0] STR_RAND   = "rand setting... ";
    localparam [127:0] STR_GSTART = "Game Start!     ";
    localparam [127:0] STR_BLANK  = "                ";
    localparam [127:0] STR_SEL    = "SELECT DIP 1-8  ";
    localparam [127:0] STR_MULTI  = "MULTI DIP ERROR ";
    localparam [127:0] STR_OPEN   = "ALREADY OPEN    ";
    localparam [127:0] STR_BLOWN  = "BLOWED UP!!!    ";
    localparam [127:0] STR_BROKEN = "BROKEN          ";
    localparam [127:0] STR_TOVER  = "TIME OVER       ";

    function [7:0] str_ch;               // 문구의 col 번째 글자
        input [127:0] s;
        input [3:0]   col;
        begin
            str_ch = s[(15 - col) * 8 +: 8];
        end
    endfunction

    //--------------------------------------------------------------------------
    // 점수 7칸 (오른쪽 정렬) : "     $0", "  $300", " -$1200", "-$99900"
    //--------------------------------------------------------------------------
    function [55:0] money_str;
        input [12:0] b;
        reg   [7:0]  sg;
        begin
            sg = b[12] ? "-" : " ";
            if (b[11:0] == 12'h000)  money_str = "     $0";
            else if (b[11:8] != 4'd0)
                money_str = {sg, "$", "0" + b[11:8], "0" + b[7:4], "0" + b[3:0], "00"};
            else if (b[7:4] != 4'd0)
                money_str = {" ", sg, "$", "0" + b[7:4], "0" + b[3:0], "00"};
            else
                money_str = {"  ", sg, "$", "0" + b[3:0], "00"};
        end
    endfunction

    function [7:0] money_ch;              // 점수를 col 9~15 에 놓을 때 col 의 글자
        input [12:0] b;
        input [3:0]  col;
        reg   [55:0] s;
        begin
            s = money_str(b);
            money_ch = (col >= 4'd9) ? s[(15 - col) * 8 +: 8] : CH_SPACE;
        end
    endfunction

    function [7:0] letter;                // 글자 코드 0~25 -> 'A'~'Z'
        input [4:0] c;
        begin
            letter = "A" + c;
        end
    endfunction

    //--------------------------------------------------------------------------
    // 랭킹 한 줄 : "1.ABC      $300"  (기록 없음 "4.---")
    //--------------------------------------------------------------------------
    function [7:0] rank_line;
        input [2:0] k;
        input [3:0] col;
        reg   [14:0] nm;
        begin
            nm = rk_names[15 * k +: 15];
            case (col)
                4'd0: rank_line = "1" + k;
                4'd1: rank_line = ".";
                4'd2: rank_line = rk_valid[k] ? letter(nm[14:10]) : "-";
                4'd3: rank_line = rk_valid[k] ? letter(nm[9:5])   : "-";
                4'd4: rank_line = rk_valid[k] ? letter(nm[4:0])   : "-";
                default: rank_line = rk_valid[k] ? money_ch(rk_money[13 * k +: 13], col) : CH_SPACE;
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // 이름 입력 2줄 : " >A  _  _   *:OK"  ('>' = 고르는 글자, '_' = 아직)
    //--------------------------------------------------------------------------
    function [7:0] name_line2;
        input [3:0] col;
        begin
            case (col)
                4'd1:  name_line2 = (name_pos == 2'd0) ? ">" : CH_SPACE;
                4'd2:  name_line2 = letter(name[14:10]);
                4'd4:  name_line2 = (name_pos == 2'd1) ? ">" : CH_SPACE;
                4'd5:  name_line2 = (name_pos >= 2'd1) ? letter(name[9:5]) : "_";
                4'd7:  name_line2 = (name_pos == 2'd2) ? ">" : CH_SPACE;
                4'd8:  name_line2 = (name_pos >= 2'd2) ? letter(name[4:0]) : "_";
                4'd12: name_line2 = "*";
                4'd13: name_line2 = ":";
                4'd14: name_line2 = "O";
                4'd15: name_line2 = "K";
                default: name_line2 = CH_SPACE;
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // 결과 1줄 : "ABC        $300" / 2줄 : "RANK 1" 또는 "NO RANK"
    //--------------------------------------------------------------------------
    function [7:0] result_line1;
        input [3:0] col;
        begin
            case (col)
                4'd0: result_line1 = letter(name[14:10]);
                4'd1: result_line1 = letter(name[9:5]);
                4'd2: result_line1 = letter(name[4:0]);
                default: result_line1 = money_ch(money, col);
            endcase
        end
    endfunction

    function [7:0] result_line2;
        input [3:0] col;
        begin
            if (my_rank > 3'd4) result_line2 = str_ch(STR_NORANK, col);
            else case (col)
                4'd0: result_line2 = "R";
                4'd1: result_line2 = "A";
                4'd2: result_line2 = "N";
                4'd3: result_line2 = "K";
                4'd5: result_line2 = "1" + my_rank;
                default: result_line2 = CH_SPACE;
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // 보너스 화면 : "MM:SS     BONUS!" / "MONEY      $300"
    //--------------------------------------------------------------------------
    function [7:0] bonus_line1;
        input [3:0] col;
        begin
            case (col)
                4'd0:  bonus_line1 = "0";
                4'd1:  bonus_line1 = "0" + t_min;
                4'd2:  bonus_line1 = ":";
                4'd3:  bonus_line1 = "0" + t_s10;
                4'd4:  bonus_line1 = "0" + t_s1;
                4'd10: bonus_line1 = "B";
                4'd11: bonus_line1 = "O";
                4'd12: bonus_line1 = "N";
                4'd13: bonus_line1 = "U";
                4'd14: bonus_line1 = "S";
                4'd15: bonus_line1 = "!";
                default: bonus_line1 = CH_SPACE;
            endcase
        end
    endfunction

    function [7:0] bonus_line2;
        input [3:0] col;
        begin
            case (col)
                4'd0: bonus_line2 = "M";
                4'd1: bonus_line2 = "O";
                4'd2: bonus_line2 = "N";
                4'd3: bonus_line2 = "E";
                4'd4: bonus_line2 = "Y";
                default: bonus_line2 = money_ch(money, col);
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // 진행 화면 1줄 : "MM:SS" ... 오른쪽 끝 하트
    //--------------------------------------------------------------------------
    function [7:0] play_line1;
        input [3:0] col;
        begin
            case (col)
                4'd0:  play_line1 = "0";
                4'd1:  play_line1 = "0" + t_min;
                4'd2:  play_line1 = ":";
                4'd3:  play_line1 = "0" + t_s10;
                4'd4:  play_line1 = "0" + t_s1;
                4'd13: play_line1 = (hearts >= 2'd3) ? CH_HEART : CH_SPACE;
                4'd14: play_line1 = (hearts >= 2'd2) ? CH_HEART : CH_SPACE;
                4'd15: play_line1 = (hearts >= 2'd1) ? CH_HEART : CH_SPACE;
                default: play_line1 = CH_SPACE;
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // 진행 화면 2줄 : 시간 바 (칸당 5열, 80단계)
    //   col 칸은 bar_level 의 5*col ~ 5*col+5 구간을 표시
    //--------------------------------------------------------------------------
    function [7:0] bar_ch;
        input [3:0] col;
        reg   [7:0] lo;
        begin
            lo = {col, 2'b00} + col;             // 5 * col
            if ({1'b0, bar_level} >= lo + 8'd5)  bar_ch = 8'h05;               // 꽉 찬 칸
            else if ({1'b0, bar_level} > lo)     bar_ch = {1'b0, bar_level} - lo; // 1~4열
            else                                 bar_ch = CH_SPACE;
        end
    endfunction

    //--------------------------------------------------------------------------
    // 화면 글자 (row 0 = 1줄, row 1 = 2줄)
    //--------------------------------------------------------------------------
    function [7:0] char_at;
        input       row;
        input [3:0] col;
        begin
            case (state)
                S_IDLE:  char_at = row ? str_ch(STR_PRESS, col)  : str_ch(STR_TITLE, col);
                S_RAND:  char_at = row ? str_ch(STR_RAND, col)   : str_ch(STR_TITLE, col);
                S_START: char_at = row ? str_ch(STR_BLANK, col)  : str_ch(STR_GSTART, col);
                S_PLAY: begin
                    if (!row) char_at = play_line1(col);
                    else case (dip_msg)
                        2'd1:    char_at = str_ch(STR_SEL, col);
                        2'd2:    char_at = str_ch(STR_MULTI, col);
                        2'd3:    char_at = str_ch(STR_OPEN, col);
                        default: char_at = bar_ch(col);
                    endcase
                end
                S_NAME:  char_at = row ? name_line2(col)         : str_ch(STR_NAME, col);
                S_BONUS: char_at = row ? bonus_line2(col)        : bonus_line1(col);
                S_RESULT:char_at = row ? result_line2(col)       : result_line1(col);
                S_RANK:  char_at = row ? rank_line((rank_idx == 3'd4) ? 3'd0 : rank_idx + 3'd1, col)
                                       : rank_line(rank_idx, col);
                S_FAIL:  char_at = row ? (fail_time ? str_ch(STR_TOVER, col) : str_ch(STR_BROKEN, col))
                                       : str_ch(STR_BLOWN, col);
                default: char_at = CH_SPACE;
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // CGRAM 패턴 (문자 ch 의 row 번째 줄, 하위 5비트가 왼쪽->오른쪽)
    //--------------------------------------------------------------------------
    function [7:0] cgram_row;
        input [2:0] ch;
        input [2:0] row;
        begin
            case (ch)
                3'd0: case (row)                     // 하트
                        3'd0: cgram_row = 8'h00;
                        3'd1: cgram_row = 8'h0A;
                        3'd2: cgram_row = 8'h1F;
                        3'd3: cgram_row = 8'h1F;
                        3'd4: cgram_row = 8'h1F;
                        3'd5: cgram_row = 8'h0E;
                        3'd6: cgram_row = 8'h04;
                        default: cgram_row = 8'h00;
                      endcase
                3'd1: cgram_row = 8'h10;             // 1열
                3'd2: cgram_row = 8'h18;             // 2열
                3'd3: cgram_row = 8'h1C;             // 3열
                3'd4: cgram_row = 8'h1E;             // 4열
                3'd5: cgram_row = 8'h1F;             // 5열 (꽉 참)
                default: cgram_row = 8'h00;
            endcase
        end
    endfunction

    //--------------------------------------------------------------------------
    // 보낼 바이트 순서
    //   step 0~7   : 초기화 명령 + CGRAM 주소
    //   step 8~55  : CGRAM 데이터 48바이트
    //   이후 refresh : pos 0 = 0x80, 1~16 = 1줄, 17 = 0xC0, 18~33 = 2줄
    //--------------------------------------------------------------------------
    localparam [6:0] STEP_LAST = 7'd55;

    reg  [6:0] step;
    reg  [5:0] pos;
    reg        in_refresh;

    reg        nb_rs;
    reg  [7:0] nb_d;
    reg        nb_long;
    wire [5:0] cg_idx = step - 7'd8;

    always @(*) begin
        nb_rs   = 1'b0;
        nb_d    = 8'h00;
        nb_long = 1'b0;
        if (!in_refresh) begin
            case (step)
                7'd0, 7'd1, 7'd2: begin nb_d = 8'h38; nb_long = 1'b1; end
                7'd3:             begin nb_d = 8'h08; end
                7'd4:             begin nb_d = 8'h01; nb_long = 1'b1; end
                7'd5:             begin nb_d = 8'h06; end
                7'd6:             begin nb_d = 8'h0C; end
                7'd7:             begin nb_d = 8'h40; end
                default:          begin nb_rs = 1'b1; nb_d = cgram_row(cg_idx[5:3], cg_idx[2:0]); end
            endcase
        end else begin
            if (pos == 6'd0)       begin nb_d = 8'h80; end
            else if (pos == 6'd17) begin nb_d = 8'hC0; end
            else if (pos < 6'd17)  begin nb_rs = 1'b1; nb_d = char_at(1'b0, pos - 6'd1); end
            else                   begin nb_rs = 1'b1; nb_d = char_at(1'b1, pos - 6'd18); end
        end
    end

    //--------------------------------------------------------------------------
    // 쓰기 타이밍 FSM
    //--------------------------------------------------------------------------
    localparam [1:0] P_PWR = 2'd0, P_LOAD = 2'd1, P_EHI = 2'd2, P_WAIT = 2'd3;

    reg [1:0]  ph;
    reg [19:0] cnt;
    reg [19:0] wait_cyc;

    always @(posedge clk) begin
        if (rst) begin
            ph         <= P_PWR;
            cnt        <= 20'd0;
            wait_cyc   <= 20'd0;
            step       <= 7'd0;
            pos        <= 6'd0;
            in_refresh <= 1'b0;
            lcd_e      <= 1'b0;
            lcd_rs     <= 1'b0;
            lcd_d      <= 8'h00;
        end else begin
            case (ph)
                P_PWR: begin
                    if (cnt == PWR_CYC - 1) begin
                        cnt <= 20'd0;
                        ph  <= P_LOAD;
                    end else begin
                        cnt <= cnt + 20'd1;
                    end
                end

                P_LOAD: begin                       // RS·D 설정 (E = 0)
                    lcd_rs   <= nb_rs;
                    lcd_d    <= nb_d;
                    lcd_e    <= 1'b0;
                    wait_cyc <= nb_long ? LONG_CYC : BYTE_CYC;
                    cnt      <= 20'd0;
                    ph       <= P_EHI;
                end

                P_EHI: begin                        // E = 1 유지
                    lcd_e <= 1'b1;
                    if (cnt == EH_CYC) begin
                        lcd_e <= 1'b0;              // 하강 에지에서 LCD 가 값을 읽음
                        cnt   <= 20'd0;
                        ph    <= P_WAIT;
                    end else begin
                        cnt <= cnt + 20'd1;
                    end
                end

                P_WAIT: begin                       // 실행 시간 대기 (RS·D 유지)
                    if (cnt == wait_cyc - 1) begin
                        cnt <= 20'd0;
                        ph  <= P_LOAD;
                        if (!in_refresh) begin
                            if (step == STEP_LAST) begin
                                in_refresh <= 1'b1;
                                pos        <= 6'd0;
                            end else begin
                                step <= step + 7'd1;
                            end
                        end else begin
                            pos <= (pos == 6'd33) ? 6'd0 : pos + 6'd1;
                        end
                    end else begin
                        cnt <= cnt + 20'd1;
                    end
                end
            endcase
        end
    end

endmodule
