# Makefile for new8085 verification
# Compares j8085 (HP pipelined core) against i8085 (original FSM core)

IVERILOG ?= iverilog
VVP ?= vvp

# Source files
HP_CORE = ../src/j8085_cpu.v ../src/j8085_alu.v ../src/j8085_decode.v
REF_CORE = ../ref/i8085_cpu.v ../ref/i8085_decode.v ../ref/i8085_core_parity_opt.v
SIM = j8085_mem_sim.v

# Default: run both testbenches
all: test_hp test_ref

# Test j8085 (HP pipelined core)
test_hp: j8085_tb.vvp
	$(VVP) $<

j8085_tb.vvp: j8085_tb.v $(HP_CORE) $(SIM)
	$(IVERILOG) -g2012 -o $@ $^

# Test original i8085 (FSM core) - cycle count comparison
test_ref: i8085_compare_tb.vvp
	$(VVP) $<

i8085_compare_tb.vvp: i8085_compare_tb.v $(REF_CORE) $(SIM)
	$(IVERILOG) -g2012 -o $@ $^

# Run both and compare
compare: test_hp test_ref
	@echo ""
	@echo "=== Comparison Complete ==="
	@echo "Check cycle counts above to see HP speedup"

# ════════════════════════════════════════════════════════════════════
# Real software benchmarks (bubble sort, division, binary search, etc.)
# ════════════════════════════════════════════════════════════════════

# Benchmark HP core
bench_hp: benchmark_tb.vvp
	$(VVP) $<

benchmark_tb.vvp: benchmark_tb.v $(HP_CORE) $(SIM)
	$(IVERILOG) -g2012 -o $@ $^

# Benchmark FSM core
bench_ref: benchmark_fsm_tb.vvp
	$(VVP) $<

benchmark_fsm_tb.vvp: benchmark_fsm_tb.v $(REF_CORE) $(SIM)
	$(IVERILOG) -g2012 -o $@ $^

# Run both benchmarks
bench: bench_hp bench_ref
	@echo ""
	@echo "=== Benchmark Comparison Complete ==="
	@echo "Compare cycle counts above to see realistic HP speedup"

clean:
	rm -f *.vvp *.vcd

.PHONY: all test_hp test_ref compare bench_hp bench_ref bench clean
