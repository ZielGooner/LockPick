`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_game_timer : 4:00 -> 0:00 카운트다운, 시간 바 80단계 (3초마다), 정지·재시작
//   시뮬레이션 속도를 위해 tick_1ms 를 매 클럭 1 로 둔다 (1클럭 = 1ms)
//------------------------------------------------------------------------------
module tb_game_timer;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        tick_1ms = 1'b1;
    reg        start = 1'b0;
    reg        run = 1'b0;
    wire [3:0] t_min, t_s10, t_s1;
    wire [6:0] bar_level;
    wire       time_zero;

    integer errors = 0;
    integer elapsed = 0;      // run 중 지난 ms

    always #500 clk = ~clk;

    game_timer dut (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms), .start(start), .run(run),
        .t_min(t_min), .t_s10(t_s10), .t_s1(t_s1),
        .bar_level(bar_level), .time_zero(time_zero)
    );

    // 지금까지 run 한 시간이 target_ms 가 될 때까지 진행 (입력은 negedge 에서 바꿈)
    task run_until(input integer target_ms);
        begin
            while (elapsed < target_ms) begin
                @(posedge clk); elapsed = elapsed + 1;
            end
            @(negedge clk);
        end
    endtask

    task expect_t(input [3:0] m, input [3:0] s10, input [3:0] s1, input integer bar, input z,
                  input [8*24-1:0] what);
        begin
            if (t_min !== m || t_s10 !== s10 || t_s1 !== s1 || bar_level !== bar || time_zero !== z) begin
                $display("FAIL %0s : %0d:%0d%0d bar=%0d zero=%b (expected %0d:%0d%0d bar=%0d zero=%b)",
                         what, t_min, t_s10, t_s1, bar_level, time_zero, m, s10, s1, bar, z);
                errors = errors + 1;
            end else begin
                $display("PASS %0s : %0d:%0d%0d bar=%0d", what, t_min, t_s10, t_s1, bar_level);
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst = 1'b0;
        expect_t(4, 0, 0, 80, 0, "after reset");

        // run=0 이면 멈춤
        repeat (5000) @(negedge clk);
        expect_t(4, 0, 0, 80, 0, "run=0 holds");

        run = 1'b1;
        run_until(999);    expect_t(4, 0, 0, 80, 0, "999ms");
        run_until(1000);   expect_t(3, 5, 9, 80, 0, "1000ms");
        run_until(2999);   expect_t(3, 5, 8, 80, 0, "2999ms");
        run_until(3000);   expect_t(3, 5, 7, 79, 0, "3000ms bar 79");
        run_until(10000);  expect_t(3, 5, 0, 77, 0, "10s");     // 10000/3000 = 3.3 -> 80-3
        run_until(60000);  expect_t(3, 0, 0, 60, 0, "60s");     // 60000/3000 = 20
        run_until(135000); expect_t(1, 4, 5, 35, 0, "135s");    // 135000/3000 = 45
        run_until(239999); expect_t(0, 0, 1, 1, 0, "239.999s");
        run_until(240000); expect_t(0, 0, 0, 0, 1, "240s zero");
        run_until(245000); expect_t(0, 0, 0, 0, 1, "stays at zero");

        // 재시작
        start = 1'b1; @(negedge clk); start = 1'b0;
        elapsed = 0;
        expect_t(4, 0, 0, 80, 0, "start reloads");

        // 중간 정지
        run_until(1500);
        run = 1'b0; repeat (3000) @(negedge clk); run = 1'b1;
        expect_t(3, 5, 9, 80, 0, "paused keeps 3:59");

        if (errors == 0) $display("TB_GAME_TIMER: ALL PASS");
        else             $display("TB_GAME_TIMER: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
