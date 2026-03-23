# Makefile - CPU core tests and benchmarks
#
# Usage:
#   make test          # Run all tests (n8085 + i8085 + benchmarks)
#   make test-m8085    # m8085 smoke tests
#   make test-m8085-compare # m8085 differential ISA/undoc compare vs i8085 expectations
#   make test-n8085    # n8085 pipelined core unit tests (66 tests)
#   make test-i8085    # i8085 FSM core unit tests (62 tests)
#   make bench         # Software benchmarks on both cores
#   make bench-m8085   # Benchmarks on m8085 only
#   make bench-n8085   # Benchmarks on n8085 only
#   make bench-i8085   # Benchmarks on i8085 only
#   make bench-summary # Per-benchmark and overall speedup (FSM / n8085)
#   make bench-summary-m8085 # Per-benchmark and overall speedup (FSM / m8085)
#   make synth-m8085   # Synthesize m8085 core wrapper for UP5K, report Fmax/LUTs
#   make synth-n8085   # Synthesize n8085 core wrapper for UP5K, report Fmax/LUTs
#   make synth-i8085   # Synthesize i8085 core wrapper for UP5K, report Fmax/LUTs
#   make synth-summary # Compare n8085 vs i8085 core Fmax/LUTs
#   make perf-summary  # Combine benchmark cycle ratio and measured core Fmax
#   make perf-summary-m8085 # Combine m8085 cycle ratio and measured core Fmax
#   make clean         # Remove build artifacts

IVERILOG ?= iverilog
VVP ?= vvp
IVFLAGS := -g2012
YOSYS ?= yosys
NEXTPNR_ICE40 ?= nextpnr-ice40
SYNTH_ICE40_FLAGS ?=
NEXTPNR_FLAGS ?=

BUILD := build/test
SYNTH_BUILD := build/synth
SYNTH_DEVICE ?= up5k
SYNTH_PACKAGE ?= sg48
SYNTH_SEED ?= 1

# Source files
N8085_CORE := n8085/n8085_cpu.v n8085/n8085_alu.v n8085/n8085_decode.v
M8085_CORE := m8085/m8085_cpu.v m8085/m8085_alu.v m8085/m8085_decode.v \
	i8085/i8085_core_parity_opt.v i8085/i8085_decode.v
I8085_CORE := i8085/i8085_cpu.v i8085/i8085_core_parity_opt.v i8085/i8085_decode.v
MEM_SIM    := n8085/n8085_mem_sim.v
M8085_SYNTH_CORE := $(M8085_CORE) m8085/m8085_synth_top.v
N8085_SYNTH_CORE := $(N8085_CORE) n8085/n8085_synth_top.v
I8085_SYNTH_CORE := $(I8085_CORE) i8085/i8085_synth_top.v
M8085_SYNTH_DIR := $(SYNTH_BUILD)/m8085
N8085_SYNTH_DIR := $(SYNTH_BUILD)/n8085
I8085_SYNTH_DIR := $(SYNTH_BUILD)/i8085

.PHONY: test test-m8085 test-m8085-compare test-n8085 test-i8085 test-j8085 bench bench-m8085 bench-n8085 \
	bench-i8085 bench-j8085 bench-summary bench-summary-m8085 synth-m8085 synth-n8085 \
	synth-i8085 synth-j8085 synth-summary perf-summary perf-summary-m8085 clean

$(BUILD):
	@mkdir -p $@

$(M8085_SYNTH_DIR) $(N8085_SYNTH_DIR) $(I8085_SYNTH_DIR):
	@mkdir -p $@

# ── Unit tests ─────────────────────────────────────────────

test: test-n8085 test-i8085 bench

$(BUILD)/m8085_test: m8085/m8085_tb.v $(M8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

test-m8085: $(BUILD)/m8085_test
	@echo "=== m8085 smoke tests ==="
	@$(VVP) $< | tail -4

$(BUILD)/m8085_compare_test: n8085/i8085_compare_tb.v $(M8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -DUSE_M8085_COMPARE -o $@ $^

test-m8085-compare: $(BUILD)/m8085_compare_test
	@echo "=== m8085 ISA/undoc compare ==="
	@$(VVP) $< | tail -3

$(BUILD)/n8085_test: n8085/n8085_tb.v $(N8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

$(BUILD)/i8085_test: n8085/i8085_compare_tb.v $(I8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

test-n8085: $(BUILD)/n8085_test
	@echo "=== n8085 pipelined core ==="
	@$(VVP) $< | tail -5

test-j8085: test-n8085

test-i8085: $(BUILD)/i8085_test
	@echo "=== i8085 FSM core ==="
	@$(VVP) $< | tail -3

# ── Benchmarks ─────────────────────────────────────────────

bench: bench-n8085 bench-i8085

$(BUILD)/bench_m8085: test/benchmark_m8085_tb.v $(M8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

$(BUILD)/bench_n8085: test/benchmark_tb.v $(N8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

$(BUILD)/bench_i8085: test/benchmark_fsm_tb.v $(I8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

bench-m8085: $(BUILD)/bench_m8085
	@echo "=== m8085 benchmarks ==="
	@$(VVP) $<

bench-n8085: $(BUILD)/bench_n8085
	@echo "=== n8085 benchmarks ==="
	@$(VVP) $<

bench-j8085: bench-n8085

bench-i8085: $(BUILD)/bench_i8085
	@echo "=== i8085 benchmarks ==="
	@$(VVP) $<

bench-summary: $(BUILD)/bench_n8085 $(BUILD)/bench_i8085 | $(BUILD)
	@$(VVP) $(BUILD)/bench_n8085 > $(BUILD)/bench_n8085.log
	@$(VVP) $(BUILD)/bench_i8085 > $(BUILD)/bench_i8085.log
	@awk '\
		FILENAME ~ /bench_n8085\.log$$/ && /Cycles:/ { n[++nn] = $$2; ntot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { i[++ni] = $$2; itot += $$2; next } \
		END { \
			name[1] = "Bubble Sort"; \
			name[2] = "Division"; \
			name[3] = "Linear Search"; \
			name[4] = "Memory Copy"; \
			name[5] = "Fibonacci"; \
			print "=== Relative Speedup (FSM / n8085) ==="; \
			for (k = 1; k <= nn && k <= ni; k++) { \
				speedup = i[k] / n[k]; \
				savings = (1 - (n[k] / i[k])) * 100; \
				printf("  %-14s %.3fx (%0.1f%% fewer cycles)\n", name[k] ":", speedup, savings); \
			} \
			if (nn > 0 && ni > 0) { \
				speedup = itot / ntot; \
				savings = (1 - (ntot / itot)) * 100; \
				printf("  %-14s %.3fx (%0.1f%% fewer cycles)\n", "Overall:", speedup, savings); \
			} \
		}' $(BUILD)/bench_n8085.log $(BUILD)/bench_i8085.log

bench-summary-m8085: $(BUILD)/bench_m8085 $(BUILD)/bench_i8085 | $(BUILD)
	@$(VVP) $(BUILD)/bench_m8085 > $(BUILD)/bench_m8085.log
	@$(VVP) $(BUILD)/bench_i8085 > $(BUILD)/bench_i8085.log
	@awk '\
		FILENAME ~ /bench_m8085\.log$$/ && /Cycles:/ { m[++mn] = $$2; mtot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { i[++ni] = $$2; itot += $$2; next } \
		END { \
			name[1] = "Bubble Sort"; \
			name[2] = "Division"; \
			name[3] = "Linear Search"; \
			name[4] = "Memory Copy"; \
			name[5] = "Fibonacci"; \
			print "=== Relative Speedup (FSM / m8085) ==="; \
			for (k = 1; k <= mn && k <= ni; k++) { \
				speedup = i[k] / m[k]; \
				savings = (1 - (m[k] / i[k])) * 100; \
				printf("  %-14s %.3fx (%0.1f%% fewer cycles)\n", name[k] ":", speedup, savings); \
			} \
			if (mn > 0 && ni > 0) { \
				speedup = itot / mtot; \
				savings = (1 - (mtot / itot)) * 100; \
				printf("  %-14s %.3fx (%0.1f%% fewer cycles)\n", "Overall:", speedup, savings); \
			} \
		}' $(BUILD)/bench_m8085.log $(BUILD)/bench_i8085.log

# ── Core Synthesis / Fmax ──────────────────────────────────

synth-m8085: $(M8085_SYNTH_DIR)/timing.txt

synth-n8085: $(N8085_SYNTH_DIR)/timing.txt

synth-j8085: synth-n8085

synth-i8085: $(I8085_SYNTH_DIR)/timing.txt

$(M8085_SYNTH_DIR)/synth.json: $(M8085_SYNTH_CORE) | $(M8085_SYNTH_DIR)
	@echo "=== m8085 core: Synthesizing ==="
	@$(YOSYS) -q -p 'read_verilog -sv $^; synth_ice40 $(SYNTH_ICE40_FLAGS) -top m8085_synth_top -json $@' 2>&1 | tee $(M8085_SYNTH_DIR)/synth.log

$(M8085_SYNTH_DIR)/timing.txt: $(M8085_SYNTH_DIR)/synth.json
	@echo "=== m8085 core: Place & Route (seed $(SYNTH_SEED)) ==="
	@$(NEXTPNR_ICE40) --$(SYNTH_DEVICE) --package $(SYNTH_PACKAGE) --json $< --seed $(SYNTH_SEED) \
		$(NEXTPNR_FLAGS) --asc $(M8085_SYNTH_DIR)/design.asc 2>&1 | tee $(M8085_SYNTH_DIR)/pnr.log
	@awk '\
		/ICESTORM_LC:/ && $$3 ~ /^[0-9]+\/$$/ && $$4 ~ /^[0-9]+$$/ { lc = $$3 $$4 } \
		/Max frequency for clock/ { for (k = 1; k <= NF; k++) if ($$k == "MHz") mhz = $$(k-1) } \
		END { \
			if (lc != "") print "ICESTORM_LC " lc; \
			if (mhz != "") print "MAX_FREQUENCY_MHZ " mhz; \
		}' $(M8085_SYNTH_DIR)/pnr.log > $@
	@echo "SEED $(SYNTH_SEED)" >> $@

$(N8085_SYNTH_DIR)/synth.json: $(N8085_SYNTH_CORE) | $(N8085_SYNTH_DIR)
	@echo "=== n8085 core: Synthesizing ==="
	@$(YOSYS) -q -p 'read_verilog -sv $^; synth_ice40 $(SYNTH_ICE40_FLAGS) -top n8085_synth_top -json $@' 2>&1 | tee $(N8085_SYNTH_DIR)/synth.log

$(N8085_SYNTH_DIR)/timing.txt: $(N8085_SYNTH_DIR)/synth.json
	@echo "=== n8085 core: Place & Route (seed $(SYNTH_SEED)) ==="
	@$(NEXTPNR_ICE40) --$(SYNTH_DEVICE) --package $(SYNTH_PACKAGE) --json $< --seed $(SYNTH_SEED) \
		$(NEXTPNR_FLAGS) --asc $(N8085_SYNTH_DIR)/design.asc 2>&1 | tee $(N8085_SYNTH_DIR)/pnr.log
	@awk '\
		/ICESTORM_LC:/ && $$3 ~ /^[0-9]+\/$$/ && $$4 ~ /^[0-9]+$$/ { lc = $$3 $$4 } \
		/Max frequency for clock/ { for (k = 1; k <= NF; k++) if ($$k == "MHz") mhz = $$(k-1) } \
		END { \
			if (lc != "") print "ICESTORM_LC " lc; \
			if (mhz != "") print "MAX_FREQUENCY_MHZ " mhz; \
		}' $(N8085_SYNTH_DIR)/pnr.log > $@
	@echo "SEED $(SYNTH_SEED)" >> $@

$(I8085_SYNTH_DIR)/synth.json: $(I8085_SYNTH_CORE) | $(I8085_SYNTH_DIR)
	@echo "=== i8085 core: Synthesizing ==="
	@$(YOSYS) -q -p 'read_verilog -sv $^; synth_ice40 $(SYNTH_ICE40_FLAGS) -top i8085_synth_top -json $@' 2>&1 | tee $(I8085_SYNTH_DIR)/synth.log

$(I8085_SYNTH_DIR)/timing.txt: $(I8085_SYNTH_DIR)/synth.json
	@echo "=== i8085 core: Place & Route (seed $(SYNTH_SEED)) ==="
	@$(NEXTPNR_ICE40) --$(SYNTH_DEVICE) --package $(SYNTH_PACKAGE) --json $< --seed $(SYNTH_SEED) \
		$(NEXTPNR_FLAGS) --asc $(I8085_SYNTH_DIR)/design.asc 2>&1 | tee $(I8085_SYNTH_DIR)/pnr.log
	@awk '\
		/ICESTORM_LC:/ && $$3 ~ /^[0-9]+\/$$/ && $$4 ~ /^[0-9]+$$/ { lc = $$3 $$4 } \
		/Max frequency for clock/ { for (k = 1; k <= NF; k++) if ($$k == "MHz") mhz = $$(k-1) } \
		END { \
			if (lc != "") print "ICESTORM_LC " lc; \
			if (mhz != "") print "MAX_FREQUENCY_MHZ " mhz; \
		}' $(I8085_SYNTH_DIR)/pnr.log > $@
	@echo "SEED $(SYNTH_SEED)" >> $@

synth-summary: synth-m8085 synth-n8085 synth-i8085
	@awk '\
		FILENAME ~ /\/m8085\/timing\.txt$$/ { core = "m8085" } \
		FILENAME ~ /\/n8085\/timing\.txt$$/ { core = "n8085" } \
		FILENAME ~ /\/i8085\/timing\.txt$$/ { core = "i8085" } \
		/^ICESTORM_LC / { lc[core] = $$2 } \
		/^MAX_FREQUENCY_MHZ / { mhz[core] = $$2 } \
		END { \
			print "=== Core Fmax Summary (UP5K) ==="; \
			printf("  m8085: %s LUT4, %s MHz\n", lc["m8085"], mhz["m8085"]); \
			printf("  n8085: %s LUT4, %s MHz\n", lc["n8085"], mhz["n8085"]); \
			printf("  i8085: %s LUT4, %s MHz\n", lc["i8085"], mhz["i8085"]); \
			if (mhz["m8085"] != "" && mhz["i8085"] != "") \
				printf("  Fmax ratio (m8085 / i8085): %.3fx\n", mhz["m8085"] / mhz["i8085"]); \
			if (mhz["n8085"] != "" && mhz["i8085"] != "") \
				printf("  Fmax ratio (n8085 / i8085): %.3fx\n", mhz["n8085"] / mhz["i8085"]); \
		}' $(M8085_SYNTH_DIR)/timing.txt $(N8085_SYNTH_DIR)/timing.txt $(I8085_SYNTH_DIR)/timing.txt

perf-summary: bench-summary synth-summary
	@awk '\
		FILENAME ~ /bench_n8085\.log$$/ && /Cycles:/ { ntot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { itot += $$2; next } \
		FILENAME ~ /\/n8085\/timing\.txt$$/ && /^MAX_FREQUENCY_MHZ / { nfreq = $$2 } \
		FILENAME ~ /\/i8085\/timing\.txt$$/ && /^MAX_FREQUENCY_MHZ / { ifreq = $$2 } \
		END { \
			if (ntot > 0 && itot > 0 && nfreq > 0 && ifreq > 0) { \
				cycle_speedup = itot / ntot; \
				fmax_ratio = nfreq / ifreq; \
				effective = cycle_speedup * fmax_ratio; \
				print "=== Projected Throughput Summary ==="; \
				printf("  Cycle ratio (FSM / n8085): %.3fx\n", cycle_speedup); \
				printf("  Fmax ratio (n8085 / i8085): %.3fx\n", fmax_ratio); \
				printf("  Combined ratio at measured Fmax: %.3fx\n", effective); \
			} \
		}' $(BUILD)/bench_n8085.log $(BUILD)/bench_i8085.log $(N8085_SYNTH_DIR)/timing.txt $(I8085_SYNTH_DIR)/timing.txt

perf-summary-m8085: bench-summary-m8085 synth-m8085 synth-i8085
	@awk '\
		FILENAME ~ /bench_m8085\.log$$/ && /Cycles:/ { mtot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { itot += $$2; next } \
		FILENAME ~ /\/m8085\/timing\.txt$$/ && /^MAX_FREQUENCY_MHZ / { mfreq = $$2 } \
		FILENAME ~ /\/i8085\/timing\.txt$$/ && /^MAX_FREQUENCY_MHZ / { ifreq = $$2 } \
		END { \
			if (mtot > 0 && itot > 0 && mfreq > 0 && ifreq > 0) { \
				cycle_speedup = itot / mtot; \
				fmax_ratio = mfreq / ifreq; \
				effective = cycle_speedup * fmax_ratio; \
				print "=== Projected Throughput Summary ==="; \
				printf("  Cycle ratio (FSM / m8085): %.3fx\n", cycle_speedup); \
				printf("  Fmax ratio (m8085 / i8085): %.3fx\n", fmax_ratio); \
				printf("  Combined ratio at measured Fmax: %.3fx\n", effective); \
			} \
		}' $(BUILD)/bench_m8085.log $(BUILD)/bench_i8085.log $(M8085_SYNTH_DIR)/timing.txt $(I8085_SYNTH_DIR)/timing.txt

# ── Clean ──────────────────────────────────────────────────

clean:
	rm -rf $(BUILD) $(SYNTH_BUILD)
