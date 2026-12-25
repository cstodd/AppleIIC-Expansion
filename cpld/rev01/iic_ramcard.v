// Apple //c 1 MB SRAM + real-time clock card: CPLD logic, rev 0.1 (PRELIMINARY)
// Target: ATF1508AS-10AU100 (TQFP-100). Pins: fit/pins.txt. Design notes: ../../docs/preliminary-design.md
//
// The card sits on the //c's CPU bus (J13) and is a "Slinky" memory card in slot 4:
//   $C0C0 pointer low, $C0C1 pointer middle, $C0C2 pointer high nibble (reads back with D7-D4 = 1),
//   $C0C3 data; every data access then adds 1 to the 20-bit pointer.
// J13 has no A2/A3, so the registers repeat at $C0C4-$C0CF (Apple's firmware never goes there).
//
// Timing scheme (everything follows PH0; 7M and Q3 are not used):
//   * PH0 high:  the access. Strobes go straight to the SRAM.
//   * PH0 falls: /WE ends; the CPLD captures what the access was and the write data.
//   * PH0 rises: the pointer (and the clock-port state) change, from the captured copy.
//   So the SRAM address is still for ~half a cycle after /WE ends. After PH0 rises, /WE waits for a delayed copy of
//   PH0 (ph0_dly, looped through the board), so the new address settles before a write can start.

module iic_ramcard (
    // Apple //c J13
    input  wire         ph0,          // CPU clock (GCLK1)
    input  wire         reset_n,      // /RESET
    input  wire         rw,           // R/W, high = read
    input  wire [1:0]   a,            // A1, A0
    input  wire [15:4]  ah,           // A15-A4
    // board
    input  wire         pwr_rst_n,    // MAX693A /RESET
    output wire         ph0_dly_o,    // PH0 delayed by one pin-to-pin time ...
    input  wire         ph0_dly,      // ... and back in through a board trace (0 ohm link, room for an RC)
    // card data bus (SRAM DQ, '245 card side)
    inout  wire [7:0]   xd,
    // SRAM
    output reg  [19:0]  ma,           // MA0-MA18 to both SRAMs; ma[19] picks the chip (internal, also a test pin)
    output wire         ram_ce_n,     // -> MAX693A CE IN -> CE# of both SRAMs
    output wire         oe0_n, oe1_n, we0_n, we1_n,
    // data buffer (74AHCT245; its DIR is wired to R/W)
    output wire         buf_oe_n,
    // DS3234 on 3-wire SPI, mode 3
    output wire         rtc_cs_n,
    output wire         rtc_sclk,
    inout  wire         rtc_dio,
    output wire         dbg0          // high = clock port open
);
    // Same key and port protocol as the Laser card's rev 0.2, so its clock driver only needs new addresses.
    localparam [63:0] KEY       = 64'h8E_27_D1_5B_3F_C4_72_A9;    // sent first byte first
    localparam [5:0]  SIGNATURE = 6'b101101;

    wire rst = ~(reset_n & pwr_rst_n);

    // ---------------------------------------------------------------- live decode
    reg  en;                                        // registers on: set by any $C4xx access, cleared by reset
    reg  rtc_mode;
    wire sel    = en & (ah == 12'hC0C);             // $C0C0-$C0CF
    wire sel_d  = sel & (a == 2'd3);                // data register

    assign ph0_dly_o = ph0;
    wire win_late  = ph0 & ph0_dly;                 // starts late, ends with PH0: writes and SPI clocks
    wire win_long  = ph0 | ph0_dly;                 // starts with PH0, ends late: read data hold, buffer

    // ---------------------------------------------------------------- strobes
    assign ram_ce_n = ~(sel_d & ~rtc_mode & win_long);
    assign oe0_n    = ~(sel_d & ~rtc_mode & win_long &  rw & ~ma[19]);
    assign oe1_n    = ~(sel_d & ~rtc_mode & win_long &  rw &  ma[19]);
    assign we0_n    = ~(sel_d & ~rtc_mode & win_late & ~rw & ~ma[19]);
    assign we1_n    = ~(sel_d & ~rtc_mode & win_late & ~rw &  ma[19]);
    assign buf_oe_n = ~(sel & win_long);

    // ---------------------------------------------------------------- register and clock-port reads
    reg  spi_cs, spi_oe, spi_mosi;
    wire drive_xd = sel & rw & win_long & (~sel_d | rtc_mode);
    reg  [7:0] rdata;
    always @* case (a)
        2'd0:    rdata = ma[7:0];
        2'd1:    rdata = ma[15:8];
        2'd2:    rdata = {4'hF, ma[19:16]};
        default: rdata = {SIGNATURE, spi_cs, rtc_dio};
    endcase
    assign xd = drive_xd ? rdata : 8'bz;

    // ---------------------------------------------------------------- capture at the end of the access
    reg  [7:0] dq;                                  // write data
    reg  op_lo, op_mid, op_hi;                      // that access wrote $C0C0 / $C0C1 / $C0C2
    reg  op_d, op_dw;                               // that access was to $C0C3 / wrote $C0C3
    always @(negedge ph0) dq <= xd;
    always @(negedge ph0 or posedge rst)
        if (rst) begin
            en <= 1'b0;
            {op_lo, op_mid, op_hi, op_d, op_dw} <= 5'b0;
        end else begin
            if (ah[15:8] == 8'hC4) en <= 1'b1;
            op_lo  <= sel & ~rw & (a == 2'd0);
            op_mid <= sel & ~rw & (a == 2'd1);
            op_hi  <= sel & ~rw & (a == 2'd2);
            op_d   <= sel_d;
            op_dw  <= sel_d & ~rw;
        end

    // ---------------------------------------------------------------- pointer
    // Not cleared by reset (nothing documents that Apple's card does; the firmware always loads it).
    always @(posedge ph0) begin
        if (op_lo)       ma[7:0]   <= dq;
        else if (op_mid) ma[15:8]  <= dq;
        else if (op_hi)  ma[19:16] <= dq[3:0];
        else if (op_d)   ma        <= ma + 20'd1;   // $FFFFF wraps to 0
    end

    // ---------------------------------------------------------------- unlock key and clock port
    // Port writes: D7 = 1 lock; D6 = 1 control (D0 = chip select, D1 = drive DIO); else D0 = next bit to send.
    // Port reads: one SPI clock each, returning {101101, CS, DIO}.
    reg  [2:0] matched;
    wire [7:0] key_byte = KEY[63 - 8*matched -: 8];
    always @(posedge ph0 or posedge rst)
        if (rst) begin
            matched  <= 3'd0;
            rtc_mode <= 1'b0;
            {spi_cs, spi_oe, spi_mosi} <= 3'b0;
        end else if (op_dw) begin
            if (rtc_mode) begin
                if (dq[7])      {rtc_mode, spi_cs, spi_oe} <= 3'b0;
                else if (dq[6]) {spi_oe, spi_cs} <= dq[1:0];
                else            spi_mosi <= dq[0];
            end else if (dq == key_byte) begin
                matched <= matched + 3'd1;          // wraps to 0 on unlock
                if (matched == 3'd7) rtc_mode <= 1'b1;
            end else
                matched <= (dq == KEY[63:56]) ? 3'd1 : 3'd0;
        end

    assign rtc_cs_n = ~spi_cs;
    assign rtc_sclk = ~(rtc_mode & spi_cs & sel_d & rw & win_late);
    assign rtc_dio  = (spi_cs & spi_oe) ? spi_mosi : 1'bz;
    assign dbg0     = rtc_mode;
endmodule
