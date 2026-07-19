# Out-of-context synthesis and place/route for CPU core comparisons.
#
# Usage:
#   vivado -mode batch -nolog -nojournal -source vivado_ooc.tcl \
#     -tclargs <i8085|n8085|m8085> [period_ns] [part]

set core   [lindex $argv 0]
set period [lindex $argv 1]
set part   [lindex $argv 2]
set git_rev [lindex $argv 3]
set rtl_hash [lindex $argv 4]

if {$core eq ""}   { set core m8085 }
if {$period eq ""} { set period 4.0 }
if {$part eq ""}   { set part xck26-sfvc784-2LV-c }
if {$git_rev eq ""} { set git_rev unknown }
if {$rtl_hash eq ""} { set rtl_hash unknown }

set here [file dirname [file normalize [info script]]]
set root [file normalize $here/../..]
set safe_part [string map {- _ / _} $part]
set safe_period [string map {. p} $period]
set outdir $root/build/synth/vivado/$safe_part/$core/period_${safe_period}ns
file mkdir $outdir

switch -- $core {
    i8085 {
        set top i8085_synth_top
        set sources [list \
            $root/i8085/i8085_cpu.v \
            $root/i8085/i8085_core_parity_opt.v \
            $root/i8085/i8085_decode.v \
            $root/i8085/i8085_synth_top.v]
    }
    n8085 {
        set top n8085_synth_top
        set sources [list \
            $root/n8085/n8085_cpu.v \
            $root/n8085/n8085_alu.v \
            $root/n8085/n8085_decode.v \
            $root/n8085/n8085_synth_top.v]
    }
    m8085 {
        set top m8085_synth_top
        set sources [list \
            $root/m8085/m8085_cpu.v \
            $root/m8085/m8085_alu.v \
            $root/m8085/m8085_decode.v \
            $root/i8085/i8085_core_parity_opt.v \
            $root/i8085/i8085_decode.v \
            $root/m8085/m8085_synth_top.v]
    }
    default {
        error "unknown core '$core'"
    }
}

create_project -in_memory -part $part
read_verilog -sv $sources

set xdc_path $outdir/core_ooc.xdc
set xdc [open $xdc_path w]
puts $xdc "create_clock -name clk -period $period \[get_ports clk\]"
puts $xdc "set_input_delay [expr {$period * 0.2}] -clock clk \[get_ports -filter {DIRECTION == IN && NAME != clk && NAME != reset_n}\]"
puts $xdc "set_output_delay [expr {$period * 0.2}] -clock clk \[all_outputs\]"
puts $xdc "set_false_path -from \[get_ports reset_n\]"
close $xdc
read_xdc $xdc_path

synth_design -top $top -part $part -mode out_of_context \
    -flatten_hierarchy rebuilt -retiming

opt_design
place_design
route_design

report_utilization -file $outdir/utilization.rpt
report_utilization -hierarchical -file $outdir/utilization_hierarchical.rpt
report_timing_summary -file $outdir/timing_summary.rpt
report_timing -delay_type max -max_paths 10 -file $outdir/timing_paths.rpt
report_design_analysis -timing -file $outdir/design_analysis.rpt
report_methodology -file $outdir/methodology.rpt
report_route_status -file $outdir/route_status.rpt
write_checkpoint -force $outdir/routed.dcp

set worst_path [get_timing_paths -max_paths 1 -nworst 1 -setup]
set wns [get_property SLACK $worst_path]
set achieved_period [expr {$period - $wns}]
set fmax_mhz [expr {1000.0 / $achieved_period}]

set util_file [open $outdir/utilization.rpt r]
set util_text [read $util_file]
close $util_file
set clb_luts NA
set clb_registers NA
regexp {\| CLB LUTs[[:space:]]+\|[[:space:]]+([0-9]+)} $util_text unused clb_luts
regexp {\| CLB Registers[[:space:]]+\|[[:space:]]+([0-9]+)} $util_text unused clb_registers

set summary [open $outdir/summary.tsv w]
puts $summary "ARCH\tvivado"
puts $summary "CORE\t$core"
puts $summary "PART\t$part"
puts $summary "TOOL_VERSION\t[version -short]"
puts $summary "GIT_REV\t$git_rev"
puts $summary "RTL_HASH\t$rtl_hash"
puts $summary "FEATURE_PROFILE\tbenchmark-no-interrupts"
puts $summary "TARGET_PERIOD_NS\t$period"
puts $summary "WNS_NS\t$wns"
puts $summary "ACHIEVED_PERIOD_NS\t$achieved_period"
puts $summary "FMAX_MHZ\t$fmax_mhz"
puts $summary "CLB_LUTS\t$clb_luts"
puts $summary "CLB_REGISTERS\t$clb_registers"
close $summary

puts "VIVADO_OOC_RESULT core=$core part=$part period=$period WNS=$wns FMAX_MHZ=$fmax_mhz"
exit
