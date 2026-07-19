# Makefile - CPU core tests and benchmarks
#
# Usage:
#   make test          # Run all three cores' tests and benchmarks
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
#   make synth-m8085   # Fresh m8085 UP5K place/route, report Fmax/logic cells
#   make synth-n8085   # Fresh n8085 UP5K place/route, report Fmax/logic cells
#   make synth-i8085   # Fresh i8085 UP5K place/route, report Fmax/logic cells
#   make synth-summary # Compare all three routed UP5K cores
#   make perf-summary  # Combine benchmark cycle ratio and measured core Fmax
#   make perf-summary-m8085 # Combine m8085 cycle ratio and measured core Fmax
#   make clean         # Remove build artifacts

IVERILOG ?= iverilog
VVP ?= vvp
IVFLAGS := -g2012
YOSYS ?= yosys
NEXTPNR_ICE40 ?= nextpnr-ice40

BUILD := build/test
SYNTH_BUILD := build/synth
SYNTH_SEED ?= 1
SYNTH_FREQ_MHZ ?= 50

# Source files
N8085_CORE := n8085/n8085_cpu.v n8085/n8085_alu.v n8085/n8085_decode.v
M8085_CORE := m8085/m8085_cpu.v m8085/m8085_alu.v m8085/m8085_decode.v \
	i8085/i8085_core_parity_opt.v i8085/i8085_decode.v
I8085_CORE := i8085/i8085_cpu.v i8085/i8085_core_parity_opt.v i8085/i8085_decode.v
MEM_SIM    := n8085/n8085_mem_sim.v
.PHONY: test test-m8085 test-m8085-compare test-n8085 test-i8085 test-j8085 bench bench-m8085 bench-n8085 \
	bench-i8085 bench-j8085 bench-summary bench-summary-m8085 synth-m8085 synth-n8085 \
	synth-i8085 synth-j8085 synth-summary perf-summary perf-summary-m8085 clean

$(BUILD):
	@mkdir -p $@

# ── Unit tests ─────────────────────────────────────────────

test: test-m8085 test-m8085-compare test-n8085 test-i8085 bench

$(BUILD)/m8085_test: m8085/m8085_tb.v $(M8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

test-m8085: $(BUILD)/m8085_test
	@echo "=== m8085 smoke tests ==="
	@$(VVP) $< > $(BUILD)/m8085_test.log
	@tail -4 $(BUILD)/m8085_test.log
	@grep -Fq "16 PASS, 0 FAIL" $(BUILD)/m8085_test.log

$(BUILD)/m8085_compare_test: n8085/i8085_compare_tb.v $(M8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -DUSE_M8085_COMPARE -o $@ $^

test-m8085-compare: $(BUILD)/m8085_compare_test
	@echo "=== m8085 ISA/undoc compare ==="
	@$(VVP) $< > $(BUILD)/m8085_compare_test.log
	@tail -3 $(BUILD)/m8085_compare_test.log
	@grep -Fq "m8085: 62 PASS, 0 FAIL" $(BUILD)/m8085_compare_test.log

$(BUILD)/n8085_test: n8085/n8085_tb.v $(N8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

$(BUILD)/i8085_test: n8085/i8085_compare_tb.v $(I8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

test-n8085: $(BUILD)/n8085_test
	@echo "=== n8085 pipelined core ==="
	@$(VVP) $< > $(BUILD)/n8085_test.log
	@tail -5 $(BUILD)/n8085_test.log
	@grep -Fq "Results: 66 PASS, 0 FAIL" $(BUILD)/n8085_test.log

test-j8085: test-n8085

test-i8085: $(BUILD)/i8085_test
	@echo "=== i8085 FSM core ==="
	@$(VVP) $< > $(BUILD)/i8085_test.log
	@tail -3 $(BUILD)/i8085_test.log
	@grep -Fq "Old i8085: 62 PASS, 0 FAIL" $(BUILD)/i8085_test.log

# ── Benchmarks ─────────────────────────────────────────────

bench: bench-m8085 bench-n8085 bench-i8085

$(BUILD)/bench_m8085: test/benchmark_m8085_tb.v $(M8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

$(BUILD)/bench_n8085: test/benchmark_tb.v $(N8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

$(BUILD)/bench_i8085: test/benchmark_fsm_tb.v $(I8085_CORE) $(MEM_SIM) | $(BUILD)
	@$(IVERILOG) $(IVFLAGS) -o $@ $^

bench-m8085: $(BUILD)/bench_m8085
	@echo "=== m8085 benchmarks ==="
	@$(VVP) $< > $(BUILD)/bench_m8085.log
	@cat $(BUILD)/bench_m8085.log
	@test "$$(grep -Fc 'Result: PASS' $(BUILD)/bench_m8085.log)" -eq 5
	@! grep -Fq 'Result: FAIL' $(BUILD)/bench_m8085.log

bench-n8085: $(BUILD)/bench_n8085
	@echo "=== n8085 benchmarks ==="
	@$(VVP) $< > $(BUILD)/bench_n8085.log
	@cat $(BUILD)/bench_n8085.log
	@test "$$(grep -Fc 'Result: PASS' $(BUILD)/bench_n8085.log)" -eq 5
	@! grep -Fq 'Result: FAIL' $(BUILD)/bench_n8085.log

bench-j8085: bench-n8085

bench-i8085: $(BUILD)/bench_i8085
	@echo "=== i8085 benchmarks ==="
	@$(VVP) $< > $(BUILD)/bench_i8085.log
	@cat $(BUILD)/bench_i8085.log
	@test "$$(grep -Fc 'Result: PASS' $(BUILD)/bench_i8085.log)" -eq 5
	@! grep -Fq 'Result: FAIL' $(BUILD)/bench_i8085.log

bench-summary: bench-n8085 bench-i8085
	@awk '\
		FILENAME ~ /bench_n8085\.log$$/ && /Cycles:/ { n[++nn] = $$2; ntot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { i[++ni] = $$2; itot += $$2; next } \
		END { \
			if (nn != 5 || ni != 5) { \
				print "error: expected five benchmark results per core" > "/dev/stderr"; \
				exit 1; \
			} \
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

bench-summary-m8085: bench-m8085 bench-i8085
	@awk '\
		FILENAME ~ /bench_m8085\.log$$/ && /Cycles:/ { m[++mn] = $$2; mtot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { i[++ni] = $$2; itot += $$2; next } \
		END { \
			if (mn != 5 || ni != 5) { \
				print "error: expected five benchmark results per core" > "/dev/stderr"; \
				exit 1; \
			} \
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

synth-m8085:
	@SYNTH_BUILD=$(SYNTH_BUILD)/multitarget YOSYS=$(YOSYS) NEXTPNR_ICE40=$(NEXTPNR_ICE40) \
		scripts/synth/run_nextpnr.sh ice40 m8085 $(SYNTH_SEED) $(SYNTH_FREQ_MHZ)

synth-n8085:
	@SYNTH_BUILD=$(SYNTH_BUILD)/multitarget YOSYS=$(YOSYS) NEXTPNR_ICE40=$(NEXTPNR_ICE40) \
		scripts/synth/run_nextpnr.sh ice40 n8085 $(SYNTH_SEED) $(SYNTH_FREQ_MHZ)

synth-j8085: synth-n8085

synth-i8085:
	@SYNTH_BUILD=$(SYNTH_BUILD)/multitarget YOSYS=$(YOSYS) NEXTPNR_ICE40=$(NEXTPNR_ICE40) \
		scripts/synth/run_nextpnr.sh ice40 i8085 $(SYNTH_SEED) $(SYNTH_FREQ_MHZ)

SYNTH_FREQ_TAG = $(subst .,p,$(SYNTH_FREQ_MHZ))
M8085_SYNTH_SUMMARY = $(SYNTH_BUILD)/multitarget/ice40/m8085/seed-$(SYNTH_SEED)/target-$(SYNTH_FREQ_TAG)mhz/summary.tsv
N8085_SYNTH_SUMMARY = $(SYNTH_BUILD)/multitarget/ice40/n8085/seed-$(SYNTH_SEED)/target-$(SYNTH_FREQ_TAG)mhz/summary.tsv
I8085_SYNTH_SUMMARY = $(SYNTH_BUILD)/multitarget/ice40/i8085/seed-$(SYNTH_SEED)/target-$(SYNTH_FREQ_TAG)mhz/summary.tsv

synth-summary: synth-m8085 synth-n8085 synth-i8085
	@awk -F '\t' '\
		FILENAME ~ /\/m8085\// { core = "m8085" } \
		FILENAME ~ /\/n8085\// { core = "n8085" } \
		FILENAME ~ /\/i8085\// { core = "i8085" } \
		$$1 == "AREA_USED" { lc[core] = $$2 } \
		$$1 == "FMAX_MHZ" { mhz[core] = $$2 } \
		END { \
			if (lc["m8085"] == "" || lc["n8085"] == "" || lc["i8085"] == "" || \
			    mhz["m8085"] == "" || mhz["n8085"] == "" || mhz["i8085"] == "") { \
				print "error: incomplete synthesis summary" > "/dev/stderr"; \
				exit 1; \
			} \
			print "=== Core Fmax Summary (UP5K) ==="; \
			printf("  m8085: %s logic cells, %s MHz\n", lc["m8085"], mhz["m8085"]); \
			printf("  n8085: %s logic cells, %s MHz\n", lc["n8085"], mhz["n8085"]); \
			printf("  i8085: %s logic cells, %s MHz\n", lc["i8085"], mhz["i8085"]); \
			if (mhz["m8085"] != "" && mhz["i8085"] != "") \
				printf("  Fmax ratio (m8085 / i8085): %.3fx\n", mhz["m8085"] / mhz["i8085"]); \
			if (mhz["n8085"] != "" && mhz["i8085"] != "") \
				printf("  Fmax ratio (n8085 / i8085): %.3fx\n", mhz["n8085"] / mhz["i8085"]); \
		}' $(M8085_SYNTH_SUMMARY) $(N8085_SYNTH_SUMMARY) $(I8085_SYNTH_SUMMARY)

perf-summary: bench-summary synth-summary
	@awk '\
		FILENAME ~ /bench_n8085\.log$$/ && /Cycles:/ { ntot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { itot += $$2; next } \
		FILENAME ~ /\/n8085\/seed-/ && $$1 == "FMAX_MHZ" { nfreq = $$2 } \
		FILENAME ~ /\/i8085\/seed-/ && $$1 == "FMAX_MHZ" { ifreq = $$2 } \
		END { \
			if (ntot > 0 && itot > 0 && nfreq > 0 && ifreq > 0) { \
				cycle_speedup = itot / ntot; \
				fmax_ratio = nfreq / ifreq; \
				effective = cycle_speedup * fmax_ratio; \
				print "=== Projected Throughput Summary ==="; \
				printf("  Cycle ratio (FSM / n8085): %.3fx\n", cycle_speedup); \
				printf("  Fmax ratio (n8085 / i8085): %.3fx\n", fmax_ratio); \
				printf("  Combined ratio at measured Fmax: %.3fx\n", effective); \
			} else { \
				print "error: incomplete n8085 performance inputs" > "/dev/stderr"; \
				exit 1; \
			} \
		}' $(BUILD)/bench_n8085.log $(BUILD)/bench_i8085.log $(N8085_SYNTH_SUMMARY) $(I8085_SYNTH_SUMMARY)

perf-summary-m8085: bench-summary-m8085 synth-m8085 synth-i8085
	@awk '\
		FILENAME ~ /bench_m8085\.log$$/ && /Cycles:/ { mtot += $$2; next } \
		FILENAME ~ /bench_i8085\.log$$/ && /Cycles:/ { itot += $$2; next } \
		FILENAME ~ /\/m8085\/seed-/ && $$1 == "FMAX_MHZ" { mfreq = $$2 } \
		FILENAME ~ /\/i8085\/seed-/ && $$1 == "FMAX_MHZ" { ifreq = $$2 } \
		END { \
			if (mtot > 0 && itot > 0 && mfreq > 0 && ifreq > 0) { \
				cycle_speedup = itot / mtot; \
				fmax_ratio = mfreq / ifreq; \
				effective = cycle_speedup * fmax_ratio; \
				print "=== Projected Throughput Summary ==="; \
				printf("  Cycle ratio (FSM / m8085): %.3fx\n", cycle_speedup); \
				printf("  Fmax ratio (m8085 / i8085): %.3fx\n", fmax_ratio); \
				printf("  Combined ratio at measured Fmax: %.3fx\n", effective); \
			} else { \
				print "error: incomplete m8085 performance inputs" > "/dev/stderr"; \
				exit 1; \
			} \
		}' $(BUILD)/bench_m8085.log $(BUILD)/bench_i8085.log $(M8085_SYNTH_SUMMARY) $(I8085_SYNTH_SUMMARY)

# ── Clean ──────────────────────────────────────────────────

clean:
	rm -rf $(BUILD) $(SYNTH_BUILD)
