`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// led_out : 해제한 칸 LED 점등
//   solved[i] = 1 이면 LED(i+1) 켜짐  (LED_D1 = led[0])
//------------------------------------------------------------------------------
module led_out (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] solved,
    output reg  [7:0] led
);

    always @(posedge clk) begin
        if (rst) led <= 8'h00;
        else     led <= solved;
    end

endmodule
