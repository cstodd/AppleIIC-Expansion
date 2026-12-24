// Testbench: Apple //c CPU bus (J13) driving the card model:
// CPLD + 74AHCT245 + MAX693A CE gate + 2 x 512K x 8 SRAM (data-sheet timing checks) + DS3234.
//
//   iverilog -g2012 -o tb iic_ramcard.v tb_iic_ramcard.v && vvp -n tb [+quick]
//   vvp -n tb +trace=FILE   replays CPU bus cycles recorded by software/rev01/test.py instead (1 MHz)
//
// NOTHING HERE IS MEASURED ON A //c YET. The bus timing is 65C02 data-sheet style (address valid late in PH0 low,
// 10 ns holds) and assumes the CPU's internal phase 2 doesn't lag PH0, the worst case for holds. Replace it
// with scope measurements when we have them. "Fast" = a 4 MHz bus, a guess at an accelerated //c+.
`timescale 1ns/100ps

module tb;
    // CPLD delays, separately adjustable so that skew between outputs can be tested
    // Defaults: ATF1508AS-10 maximums as built, i.e. /WE, MA and the delay loop at full power, the rest reduced power (+11 ns)
    parameter real T_WE  = 10.0;    // input -> /WE pins (tPD1)
    parameter real T_ADR = 10.0;    // PH0 -> MA pins (tACOP, product-term clock)
    parameter real T_DLY = 10.0;    // PH0 -> ph0_dly_o pin
    parameter real T_STB = 21.0;    // input -> CE, '245 enable (tPD1 + tRPA)
    parameter real T_OEN = 41.0;    // input -> SRAM /OE (two reduced-power passes: decoded from ram_ce_n)
    localparam real T_245 = 8.0;    // 74AHCT245
    parameter  real T_CE  = 10.0;   // MAX693A CE IN -> CE OUT, max
    parameter real T_AA = 55, T_OE = 30, T_DW = 25, T_WP = 45;     // AS6C4008-55
    localparam real T_HOLD = 10.0;  // address, R/W and write data held after PH0 falls

    // ---------------------------------------------------------------- //c side
    reg ph0 = 1, reset_n = 1, rw = 1, pwr_rst_n = 1;
    reg [15:0] adr = 16'hFFFF;
    reg [7:0] cpu_d = 0; reg cpu_drive = 0;
    wire [7:0] d = cpu_drive ? cpu_d : 8'bz;

    // ---------------------------------------------------------------- card
    wire [7:0] xd; wire [19:0] ma;
    wire ram_ce_n, oe0_n, oe1_n, we0_n, we1_n, buf_oe_n, ph0_dly_o, rtc_cs_n, rtc_sclk, dbg0;
    tri0 rtc_dio;                                       // board pull-down
    wire #(T_DLY) ph0_dly = ph0_dly_o;
    iic_ramcard dut(.ph0(ph0), .reset_n(reset_n), .rw(rw), .a(adr[1:0]), .ah(adr[15:4]), .pwr_rst_n(pwr_rst_n),
        .ph0_dly_o(ph0_dly_o), .ph0_dly(ph0_dly), .xd(xd), .ma(ma), .ram_ce_n(ram_ce_n), .oe0_n(oe0_n), .oe1_n(oe1_n),
        .we0_n(we0_n), .we1_n(we1_n), .buf_oe_n(buf_oe_n), .rtc_cs_n(rtc_cs_n), .rtc_sclk(rtc_sclk),
        .rtc_dio(rtc_dio), .dbg0(dbg0));

    wire #(T_STB) ce_d = ram_ce_n, boe_d = buf_oe_n;
    wire #(T_OEN) oe0_d = oe0_n, oe1_d = oe1_n;
    wire #(T_WE)  we0_d = we0_n, we1_d = we1_n;
    wire #(T_CE) ceo_n = ce_d;
    wire [18:0] ma_d; assign #(T_ADR) ma_d = ma[18:0];
    assign #(T_245) d  = (!boe_d &&  rw) ? xd : 8'bz;    // DIR = R/W
    assign #(T_245) xd = (!boe_d && !rw) ? d  : 8'bz;
    sram #(.T_AA(T_AA), .T_OE(T_OE), .T_DW(T_DW), .T_WP(T_WP))
        u5(.a(ma_d), .dq(xd), .ce_n(ceo_n), .oe_n(oe0_d), .we_n(we0_d)),
        u6(.a(ma_d), .dq(xd), .ce_n(ceo_n), .oe_n(oe1_d), .we_n(we1_d));
    ds3234 rtc(.cs_n(rtc_cs_n), .sclk(rtc_sclk), .dio(rtc_dio));

    // ---------------------------------------------------------------- bus cycles (each starts at a PH0 fall)
    integer errors = 0, fast = 0, holdviol = 0, quiet = 0, setupviol = 0;
    real min_margin [0:1], min_hold = 1e9, t_dchg = 0, t_fall = 0;
    always @(d) t_dchg = $realtime;
    reg chk_hold = 0;
    always @(d) if (chk_hold && !ph0) begin
        if ($realtime - t_fall < min_hold) min_hold = $realtime - t_fall;
        if ($realtime - t_fall < T_HOLD) holdviol++;
        chk_hold = 0;
    end
    // the '245 must be off well before anything else uses the bus, and never on in the second part of PH0 low
    always @(negedge ph0) if ($realtime > 0) begin
        #45 if (!ph0 && (boe_d !== 1 || ceo_n !== 1)) begin quiet++; if (quiet < 4) $display("FAIL card active in PH0 low at %0t", $time); end
    end
    always @(negedge boe_d) if (!ph0) begin quiet++; $display("FAIL '245 turned on in PH0 low at %0t", $time); end

    task cyc(input wr, input [15:0] ad, input [7:0] wd, output [7:0] rd);
        real half, tsu, m;
        begin
            half = fast ? 125 : 489; tsu = fast ? 10 : 40;
            #(T_HOLD) cpu_drive = 0; rw = 1;
            adr = ($urandom & 1) ? 16'hC0C3 : $urandom;      // address lines in motion (worst: looks like us)
            #(half * 0.4) adr = $urandom;
            #(half * 0.3) adr = ad; rw = !wr;
            #(half * 0.3 - T_HOLD) ph0 = 1;
            if (wr) begin #(fast ? 30 : 100) cpu_d = wd; cpu_drive = 1; #(half - (fast ? 30 : 100)); rd = wd; end
            else begin
                #(half - tsu) m = $realtime - t_dchg; #(tsu) rd = d;
                if (^d !== 1'bx) begin
                    if (m < min_margin[fast]) min_margin[fast] = m;
                    if ($realtime - t_dchg < tsu) setupviol++;
                    chk_hold = 1;
                end
            end
            ph0 = 0; t_fall = $realtime;
        end
    endtask
    reg [7:0] junk;
    task wr(input [15:0] ad, input [7:0] v); cyc(1, ad, v, junk); endtask
    task idle(input integer n); integer j; for (j = 0; j < n; j++) cyc(0, 16'h2000 + j, 0, junk); endtask
    task expect8(input [15:0] ad, input [7:0] want, input string what);
        reg [7:0] g; begin cyc(0, ad, 0, g);
            if (g !== want) begin errors++; if (errors < 25) $display("FAIL %s: $%04h got %02h want %02h fast=%0d t=%0t", what, ad, g, want, fast, $time); end end
    endtask
    task ptr(input [19:0] p); begin wr(16'hC0C0, p[7:0]); idle(1); wr(16'hC0C1, p[15:8]); idle(1); wr(16'hC0C2, {4'h0, p[19:16]}); idle(1); end endtask
    task expptr(input [19:0] p, input string what);
        begin expect8(16'hC0C0, p[7:0], what); expect8(16'hC0C1, p[15:8], what); expect8(16'hC0C2, {4'hF, p[19:16]}, what); end
    endtask
    task ck(input ok, input string what); if (ok !== 1'b1) begin errors++; $display("FAIL %s at %0t", what, $time); end endtask

    // ---------------------------------------------------------------- tests
    localparam [63:0] KEY = 64'h8E_27_D1_5B_3F_C4_72_A9;
    reg [7:0] shadow [0:1048575];
    reg [19:0] ads [0:299];
    reg [7:0] v, sv; reg [19:0] p; integer i, k, s, j, nxt, sz; reg found;
    reg [7:0] kb [0:7];
    reg [47:0] pats = 48'hFFCCAA553300;
    reg [15:0] others [0:7];

    task key; for (int q = 0; q < 8; q++) begin wr(16'hC0C0, 0); wr(16'hC0C3, kb[q]); end endtask
    task spi_tx(input [7:0] b); for (int q = 7; q >= 0; q--) begin wr(16'hC0C3, {7'b0, b[q]}); idle(3); cyc(0, 16'hC0C3, 0, junk); idle(3); end endtask
    task spi_rx(output [7:0] b); reg [7:0] r; for (int q = 7; q >= 0; q--) begin cyc(0, 16'hC0C3, 0, r); b[q] = r[0]; idle(3); end endtask

    task all_tests; begin
        // 1. after /RESET the registers are off until a $C4xx access
        reset_n = 0; idle(3); reset_n = 1; idle(2);
        expect8(16'hC0C0, 8'hzz, "registers off after reset");
        expect8(16'hC3FF, 8'hzz, "off"); expect8(16'hC0C2, 8'hzz, "still off after $C3xx");
        cyc(0, 16'hC400, 0, junk); expect8(16'hC400, 8'hzz, "slot ROM space not driven");
        // 2. Apple's register diagnostic
        for (i = 0; i < 6; i++) begin
            v = pats[47 - 8*i -: 8];
            wr(16'hC0C0, v); wr(16'hC0C1, v); wr(16'hC0C2, v);
            expect8(16'hC0C0, v, "diag low"); expect8(16'hC0C1, v, "diag mid"); expect8(16'hC0C2, v | 8'hF0, "diag high");
        end
        // each register loads alone
        ptr(20'h12345); wr(16'hC0C1, 8'hEE); expptr(20'h1EE45, "load mid only"); wr(16'hC0C2, 8'h07); expptr(20'h7EE45, "load high only");
        // 3. pointer rollover, and every carry
        ptr(20'hFFFFF); cyc(0, 16'hC0C3, 0, junk); expptr(20'h00000, "rollover");
        for (i = 0; i < 20; i++) begin p = (20'd1 << i) - 1; ptr(p); wr(16'hC0C3, i); expptr(p + 1, "carry"); end
        for (i = 0; i < 40; i++) begin p = $urandom; ptr(p); cyc(0, 16'hC0C3, 0, junk); expptr(p + 20'd1, "increment"); end
        // 4. DEC $C0C0: 65C02 (read, read, write) and NMOS (read, write old, write new)
        ptr(20'h45610); expect8(16'hC0C0, 8'h10, "DEC"); expect8(16'hC0C0, 8'h10, "DEC"); wr(16'hC0C0, 8'h0F); expptr(20'h4560F, "DEC 65C02");
        expect8(16'hC0C0, 8'h0F, "DEC"); wr(16'hC0C0, 8'h0F); wr(16'hC0C0, 8'h0E); expptr(20'h4560E, "DEC NMOS");
        // 5. RAM: random addresses, read back in another order; then runs across the awkward boundaries
        for (i = 0; i < 300; i++) begin ads[i] = $urandom; v = $urandom; shadow[ads[i]] = v; ptr(ads[i]); wr(16'hC0C3, v); end
        for (i = 0; i < 300; i++) begin k = (i * 7919 + 123) % 300; ptr(ads[k]); expect8(16'hC0C3, shadow[ads[k]], "ram"); end
        for (k = 0; k < 4; k++) begin
            p = (k == 0) ? 20'h0FFE0 : (k == 1) ? 20'h7FFE0 : (k == 2) ? 20'hFFFE0 : 20'h3FFE0;
            ptr(p); for (i = 0; i < 64; i++) begin shadow[p + 20'(i)] = i * 37 + k; wr(16'hC0C3, i * 37 + k); end   // back-to-back writes
            ptr(p); for (i = 0; i < 64; i++) expect8(16'hC0C3, shadow[(p + i) & 20'hFFFFF], "run");
        end
        // address uniqueness: same offset, all 1-bit-different addresses
        for (i = 0; i < 20; i++) begin ptr(20'd1 << i); wr(16'hC0C3, 8'h40 + i); shadow[20'd1 << i] = 8'h40 + i; end
        for (i = 0; i < 20; i++) begin ptr(20'd1 << i); expect8(16'hC0C3, 8'h40 + i, "address lines"); end
        // consecutive-cycle read, then write ($C0C3 indexed-store false read, across the chip boundary)
        ptr(20'h7FFFF); wr(16'hC0C3, 8'h11); wr(16'hC0C3, 8'h22); wr(16'hC0C3, 8'h33);
        ptr(20'h7FFFF); expect8(16'hC0C3, 8'h11, "RW pair"); wr(16'hC0C3, 8'h99); expect8(16'hC0C3, 8'h33, "RW pair next");
        ptr(20'h7FFFF); expect8(16'hC0C3, 8'h11, "RW pair kept"); expect8(16'hC0C3, 8'h99, "RW pair written");
        // 6. Apple's size test: $A5 at each 64K step from the top; the first that sticks gives the size
        found = 0;
        for (i = 15; i >= 0 && !found; i--) begin
            ptr({i[3:0], 16'h0}); cyc(0, 16'hC0C3, 0, sv); cyc(0, 16'hC0C0, 0, v); idle(1); wr(16'hC0C0, v - 8'd1);
            wr(16'hC0C3, 8'hA5); cyc(0, 16'hC0C0, 0, v); idle(1); wr(16'hC0C0, v - 8'd1); cyc(0, 16'hC0C3, 0, v);
            if (v === 8'hA5) begin found = 1; sz = (i + 1) * 64; end
            ptr({i[3:0], 16'h0}); wr(16'hC0C3, sv);
        end
        ck(found && sz == 1024, "size test = 1024K");
        // 7. nearby addresses: no response, pointer unchanged
        others[0] = 16'hC0B3; others[1] = 16'hC0D3; others[2] = 16'hC1C3; others[3] = 16'h00C3;
        others[4] = 16'hD0C3; others[5] = 16'h40C3; others[6] = 16'hC8C3; others[7] = 16'h80C3;
        ptr(20'h24680);
        for (i = 0; i < 8; i++) begin expect8(others[i], 8'hzz, "other address"); wr(others[i], 8'h5A); end
        for (i = 4; i < 16; i++) begin others[0] = 16'hC0C3 ^ (16'd1 << i); expect8(others[0], 8'hzz, "decode bit"); end
        expptr(20'h24680, "pointer after other addresses");
        expect8(16'hC0C8, 8'h80, "mirror $C0C8");
        // 8. clock: wrong 8th byte doesn't unlock; right key does; then the driver's sequence
        ptr(20'h31400); wr(16'hC0C3, 8'h77);
        for (k = 0; k < 8; k++) begin wr(16'hC0C0, 0); wr(16'hC0C3, k == 7 ? 8'h00 : kb[k]); end
        idle(1); ck(dbg0 === 0, "near-miss key stays locked");
        key; idle(1); ck(dbg0 === 1, "key unlocks");
        expect8(16'hC0C3, 8'b10110100, "signature"); ck(rtc.edges == 0 || fast, "SCLK quiet while deselected");
        idle(3); wr(16'hC0C3, 8'h41); idle(4);                      // select, DIO not driven: pull-down sends address 00
        spi_rx(v);
        for (k = 0; k < 7; k++) begin spi_rx(v); ck(v === rtc.regs[k], "clock burst read"); end
        wr(16'hC0C3, 8'h40); idle(4);
        wr(16'hC0C3, 8'h43); idle(3); spi_tx(8'h81); spi_tx(fast ? 8'h42 : 8'h17); wr(16'hC0C3, 8'h40); idle(4);
        ck(rtc.regs[1] === (fast ? 8'h42 : 8'h17), "clock register write");
        wr(16'hC0C3, 8'h80); idle(1); ck(dbg0 === 0 && rtc_cs_n === 1, "lock");
        ptr(20'h31400); expect8(16'hC0C3, kb[7] & 8'hFF, "8th key byte went to RAM, port writes didn't");
        // 9. resets: /RESET locks the clock port, turns the registers off, keeps the pointer; same for power reset
        for (k = 0; k < 2; k++) begin
            ptr(20'h5A500); key; idle(1); ck(dbg0 === 1, "unlock before reset");
            ptr(20'h5A5C3);
            if (k) pwr_rst_n = 0; else reset_n = 0;
            idle(2); pwr_rst_n = 1; reset_n = 1;
            ck(dbg0 === 0, "reset locks the clock port");
            wr(16'hC0C0, 8'h00); expect8(16'hC0C0, 8'hzz, "off after reset");
            wr(16'hC4FF, 0); expptr(20'h5A5C3, "pointer kept");
        end
        for (i = 0; i < 300; i += 7) if (ads[i] != 20'h5A500 && ads[i] != 20'h31400) begin ptr(ads[i]); expect8(16'hC0C3, shadow[ads[i]], "ram at the end"); end
    end endtask

    // replay: one "write address data" line per bus cycle; data zz on a read = the card must not drive it
    reg [1023:0] tname; integer tf, n_cyc = 0, n_card = 0, tw; reg [15:0] ta; reg [7:0] td;
    task replay; begin
        tf = $fopen(tname, "r"); ck(tf != 0, "open trace");
        reset_n = 0; idle(3); reset_n = 1; idle(2);
        while ($fscanf(tf, "%d %h %h", tw, ta, td) == 3) begin
            n_cyc++; if (ta[15:4] == 12'hC0C) n_card++;
            if (tw) wr(ta, td); else expect8(ta, td, "trace read");
        end
        ck(n_card > 500, "trace has card cycles"); ck(dbg0 === 0 && rtc_cs_n === 1, "clock port locked at the end");
        $display("trace: %0d bus cycles, %0d to the card, %0d mismatches", n_cyc, n_card, errors);
    end endtask

    initial begin
        for (k = 0; k < 8; k++) kb[k] = KEY[63 - 8*k -: 8];
        min_margin[0] = 1e9; min_margin[1] = 1e9;
        #20 ph0 = 0; t_fall = $realtime;
        if ($value$plusargs("trace=%s", tname)) replay;
        else for (int f = 0; f < 2; f++) begin fast = f; all_tests; end
        // 10. key matcher, exhaustive: every state x every byte, the state after found by which key tail unlocks
        if (!$test$plusargs("quick") && !$test$plusargs("trace")) for (s = 0; s < 8; s++) for (i = 0; i < 256; i++) begin
            nxt = (i == kb[s]) ? s + 1 : (i == kb[0]) ? 1 : 0;
            for (j = 0; j < ((nxt == 8) ? 1 : 8); j++) begin
                pwr_rst_n = 0; #20 pwr_rst_n = 1; wr(16'hC400, 0);
                for (k = 0; k < s; k++) wr(16'hC0C3, kb[k]);
                wr(16'hC0C3, i[7:0]);
                if (nxt < 8) for (k = j; k < 8; k++) wr(16'hC0C3, kb[k]);
                idle(1);
                if (dbg0 !== (nxt == 8 || j == nxt || j == 0)) begin errors++; if (errors < 25) $display("FAIL key: state %0d byte %02h tail %0d", s, i[7:0], j); end
            end
        end
        $display("read data valid before PH0 falls: %0.1f ns at 1 MHz, %0.1f ns at 4 MHz; held after it: %0.1f ns",
                 min_margin[0] + 40, min_margin[1] + 10, min_hold);
        $display("violations: SRAM %0d, bus setup %0d, bus hold %0d, card active in PH0 low %0d, DS3234 %0d, DIO fights %0d",
                 u5.viol + u6.viol, setupviol, holdviol, quiet, rtc.viol, rtc.fight);
        errors += u5.viol + u6.viol + setupviol + holdviol + quiet + rtc.viol + rtc.fight;
        if (errors == 0) $display("PASS"); else $display("FAILED with %0d errors", errors);
        $finish;
    end
endmodule

// 512K x 8 SRAM: data is X until every access time has passed; write pulse, data and address timing checked
module sram #(parameter real T_AA = 55, T_OE = 30, T_DW = 25, T_WP = 45)
             (input [18:0] a, inout [7:0] dq, input ce_n, oe_n, we_n);
    reg [7:0] mem [0:524287];
    integer viol = 0; real t_a = 0, t_w = 0, t_dq = 0, t_end = 0;
    initial for (int n = 0; n < 524288; n++) mem[n] = $urandom;      // real RAM powers up with something in it
    wire [18:0] a_ok; assign #(T_AA) a_ok = a;
    wire #(T_AA, 0) ce_ok = !ce_n;
    wire #(T_OE, 0) oe_ok = !oe_n;
    wire on = !ce_n && !oe_n && we_n;
    assign dq = on ? ((a_ok === a && ce_ok && oe_ok) ? mem[a] : 8'hxx) : 8'bz;
    wire wr = !ce_n && !we_n;
    task v(input string s); begin viol++; if (viol < 6) $display("SRAM %m: %s at %0t", s, $time); end endtask
    always @(dq) t_dq = $realtime;
    always @(a) begin t_a = $realtime; if (wr) v("address changed during a write"); if ($realtime == t_end && t_end > 0) v("no address hold"); end
    always @(posedge wr) begin t_w = $realtime; if ($realtime <= t_a) v("address setup"); end
    always @(negedge wr) if (t_w > 0) begin
        t_end = $realtime;
        if ($realtime - t_w < T_WP) v("tWP"); if ($realtime - t_dq < T_DW) v("tDW");
        if (^dq === 1'bx) v("write data X/Z"); else mem[a] = dq;
    end
endmodule

// DS3234 SPI model (mode 3: SCLK idles high when CS falls). Registers wrap at 32. Checks the datasheet
// timing that matters for this interface; DOUT changes tCDD = 80 ns after SCLK falls.
module ds3234(input cs_n, input sclk, inout dio);
    reg [7:0] regs [0:31];
    integer viol = 0, fight = 0, edges = 0, nread = 0;
    reg [7:0] sh, addr; integer nbit; reg addr_done, rmode, dout_en, dout;
    real t_fall = -1e9, t_rise = -1e9, t_csf = -1e9, t_csr = -1e9, t_d = 0;
    assign dio = dout_en ? dout : 1'bz;
    initial begin
        regs[0] = 8'h33; regs[1] = 8'h47; regs[2] = 8'h21; regs[3] = 8'h01;
        regs[4] = 8'h15; regs[5] = 8'h11; regs[6] = 8'h26; regs[7] = 8'h00;
        dout_en = 0; dout = 0;
    end
    always @(dio) begin t_d = $realtime; if (dio === 1'bx) begin fight++; if (fight <= 3) $display("DS3234: DIO contention at %0t", $time); end end
    task automatic v(input string s); begin viol++; if (viol <= 5) $display("DS3234 timing: %s at %0t", s, $time); end endtask
    always @(negedge cs_n) begin
        t_csf = $realtime; nbit = 0; addr_done = 0; rmode = 0; dout_en = 0;
        if (sclk !== 1'b1) v("SCLK not high at CS fall (mode 3)");
        if ($realtime - t_csr < 400) v("CS inactive time < 400 ns");
    end
    always @(posedge cs_n) begin t_csr = $realtime; dout_en = 0;
        if ($realtime - t_rise < 100) v("SCLK to CS hold < 100 ns"); end
    always @(negedge sclk) if (!cs_n) begin
        edges++; t_fall = $realtime;
        if ($realtime - t_csf < 400) v("CS to SCLK setup < 400 ns");
        if ($realtime - t_rise < 110) v("SCLK high time < 110 ns");
        if (addr_done && rmode) begin
            dout_en <= #80 1;
            dout <= #80 regs[addr[4:0]][7 - (nbit % 8)];
        end
    end else edges++;
    always @(posedge sclk) if (!cs_n) begin
        t_rise = $realtime;
        if ($realtime - t_fall < 110) v("SCLK low time < 110 ns");
        if (!rmode && $realtime - t_d < 30) v("DIN setup < 30 ns");
        if (!addr_done) begin
            sh = {sh[6:0], dio}; nbit++;
            if (nbit == 8) begin addr = sh; addr_done = 1; rmode = !sh[7]; addr[7] = 0; nbit = 0; end
        end else if (rmode) begin
            nbit++;
            if (nbit % 8 == 0) begin addr = addr + 1; nread++; end
        end else begin
            sh = {sh[6:0], dio}; nbit++;
            if (nbit % 8 == 0) begin regs[addr[4:0]] = sh; addr = addr + 1; end
        end
    end
    // DIN hold: DIO must not change within 30 ns after a rising edge while writing
    always @(dio) if (!cs_n && !rmode && t_rise > 0 && $realtime - t_rise < 30) v("DIN hold < 30 ns");
endmodule
