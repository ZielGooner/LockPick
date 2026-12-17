`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_seg7_scan : 자리 선택 순서(S0->S7), 숫자 패턴, en=0 자리 꺼짐 확인
//------------------------------------------------------------------------------
module tb_seg7_scan;

    reg         clk = 1'b0;
    reg         rst = 1'b1;
    reg         tick_1ms = 1'b0;
    reg  [31:0] digits;
    reg  [7:0]  en;
    wire [7:0]  seg_data, seg_com;

    integer errors = 0;
    integer n, k, pos;
    reg [7:0] expect_data;

    always #500 clk = ~clk;

    integer tc = 0;
    always @(posedge clk) begin
        tc       <= (tc == 9) ? 0 : tc + 1;
        tick_1ms <= (tc == 9);
    end

    seg7_scan dut (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .digits(digits), .en(en), .seg_data(seg_data), .seg_com(seg_com)
    );

    function [7:0] pattern;   // {dp,g,f,e,d,c,b,a}
        input [3:0] v;
        case (v)
            4'd0: pattern = 8'h3F; 4'd1: pattern = 8'h06; 4'd2: pattern = 8'h5B;
            4'd3: pattern = 8'h4F; 4'd4: pattern = 8'h66; 4'd5: pattern = 8'h6D;
            4'd6: pattern = 8'h7D; 4'd7: pattern = 8'h07; 4'd8: pattern = 8'h7F;
            4'd9: pattern = 8'h6F; 4'hA: pattern = 8'h40; default: pattern = 8'h00;
        endcase
    endfunction

    task run_check(input [31:0] d, input [7:0] e);
        begin
            digits = d; en = e;
            repeat (30) @(posedge clk);
            // 16번 스캔(2바퀴) 동안 각 자리 확인 : 틱 직후 2클럭 지나서 비교
            for (n = 0; n < 16; n = n + 1) begin
                @(posedge tick_1ms); repeat (3) @(posedge clk);
                pos = -1;
                for (k = 0; k < 8; k = k + 1)
                    if (seg_com == ~(8'b1 << k)) pos = k;
                if (pos < 0) begin
                    $display("FAIL seg_com not one-hot active-low: %b", seg_com);
                    errors = errors + 1;
                end else begin
                    expect_data = e[pos] ? pattern(d[pos*4 +: 4]) : 8'h00;
                    if (seg_data !== expect_data) begin
                        $display("FAIL S%0d data=%h expected=%h", pos, seg_data, expect_data);
                        errors = errors + 1;
                    end
                end
            end
        end
    endtask

    // 자리 순서 : 매 틱마다 S0 -> S1 -> ... -> S7 -> S0
    reg [2:0] last_pos;
    reg       have_last = 1'b0;
    integer   p;

    initial begin
        digits = 32'h0; en = 8'h00;
        repeat (10) @(posedge clk);
        rst = 1'b0;

        run_check(32'h7654_3210, 8'hFF);       // 모든 자리 0~7
        run_check(32'hA989_8A98, 8'hFF);       // 8, 9, '-'
        run_check(32'h1234_5678, 8'b1010_0101); // 일부 자리만 켬

        // 순서 확인 : 연속 8틱 동안 S0..S7 이 차례로 한 번씩
        for (n = 0; n < 9; n = n + 1) begin
            @(posedge tick_1ms); repeat (3) @(posedge clk);
            for (k = 0; k < 8; k = k + 1)
                if (seg_com == ~(8'b1 << k)) p = k;
            if (have_last && p != ((last_pos + 1) % 8)) begin
                $display("FAIL scan order : S%0d after S%0d", p, last_pos);
                errors = errors + 1;
            end
            last_pos = p; have_last = 1'b1;
        end

        if (errors == 0) $display("TB_SEG7_SCAN: ALL PASS");
        else             $display("TB_SEG7_SCAN: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
