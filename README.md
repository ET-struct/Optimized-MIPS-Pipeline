### Optimized 5-Stage MIPS Pipeline (Hardware Data Forwarding)

**Group Members:** Ethan Tungpalan, Joshua Navarrete, David Calvillo

---

#### Design Scope and Assumptions
* **In scope:** Architectural optimization of our baseline 32-bit, 5-stage pipelined MIPS processor (IF, ID, EX, MEM, WB) by integrating a **Data Forwarding (Bypass) Unit** in the Execute stage (`EX/MEM` and `MEM/WB` forwarding) and a **WB-to-ID bypass** inside the Register File. This optimization is derived from our Dynamic Scheduling literature review (Tomasulo's Common Data Bus concept and Patterson & Hennessy, Chapter 4) to eliminate software-inserted `NOP` stalls caused by Read-After-Write (RAW) data hazards.
* **Out of scope:** Load-Use Hazard Detection Unit (automatic 1-cycle stall for an `lw` immediately followed by a dependent instruction), branch prediction/flushing, cache hierarchy, exception handling, and FPGA board synthesis.
* **Assumptions:**
  * 32-bit instruction and data paths with a 32-entry register file (`REG[0:31]`), where `$zero` (`REG[0]`) is hardwired to `32'd0` and `REG[10:31]` are initialized to `0`.
  * Word-addressed 256 × 32-bit instruction and data memories (`pc + 1`), initialized via `$readmemb` from `instr.mem` and `data.mem`.
  * 10 ns clock period (`5 ns` half-period) with active-high synchronous reset (`rst`).
  * All 11 manual `NOP` instructions (`32'h80000000`) from the baseline program are removed from `instr.mem`, leaving 7 back-to-back instructions.
* **Limitations:**
  * Supports `ADD`, `SUB`, `AND`, `OR`, `SLT`, `LW`, `SW`, and `BEQ`.
  * While `EX/MEM` and `MEM/WB` forwarding resolve all R-type RAW hazards and 2-cycle-separated loads, an immediate back-to-back load-use dependency (e.g., `lw $1` directly followed by `add $2, $1, $3`) still requires a 1-cycle stall unit.

---

#### Requirements
| ID | Requirement | Verification Method |
| ------ | ------ | ------ |
| REQ-01 | **Register Source Latching:** `idExLatch` shall latch and pass the 5-bit `rs` field (`if_id_instr[25:21]`) from ID to EX alongside `rt` and `rd`. | Waveform inspection of `id_ex_instr_bits_25_21` / `instr_2521`. |
| REQ-02 | **EX/MEM & MEM/WB Forwarding:** `forwarding_unit` shall detect RAW hazards and drive `forward_a` and `forward_b` (`2'b10` for EX/MEM priority, `2'b01` for MEM/WB, `2'b00` for none), while never forwarding writes to `$zero` (`5'd0`). | Waveform inspection of `fwd0` control lines and ALU inputs (`alu_in_a`, `forward_b_data`). |
| REQ-03 | **WB-to-ID Bypass:** `regfile` shall bypass `writedata` directly to `A_readdata1` or `B_readdata2` when WB writes to a register being read in ID during the same clock cycle. | Cycle-by-cycle verification of Cycle 5 (`lw $1` WB → `add $1, $1, $2` ID). |
| REQ-04 | **Functional Equivalence:** The optimized pipeline executing the 7-instruction NOP-free program shall produce the exact same final register state (`REG[1] = 0x0000000C`, `REG[2] = 0x2`, `REG[3] = 0x3`) as the 24-word NOP-padded baseline. | End-to-end Vivado simulation (`FullMIPSPipelineTB.v`). |
| REQ-05 | **Performance Gain:** Removing manual NOPs via hardware forwarding shall measurably reduce total execution cycles and effective CPI compared to the baseline pipeline. | Before-vs-after cycle count comparison in Vivado waveforms. |

---

#### Architecture
The optimized pipeline routes `rs` (`[25:21]`) through `ID/EX` and feeds destination register numbers and `RegWrite` flags from `EX/MEM` and `MEM/WB` back into `forwarding_unit` inside the Execute stage. Two 3-to-1 multiplexers intercept the ALU operands **before** the `ALUSrc` (`top_mux`) multiplexer so `lw`/`sw` address calculations remain intact while `sw` also receives forwarded store data.

```text
[IF: fetch] -> (IF/ID) -> [ID: decode] -> (ID/EX) -> [EX: execute] -> (EX/MEM) -> [MEM: MEMORY] -> (MEM/WB) -> [WB: wb_mux]
     ^                         ^                           ^  ^          |             |                           |
     |                         |                           |  +--(Fwd: EX/MEM, 2'b10)--+                           |
     |                         |                           +-----(Fwd: MEM/WB, 2'b01)------------------------------+
     |                         +---------------------(WB-to-ID Bypass & RegWrite)----------------------------------+
     +-----------------------------------------------(PCSrc, ex_mem_adder_out)---------+
```

##### Timing and Waveform Diagrams

**Baseline Pipeline (24 Words with Manual NOPs — 22 Cycles)**
![Baseline Full MIPS Pipeline](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/images/FullMIPSPipeline.png)

**Optimized Pipeline (7 Back-to-Back Instructions — 11 Cycles)**
![Optimized Full MIPS Pipeline](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/images/optMIPSpipeline.png)

**Execute Stage Forwarding Detail (`forward_a`, `forward_b`, `alu_in_a`, `forward_b_data`)**
![Optimized Execute Stage](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/images/optEXECUTEstage.png)

---

#### Implementation
##### Source Code
*(Bolded files were added or modified for this optimization.)*

| Stage | Files |
| ------ | ------ |
| **Top-Level** | **[OptimizedMIPSPipeline.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/OptimizedMIPSPipeline.v)** *(wired `id_ex_instr_bits_25_21` and `MEM/WB` forwarding ports)* |
| **IF** | [fetch.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/IF%20Stage/fetch.v), [pc.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/IF%20Stage/pc.v), [mux.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/IF%20Stage/mux.v), [incrementer.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/IF%20Stage/incrementer.v), [instrMem.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/IF%20Stage/instrMem.v), [ifIdLatch.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/IF%20Stage/ifIdLatch.v) |
| **ID** | **[decode.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Decode%20Stage/decode.v)**, [control.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Decode%20Stage/control.v), **[regfile.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Decode%20Stage/regfile.v)**, [signExtend.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Decode%20Stage/signExtend.v), **[idExLatch.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Decode%20Stage/idExLatch.v)** |
| **EX** | **[execute.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/execute.v)**, **[forwarding_unit.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/forwarding_stage.v)** *(new)*, [adder.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/adder.v), [alu.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/alu.v), [alu_control.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/alu_control.v), [top_mux.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/top_mux.v), [bottom_mux.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/bottom_mux.v), [ex_mem.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Execute%20Stage/ex_mem.v) |
| **MEM/WB** | [MEMORY.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Memory%20and%20Writeback%20Stages/MEMORY.v), [data_memory.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Memory%20and%20Writeback%20Stages/data_memory.v), [mem_wb.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Memory%20and%20Writeback%20Stages/mem_wb.v), [AND.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Memory%20and%20Writeback%20Stages/AND.v), [wb_mux.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/Memory%20and%20Writeback%20Stages/wb_mux.v) |
| **Test / Init** | [OptimizedMIPSPipelineTB.v](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/OptimizedMIPSPipelineTB.v), **[instr.mem](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/instr.mem)** *(NOPs removed)*, [data.mem](https://github.com/ET-struct/Optimized-MIPS-Pipeline/blob/main/data.mem) |

##### Key Optimization Details
* **Forwarding Priority (`forwarding_unit.v`):** Evaluates `EX/MEM` before `MEM/WB` (`if ... else if ...`) so double data hazards always receive the most recent value, and explicitly blocks forwarding when `rd == 5'd0` to preserve `$zero`.
* **Mux Placement (`execute.v`):** Places the 3-to-1 `forward_b` multiplexer upstream of `top_mux` (`ALUSrc`) and routes `forward_b_data` to both `top_mux.b` and `ex_mem3.readdat2`, preventing forwarding from overriding sign-extended immediate offsets during `lw`/`sw`.
* **WB-to-ID Bypass & Clean Initialization (`regfile.v`):** Adds combinational read-bypass logic (`else if (regwrite && (rd == rs/rt))`) so an instruction in ID reads the fresh WB value in the same cycle, and initializes `REG[0:31]` to `0` before preset values to eliminate `XXXXXXXX` states in waveforms.

---

#### Verification
Verified via behavioral simulation in **Xilinx Vivado 2022.2 (`xsim`)** using `FullMIPSPipelineTB.v` on the 7 back-to-back test instructions:
1. `lw $1, 1($0)`
2. `lw $2, 2($0)`
3. `lw $3, 3($0)`
4. `add $1, $1, $2`
5. `add $1, $1, $3`
6. `add $1, $1, $1`
7. `add $1, $1, $0`

##### Performance Comparison (Baseline vs. Optimized)
| Metric | Baseline (Software NOPs) | Optimized (Data Forwarding) | Improvement |
| ------ | ------ | ------ | ------ |
| **Useful Instructions** | 7 (`3 lw`, `4 add`) | 7 (`3 lw`, `4 add`) | — |
| **Manual NOPs Required** | 11 between instructions (24 total words) | 0 (7 total words) | **100% eliminated** |
| **Cycles to Final Writeback** | 22 cycles (after reset) | 11 cycles (after reset) | **2.0× speedup** |
| **Effective CPI (7 useful instr.)** | 3.14 | 1.57 | **50% lower CPI** |
| **Final `REG[1:3]` Output** | `0x0000000C`, `0x2`, `0x3` | `0x0000000C`, `0x2`, `0x3` | **100% identical** |

##### Functional Test Results
| Test Case | Hazard / Path Tested | Expected Behavior | Observed Result | Status |
| ------ | ------ | ------ | ------ | ------ |
| TC-01 — WB-to-ID Bypass | `lw $1` (WB) → `add $1, $1, $2` (ID) | `regfile` forwards `1` directly to `A_readdata1` during Cycle 5. | `alu_in_a = 0x00000001` in Cycle 6. | Pass |
| TC-02 — MEM/WB Forward | `lw $2` (WB) → `add $1, $1, $2` (EX) | `forward_b = 2'b01` selects `wb_write_data` (`2`); ALU outputs `3`. | `forward_b` pulsed `1`; `alu_result_out = 0x00000003`. | Pass |
| TC-03 — EX/MEM + MEM/WB | `add $1` (MEM) & `lw $3` (WB) → `add $1, $1, $3` (EX) | `forward_a = 2'b10` (`3`), `forward_b = 2'b01` (`3`); ALU outputs `6`. | `forward_a = 2`, `forward_b = 1`; `alu_result_out = 0x00000006`. | Pass |
| TC-04 — Dual EX/MEM Forward | `add $1` (MEM) → `add $1, $1, $1` (EX) | `forward_a = 2'b10` (`6`), `forward_b = 2'b10` (`6`); ALU outputs `12` (`0xC`). | Both pulsed `2`; `alu_result_out = 0x0000000c`. | Pass |
| TC-05 — `$zero` Guard & Drain | `add $1, $1, $0` (EX) & trailing NOPs | `forward_a = 2'b10`, `forward_b = 2'b00`; `REG[0] = 0`, `REG[1] = 0x0000000C`. | `REG[0] = 00000000`; `REG[1] = 0000000c`; no unintended writes. | Pass |

---

#### Reproduction Instructions (Vivado 2022.2)
1. Open or create the RTL project in **Vivado 2022.2** and add `FullMIPSPipeline.v`, `Execute-Stage/forwarding_unit.v`, and all stage `.v` files under **Design Sources**.
2. Add `FullMIPSPipelineTB.v` under **Simulation Sources** and set it as the simulation top module.
3. Ensure the updated 7-line `instr.mem` (no NOPs, no text header) and `data.mem` are configured in the simulation path matching the `$readmemb` calls in `instrMem.v` and `data_memory.v`.
4. Click **Run Simulation → Run Behavioral Simulation**.
5. Add `uut -> e1 -> fwd0 -> forward_a`, `forward_b`, `alu_in_a`, `forward_b_data`, `alu_result_out`, and `uut -> d1 -> rf0 -> REG[0:31]` to the waveform window, restart, and run for `180 ns`.

---

#### Repository Organization
```text
.
├── README.md
├── FullMIPSPipeline.v
├── FullMIPSPipelineTB.v
├── instr.mem
├── data.mem
├── images/
│   ├── FullMIPSPipeline.png
│   ├── optMIPSpipeline.png
│   └── optEXECUTEstage.png
├── IF-Stage/
│   ├── fetch.v
│   ├── pc.v
│   ├── mux.v
│   ├── incrementer.v
│   ├── instrMem.v
│   └── ifIdLatch.v
├── Decode-Stage/
│   ├── decode.v
│   ├── control.v
│   ├── regfile.v
│   ├── signExtend.v
│   └── idExLatch.v
├── Execute-Stage/
│   ├── execute.v
│   ├── forwarding_unit.v
│   ├── adder.v
│   ├── alu.v
│   ├── alu_control.v
│   ├── top_mux.v
│   ├── bottom_mux.v
│   └── ex_mem.v
└── Memory-and-Writeback-Stage/
    ├── MEMORY.v
    ├── data_memory.v
    ├── mem_wb.v
    ├── AND.v
    └── wb_mux.v
```

---

#### Known Issues and Future Improvements
* **Load-Use Data Hazards:** While forwarding resolves ALU-to-ALU and 2-cycle-separated load hazards, an `lw` immediately followed by a dependent instruction still requires a 1-cycle stall. Adding a **Hazard Detection Unit** (to freeze `PC` and `IF/ID` while inserting a bubble into `ID/EX`) is the next logical hardware upgrade.
* **Control Hazards:** `BEQ` resolves in the MEM stage without branch prediction or pipeline flushing. Adding static/dynamic branch prediction and IF/ID/EX flush logic would eliminate branch penalties.
* **Addressing & ISA Expansion:** The pipeline uses word-addressed increments (`+1`) without a shift-left-2 before the branch adder to match `instr.mem`/`data.mem`. Future work includes converting to standard MIPS byte addressing (`+4`, `addr[9:2]`) and adding immediate/jump instructions (`ADDI`, `ANDI`, `ORI`, `J`).
