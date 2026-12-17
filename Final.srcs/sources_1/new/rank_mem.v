`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// rank_mem : 랭킹 Top 5 (이름 + 점수), 점수 높은 순으로 정렬해 보관
//
//   - save 펄스 : (name, score_n, score_bcd) 를 알맞은 자리에 끼워 넣고 아래 칸을 한 칸씩 내림
//                 넣을 자리 p = 저장된 기록 중 점수가 새 점수 이상인 개수
//                 (같은 점수면 먼저 세운 기록이 위)  p = 5 이면 Top 5 밖 -> 저장 안 함
//   - new_rank : 마지막으로 저장한 기록의 순위 (0 = 1등 ... 4 = 5등, 5 = Top 5 밖)
//   - rst 는 전원 투입 리셋만 연결 (# 로는 지워지지 않음, 전원을 끄면 사라짐)
//   - 출력은 칸 k 를 [k*폭 +: 폭] 로 이어 붙임
//        valid[k], names[15k +: 15], bcds[13k +: 13] ({음수, 백, 십, 일}, 100달러 단위)
//------------------------------------------------------------------------------
module rank_mem (
    input  wire               clk,
    input  wire               rst,
    input  wire               save,
    input  wire [14:0]        name,
    input  wire signed [10:0] score_n,
    input  wire [12:0]        score_bcd,
    output wire [4:0]         valid,
    output wire [74:0]        names,
    output wire [64:0]        bcds,
    output reg  [2:0]         new_rank
);

    reg               v [0:4];
    reg [14:0]        nm[0:4];
    reg signed [10:0] sc[0:4];
    reg [12:0]        bc[0:4];

    // 넣을 자리 : 위에서부터 (기록 있음 && 점수 >= 새 점수) 인 칸 수 (정렬되어 있으므로 연속)
    wire [4:0] above;
    genvar g;
    generate
        for (g = 0; g < 5; g = g + 1) begin : g_cmp
            assign above[g] = v[g] && (sc[g] >= score_n);
        end
    endgenerate

    wire [2:0] p = above[4] ? 3'd5 : above[3] ? 3'd4 : above[2] ? 3'd3 :
                   above[1] ? 3'd2 : above[0] ? 3'd1 : 3'd0;

    integer k;
    always @(posedge clk) begin
        if (rst) begin
            for (k = 0; k < 5; k = k + 1) begin
                v[k]  <= 1'b0;
                nm[k] <= 15'd0;
                sc[k] <= 11'sd0;
                bc[k] <= 13'd0;
            end
            new_rank <= 3'd5;
        end else if (save) begin
            new_rank <= p;
            for (k = 1; k < 5; k = k + 1) begin
                if (k > p) begin                 // 아래로 한 칸
                    v[k]  <= v[k-1];
                    nm[k] <= nm[k-1];
                    sc[k] <= sc[k-1];
                    bc[k] <= bc[k-1];
                end
            end
            for (k = 0; k < 5; k = k + 1) begin
                if (k == p) begin
                    v[k]  <= 1'b1;
                    nm[k] <= name;
                    sc[k] <= score_n;
                    bc[k] <= score_bcd;
                end
            end
        end
    end

    generate
        for (g = 0; g < 5; g = g + 1) begin : g_out
            assign valid[g]          = v[g];
            assign names[15*g +: 15] = nm[g];
            assign bcds[13*g +: 13]  = bc[g];
        end
    endgenerate

endmodule
