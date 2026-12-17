`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// piezo_tone : 정답음 / 경고음
//   - ok_req  : 정답음 OK_HZ (도, 1047Hz) 를 OK_MS (0.1초) 동안
//   - bad_req : 경고음 BAD_HZ (도, 262Hz, 정답음보다 2옥타브 낮음) 를 BAD_MS (0.3초) 동안
//   - 경고음이 우선 : 경고음 중에는 정답음 요청을 무시, 정답음 중 경고음 요청은 바로 교체
//   - 소리가 없을 때 piezo = 0
//------------------------------------------------------------------------------
module piezo_tone #(
    parameter integer CLK_HZ = 1_000_000,
    parameter integer OK_HZ  = 1047,
    parameter integer BAD_HZ = 262,
    parameter integer OK_MS  = 100,
    parameter integer BAD_MS = 300
)(
    input  wire clk,
    input  wire rst,
    input  wire tick_1ms,
    input  wire ok_req,
    input  wire bad_req,
    output reg  piezo
);

    localparam integer OK_HALF  = CLK_HZ / (2 * OK_HZ);    // 반주기 클럭 수
    localparam integer BAD_HALF = CLK_HZ / (2 * BAD_HZ);

    localparam [1:0] M_OFF = 2'd0, M_OK = 2'd1, M_BAD = 2'd2;

    reg [1:0]  mode;
    reg [9:0]  dur;       // 남은 ms
    reg [19:0] cnt;

    wire [19:0] half = (mode == M_BAD) ? BAD_HALF : OK_HALF;

    always @(posedge clk) begin
        if (rst) begin
            mode  <= M_OFF;
            dur   <= 10'd0;
            cnt   <= 20'd0;
            piezo <= 1'b0;
        end else if (bad_req) begin
            mode  <= M_BAD;
            dur   <= BAD_MS;
            cnt   <= 20'd0;
            piezo <= 1'b0;
        end else if (ok_req && mode != M_BAD) begin
            mode  <= M_OK;
            dur   <= OK_MS;
            cnt   <= 20'd0;
            piezo <= 1'b0;
        end else if (mode != M_OFF) begin
            if (tick_1ms) begin
                if (dur == 10'd1) begin
                    mode  <= M_OFF;
                    piezo <= 1'b0;
                end
                dur <= dur - 10'd1;
            end
            if (cnt == half - 1) begin
                cnt <= 20'd0;
                if (!(tick_1ms && dur == 10'd1)) piezo <= ~piezo;
            end else begin
                cnt <= cnt + 20'd1;
            end
        end
    end

endmodule
