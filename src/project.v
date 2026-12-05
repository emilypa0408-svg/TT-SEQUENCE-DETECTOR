/*
 * Copyright (c) 2024 Your Name
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Tiny Tapeout: Serial sequence detector for the bit pattern 1011.
//
// Pin mapping:
//   ui_in[0]   : serial data input
//   ui_in[1]   : sample enable (a bit is consumed only when this is high)
//   ui_in[7:2] : unused
//   uo_out[0]  : one-clock-cycle detection pulse
//   uo_out[4:1]: 4-bit detection counter (wraps modulo 16)
//   uo_out[7:5]: current FSM state (debug output)
//   uio_*     : unused; bidirectional pins are kept in input mode
//
// The detector supports overlapping matches. For example, the stream
// 1011011 contains two occurrences of 1011.

module tt_um_erikpa47_sequence_detector (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       ena,
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe
);

    // FSM states represent the longest suffix of the received stream
    // that is also a prefix of the target pattern 1011.
    localparam [2:0] ST_IDLE = 3'b000; // No matching prefix
    localparam [2:0] ST_1    = 3'b001; // Matched: 1
    localparam [2:0] ST_10   = 3'b010; // Matched: 10
    localparam [2:0] ST_101  = 3'b011; // Matched: 101

    reg [2:0] state;
    reg [2:0] next_state;
    reg [3:0] detection_count;
    reg       detect_pulse;

    wire serial_bit = ui_in[0];
    wire sample_en  = ui_in[1];
    wire detect_event = (state == ST_101) && serial_bit;

    // Next-state logic for the overlapping sequence 1011.
    always @* begin
        next_state = state;

        case (state)
            ST_IDLE: begin
                if (serial_bit)
                    next_state = ST_1;
                else
                    next_state = ST_IDLE;
            end

            ST_1: begin
                if (serial_bit)
                    next_state = ST_1;
                else
                    next_state = ST_10;
            end

            ST_10: begin
                if (serial_bit)
                    next_state = ST_101;
                else
                    next_state = ST_IDLE;
            end

            ST_101: begin
                if (serial_bit)
                    // 1011 detected. Its final '1' can start a new match.
                    next_state = ST_1;
                else
                    // The suffix '10' remains a valid prefix.
                    next_state = ST_10;
            end

            default: begin
                next_state = ST_IDLE;
            end
        endcase
    end

    // State, detection pulse, and modulo-16 detection counter.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= ST_IDLE;
            detection_count <= 4'b0000;
            detect_pulse    <= 1'b0;
        end else if (ena && sample_en) begin
            state        <= next_state;
            detect_pulse <= detect_event;

            if (detect_event)
                detection_count <= detection_count + 1'b1;
        end else begin
            // Do not consume input bits while disabled. The pulse is always
            // cleared so it remains exactly one clock cycle wide.
            detect_pulse <= 1'b0;
        end
    end

    // Output bus: {FSM state, detection count, detection pulse}.
    assign uo_out = {state, detection_count, detect_pulse};

    // No bidirectional pins are required by this design.
    assign uio_out = 8'b00000000;
    assign uio_oe  = 8'b00000000;

    // uio_in is intentionally unused.

endmodule

`default_nettype wire
