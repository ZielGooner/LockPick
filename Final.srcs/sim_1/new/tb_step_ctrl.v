`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_step_ctrl : 칸 해제 -> 스텝모터 36도 x (d+1), 오른쪽/왼쪽 번갈아
//   tick_1ms 를 매 클럭 1 로 둔다 (1클럭 = 1ms), STEPS_PER_REV = 200, STEP_MS = 5
//   출력 상의 변화를 따라가며 위치(스텝, 오른쪽 +)를 센다 :
//     1스텝 옆 상으로만 움직이는지, 출력이 항상 0000 또는 1개만 1 인지, 스텝 간격
//------------------------------------------------------------------------------
module tb_step_ctrl;

    localparam integer SPR = 200;
    localparam integer SMS = 5;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        new_game = 1'b0, go = 1'b0;
    reg  [3:0] digit = 4'd0;
    wire [3:0] step;
    wire       busy;

    // 반올림 확인용 (한 바퀴 2048 스텝 모터)
    reg  [3:0] digit2 = 4'd0;
    wire [3:0] step2;
    wire       busy2;

    integer errors = 0;
    integer cyc = 0;
    integer pos = 0, min_pos = 0, max_pos = 0, n_steps = 0;
    integer bad_jump = 0, bad_pat = 0, min_gap = 1000000, last_step_cyc = -1000;
    integer p0, t0, t1;

    always #500 clk = ~clk;

    step_ctrl #(.STEPS_PER_REV(SPR), .STEP_MS(SMS)) dut (
        .clk(clk), .rst(rst), .tick_1ms(1'b1), .new_game(new_game), .go(go),
        .digit(digit), .step(step), .busy(busy)
    );

    step_ctrl #(.STEPS_PER_REV(2048), .STEP_MS(SMS)) dut2 (
        .clk(clk), .rst(rst), .tick_1ms(1'b1), .new_game(1'b0), .go(1'b0),
        .digit(digit2), .step(step2), .busy(busy2)
    );

    //--------------------------------------------------------------------------
    // 위치 추적
    //--------------------------------------------------------------------------
    reg [1:0] ph, up, dn;
    reg [1:0] last_ph = 2'd0;      // 모듈의 상 초기값 = 0
    reg       have_ph = 1'b1;

    always @(posedge clk) begin
        cyc = cyc + 1;
        #1;
        if (step !== 4'b0000) begin
            case (step)
                4'b0001: ph = 2'd0;
                4'b0010: ph = 2'd1;
                4'b0100: ph = 2'd2;
                4'b1000: ph = 2'd3;
                default: begin ph = last_ph; bad_pat = bad_pat + 1;
                         $display("FAIL bad pattern %b at %0d", step, cyc); end
            endcase
            if (have_ph && ph != last_ph) begin
                up = last_ph + 2'd1;
                dn = last_ph - 2'd1;
                if (ph == up)      pos = pos + 1;
                else if (ph == dn) pos = pos - 1;
                else begin
                    bad_jump = bad_jump + 1;
                    $display("FAIL phase jump %0d -> %0d at %0d", last_ph, ph, cyc);
                end
                n_steps = n_steps + 1;
                if (cyc - last_step_cyc < min_gap) min_gap = cyc - last_step_cyc;
                last_step_cyc = cyc;
                if (pos < min_pos) min_pos = pos;
                if (pos > max_pos) max_pos = pos;
            end else if (!have_ph) begin
                last_step_cyc = cyc;     // 처음 켜진 상 = 기준 (모터가 그 상으로 1스텝)
            end
            last_ph = ph;
            have_ph = 1'b1;
        end
    end

    //--------------------------------------------------------------------------
    task tick(input integer n);
        repeat (n) @(negedge clk);
    endtask

    task unlock(input [3:0] d);
        begin
            @(negedge clk); digit = d; go = 1'b1;
            @(negedge clk); go = 1'b0;
        end
    endtask

    task wait_idle;
        integer t;
        begin
            t = 0;
            while (busy && t < 100000) begin @(negedge clk); t = t + 1; end
            if (busy) begin $display("FAIL wait_idle timeout"); errors = errors + 1; end
        end
    endtask

    task check(input cond, input [8*56-1:0] what);
        begin
            if (cond !== 1'b1) begin
                $display("FAIL %0s (pos=%0d step=%b)", what, pos, step);
                errors = errors + 1;
            end else $display("PASS %0s (pos=%0d)", what, pos);
        end
    endtask

    //--------------------------------------------------------------------------
    initial begin
        tick(3);
        check(step == 4'b0000 && busy == 1'b0, "reset: coils off, idle");
        rst = 1'b0;
        tick(20);
        check(step == 4'b0000, "idle: coils off");

        // 반올림 : 2048 스텝 모터
        digit2 = 4'd0; #1 check(dut2.n_go == 205,  "2048/rev: d=0 -> 205 steps (36deg)");
        digit2 = 4'd4; #1 check(dut2.n_go == 1024, "2048/rev: d=4 -> 1024 steps (180deg)");
        digit2 = 4'd9; #1 check(dut2.n_go == 2048, "2048/rev: d=9 -> 2048 steps (360deg)");

        // 1번째 해제 : d=0 -> 오른쪽 36도 = 20스텝
        @(negedge clk); new_game = 1'b1; @(negedge clk); new_game = 1'b0;
        t0 = cyc;
        unlock(4'd0);
        wait_idle;
        t1 = cyc;
        check(pos == 20, "1st unlock d=0 : right 20 steps (36deg)");
        check(step == 4'b0000, "coils off after move");
        $display("INFO 20 steps took %0d ms (incl. hold)", t1 - t0);
        check(t1 - t0 >= 19 * SMS && t1 - t0 <= 22 * SMS + 3, "move time ~ steps x STEP_MS");

        // 2번째 : d=9 -> 왼쪽 360도 = 200스텝
        unlock(4'd9);
        wait_idle;
        check(pos == 20 - 200, "2nd unlock d=9 : left 200 steps (360deg)");

        // 3번째 : d=4 -> 오른쪽 180도 = 100스텝
        unlock(4'd4);
        wait_idle;
        check(pos == -180 + 100, "3rd unlock d=4 : right 100 steps (180deg)");

        // 4·5번째를 연달아 : 왼쪽 60스텝(d=2) 끝난 뒤 오른쪽 120스텝(d=5)
        p0 = pos; min_pos = pos; max_pos = pos;
        unlock(4'd2);
        tick(30);
        unlock(4'd5);
        wait_idle;
        check(min_pos == p0 - 60, "queued: left 60 first (reached -60)");
        check(pos == p0 - 60 + 120, "queued: then right 120");

        // 새 게임 : 방향이 다시 오른쪽부터
        @(negedge clk); new_game = 1'b1; @(negedge clk); new_game = 1'b0;
        p0 = pos;
        unlock(4'd1);
        wait_idle;
        check(pos == p0 + 40, "new game: 1st unlock right again (d=1 -> 40)");

        // 회전 중 리셋 -> 그 자리에서 멈춤, 다음은 오른쪽
        p0 = pos;
        unlock(4'd9);                  // 2번째 = 왼쪽 200
        tick(50 * SMS);
        rst = 1'b1; tick(2); rst = 1'b0;
        t0 = pos;
        tick(100);
        check(pos == t0 && step == 4'b0000 && !busy, "reset during move: stops, coils off");
        check(p0 - pos >= 45 && p0 - pos <= 55, "had moved ~50 steps left before reset");
        p0 = pos;
        unlock(4'd0);
        wait_idle;
        check(pos == p0 + 20, "after reset: next unlock right 20");

        check(bad_jump == 0 && bad_pat == 0, "always one-hot, only neighbour phases");
        check(min_gap == SMS, "step interval = STEP_MS");
        $display("INFO total steps %0d", n_steps);

        if (errors == 0) $display("TB_STEP_CTRL: ALL PASS");
        else             $display("TB_STEP_CTRL: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
