`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// servo_pwm : 각도(0~180) -> 50Hz 서보 PWM
//   주기 20ms, 펄스 폭 = MIN_US + angle * (MAX_US - MIN_US) / 180
//   나눗셈 대신 고정소수점 상수곱 : (angle * STEP_Q8) >> 8
//
//   MIN_US / MAX_US 는 보드에서 보정한다.
//     - 9주차 실습 값 : 0도 700us, 180도 2300us  (기본값)
//     - 제안서 값     : 0도 500us, 180도 2500us
//   0도·180도에서 서보가 '지잉' 소리를 내며 떨면 기계적 한계를 넘은 것이므로
//   MIN_US 를 올리거나 MAX_US 를 내린다.
//------------------------------------------------------------------------------
module servo_pwm #(
    parameter integer CLK_HZ    = 1_000_000,
    parameter integer MIN_US    = 700,
    parameter integer MAX_US    = 2300,
    parameter integer PERIOD_US = 20_000
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] angle,     // 0~180
    output reg        servo
);

    localparam integer CYC_PER_US = CLK_HZ / 1_000_000;           // 1MHz -> 1
    localparam integer PERIOD_CYC = PERIOD_US * CYC_PER_US;
    localparam integer STEP_Q8    = ((MAX_US - MIN_US) * 256 + 90) / 180;  // 1도당 us x256

    reg  [19:0] cnt;
    reg  [19:0] pulse_cyc;       // 현재 주기의 펄스 폭 (주기 시작에서만 갱신)
    wire [19:0] pulse_us_w;

    assign pulse_us_w = MIN_US + ((angle * STEP_Q8) >> 8);

    always @(posedge clk) begin
        if (rst) begin
            cnt       <= 20'd0;
            pulse_cyc <= MIN_US * CYC_PER_US;
            servo     <= 1'b0;
        end else begin
            if (cnt == PERIOD_CYC - 1) begin
                cnt       <= 20'd0;
                pulse_cyc <= pulse_us_w * CYC_PER_US;   // 주기 중간에 폭이 바뀌지 않도록
            end else begin
                cnt <= cnt + 20'd1;
            end
            servo <= (cnt < pulse_cyc);
        end
    end

endmodule
