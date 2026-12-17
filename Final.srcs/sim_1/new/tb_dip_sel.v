`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_dip_sel : DIP 8비트 256가지 전부 대입해 ON 개수 판별과 칸 번호 확인
//              + 디바운스 (짧은 흔들림 무시) 확인
//------------------------------------------------------------------------------
module tb_dip_sel;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        tick_1ms = 1'b0;
    reg  [7:0] dip_raw = 8'h00;
    wire [7:0] dip;
    wire       none, one, multi;
    wire [2:0] sel_idx;

    integer errors = 0;
    integer v, k, ones, idx;

    always #500 clk = ~clk;

    // 5클럭마다 1클럭 폭 틱 (시뮬레이션용 축소 ms)
    integer tc = 0;
    always @(posedge clk) begin
        tc       <= (tc == 4) ? 0 : tc + 1;
        tick_1ms <= (tc == 4);
    end

    dip_sel #(.DEBOUNCE_MS(10)) dut (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms), .dip_raw(dip_raw),
        .dip(dip), .none(none), .one(one), .multi(multi), .sel_idx(sel_idx)
    );

    initial begin
        repeat (10) @(posedge clk);
        rst = 1'b0;

        // 1) 256가지 전부
        for (v = 0; v < 256; v = v + 1) begin
            dip_raw = v;
            repeat (5 * 15) @(posedge clk);       // 15 ms
            ones = 0; idx = 0;
            for (k = 0; k < 8; k = k + 1)
                if (dip_raw[k]) begin ones = ones + 1; idx = k; end
            if (dip !== v[7:0] ||
                none  !== (ones == 0) ||
                one   !== (ones == 1) ||
                multi !== (ones >= 2) ||
                (ones == 1 && sel_idx !== idx)) begin
                $display("FAIL v=%b dip=%b ones=%0d none=%b one=%b multi=%b sel=%0d idx=%0d", v[7:0], dip, ones, none, one, multi, sel_idx, idx);
                errors = errors + 1;
            end
        end
        $display("%s 256 combinations", (errors == 0) ? "PASS" : "FAIL");

        // 2) 디바운스 : 5ms 짜리 흔들림은 반영되지 않아야 함
        dip_raw = 8'h04; repeat (5 * 15) @(posedge clk);
        dip_raw = 8'h0C; repeat (5 * 5)  @(posedge clk);
        dip_raw = 8'h04; repeat (5 * 15) @(posedge clk);
        if (dip !== 8'h04 || !one || sel_idx !== 3'd2) begin
            $display("FAIL debounce : dip=%b", dip);
            errors = errors + 1;
        end else $display("PASS debounce (5ms glitch ignored)");

        if (errors == 0) $display("TB_DIP_SEL: ALL PASS");
        else             $display("TB_DIP_SEL: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
