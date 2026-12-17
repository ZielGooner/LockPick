`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_rank_mem : 랭킹 Top 5 정렬 삽입
//   - 빈 랭킹에 차례로 넣기, 같은 점수는 먼저 세운 기록이 위
//   - Top 5 밖 점수는 저장 안 함 (new_rank = 5)
//   - 음수 점수, 무작위 300개를 참조 모델(배열 삽입 정렬)과 비교
//   - rst 로 모두 지움
//------------------------------------------------------------------------------
module tb_rank_mem;

    reg         clk = 1'b0;
    reg         rst = 1'b1;
    reg         save = 1'b0;
    reg  [14:0] name = 15'd0;
    reg  signed [10:0] score_n = 11'sd0;
    reg  [12:0] score_bcd = 13'd0;
    wire [4:0]  valid;
    wire [74:0] names;
    wire [64:0] bcds;
    wire [2:0]  new_rank;

    integer errors = 0;
    reg [14:0] nm_r;
    integer i, k, p, cnt, ok_model, v;

    // 참조 모델
    integer   r_cnt;
    integer   r_sc [0:4];
    reg [14:0] r_nm [0:4];

    always #500 clk = ~clk;

    rank_mem dut (
        .clk(clk), .rst(rst), .save(save), .name(name), .score_n(score_n), .score_bcd(score_bcd),
        .valid(valid), .names(names), .bcds(bcds), .new_rank(new_rank)
    );

    function [12:0] to_bcd(input integer n);
        integer m;
        begin
            m = (n < 0) ? -n : n;
            to_bcd = {(n < 0), (m / 100) % 10, (m / 10) % 10, m % 10};
        end
    endfunction

    task put(input integer n, input [14:0] nm);
        begin
            @(negedge clk);
            name = nm; score_n = n; score_bcd = to_bcd(n); save = 1'b1;
            @(negedge clk);
            save = 1'b0;
        end
    endtask

    // 참조 모델에 넣기 : 돌려주는 값 = 순위 (5 = 밖)
    task model_put(input integer n, input [14:0] nm, output integer rank);
        integer j;
        begin
            rank = 0;
            while (rank < r_cnt && r_sc[rank] >= n) rank = rank + 1;
            if (rank < 5) begin
                for (j = 4; j > rank; j = j - 1) begin
                    r_sc[j] = r_sc[j-1]; r_nm[j] = r_nm[j-1];
                end
                r_sc[rank] = n; r_nm[rank] = nm;
                if (r_cnt < 5) r_cnt = r_cnt + 1;
            end
        end
    endtask

    function integer same_as_model(input dummy);
        integer j;
        begin
            same_as_model = 1;
            for (j = 0; j < 5; j = j + 1) begin
                if (valid[j] !== (j < r_cnt)) same_as_model = 0;
                else if (j < r_cnt) begin
                    if (names[15*j +: 15] !== r_nm[j] || bcds[13*j +: 13] !== to_bcd(r_sc[j]))
                        same_as_model = 0;
                end
            end
        end
    endfunction

    task check(input cond, input [8*56-1:0] what);
        begin
            if (cond !== 1'b1) begin
                $display("FAIL %0s (valid=%b new_rank=%0d)", what, valid, new_rank);
                errors = errors + 1;
            end else $display("PASS %0s", what);
        end
    endtask

    initial begin
        r_cnt = 0;
        repeat (3) @(negedge clk); rst = 1'b0;
        check(valid == 5'b00000, "reset: empty");

        // 차례로 : 3, 5, 1 -> [5, 3, 1]
        put(3, 15'd1); model_put(3, 15'd1, p); check(new_rank == 0 && p == 0, "first entry rank 1");
        put(5, 15'd2); model_put(5, 15'd2, p); check(new_rank == 0, "higher score goes to top");
        put(1, 15'd3); model_put(1, 15'd3, p); check(new_rank == 2, "lower score rank 3");
        check(same_as_model(0) == 1 && valid == 5'b00111, "order [5,3,1]");

        // 같은 점수 3 -> 기존 3 아래 (순위 3)
        put(3, 15'd4); model_put(3, 15'd4, p); check(new_rank == 2, "tie: new one below old");
        // 음수 -2 -> 맨 아래 (순위 5), 꽉 참
        put(-2, 15'd5); model_put(-2, 15'd5, p); check(new_rank == 4 && valid == 5'b11111, "negative last, full");
        check(same_as_model(0) == 1, "order [5,3,3,1,-2]");

        // Top 5 밖 : -2 (같은 점수, 꽉 참) -> 저장 안 함
        put(-2, 15'd6); model_put(-2, 15'd6, p); check(new_rank == 5 && p == 5, "tie with 5th when full: not in");
        put(-9, 15'd7); model_put(-9, 15'd7, p); check(new_rank == 5, "below 5th: not in");
        check(same_as_model(0) == 1, "unchanged after out-of-top");

        // 새 1등 -> 5등(-2) 밀려 나감
        put(999, 15'd8); model_put(999, 15'd8, p); check(new_rank == 0, "new top");
        check(same_as_model(0) == 1, "order [999,5,3,3,1]");

        // 무작위 300개
        ok_model = 1;
        for (i = 0; i < 300; i = i + 1) begin
            v = ($random % 1000);              // -999 ~ 999
            if (i % 7 == 0) v = v % 4;         // 같은 점수가 자주 나오게
            nm_r = i;
            put(v, nm_r);
            model_put(v, nm_r, p);
            if (new_rank != p || !same_as_model(0)) begin
                if (ok_model) $display("FAIL random #%0d score %0d : rank %0d (model %0d)", i, v, new_rank, p);
                ok_model = 0;
            end
        end
        check(ok_model == 1, "300 random entries match model");

        // rst -> 모두 지움
        @(negedge clk); rst = 1'b1; @(negedge clk); rst = 1'b0;
        check(valid == 5'b00000, "rst clears ranking");

        if (errors == 0) $display("TB_RANK_MEM: ALL PASS");
        else             $display("TB_RANK_MEM: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
