`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_match_dwell : 정답 각도 도달 -> 0.5초 뒤 정답음 (벗어나도 반드시)
//   tick_1ms 를 매 클럭 1 로 둔다 (1클럭 = 1ms)
//------------------------------------------------------------------------------
module tb_match_dwell;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        en = 1'b0;
    reg  [7:0] angle = 8'd90, target = 8'd42;
    reg  [2:0] sel_idx = 3'd0;
    wire       ok_pulse;

    integer errors = 0;
    integer pulses = 0;
    integer last_pulse_cyc = 0;
    integer cyc = 0;
    integer t0;

    always #500 clk = ~clk;

    match_dwell #(.DELAY_MS(500)) dut (
        .clk(clk), .rst(rst), .tick_1ms(1'b1), .en(en),
        .angle(angle), .target(target), .sel_idx(sel_idx), .ok_pulse(ok_pulse)
    );

    always @(posedge clk) begin
        cyc = cyc + 1;
        if (ok_pulse) begin pulses = pulses + 1; last_pulse_cyc = cyc; end
    end

    task hold(input integer ms);
        repeat (ms) @(negedge clk);
    endtask

    task expect_pulses(input integer n, input [8*44-1:0] what);
        begin
            if (pulses != n) begin
                $display("FAIL %0s : pulses=%0d expected %0d", what, pulses, n);
                errors = errors + 1;
            end else $display("PASS %0s : pulses=%0d", what, pulses);
        end
    endtask

    task expect_delay(input [8*44-1:0] what);
        begin
            if (last_pulse_cyc - t0 < 500 || last_pulse_cyc - t0 > 502) begin
                $display("FAIL %0s : %0d ms after arrival", what, last_pulse_cyc - t0);
                errors = errors + 1;
            end else $display("PASS %0s : %0d ms after arrival", what, last_pulse_cyc - t0);
        end
    endtask

    initial begin
        hold(3); rst = 1'b0; en = 1'b1;

        // 1) 도달 후 머무름 : 499ms 없음, 500ms 에 1번, 이후 반복 없음
        angle = 8'd42; t0 = cyc;
        hold(499); expect_pulses(0, "499ms no tone");
        hold(3);   expect_pulses(1, "500ms one tone");
        expect_delay("stay: delay");
        hold(3000); expect_pulses(1, "stay 3s no repeat");

        // 2) 도달 후 50ms 만에 벗어나도 0.5초 뒤 반드시 울림
        angle = 8'd43; hold(100);
        angle = 8'd42; t0 = cyc; hold(50);
        angle = 8'd43;
        hold(440); expect_pulses(1, "left after 50ms: not yet");
        hold(20);  expect_pulses(2, "left after 50ms: tone anyway");
        expect_delay("left: delay");

        // 3) 대기 중 여러 번 지나가도 첫 도달 기준 1번
        angle = 8'd42; t0 = cyc; hold(50);
        angle = 8'd41; hold(50);
        angle = 8'd42; hold(50);
        angle = 8'd43; hold(50);
        angle = 8'd42; hold(50);
        angle = 8'd41; hold(800);
        expect_pulses(3, "pass-through x3 within 0.5s: one tone");
        expect_delay("pass-through: delay");

        // 4) 소리 난 뒤 다시 도달 -> 또 1번
        angle = 8'd42; t0 = cyc; hold(600);
        expect_pulses(4, "arrive again after tone");
        expect_delay("again: delay");

        // 5) 같은 목표 각도인 다른 칸으로 선택 변경 -> 새 도달
        hold(1000);
        sel_idx = 3'd5; t0 = cyc; hold(600);
        expect_pulses(5, "sel change = new arrival");

        // 6) 대기 중 en 이 0 이 되어도 (DIP 변경 등) 소리는 남
        angle = 8'd41; hold(50);
        angle = 8'd42; t0 = cyc; hold(100);
        en = 1'b0; hold(500);
        expect_pulses(6, "en dropped while pending: tone anyway");
        expect_delay("en dropped: delay");

        // 7) en = 0 상태에서 도달 -> 없음
        angle = 8'd41; hold(10); angle = 8'd42; hold(1000);
        expect_pulses(6, "en=0 arrival: no tone");

        if (errors == 0) $display("TB_MATCH_DWELL: ALL PASS");
        else             $display("TB_MATCH_DWELL: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
