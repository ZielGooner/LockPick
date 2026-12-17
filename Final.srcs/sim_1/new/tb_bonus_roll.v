`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_bonus_roll : Full Color LED 룰렛 + 점수
//   tick_1ms 를 매 클럭 1 로 둔다 (1클럭 = 1ms)
//   - active 가 아니면 꺼짐, 시작하면 바로 색
//   - 색은 0.1초 경계에서만 바뀜, 300번 뽑기 분포 (각 색 25~42%)
//   - * : 그 순간 색으로 +1 / 0 / -1 (100달러 단위), gain/loss 펄스
//         0.5초 동안 같은 색 유지, 그동안 * 무시, 그 뒤 다시 돎
//   - 무작위 400번 * : 참조 모델과 score_n, score_bcd(부호+BCD) 일치
//   - +999 / -999 에서 멈춤 (색을 force), clear 로 0
//------------------------------------------------------------------------------
module tb_bonus_roll;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        clear = 1'b0, active = 1'b0, stop = 1'b0;
    wire [1:0] color;
    wire       gain, loss;
    wire signed [10:0] score_n;
    wire [12:0] score_bcd;

    integer errors = 0;
    integer cyc = 0;
    integer i, k, n_ref, t0, bad_edge, changes, gains, losses;
    integer cnt [0:3];
    reg [1:0] c_at_stop, c_prev;

    always #500 clk = ~clk;

    bonus_roll #(.ROLL_MS(100), .HOLD_MS(500)) dut (
        .clk(clk), .rst(rst), .tick_1ms(1'b1), .clear(clear), .active(active), .stop(stop),
        .color(color), .gain(gain), .loss(loss), .score_n(score_n), .score_bcd(score_bcd)
    );

    always @(posedge clk) begin
        cyc = cyc + 1;
        if (gain) gains = gains + 1;
        if (loss) losses = losses + 1;
    end

    task tick(input integer n);
        repeat (n) @(negedge clk);
    endtask

    task check(input cond, input [8*56-1:0] what);
        begin
            if (cond !== 1'b1) begin
                $display("FAIL %0s (color=%0d n=%0d bcd=%h)", what, color, score_n, score_bcd);
                errors = errors + 1;
            end else $display("PASS %0s", what);
        end
    endtask

    // BCD 표시값 -> 정수
    function integer bcd_val(input [12:0] b);
        integer m;
        begin
            m = b[11:8] * 100 + b[7:4] * 10 + b[3:0];
            bcd_val = b[12] ? -m : m;
        end
    endfunction

    // * 한 번 (negedge 에서 1클럭) : 누른 순간 색을 돌려줌
    task press_stop(output [1:0] c);
        begin
            @(negedge clk);
            c = color;
            stop = 1'b1;
            @(negedge clk);
            stop = 1'b0;
        end
    endtask

    integer ok_model;
    initial begin
        gains = 0; losses = 0;
        tick(3); rst = 1'b0;
        tick(200);
        check(color == 2'd0, "inactive: LED off");

        //---------------- 시작, 0.1초 경계 ----------------
        @(negedge clk); active = 1'b1; t0 = cyc;
        tick(2);
        check(color != 2'd0, "active: color right away");
        bad_edge = 0; changes = 0;
        c_prev = color;
        for (k = 0; k < 4; k = k + 1) cnt[k] = 0;
        for (i = 0; i < 30000; i = i + 1) begin
            @(negedge clk);
            if (color != c_prev) begin
                changes = changes + 1;
                if (((cyc - t0) % 100) > 2) bad_edge = bad_edge + 1;
            end
            if (((cyc - t0) % 100) == 50) cnt[color] = cnt[color] + 1;
            c_prev = color;
        end
        $display("INFO 300 picks: red %0d, yellow %0d, green %0d, off %0d (changes %0d)",
                 cnt[1], cnt[2], cnt[3], cnt[0], changes);
        check(bad_edge == 0, "color changes only at 0.1s steps");
        check(changes > 150, "color keeps changing");
        check(cnt[0] == 0, "never off while active");
        check(cnt[1] >= 75 && cnt[1] <= 126 && cnt[2] >= 75 && cnt[2] <= 126 && cnt[3] >= 75 && cnt[3] <= 126,
              "each color 25..42%");

        //---------------- * 한 번 : 점수, 0.5초 유지 ----------------
        n_ref = 0;
        press_stop(c_at_stop);
        tick(1);
        if (c_at_stop == 2'd3) n_ref = n_ref + 1;
        if (c_at_stop == 2'd1) n_ref = n_ref - 1;
        check(score_n == n_ref && bcd_val(score_bcd) == n_ref, "stop: score by color");
        check(gains == (c_at_stop == 2'd3) && losses == (c_at_stop == 2'd1), "stop: gain/loss pulse");
        changes = 0;
        for (i = 0; i < 495; i = i + 1) begin
            @(negedge clk); if (color != c_at_stop) changes = changes + 1;
        end
        check(changes == 0, "result color held 0.5s");
        stop = 1'b1; @(negedge clk); stop = 1'b0;          // 유지 중 * : 무시
        tick(1);
        check(score_n == n_ref, "stop ignored while holding");
        tick(600);

        //---------------- 무작위 400번 : 참조 모델 ----------------
        ok_model = 1;
        for (i = 0; i < 400; i = i + 1) begin
            tick(510 + ($random & 255));
            press_stop(c_at_stop);
            tick(1);
            if (c_at_stop == 2'd3 && n_ref < 999)  n_ref = n_ref + 1;
            if (c_at_stop == 2'd1 && n_ref > -999) n_ref = n_ref - 1;
            if (score_n != n_ref || bcd_val(score_bcd) != n_ref || (n_ref == 0 && score_bcd[12])) begin
                if (ok_model) $display("FAIL model #%0d : n=%0d bcd=%h ref=%0d", i, score_n, score_bcd, n_ref);
                ok_model = 0;
            end
        end
        $display("INFO after 400 stops : score %0d (x100 dollars)", n_ref);
        check(ok_model == 1, "400 random stops match reference (n and BCD)");

        //---------------- 0 을 지나 음수 ----------------
        @(negedge clk); clear = 1'b1; @(negedge clk); clear = 1'b0;
        tick(600);
        check(score_n == 0 && score_bcd == 13'd0, "clear -> 0");
        force dut.color = 2'd1;
        for (i = 0; i < 3; i = i + 1) begin press_stop(c_at_stop); tick(505); end
        check(score_n == -3 && score_bcd == {1'b1, 12'h003}, "red x3 -> -300");
        force dut.color = 2'd3;
        for (i = 0; i < 5; i = i + 1) begin press_stop(c_at_stop); tick(505); end
        check(score_n == 2 && score_bcd == {1'b0, 12'h002}, "green x5 -> +200 (crosses zero)");
        force dut.color = 2'd2;
        for (i = 0; i < 3; i = i + 1) begin press_stop(c_at_stop); tick(505); end
        check(score_n == 2, "yellow -> no change");

        //---------------- 한계 +999 / -999 ----------------
        force dut.color = 2'd3;
        for (i = 0; i < 1000; i = i + 1) begin press_stop(c_at_stop); tick(502); end
        check(score_n == 999 && score_bcd == {1'b0, 12'h999}, "max +999 (99900 dollars)");
        force dut.color = 2'd1;
        for (i = 0; i < 2000; i = i + 1) begin press_stop(c_at_stop); tick(502); end
        check(score_n == -999 && score_bcd == {1'b1, 12'h999}, "min -999");
        release dut.color;

        //---------------- 끝 ----------------
        @(negedge clk); active = 1'b0; tick(2);
        check(color == 2'd0, "inactive again: LED off");
        @(negedge clk); clear = 1'b1; @(negedge clk); clear = 1'b0;
        check(score_n == 0 && score_bcd == 13'd0, "clear (new game) -> 0");

        if (errors == 0) $display("TB_BONUS_ROLL: ALL PASS");
        else             $display("TB_BONUS_ROLL: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
