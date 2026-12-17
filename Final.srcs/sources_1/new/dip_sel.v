`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// dip_sel : DIP 스위치 8비트 칸 선택
//   1) 2단 동기화 + 디바운스 (8비트가 DEBOUNCE_MS 동안 같으면 확정)
//   2) ON 개수 판별 (조합회로)
//        none  : 0개 ON
//        one   : 1개 ON      ->  d & (d - 1) == 0  이고 d != 0
//        multi : 2개 이상 ON
//   3) one 일 때 선택 칸 번호 sel_idx (0 = DIP1/LED1 ... 7 = DIP8/LED8)
//------------------------------------------------------------------------------
module dip_sel #(
    parameter integer DEBOUNCE_MS = 10
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_1ms,
    input  wire [7:0] dip_raw,
    output reg  [7:0] dip,        // 디바운스된 값
    output wire       none,
    output wire       one,
    output wire       multi,
    output reg  [2:0] sel_idx     // one 일 때만 의미 있음
);

    reg [7:0] s0, s1;
    reg [7:0] db_cnt;

    always @(posedge clk) begin
        if (rst) begin
            s0     <= 8'h00;
            s1     <= 8'h00;
            dip    <= 8'h00;
            db_cnt <= 8'd0;
        end else begin
            s0 <= dip_raw;
            s1 <= s0;
            if (s1 == dip) begin
                db_cnt <= 8'd0;
            end else if (tick_1ms) begin
                if (db_cnt == DEBOUNCE_MS - 1) begin
                    dip    <= s1;
                    db_cnt <= 8'd0;
                end else begin
                    db_cnt <= db_cnt + 8'd1;
                end
            end
        end
    end

    // ON 개수 판별
    assign none  = (dip == 8'h00);
    assign one   = ~none & ((dip & (dip - 8'd1)) == 8'h00);
    assign multi = ~none & ~one;

    // 선택 칸 번호 (8-to-3 인코더)
    always @(*) begin
        case (dip)
            8'b0000_0001: sel_idx = 3'd0;
            8'b0000_0010: sel_idx = 3'd1;
            8'b0000_0100: sel_idx = 3'd2;
            8'b0000_1000: sel_idx = 3'd3;
            8'b0001_0000: sel_idx = 3'd4;
            8'b0010_0000: sel_idx = 3'd5;
            8'b0100_0000: sel_idx = 3'd6;
            8'b1000_0000: sel_idx = 3'd7;
            default:      sel_idx = 3'd0;
        endcase
    end

endmodule
