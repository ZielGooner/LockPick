`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// lcd_model : 시뮬레이션용 HD44780 동작 모델 (쓰기만)
//   - E 하강 에지에서 RS·D 를 읽어 명령/데이터 처리
//   - DDRAM (1줄 0x00~0x0F, 2줄 0x40~0x4F), CGRAM 64바이트, 주소 자동 증가
//   - 타이밍 검사 : E high >= 230ns, E high 동안 RS·D 고정,
//                   이전 명령 실행 시간(37us / 데이터 43us / 지우기 1.52ms) 전에 E 올리면 오류
//   - line1 / line2 : 현재 화면 16글자 (문자 코드 그대로)
//   - frames : 0x80 명령 횟수 (화면 갱신 1회마다 1 증가)
//------------------------------------------------------------------------------
module lcd_model (
    input wire       e,
    input wire       rs,
    input wire       rw,
    input wire [7:0] d
);

    reg [7:0]   ddram [0:127];
    reg [7:0]   cgram [0:63];
    reg [6:0]   ac;
    reg         cg_mode;

    reg [127:0] line1, line2;
    integer     frames     = 0;
    integer     writes     = 0;
    integer     timing_err = 0;
    reg         seen_38 = 1'b0, seen_0C = 1'b0, seen_06 = 1'b0, seen_01 = 1'b0;
    realtime    first_e_rise = -1.0;

    realtime    t_rise = 0.0;
    realtime    t_ready = 0.0;          // 이 시각 이후에 다음 E 를 올려야 함
    reg         rs_at_rise;
    reg [7:0]   d_at_rise;
    integer     i;

    task rebuild_lines;
        integer c;
        begin
            for (c = 0; c < 16; c = c + 1) begin
                line1[(15 - c) * 8 +: 8] = ddram[c];
                line2[(15 - c) * 8 +: 8] = ddram[8'h40 + c];
            end
        end
    endtask

    initial begin
        for (i = 0; i < 128; i = i + 1) ddram[i] = 8'h20;
        for (i = 0; i < 64;  i = i + 1) cgram[i] = 8'h00;
        ac = 7'd0;
        cg_mode = 1'b0;
        rebuild_lines;
    end

    reg e_was_high = 1'b0;     // 0->1->0 로 실제 펄스가 있었을 때만 처리 (X->0 무시)

    always @(posedge e) begin
        e_was_high = (e === 1'b1);
        t_rise     = $realtime;
        rs_at_rise = rs;
        d_at_rise  = d;
        if (first_e_rise < 0.0) first_e_rise = $realtime;
        if ($realtime < t_ready) begin
            timing_err = timing_err + 1;
            $display("LCD TIMING ERROR: E rise at %0t before previous command finished (%0t)",
                     $realtime, t_ready);
        end
    end

    always @(negedge e) if (e_was_high && e === 1'b0) begin
        e_was_high = 1'b0;
        writes = writes + 1;
        if ($realtime - t_rise < 230.0) begin
            timing_err = timing_err + 1;
            $display("LCD TIMING ERROR: E high only %0t", $realtime - t_rise);
        end
        if (rs !== rs_at_rise || d !== d_at_rise) begin
            timing_err = timing_err + 1;
            $display("LCD TIMING ERROR: RS/D changed while E high at %0t", $realtime);
        end
        if (rw !== 1'b0) begin
            timing_err = timing_err + 1;
            $display("LCD ERROR: RW is not 0");
        end

        t_ready = $realtime + 37000.0;
        if (!rs) begin
            if (d[7]) begin                         // DDRAM 주소
                ac      = d[6:0];
                cg_mode = 1'b0;
                if (d == 8'h80) frames = frames + 1;
            end else if (d[6]) begin                // CGRAM 주소
                ac      = {1'b0, d[5:0]};
                cg_mode = 1'b1;
            end else if (d[5]) begin                // 기능 설정
                if (d == 8'h38) seen_38 = 1'b1;
            end else if (d[4]) begin                // 커서 이동 (사용 안 함)
            end else if (d[3]) begin                // 표시 on/off
                if (d == 8'h0C) seen_0C = 1'b1;
            end else if (d[2]) begin                // 입력 모드
                if (d == 8'h06) seen_06 = 1'b1;
            end else if (d[1]) begin                // 커서 홈
                ac = 7'd0;
                t_ready = $realtime + 1_520_000.0;
            end else if (d[0]) begin                // 지우기
                for (i = 0; i < 128; i = i + 1) ddram[i] = 8'h20;
                ac      = 7'd0;
                cg_mode = 1'b0;
                seen_01 = 1'b1;
                t_ready = $realtime + 1_520_000.0;
                rebuild_lines;
            end
        end else begin
            if (cg_mode) cgram[ac[5:0]] = d;
            else         ddram[ac]      = d;
            ac      = ac + 7'd1;
            t_ready = $realtime + 43000.0;
            rebuild_lines;
        end
    end

endmodule
