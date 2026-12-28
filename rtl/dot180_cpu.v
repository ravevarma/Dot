// ============================================================================
// dot180_cpu.v : RV32IM_Zicsr processor, machine and user mode, one instruction at a time.
// Provenance: written for this project (Dot-1, 27 Dec 2026), changed for DOT-180:
//   * A extension removed: no atomics are advertised, AMO opcodes are illegal instructions.
//   * every misaligned load or store traps (cause 4 or 6) before touching the bus.
//   * "insn" marks fetches so that the fabric can refuse to execute from registers.
//   * "wfi" tells the power unit that the CPU sleeps.
// Little endian. Traps: 0 misaligned jump, 1 fetch fault, 2 illegal, 3 ebreak, 4/6 misaligned,
// 5 load fault, 7 store fault, 8 ecall from U, 11 ecall from M. Interrupts: 7 timer, 11 external.
// mtvec direct or vectored. FENCE and FENCE.I are no-ops: there is one bus and no cache.
// Not present: C, A, F, PMP, debug triggers.
// ============================================================================
`default_nettype none
module dot180_cpu #(
    parameter [31:0] RESET_PC = 32'h0000_0000
)(
    input  wire        clk,
    input  wire        rst,          // synchronous, active high
    output reg         req,
    output reg         we,
    output reg  [31:0] addr,         // always word aligned (addr[1:0] = 0)
    output reg  [31:0] wdata,
    output reg  [3:0]  wstrb,        // which of the 4 bytes to write
    input  wire        ack,
    input  wire        err,          // valid with ack: nothing lives there
    input  wire [31:0] rdata,
    input  wire        irq_soft,     // from CLINT
    input  wire        irq_timer,    // from CLINT
    input  wire        irq_ext,      // from interrupt controller
    input  wire [63:0] mtime,        // wall clock, readable as the "time" CSR
    output wire        insn,         // this request is an instruction fetch
    output wire        wfi,          // sleeping in WFI
    output wire        irq_wake,     // an interrupt is pending AND enabled in mie: exactly what ends WFI
    output wire        retire        // pulses once per finished instruction
);
    // ---- states -----------------------------------------------------------
    localparam S_FETCH=0, S_FWAIT=1, S_DECODE=2, S_EXEC=3, S_MEM=4,
               S_MULDIV=6, S_WFI=7, S_TRAP=8, S_MDEND=9;
    reg [3:0] state;

    // ---- architectural state: what a programmer can see ---------------------
    reg [31:0] pc;
    reg [31:0] regs [0:31];
    reg [1:0]  priv;                              // 3 = Machine, 0 = User
    reg        ms_mie, ms_mpie;                   // mstatus: irq enable + saved copy
    reg [1:0]  ms_mpp;                            // mstatus: privilege before the trap
    reg        ms_tw;                             // mstatus: trap WFI in user mode
    reg [31:0] mtvec, mscratch, mepc, mcause, mtval, mcounteren;
    reg        mie_s, mie_t, mie_e;               // software / timer / external enables
    reg [63:0] mcycle, minstret; reg cy_full, ir_full, no_count;

    // ---- working registers ----------------------------------------------------
    reg [31:0] ir;                                // current instruction
    reg [31:0] a, b;                              // values of rs1 and rs2
    reg [31:0] ea;                                // effective address of load/store
    reg [31:0] trap_cause, trap_val;

    // ---- pull the instruction apart (fixed positions: RISC-V's best idea) -----
    wire [6:0] op  = ir[6:0];
    wire [4:0] rd  = ir[11:7];
    wire [2:0] f3  = ir[14:12];
    wire [4:0] rs1 = ir[19:15];
    wire [4:0] rs2 = ir[24:20];
    wire [6:0] f7  = ir[31:25];
    // Constants are scattered in the instruction so that the sign bit is ALWAYS
    // bit 31. That keeps the sign-extension wiring short and fast.
    wire [31:0] imm_i = {{20{ir[31]}}, ir[31:20]};
    wire [31:0] imm_s = {{20{ir[31]}}, ir[31:25], ir[11:7]};
    wire [31:0] imm_b = {{19{ir[31]}}, ir[31], ir[7], ir[30:25], ir[11:8], 1'b0};
    wire [31:0] imm_u = {ir[31:12], 12'b0};
    wire [31:0] imm_j = {{11{ir[31]}}, ir[31], ir[19:12], ir[20], ir[30:21], 1'b0};

    localparam OP_LUI=7'h37, OP_AUIPC=7'h17, OP_JAL=7'h6f, OP_JALR=7'h67,
               OP_BR=7'h63, OP_LOAD=7'h03, OP_STORE=7'h23, OP_IMM=7'h13,
               OP_REG=7'h33, OP_FENCE=7'h0f, OP_SYS=7'h73;

    // ---- ALU: one shared adder/subtractor, comparator and shifter --------------
    wire        is_reg = (op == OP_REG);
    reg  [31:0] y;                   // second ALU operand, chosen in S_DECODE
    // Subtract = add the inverse plus one. The 33rd bit tells us "a < y".
    wire [32:0] diff   = {1'b0, a} - {1'b0, y};
    wire        ltu    = diff[32];
    wire        lt     = (a[31] ^ y[31]) ? a[31] : diff[32];
    reg  [31:0] alu;
    always @* case (f3)
        3'd0: alu = (is_reg && ir[30]) ? diff[31:0] : a + y;
        3'd1: alu = a << y[4:0];
        3'd2: alu = {31'b0, lt};
        3'd3: alu = {31'b0, ltu};
        3'd4: alu = a ^ y;
        3'd5: alu = ir[30] ? $unsigned($signed(a) >>> y[4:0]) : a >> y[4:0];
        3'd6: alu = a | y;
        3'd7: alu = a & y;
    endcase
    wire alu_legal = is_reg ? (f7 == 7'h00 || (f7 == 7'h20 && (f3 == 0 || f3 == 5)))
                            : (f3 == 1 ? f7 == 7'h00 :
                               f3 == 5 ? (f7 == 7'h00 || f7 == 7'h20) : 1'b1);

    // ---- branches ---------------------------------------------------------------
    wire b_eq  = (a == b);
    wire b_ltu = (a < b);
    wire b_lt  = ($signed(a) < $signed(b));
    wire taken = (f3[2:1] == 2'b00) ? (b_eq ^ f3[0]) :
                 (f3[2:1] == 2'b10) ? (b_lt ^ f3[0]) : (b_ltu ^ f3[0]);
    wire [31:0] pc4     = pc + 32'd4;
    reg  [31:0] tgt;                 // pc + constant, added up in S_DECODE
    wire [31:0] br_tgt  = tgt;
    wire [31:0] jal_tgt = tgt;
    wire [31:0] jalr_s  = a + imm_i;
    wire [31:0] jalr_tgt= {jalr_s[31:1], 1'b0};

    // ---- load/store address, alignment, byte lanes --------------------------------
    wire [31:0] ls_addr = a + (op == OP_STORE ? imm_s : imm_i);
    wire misaligned = (f3[1:0] == 2'd1 && ls_addr[0]) || (f3[1:0] == 2'd2 && ls_addr[1:0] != 0);
    wire [3:0]  st_mask = (f3[1:0] == 0) ? 4'b0001 : (f3[1:0] == 1) ? 4'b0011 : 4'b1111;
    // Memory is 32 bits wide. A byte load reads the word, then picks its byte.
    wire [31:0] ld_sh = rdata >> {ea[1:0], 3'b000};
    reg  [31:0] ld_val;
    always @* case (f3)
        3'd0:    ld_val = {{24{ld_sh[7]}},  ld_sh[7:0]};    // LB  sign-extended
        3'd1:    ld_val = {{16{ld_sh[15]}}, ld_sh[15:0]};   // LH
        3'd4:    ld_val = {24'b0, ld_sh[7:0]};              // LBU zero-extended
        3'd5:    ld_val = {16'b0, ld_sh[15:0]};             // LHU
        default: ld_val = ld_sh;                            // LW
    endcase

    // ---- multiply / divide: school methods, one binary digit per clock -----------------
    // Multiply: if the lowest digit is 1 add the other number, then shift.
    // Divide:   bring down one digit, subtract the divisor if it fits.
    // Both work on positive numbers; the sign is fixed at the end.
    reg [63:0] acc;                 // mul: {partial, multiplier}  div: {remainder, quotient}
    reg [31:0] mdb;                 // multiplicand or divisor
    reg [5:0]  cnt;
    reg        neg_q, neg_r;
    wire       md_div  = f3[2];
    wire       a_sgn   = md_div ? !f3[0] : (f3 == 3'd1 || f3 == 3'd2);
    wire       b_sgn   = md_div ? !f3[0] : (f3 == 3'd1);
    wire       a_neg   = a_sgn && a[31];
    wire       b_neg   = b_sgn && b[31];
    wire [32:0] mul_sum = {1'b0, acc[63:32]} + (acc[0] ? {1'b0, mdb} : 33'd0);
    wire [32:0] div_try = acc[63:31] - {1'b0, mdb};
    // Sign repair, 32 bits per clock. Negating 64 bits = invert, add 1, and pass the carry from low to high half.
    reg         second_half;
    wire        flip   = md_div ? (f3[1] ? neg_r : neg_q) : neg_q;
    wire [31:0] fix_in = (md_div ? f3[1] : second_half) ? acc[63:32] : acc[31:0];
    reg         fix_c;
    wire [32:0] fix_out = flip ? {1'b0, ~fix_in} + {32'd0, (second_half ? fix_c : 1'b1)} : {1'b0, fix_in};
    wire        md_high = !md_div && f3 != 3'd0;        // MULH*: the low half goes first, only for its carry

    // ---- control registers (CSRs) -----------------------------------------------------
    wire [11:0] csr = ir[31:20];
    wire [31:0] mstatus = {10'b0, ms_tw, 8'b0, ms_mpp, 3'b0, ms_mpie, 3'b0, ms_mie, 3'b0};
    wire [31:0] mip     = {20'b0, irq_ext, 3'b0, irq_timer, 3'b0, irq_soft, 3'b0};
    wire [31:0] mie     = {20'b0, mie_e,   3'b0, mie_t,     3'b0, mie_s,    3'b0};
    reg  [31:0] csr_r, csr_rq;       // csr_rq, ill_q: decided in S_DECODE, used in S_EXEC
    reg         csr_ok, ill_q;
    always @* begin
        csr_ok = 1'b1;
        case (csr)
            12'h300: csr_r = mstatus;
            12'h301: csr_r = 32'h4010_1100;            // misa: RV32, I M U
            12'h304: csr_r = mie;
            12'h305: csr_r = mtvec;
            12'h306: csr_r = mcounteren;
            12'h310: csr_r = 32'd0;                    // mstatush
            12'h320: csr_r = 32'd0;                    // mcountinhibit (never stops)
            12'h340: csr_r = mscratch;
            12'h341: csr_r = mepc;
            12'h342: csr_r = mcause;
            12'h343: csr_r = mtval;
            12'h344: csr_r = mip;
            12'hB00: csr_r = mcycle[31:0];
            12'hB80: csr_r = mcycle[63:32];
            12'hB02: csr_r = minstret[31:0];
            12'hB82: csr_r = minstret[63:32];
            12'hC00: csr_r = mcycle[31:0];
            12'hC80: csr_r = mcycle[63:32];
            12'hC01: csr_r = mtime[31:0];
            12'hC81: csr_r = mtime[63:32];
            12'hC02: csr_r = minstret[31:0];
            12'hC82: csr_r = minstret[63:32];
            12'hF11, 12'hF12, 12'hF13, 12'hF14, 12'hF15: csr_r = 32'd0; // vendor, arch, impl, hart 0
            default: begin csr_r = 32'd0; csr_ok = 1'b0; end
        endcase
        // csr[9:8] encodes the lowest privilege allowed; csr[11:10]=3 is read-only.
        if (priv < csr[9:8]) csr_ok = 1'b0;
        if (priv == 0 && csr[11:8] == 4'hC && !mcounteren[csr[4:0]]) csr_ok = 1'b0;
        if (csr[11:10] == 2'b11 && csr_wr) csr_ok = 1'b0;
    end
    wire [31:0] csr_src = f3[2] ? {27'b0, rs1} : a;
    wire        csr_wr  = (f3[1:0] == 2'd1) || (rs1 != 0);
    wire [31:0] csr_w   = (f3[1:0] == 2'd1) ? csr_src :
                          (f3[1:0] == 2'd2) ? (csr_rq | csr_src) : (csr_rq & ~csr_src);

    // ---- interrupts: pending AND enabled AND globally allowed ----------------------------
    // User mode can always be interrupted, otherwise a program could freeze the machine.
    wire [2:0] irq_act = {irq_ext & mie_e, irq_soft & mie_s, irq_timer & mie_t};
    wire       irq_any = |irq_act;
    assign     irq_wake = irq_any;           // the power unit must use the same condition (review finding R2-03)
    wire       irq_go  = irq_any && (ms_mie || priv != 2'd3);
    wire [3:0] irq_num = irq_act[2] ? 4'd11 : irq_act[1] ? 4'd3 : 4'd7;

    // ---- register write port -------------------------------------------------------------
    // One write per instruction. x0 is hard-wired to zero, so it is never written.
    reg         rf_we;
    reg  [31:0] rf_d;
    // The write is delayed by one clock. That cuts the longest path in two (register -> ALU -> register file) and
    // costs nothing: the next instruction reads its registers at least three clocks later.
    reg         wb_we; reg [4:0] wb_rd; reg [31:0] wb_d;
    always @(posedge clk) begin wb_we <= rf_we && rd != 0 && !rst; wb_rd <= rd; wb_d <= rf_d; end
    always @(posedge clk) if (wb_we) regs[wb_rd] <= wb_d;
    // Silicon wakes up with RANDOM register contents (an FPGA does not), so x0 is forced
    // to zero where it is READ, in S_DECODE, instead of trusting a start-up value.

    // "Is this instruction legal?" depends only on the instruction bits and the privilege, so it is settled early.
    reg ex_illegal;
    always @* begin
        ex_illegal = 1'b0;
        case (op)
            OP_LUI, OP_AUIPC, OP_JAL: ;
            OP_JALR:  ex_illegal = (f3 != 0);
            OP_BR:    ex_illegal = (f3[2:1] == 2'b01);
            OP_LOAD:  ex_illegal = (f3 == 3 || f3 >= 6);
            OP_STORE: ex_illegal = (f3 >= 3);
            OP_IMM:   ex_illegal = !alu_legal;
            OP_REG:   ex_illegal = (f7 != 7'h01) && !alu_legal;
            OP_FENCE: ex_illegal = (f3 > 1);
            OP_SYS:   if (f3 == 0) ex_illegal = !(ir == 32'h0000_0073 || ir == 32'h0010_0073 ||
                                        (ir == 32'h3020_0073 && priv == 3) || (ir == 32'h1050_0073 && (priv == 3 || !ms_tw)));
                      else ex_illegal = (f3 == 4) || !csr_ok;
            default:  ex_illegal = 1'b1;
        endcase
    end
    always @(posedge clk) begin ill_q <= ex_illegal; csr_rq <= csr_r; end
    // Which value is written, and when. Pure logic: it follows the state machine below.
    always @* begin
        rf_we = 1'b0; rf_d = alu;
        case (state)
        S_EXEC: if (!ill_q) case (op)
            OP_LUI:   begin rf_we = 1; rf_d = imm_u; end
            OP_AUIPC: begin rf_we = 1; rf_d = tgt; end
            OP_JAL:   begin rf_we = !jal_tgt[1];  rf_d = pc4; end
            OP_JALR:  begin rf_we = !jalr_tgt[1]; rf_d = pc4; end
            OP_IMM:   rf_we = 1;
            OP_REG:   rf_we = (f7 != 7'h01);
            OP_SYS:   begin rf_we = (f3 != 0); rf_d = csr_rq; end
            default:  ;
        endcase
        S_MEM:   if (ack && !err && !we) begin
                     rf_we = 1;
                     rf_d  = ld_val;
                 end
        S_MDEND: begin rf_we = !md_high || second_half; rf_d = fix_out[31:0]; end
        default: ;
        endcase
    end

    // ---- "instruction finished" pulse (for the instret counter) -----------------------------
    reg done;
    assign retire = done;
    assign insn   = (state == S_FWAIT);
    assign wfi    = (state == S_WFI);

    // ==== the state machine ===================================================================
    always @(posedge clk) begin
        // 64-bit counters in two halves without a 64-bit carry chain: a flag remembers "the low half is all ones", so
        // both halves change in the same clock and software can never see one half old and one half new
        // (review finding R2-05). A CSR write to either half replaces that clock's count.
        mcycle[31:0] <= mcycle[31:0] + 32'd1;
        cy_full      <= (mcycle[31:0] == 32'hFFFF_FFFE);
        if (cy_full) mcycle[63:32] <= mcycle[63:32] + 32'd1;
        done <= 1'b0; no_count <= 1'b0;
        if (done && !no_count) begin
            minstret[31:0] <= minstret[31:0] + 32'd1;
            ir_full        <= (minstret[31:0] == 32'hFFFF_FFFE);
            if (ir_full) minstret[63:32] <= minstret[63:32] + 32'd1;
        end

        case (state)
        // ---- ask for the next instruction, unless an interrupt wants in first
        S_FETCH: if (irq_go) begin
                trap_cause <= {1'b1, 27'b0, irq_num};
                trap_val   <= 32'd0;
                state      <= S_TRAP;
            end else begin
                req <= 1; we <= 0; addr <= pc; wstrb <= 4'hf;
                state <= S_FWAIT;
            end
        S_FWAIT: if (ack) begin
                req <= 0;
                ir  <= rdata;
                state <= S_DECODE;
                if (err) begin trap_cause <= 1; trap_val <= pc; state <= S_TRAP; end
            end

        S_DECODE: begin
                a <= (rs1 == 0) ? 32'd0 : regs[rs1];
                b <= (rs2 == 0) ? 32'd0 : regs[rs2];
                y <= !is_reg ? imm_i : (rs2 == 0) ? 32'd0 : regs[rs2];
                tgt <= pc + (op == OP_BR ? imm_b : op == OP_JAL ? imm_j : imm_u);
                state <= S_EXEC;
            end

        S_EXEC: begin
                // Default: finished, move on to the next instruction.
                pc    <= pc4;
                state <= S_FETCH;
                done  <= 1'b1;
                if (ill_q) begin
                    trap_cause <= 2; trap_val <= ir;
                    pc <= pc; done <= 0; state <= S_TRAP;
                end else case (op)
                OP_JAL, OP_JALR, OP_BR: begin
                    if (op == OP_JAL)  pc <= jal_tgt;
                    if (op == OP_JALR) pc <= jalr_tgt;
                    if (op == OP_BR && taken) pc <= br_tgt;
                    // Targets must be 4-byte aligned (we have no compressed instructions).
                    if ((op == OP_JAL  && jal_tgt[1]) || (op == OP_JALR && jalr_tgt[1]) ||
                        (op == OP_BR && taken && br_tgt[1])) begin
                        trap_cause <= 0;
                        trap_val   <= op == OP_JAL ? jal_tgt : op == OP_JALR ? jalr_tgt : br_tgt;
                        pc <= pc; done <= 0; state <= S_TRAP;
                    end
                end
                OP_LOAD, OP_STORE: begin
                    ea <= ls_addr;
                    if (misaligned) begin
                        // 4 = load misaligned, 6 = store/AMO misaligned.
                        trap_cause <= (op == OP_LOAD) ? 4 : 6;
                        trap_val   <= ls_addr;
                        pc <= pc; done <= 0; state <= S_TRAP;
                    end else begin
                        req   <= 1;
                        we    <= (op == OP_STORE);
                        addr  <= {ls_addr[31:2], 2'b00};
                        // Slide the bytes to their lanes.
                        wdata <= b << {ls_addr[1:0], 3'b000};
                        wstrb <= (op == OP_STORE || f3[1:0] != 0) ? (st_mask << ls_addr[1:0]) : (4'b0001 << ls_addr[1:0]);
                        pc <= pc; done <= 0; state <= S_MEM;
                    end
                end
                OP_REG: if (f7 == 7'h01) begin
                    acc   <= {32'b0, a_neg ? -a : a};
                    mdb   <= b_neg ? -b : b;
                    // Dividing by zero must give quotient -1, so do not negate then.
                    neg_q <= (a_neg ^ b_neg) && !(md_div && b == 0);
                    neg_r <= a_neg;
                    cnt   <= 6'd32;
                    pc <= pc; done <= 0; state <= S_MULDIV;
                end
                OP_SYS: if (f3 != 0) begin
                    if (csr_wr) case (csr)
                        12'h300: begin
                            ms_mie <= csr_w[3]; ms_mpie <= csr_w[7]; ms_tw <= csr_w[21];
                            // Only 3 (M) and 0 (U) exist; ignore anything else.
                            if (csr_w[12:11] == 3 || csr_w[12:11] == 0) ms_mpp <= csr_w[12:11];
                        end
                        12'h304: begin mie_s <= csr_w[3]; mie_t <= csr_w[7]; mie_e <= csr_w[11]; end
                        12'h305: mtvec      <= {csr_w[31:2], 1'b0, csr_w[0]};
                        12'h306: mcounteren <= csr_w;
                        12'h340: mscratch   <= csr_w;
                        12'h341: mepc       <= {csr_w[31:2], 2'b00};
                        12'h342: mcause     <= csr_w;
                        12'h343: mtval      <= csr_w;
                        12'hB00: begin mcycle <= {mcycle[63:32], csr_w}; cy_full <= &csr_w; end
                        12'hB80: begin mcycle <= {csr_w, mcycle[31:0]};  cy_full <= cy_full; end
                        // The writing instruction finishes like any other (retire pulses, R2-04) but does not count itself.
                        12'hB02: begin minstret[31:0]  <= csr_w; ir_full <= &csr_w; no_count <= 1; end
                        12'hB82: begin minstret[63:32] <= csr_w; no_count <= 1; end
                        default: ;
                    endcase
                end else case (csr)
                    12'h000: begin                       // ECALL: a system call
                        trap_cause <= priv == 3 ? 11 : 8; trap_val <= 0;
                        pc <= pc; done <= 0; state <= S_TRAP;
                    end
                    12'h001: begin                       // EBREAK: debugger breakpoint
                        trap_cause <= 3; trap_val <= pc;
                        pc <= pc; done <= 0; state <= S_TRAP;
                    end
                    12'h302: begin                       // MRET: undo a trap
                        pc      <= mepc;
                        priv    <= ms_mpp;
                        ms_mie  <= ms_mpie;
                        ms_mpie <= 1'b1;
                        ms_mpp  <= 2'd0;
                    end
                    default: state <= S_WFI;             // WFI: sleep
                endcase
                default: ;
                endcase
            end

        // ---- load / store: wait for memory
        S_MEM: if (ack) begin
                req   <= 0;
                state <= S_FETCH;
                pc    <= pc4;
                done  <= 1'b1;
                if (err) begin
                    trap_cause <= (op == OP_LOAD) ? 5 : 7; trap_val <= ea;
                    pc <= pc; done <= 0; state <= S_TRAP;
                end
            end
        S_MULDIV: begin
                if (!md_div)          acc <= {mul_sum, acc[31:1]};
                else if (div_try[32]) acc <= {acc[62:0], 1'b0};                 // does not fit
                else                  acc <= {div_try[31:0], acc[30:0], 1'b1};  // fits
                cnt <= cnt - 1;
                if (cnt == 1) state <= S_MDEND;
            end
        S_MDEND: begin
                fix_c <= fix_out[32];
                if (md_high && !second_half) second_half <= 1;
                else begin second_half <= 0; pc <= pc4; done <= 1; state <= S_FETCH; end
            end

        // ---- sleep until ANY enabled interrupt is pending (even if globally masked)
        S_WFI: if (irq_any) state <= S_FETCH;

        // ---- enter the trap handler: save where we were, then jump
        S_TRAP: begin
                mepc    <= pc;
                mcause  <= trap_cause;
                mtval   <= trap_val;
                ms_mpp  <= priv;
                ms_mpie <= ms_mie;
                ms_mie  <= 1'b0;         // no nested interrupts until software allows it
                priv    <= 2'd3;
                // Vectored mode (mtvec bit 0): each interrupt gets its own entry point.
                pc      <= {mtvec[31:2], 2'b00} +
                           ((mtvec[0] && trap_cause[31]) ? {26'b0, trap_cause[3:0], 2'b00} : 32'd0);
                state   <= S_FETCH;
            end
        default: state <= S_FETCH;
        endcase

        if (rst) begin
            state <= S_FETCH; req <= 0; we <= 0; pc <= RESET_PC; priv <= 2'd3;
            ms_mie <= 0; ms_mpie <= 0; ms_mpp <= 0; ms_tw <= 0;
            mie_s <= 0; mie_t <= 0; mie_e <= 0; mtvec <= 0; mcounteren <= 0;
            mcause <= 0; mcycle <= 0; minstret <= 0; cy_full <= 0; ir_full <= 0; no_count <= 0; second_half <= 0; done <= 0;
        end
    end
endmodule
`default_nettype wire
