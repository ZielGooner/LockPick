`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// tb_servo_pwm : 0도 / 90도 / 180도 펄스 폭과 20ms 주기 확인 (1MHz 클럭)
//------------------------------------------------------------------------------
module tb_servo_pwm;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg  [7:0] angle = 8'd0;
    wire       servo;

    integer errors = 0;
    realtime t_rise, t_fall, t_prev_rise;

    always #500 clk = ~clk;   // 1MHz

    servo_pwm #(.CLK_HZ(1_000_000), .MIN_US(700), .MAX_US(2300)) dut (
        .clk(clk), .rst(rst), .angle(angle), .servo(servo)
    );

    // 다음 주기의 펄스 폭(us)과 주기(us)를 측정해 기대값과 비교
    task check_pulse(input [7:0] a, input integer exp_us);
        real width_us, period_us;
        begin
            angle = a;
            @(posedge servo);              // 새 각도가 반영될 때까지 한 주기 버림
            @(posedge servo); t_prev_rise = $realtime;
            @(negedge servo); t_fall      = $realtime;
            @(posedge servo); t_rise      = $realtime;
            width_us  = (t_fall - t_prev_rise) / 1000.0;
            period_us = (t_rise - t_prev_rise) / 1000.0;
            if (width_us < exp_us - 1 || width_us > exp_us + 1) begin
                $display("FAIL angle=%0d width=%0.1fus (expected %0dus)", a, width_us, exp_us);
                errors = errors + 1;
            end else begin
                $display("PASS angle=%0d width=%0.1fus", a, width_us);
            end
            if (period_us != 20000.0) begin
                $display("FAIL period=%0.1fus (expected 20000us)", period_us);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        #5000 rst = 1'b0;
        check_pulse(8'd0,   700);
        check_pulse(8'd90,  1500);
        check_pulse(8'd180, 2300);
        check_pulse(8'd45,  1100);
        if (errors == 0) $display("TB_SERVO_PWM: ALL PASS");
        else             $display("TB_SERVO_PWM: %0d ERROR(S)", errors);
        $finish;
    end

endmodule
