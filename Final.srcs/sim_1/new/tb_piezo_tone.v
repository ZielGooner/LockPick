`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_piezo_tone : 실제 시간 기준 (1MHz, tick 1ms = 1000클럭)
//   정답음 1047Hz 0.1초, 경고음 262Hz 0.3초, 경고음 우선
//------------------------------------------------------------------------------
module tb_piezo_tone;

    reg  clk = 1'b0;
    reg  rst = 1'b1;
    reg  tick_1ms = 1'b0;
    reg  ok_req = 1'b0, bad_req = 1'b0;
    wire piezo;

    integer errors = 0;
    integer tc = 0;

    always #500 clk = ~clk;
    always @(posedge clk) begin
        tc       <= (tc == 999) ? 0 : tc + 1;
        tick_1ms <= (tc == 999);
    end

    piezo_tone dut (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .ok_req(ok_req), .bad_req(bad_req), .piezo(piezo)
    );

    // 소리 측정 : 요청 시각부터 piezo 에지를 기록
    realtime t_req, t_first, t_last, t_prev;
    real     min_half, max_half;
    integer  edges;
    reg      measuring = 1'b0;

    // 반주기 통계는 "다음 에지가 온 구간"만 반영한다.
    // 소리가 끝날 때 0 으로 끊는 마지막 짧은 구간(last_iv)은 제외.
    real last_iv;
    always @(piezo) if (measuring) begin
        if (edges == 0) t_first = $realtime;
        else begin
            if (edges >= 2) begin
                if (last_iv < min_half) min_half = last_iv;
                if (last_iv > max_half) max_half = last_iv;
            end
            last_iv = $realtime - t_prev;
        end
        t_prev = $realtime; t_last = $realtime;
        edges = edges + 1;
    end

    task request(input is_bad);
        begin
            @(negedge clk);
            if (is_bad) bad_req = 1'b1; else ok_req = 1'b1;
            t_req = $realtime;
            edges = 0; min_half = 1e12; max_half = 0; measuring = 1'b1;
            @(negedge clk);
            bad_req = 1'b0; ok_req = 1'b0;
        end
    endtask

    task check_tone(input [8*16-1:0] name, input real exp_half_us, input real exp_ms);
        real freq, dur_ms;
        begin
            measuring = 1'b0;
            freq   = 1.0e9 / (2.0 * (min_half + max_half) / 2.0);
            dur_ms = (t_last - t_req) / 1.0e6;
            $display("%0s : half %0.0f~%0.0f us, %0.1f Hz, last edge at %0.2f ms, edges %0d, piezo now %b",
                     name, min_half / 1000.0, max_half / 1000.0, freq, dur_ms, edges, piezo);
            if (min_half / 1000.0 < exp_half_us - 2 || max_half / 1000.0 > exp_half_us + 2) begin
                $display("FAIL %0s half period", name); errors = errors + 1;
            end
            // 마지막 에지는 끝나기 최대 반주기(+1ms 틱 정렬) 전일 수 있음
            if (dur_ms < exp_ms - 1.0 - exp_half_us / 1000.0 - 0.1 || dur_ms > exp_ms + 1.0) begin
                $display("FAIL %0s duration", name); errors = errors + 1;
            end
            if (piezo !== 1'b0) begin
                $display("FAIL %0s piezo not 0 after tone", name); errors = errors + 1;
            end
        end
    endtask

    initial begin
        repeat (5) @(negedge clk); rst = 1'b0;
        repeat (3000) @(negedge clk);
        if (piezo !== 1'b0) begin $display("FAIL idle piezo"); errors = errors + 1; end

        // 정답음 : 반주기 477us (1047Hz), 0.1초
        request(1'b0);
        repeat (150_000) @(negedge clk);
        check_tone("OK tone", 477.0, 100.0);

        // 경고음 : 반주기 1908us (262Hz), 0.3초
        request(1'b1);
        repeat (400_000) @(negedge clk);
        check_tone("BAD tone", 1908.0, 300.0);

        // 경고음 중 정답음 요청 -> 무시 (경고음 그대로 0.3초)
        request(1'b1);
        repeat (50_000) @(negedge clk);
        @(negedge clk); ok_req = 1'b1; @(negedge clk); ok_req = 1'b0;
        repeat (350_000) @(negedge clk);
        check_tone("BAD + ok ignored", 1908.0, 300.0);

        // 정답음 중 경고음 요청 -> 경고음으로 교체
        request(1'b0);
        repeat (30_000) @(negedge clk);
        request(1'b1);
        repeat (400_000) @(negedge clk);
        check_tone("OK -> BAD", 1908.0, 300.0);

        if (errors == 0) $display("TB_PIEZO_TONE: ALL PASS");
        else             $display("TB_PIEZO_TONE: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
