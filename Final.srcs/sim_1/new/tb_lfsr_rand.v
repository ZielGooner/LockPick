`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_lfsr_rand
//   1) LFSR 다항식 x^16+x^14+x^13+x^11+1 이 최대 주기(65535)인지 확인
//   2) 여러 시드로 8개 생성 -> 참조 모델(8번 시프트, 181 이상 버림)과 같은지,
//      0~180 범위인지, 칸 번호 0~7 순서인지, gen_done 인지
//   3) 시드 0 은 1 로 대체
//   4) 시드 200개 x 8값 = 1600개가 0~180 의 10구간에 고르게 퍼지는지
//------------------------------------------------------------------------------
module tb_lfsr_rand;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        seed_load = 1'b0;
    reg        gen_start = 1'b0;
    wire       wr_en;
    wire [2:0] wr_idx;
    wire [7:0] wr_data;
    wire       gen_done;

    integer errors = 0;
    integer n, k, g, bin;
    integer hist [0:9];
    reg [15:0] ref, seed;
    reg [7:0]  exp_val [0:7];
    reg [7:0]  got_val [0:7];
    integer    got_n;

    always #500 clk = ~clk;

    lfsr_rand dut (
        .clk(clk), .rst(rst), .seed_load(seed_load), .gen_start(gen_start),
        .wr_en(wr_en), .wr_idx(wr_idx), .wr_data(wr_data), .gen_done(gen_done)
    );

    function [15:0] step;   // 참조 LFSR 1번 시프트
        input [15:0] q;
        step = {q[14:0], q[15] ^ q[13] ^ q[12] ^ q[10]};
    endfunction

    // 기록 : wr_en 마다 저장
    always @(posedge clk) begin
        if (wr_en) begin
            if (wr_idx !== got_n[2:0]) begin
                $display("FAIL write order: idx=%0d expected %0d", wr_idx, got_n);
                errors = errors + 1;
            end
            got_val[wr_idx] = wr_data;
            got_n = got_n + 1;
        end
    end

    task run_one(input integer wait_cycles, input integer verbose);
        begin
            repeat (wait_cycles) @(negedge clk);
            seed = (dut.free_cnt == 16'd0) ? 16'd1 : dut.free_cnt;   // 이번 클럭에 로드될 값
            got_n = 0;
            seed_load = 1'b1; gen_start = 1'b1;
            @(negedge clk);
            seed_load = 1'b0; gen_start = 1'b0;
            // 참조 모델
            ref = seed;
            for (n = 0; n < 8; n = n + 0) begin
                for (k = 0; k < 8; k = k + 1) ref = step(ref);
                if (ref[7:0] <= 8'd180) begin exp_val[n] = ref[7:0]; n = n + 1; end
            end
            wait (gen_done);
            @(posedge clk);          // gen_done 과 같은 클럭에 나온 마지막 wr_en 을 기록한 뒤
            @(negedge clk);
            if (got_n != 8) begin
                $display("FAIL seed %h: %0d writes", seed, got_n);
                errors = errors + 1;
            end
            for (n = 0; n < 8; n = n + 1) begin
                if (got_val[n] !== exp_val[n] || got_val[n] > 180) begin
                    $display("FAIL seed %h idx %0d: got %0d expected %0d", seed, n, got_val[n], exp_val[n]);
                    errors = errors + 1;
                end
                bin = got_val[n] * 10 / 181;
                hist[bin] = hist[bin] + 1;
            end
            if (verbose)
                $display("seed %h -> %0d %0d %0d %0d %0d %0d %0d %0d", seed,
                         got_val[0], got_val[1], got_val[2], got_val[3],
                         got_val[4], got_val[5], got_val[6], got_val[7]);
        end
    endtask

    initial begin
        for (n = 0; n < 10; n = n + 1) hist[n] = 0;

        // 1) 최대 주기
        ref = 16'h0001;
        for (n = 1; n <= 65535; n = n + 1) begin
            ref = step(ref);
            if (ref == 16'h0001 && n != 65535) begin
                $display("FAIL LFSR period %0d (not maximal)", n);
                errors = errors + 1;
                n = 70000;
            end
        end
        if (ref == 16'h0001) $display("PASS LFSR period 65535 (maximal)");
        else begin $display("FAIL LFSR did not return to seed after 65535"); errors = errors + 1; end

        // 3) 시드 0 -> 1 : 리셋 직후 free_cnt = 0 일 때 로드
        @(negedge clk); rst = 1'b0;
        run_one(0, 1);
        if (seed !== 16'd1) begin
            $display("FAIL seed 0 not replaced (seed=%h)", seed);
            errors = errors + 1;
        end else $display("PASS seed 0 -> 1");

        // 2) 여러 시드
        run_one(1234, 1);
        run_one(7, 1);
        run_one(40000, 1);

        // 4) 분포
        for (g = 0; g < 200; g = g + 1) run_one(13 + g * 37, 0);
        for (n = 0; n < 10; n = n + 1) begin
            $display("bin %0d (%0d~%0d): %0d", n, n * 181 / 10, (n + 1) * 181 / 10 - 1, hist[n]);
            if (hist[n] < 90 || hist[n] > 240) begin   // 평균 약 163
                $display("FAIL distribution bin %0d", n);
                errors = errors + 1;
            end
        end

        if (errors == 0) $display("TB_LFSR_RAND: ALL PASS");
        else             $display("TB_LFSR_RAND: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
