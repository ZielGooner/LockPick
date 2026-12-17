`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// name_entry : 이름 3글자 입력 (오락실 방식)
//   - clear  : 3글자 모두 'A', 첫 글자부터
//   - inc    : 지금 글자 다음 알파벳 (Z -> A),  키패드 2
//   - dec    : 지금 글자 이전 알파벳 (A -> Z),  키패드 1
//   - ok     : 지금 글자 확정 -> 다음 글자.  3번째 확정에서 done 펄스,  키패드 *
//   - 글자 코드 : 0 = A ... 25 = Z (5비트),  name = {1번째, 2번째, 3번째}
//   - pos : 지금 고르는 글자 (0~2), 3 = 입력 끝
//------------------------------------------------------------------------------
module name_entry (
    input  wire        clk,
    input  wire        rst,
    input  wire        clear,
    input  wire        inc,
    input  wire        dec,
    input  wire        ok,
    output reg  [14:0] name,
    output reg  [1:0]  pos,
    output reg         done
);

    wire [4:0] cur = (pos == 2'd0) ? name[14:10] :
                     (pos == 2'd1) ? name[9:5]   : name[4:0];

    reg  [4:0] nxt;
    always @(*) begin
        nxt = cur;
        if (inc && !dec)      nxt = (cur == 5'd25) ? 5'd0  : cur + 5'd1;
        else if (dec && !inc) nxt = (cur == 5'd0)  ? 5'd25 : cur - 5'd1;
    end

    always @(posedge clk) begin
        if (rst || clear) begin
            name <= 15'd0;
            pos  <= 2'd0;
            done <= 1'b0;
        end else begin
            done <= 1'b0;
            if (pos != 2'd3) begin
                if (ok) begin
                    pos <= pos + 2'd1;
                    if (pos == 2'd2) done <= 1'b1;
                end else begin
                    case (pos)
                        2'd0:    name[14:10] <= nxt;
                        2'd1:    name[9:5]   <= nxt;
                        default: name[4:0]   <= nxt;
                    endcase
                end
            end
        end
    end

endmodule
