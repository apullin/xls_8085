# Makefile for new8085 - HP pipelined 8085 core
# Synthesis comparison between HP and FSM cores

YOSYS ?= yosys
NEXTPNR_ICE40 ?= nextpnr-ice40
ICEPACK ?= icepack
ICETIME ?= icetime

# Source files
HP_CORE = src/j8085_cpu.v src/j8085_alu.v src/j8085_decode.v
FSM_CORE = ref/i8085_cpu.v ref/i8085_decode.v ref/i8085_core_parity_opt.v

# Default: show both stats
all: stats

# Stats comparison (no P&R, just synthesis for LUT count)
stats: stats_hp stats_fsm

stats_hp:
	@echo "=== j8085 HP (Pipelined) Core ==="
	$(YOSYS) -p "read_verilog -sv $(HP_CORE); synth_ice40 -top j8085_cpu; stat" 2>&1 | grep -E "(LUT4|DFF|Estimated|cells)"

stats_fsm:
	@echo "=== i8085 FSM (Original) Core ==="
	$(YOSYS) -p "read_verilog -sv $(FSM_CORE); synth_ice40 -top i8085_cpu; stat" 2>&1 | grep -E "(LUT4|DFF|Estimated|cells)"

# Full synthesis with JSON output
json_hp: hp_core.json
json_fsm: fsm_core.json

hp_core.json: $(HP_CORE)
	$(YOSYS) -p "read_verilog -sv $(HP_CORE); synth_ice40 -json $@ -top j8085_cpu"

fsm_core.json: $(FSM_CORE)
	$(YOSYS) -p "read_verilog -sv $(FSM_CORE); synth_ice40 -json $@ -top i8085_cpu"

# Place and route for Fmax (UP5K target)
hp_up5k.asc: hp_core.json
	$(NEXTPNR_ICE40) --up5k --package sg48 --freq 25 --json $< --asc $@ --pcf-allow-unconstrained

fsm_up5k.asc: fsm_core.json
	$(NEXTPNR_ICE40) --up5k --package sg48 --freq 25 --json $< --asc $@ --pcf-allow-unconstrained

# Timing analysis
fmax: hp_up5k.asc fsm_up5k.asc
	@echo "=== HP Core Fmax ==="
	$(ICETIME) -d up5k $< 2>&1 | grep -E "MHz"
	@echo "=== FSM Core Fmax ==="
	$(ICETIME) -d up5k fsm_up5k.asc 2>&1 | grep -E "MHz"

# Verification
test:
	cd verify && make all

clean:
	rm -f *.json *.asc *.bin
	cd verify && make clean

.PHONY: all stats stats_hp stats_fsm json_hp json_fsm fmax test clean
