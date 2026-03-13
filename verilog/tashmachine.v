
module edge_detector
  (
  input wire clk,
  input wire in,
  output wire out
  );
  
  reg [1:0] register;
  
  always @(posedge clk) begin
    register <= {register[0], in};
  end
  
  assign out = register[1] & ~register[0];
  
endmodule


module clock_generator
  (
  input wire reset_n,
  input wire fclk,
  input wire fclk_is_8_mhz,
  output wire clk_2_mhz,
  output wire clk_1_mhz
  );
  
  // define a ripple counter that counts from 0 to 7 in 8 MHz mode or 0 to 6 in 7 MHz mode
  
  wire [2:0] counter;
  wire reset_on_7_n;
  
  assign reset_on_7_n = ~counter[2] | ~counter[1] | ~counter[0] | fclk_is_8_mhz;
  
  tff counter_0 ( .t(1'b1), .clk(~fclk),       .clrn(reset_n & reset_on_7_n), .prn(1'b1), .q(counter[0]) );
  tff counter_1 ( .t(1'b1), .clk(~counter[0]), .clrn(reset_n & reset_on_7_n), .prn(1'b1), .q(counter[1]) );
  tff counter_2 ( .t(1'b1), .clk(~counter[1]), .clrn(reset_n & reset_on_7_n), .prn(1'b1), .q(counter[2]) );
  
  // make a 2 MHz clock that changes on both rising and falling edges of `fclk` by XORing the output of two registers, one that
  // clocks on a positive edge and one that clocks on a negative edge
  
  reg clk_2_mhz_rise;
  
  always @(negedge reset_n, posedge fclk) begin
    if (reset_n == 1'b0) begin
      clk_2_mhz_rise <= 1'b0;
    end else if (counter == 3'b000 || counter == 3'b100) begin
      clk_2_mhz_rise <= ~clk_2_mhz_rise;
    end else begin
      clk_2_mhz_rise <= clk_2_mhz_rise;
    end
  end
  
  reg clk_2_mhz_fall;
  
  always @(negedge reset_n, negedge fclk) begin
    if (reset_n == 1'b0) begin
      clk_2_mhz_fall <= 1'b0;
    end else if (counter == 3'b000) begin
      clk_2_mhz_fall <= ~clk_2_mhz_fall;
    end else if (counter == 3'b011 && !fclk_is_8_mhz) begin
      clk_2_mhz_fall <= ~clk_2_mhz_fall;
    end else if (counter == 3'b100 && fclk_is_8_mhz) begin
      clk_2_mhz_fall <= ~clk_2_mhz_fall;
    end else begin
      clk_2_mhz_fall <= clk_2_mhz_fall;
    end
  end
  
  assign clk_2_mhz = clk_2_mhz_rise ^ clk_2_mhz_fall;
  
  // undo all this hard work by halving the clock through a TFF
  
  tff halve_clock ( .t(1'b1), .clk(clk_2_mhz), .clrn(reset_n), .prn(1'b1), .q(clk_1_mhz) );
  
endmodule


module motor_control
  (
  input wire reset_n,
  input wire clk_1_mhz,
  input wire disable_timer,
  input wire lmotor_on,
  output wire motor_on
  );
  
  wire [20:0] countdown;
  
  tff first_ff ( .t(1'b1), .clk(clk_1_mhz), .clrn(~lmotor_on), .prn(1'b1), .q(countdown[0]) );
  
  genvar i;
  generate 
    for (i = 0; i < 19; i = i + 1) begin: cascade
      tff mid_ff ( .t(1'b1), .clk(~countdown[i]), .clrn(~lmotor_on), .prn(1'b1), .q(countdown[i + 1]) );
    end
  endgenerate
  
  dff last_ff ( .d(1'b0), .clk(~countdown[19]), .clrn(reset_n), .prn(~lmotor_on | ~reset_n), .q(countdown[20]) );
  
  assign motor_on = disable_timer ? lmotor_on : countdown[20];
  
endmodule


module state_register
  (
  input wire reset_n,
  input wire dev_n,
  input wire [3:0] addr,
  output reg l7,
  output reg l6,
  output reg drive_sel,
  output reg lmotor_on,
  output reg [3:0] phase
  );
  
  // "the falling edge of !DEV latches information on A0-A3"
  
  always @(negedge reset_n, negedge dev_n) begin
    if (reset_n == 1'b0) begin
      phase <= 4'b0000;
      lmotor_on <= 1'b0;
      drive_sel <= 1'b0;
      l6 <= 1'b0;
      l7 <= 1'b0;
    end else begin
      case (addr[3:1])
        3'b000: phase[0] <= addr[0];
        3'b001: phase[1] <= addr[0];
        3'b010: phase[2] <= addr[0];
        3'b011: phase[3] <= addr[0];
        3'b100: lmotor_on <= addr[0];
        3'b101: drive_sel <= addr[0];
        3'b110: l6 <= addr[0];
        3'b111: l7 <= addr[0];
      endcase
    end
  end
  
endmodule


module rddata_reader
  (
  input wire reset_n,
  input wire clk,
  input wire rddata_pulse,
  output wire clk_out,
  output wire data_out
  );
  
  wire [3:0] clk_one_hot;
  wire [1:0] data_one_hot;
  
  dff clk_0 ( .d(clk_one_hot[3]), .clk(clk), .clrn(reset_n                ), .prn(~rddata_pulse), .q(clk_one_hot[0]) );
  dff clk_1 ( .d(clk_one_hot[0]), .clk(clk), .clrn(reset_n & ~rddata_pulse), .prn(1'b1         ), .q(clk_one_hot[1]) );
  dff clk_2 ( .d(clk_one_hot[1]), .clk(clk), .clrn(reset_n & ~rddata_pulse), .prn(1'b1         ), .q(clk_one_hot[2]) );
  dff clk_3 ( .d(clk_one_hot[2]), .clk(clk), .clrn(reset_n & ~rddata_pulse), .prn(1'b1         ), .q(clk_one_hot[3]) );
  
  dff data_0 ( .d(1'b0           ), .clk(clk), .clrn(reset_n                ), .prn(~rddata_pulse), .q(data_one_hot[0]) );
  dff data_1 ( .d(data_one_hot[0]), .clk(clk), .clrn(reset_n & ~rddata_pulse), .prn(1'b1         ), .q(data_one_hot[1]) );
  
  assign clk_out = clk_one_hot[1];
  assign data_out = data_one_hot[0] | data_one_hot[1];
  
endmodule


module read_shift_register
  (
  input wire reset_n,
  input wire clk,
  input wire data_clk,
  input wire data_in,
  output wire [7:0] out
  );
  
  // ensure that `out` retains its contents until the third bit of a new byte is clocked in
  
  reg [7:0] register;
  reg [1:0] pre_register;
  
  always @(negedge reset_n, posedge data_clk) begin
    if (reset_n == 1'b0) begin
      register <= 8'b00000000;
      pre_register <= 2'b00;
    end else if (register[7] == 1'b1 && pre_register[1] == 1'b0) begin
      pre_register <= {pre_register[0], data_in};
    end else if (register[7] == 1'b1 && pre_register[1] == 1'b1) begin
      register <= {5'b00000, pre_register, data_in};
      pre_register <= 2'b00;
    end else begin
      register <= {register[6:0], data_in};
    end
  end
  
  // ensure that four `clk` ticks pass between bits 6:0 of `out` being valid and bit 7 of `out` going high
  
  wire [2:0] qualifier;
  
  tff qualifier_0 ( .t(1'b1), .clk(clk),           .clrn(register[7]), .prn(1'b1), .q(qualifier[0]) );
  tff qualifier_1 ( .t(1'b1), .clk(~qualifier[0]), .clrn(register[7]), .prn(1'b1), .q(qualifier[1]) );
  dff qualifier_2 ( .d(1'b1), .clk(~qualifier[1]), .clrn(register[7]), .prn(1'b1), .q(qualifier[2]) );
  
  assign out = {qualifier[2], register[6:0]};
  
endmodule


module read_latch
  (
  input wire reset_n,
  input wire fclk,
  input wire dev_n,
  input wire [7:0] read_sr_in,
  output wire [7:0] latch_out
  );
  
  wire valid_read;
  
  dff valid_read_dff ( .d(register[7]), .clk(~dev_n), .clrn(reset_n & ~counter_is_15), .prn(1'b1), .q(valid_read) );
  
  wire [3:0] counter;
  wire counter_is_13;
  wire counter_is_15;
  
  tff counter_0 ( .t(1'b1), .clk(~fclk),       .clrn(reset_n & valid_read), .prn(1'b1), .q(counter[0]) );
  tff counter_1 ( .t(1'b1), .clk(~counter[0]), .clrn(reset_n & valid_read), .prn(1'b1), .q(counter[1]) );
  tff counter_2 ( .t(1'b1), .clk(~counter[1]), .clrn(reset_n & valid_read), .prn(1'b1), .q(counter[2]) );
  tff counter_3 ( .t(1'b1), .clk(~counter[2]), .clrn(reset_n & valid_read), .prn(1'b1), .q(counter[3]) );
  
  assign counter_is_13 = counter == 4'b1101 ? 1'b1 : 1'b0;
  assign counter_is_15 = counter == 4'b1111 ? 1'b1 : 1'b0;
  
  wire [7:0] register;
  
  dff reg_0 ( .d(read_sr_in[0]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[0]) );
  dff reg_1 ( .d(read_sr_in[1]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[1]) );
  dff reg_2 ( .d(read_sr_in[2]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[2]) );
  dff reg_3 ( .d(read_sr_in[3]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[3]) );
  dff reg_4 ( .d(read_sr_in[4]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[4]) );
  dff reg_5 ( .d(read_sr_in[5]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[5]) );
  dff reg_6 ( .d(read_sr_in[6]), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[6]) );
  dff reg_7 ( .d(1'b1         ), .clk(read_sr_in[7]), .clrn(reset_n & ~counter_is_13), .prn(1'b1), .q(register[7]) );
  
  assign latch_out = valid_read ? register : 8'b00000000;
  
endmodule


module sync_write_logic
  (
  input wire reset_n,
  input wire q3,
  input wire l7,
  input wire l6,
  input wire motor_on,
  input wire [7:0] data,
  output wire wrdata,
  output wire wrreq_n
  );
  
  wire wrreq;
  
  assign wrreq = reset_n & l7 & motor_on;
  
  // define a ripple counter that divides `q3` (which is 2 MHz) down to 250 kHz and that triggers events when it equals 3 and 7
  
  wire [2:0] state;
  wire state_is_3;
  wire state_is_7;
  
  tff state_0 ( .t(1'b1), .clk(~q3),       .clrn(wrreq), .prn(1'b1), .q(state[0]) );
  tff state_1 ( .t(1'b1), .clk(~state[0]), .clrn(wrreq), .prn(1'b1), .q(state[1]) );
  tff state_2 ( .t(1'b1), .clk(~state[1]), .clrn(wrreq), .prn(1'b1), .q(state[2]) );
  
  assign state_is_3 = state == 3'b011 ? 1'b1 : 1'b0;
  assign state_is_7 = state == 3'b111 ? 1'b1 : 1'b0;
  
  // define our write shift register
  
  reg [7:0] register;
  
  always @(negedge reset_n, posedge state_is_3) begin
    if (reset_n == 1'b0) begin
      register <= 8'b00000000;
    end else if (l6 == 1'b0) begin
      register <= {register[6:0], 1'b0};
    end else if (l6 == 1'b1) begin
      register <= data;
    end
  end
  
  // define `wrdata` as a TFF controlled by the MSb of `register`
  
  tff wrdata_tff ( .t(register[7]), .clk(state_is_7), .clrn(wrreq), .prn(1'b1), .q(wrdata) );
  
  // main module uses an active-low `wrreq`, so invert it here
  
  assign wrreq_n = ~wrreq;
  
endmodule


module async_write_logic
  (
  input wire reset_n,
  input wire clk,
  input wire write_clk,
  input wire write_sel,
  input wire in_write_state,
  input wire [7:0] data,
  output wire wrdata,
  output wire wrreq_n,
  output wire write_ready,
  output wire underrun_n
  );
  
  // four ticks of `clk` to one change on `wrdata`
  // clearing l7 resets underrun
  
  wire [4:0] state;
  wire state_tick_1;
  wire state_tick_3;
  wire state_end;
  wire state_end_1;
  wire state_end_3;
  
  tff state_0 ( .t(1'b1), .clk(~clk),      .clrn(in_write_state), .prn(1'b1), .q(state[0]) );
  tff state_1 ( .t(1'b1), .clk(~state[0]), .clrn(in_write_state), .prn(1'b1), .q(state[1]) );
  tff state_2 ( .t(1'b1), .clk(~state[1]), .clrn(in_write_state), .prn(1'b1), .q(state[2]) );
  tff state_3 ( .t(1'b1), .clk(~state[2]), .clrn(in_write_state), .prn(1'b1), .q(state[3]) );
  tff state_4 ( .t(1'b1), .clk(~state[3]), .clrn(in_write_state), .prn(1'b1), .q(state[4]) );
  
  assign state_tick_1 = state[1:0] == 2'b01 ? 1'b1 : 1'b0;
  assign state_tick_3 = state[1:0] == 2'b11 ? 1'b1 : 1'b0;
  assign state_end = state[4:2] == 3'b111 ? 1'b1 : 1'b0;
  assign state_end_1 = state == 5'b11101 ? 1'b1 : 1'b0;
  assign state_end_3 = state == 5'b11111 ? 1'b1 : 1'b0;
  
  wire [7:0] buffer;
  
  dff buffer_0 ( .d(write_sel ? data[0] : buffer[0]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[0]) );
  dff buffer_1 ( .d(write_sel ? data[1] : buffer[1]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[1]) );
  dff buffer_2 ( .d(write_sel ? data[2] : buffer[2]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[2]) );
  dff buffer_3 ( .d(write_sel ? data[3] : buffer[3]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[3]) );
  dff buffer_4 ( .d(write_sel ? data[4] : buffer[4]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[4]) );
  dff buffer_5 ( .d(write_sel ? data[5] : buffer[5]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[5]) );
  dff buffer_6 ( .d(write_sel ? data[6] : buffer[6]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[6]) );
  dff buffer_7 ( .d(write_sel ? data[7] : buffer[7]), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer[7]) );
  
  wire buffer_set;
  
  dff buffer_set_dff ( .d(write_sel ? 1'b1 : buffer_set), .clk(write_clk), .clrn(~state_end_3), .prn(1'b1), .q(buffer_set) );
  
  reg [7:0] register;
  
  always @(negedge in_write_state, posedge state_tick_1) begin
    if (in_write_state == 1'b0) begin
      register <= 8'b00000000;
    end else if (state_end == 1'b1) begin
      register <= buffer;
    end else begin
      register <= {register[6:0], 1'b0};
    end
  end
  
  assign wrreq_n = in_write_state & underrun_n ? 1'b0 : 1'b1;
  assign write_ready = buffer == 8'b00000000 ? 1'b1 : 1'b0;
  
  tff wrdata_tff ( .t(register[7]), .clk(state_tick_3), .clrn(~wrreq_n), .prn(1'b1), .q(wrdata) );
  
  dff underrun_n_dff ( .d(buffer_set), .clk(state_end_1), .clrn(1'b1), .prn(in_write_state), .q(underrun_n) );
  
endmodule


module mode_register
  (
  input wire reset_n,
  input wire write_clk,
  input wire write_sel,
  input wire [7:0] data,
  output reg latch_mode,
  output reg async_mode,
  output reg disable_timer,
  output reg fast_mode,
  output reg fclk_is_8_mhz
  );
  
  always @(negedge reset_n, posedge write_clk) begin
    if (reset_n == 1'b0) begin
      latch_mode <= 1'b0;
      async_mode <= 1'b0;
      disable_timer <= 1'b0;
      fast_mode <= 1'b0;
      fclk_is_8_mhz <= 1'b0;
    end else if (write_sel == 1'b1) begin
      latch_mode <= data[0];
      async_mode <= data[1];
      disable_timer <= data[2];
      fast_mode <= data[3];
      fclk_is_8_mhz <= data[4];
    end
  end
  
endmodule


module tashmachine
  (
  // IWM inputs from MPU
  input wire dev_n,
  input wire reset_n,
  input wire q3,
  input wire fclk,
  input wire [3:0] addr,
  
  // IWM data bus
  inout wire [7:0] data,
  
  // IWM inputs from drive(s)
  input wire rddata,
  input wire sense,
  
  // IWM outputs to drive(s)
  output wire enbl1_n,
  output wire enbl2_n,
  output wire [3:0] phase,
  output wire wrreq_n,
  output wire wrdata
  );
  
  wire l7;
  wire l6;
  wire drive_sel;
  wire lmotor_on;
  
  wire latch_mode;
  wire async_mode;
  wire disable_timer;
  wire fast_mode;
  wire fclk_is_8_mhz;
  
  wire clk_2_mhz;
  wire clk_1_mhz;
  
  wire motor_on;
  
  wire rddata_pulse;
  wire rddata_clk;
  wire rddata_data;
  wire [7:0] read_shift_register_out;
  wire [7:0] read_latch_out;
  
  wire sync_wrdata;
  wire sync_wrreq_n;
  wire async_wrdata;
  wire async_wrreq_n;
  wire async_write_ready;
  wire async_underrun_n;
  
  wire [7:0] status_register;
  wire [7:0] write_handshake_register;
  wire [7:0] read_data_register;
  
  state_register state_register_unit
    (
    .reset_n(reset_n),
    .dev_n(dev_n),
    .addr(addr),
    .l7(l7),
    .l6(l6),
    .drive_sel(drive_sel),
    .lmotor_on(lmotor_on),
    .phase(phase)
    );
  
  mode_register mode_register_unit
    (
    .reset_n(reset_n),
    .write_clk(q3 | dev_n),
    .write_sel(l7 & l6 & ~motor_on),
    .data(data),
    .latch_mode(latch_mode),
    .async_mode(async_mode),
    .disable_timer(disable_timer),
    .fast_mode(fast_mode),
    .fclk_is_8_mhz(fclk_is_8_mhz)
    );
  
  clock_generator clock_generator_unit
    (
    .reset_n(reset_n),
    .fclk(fclk),
    .fclk_is_8_mhz(fclk_is_8_mhz),
    .clk_2_mhz(clk_2_mhz),
    .clk_1_mhz(clk_1_mhz)
    );
  
  motor_control motor_control_unit
    (
    .reset_n(reset_n),
    .clk_1_mhz(clk_1_mhz),
    .disable_timer(disable_timer),
    .lmotor_on(lmotor_on),
    .motor_on(motor_on)
    );
  
  edge_detector edge_detector_unit
    (
    .clk(fclk),
    .in(~rddata),
    .out(rddata_pulse)
    );
  
  rddata_reader rddata_reader_unit
    (
    .reset_n(reset_n),
    .clk(fast_mode ? clk_2_mhz : clk_1_mhz),
    .rddata_pulse(rddata_pulse),
    .clk_out(rddata_clk),
    .data_out(rddata_data)
    );
  
  read_shift_register read_shift_register_unit
    (
    .reset_n(reset_n),
    .clk(fast_mode ? clk_2_mhz : clk_1_mhz),
    .data_clk(rddata_clk),
    .data_in(rddata_data),
    .out(read_shift_register_out)
    );
  
  read_latch read_latch_unit
    (
    .reset_n(reset_n),
    .fclk(fclk),
    .dev_n(dev_n),
    .read_sr_in(read_shift_register_out),
    .latch_out(read_latch_out)
    );
  
  sync_write_logic sync_write_logic_unit
    (
    .reset_n(reset_n),
    .q3(q3),
    .l7(l7),
    .l6(l6),
    .motor_on(motor_on),
    .data(data),
    .wrdata(sync_wrdata),
    .wrreq_n(sync_wrreq_n)
    );
  
  async_write_logic async_write_logic_unit
    (
    .reset_n(reset_n),
    .clk(fast_mode ? clk_2_mhz : clk_1_mhz),
    .write_clk(q3 | dev_n),
    .write_sel(l7 & l6 & motor_on),
    .in_write_state(l7 & motor_on),
    .data(data),
    .wrdata(async_wrdata),
    .wrreq_n(async_wrreq_n),
    .write_ready(async_write_ready),
    .underrun_n(async_underrun_n)
    );
  
  assign enbl1_n = ~motor_on | drive_sel;
  assign enbl2_n = ~motor_on | ~drive_sel;
  
  assign wrdata = async_mode ? async_wrdata : sync_wrdata;
  assign wrreq_n = async_mode ? async_wrreq_n : sync_wrreq_n;
  
  assign status_register = {sense, 1'b0, motor_on, fclk_is_8_mhz, fast_mode, disable_timer, async_mode, latch_mode};
  assign write_handshake_register = {async_write_ready, async_underrun_n, 6'b111111};
  assign read_data_register = latch_mode ? read_latch_out : read_shift_register_out;
  
  assign data = dev_n | addr[0] ? 8'bZZZZZZZZ : ~l7 & ~l6 &  motor_on ? read_data_register :
                                                ~l7 &  l6             ? status_register :
                                                 l7 & ~l6             ? write_handshake_register :
                                                8'b11111111;  // all-ones register and write-only registers
  
endmodule
