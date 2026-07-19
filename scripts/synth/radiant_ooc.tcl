# Out-of-context Lattice Radiant synthesis and place/route for CPU comparisons.
#
# Usage:
#   radiantc radiant_ooc.tcl <i8085|n8085|m8085> [period-ns] \
#       [noretime|retime] [core|interface] [part] [performance]

set core [lindex $argv 0]
set period [lindex $argv 1]
set retiming_mode [lindex $argv 2]
set interface_mode [lindex $argv 3]
set part [lindex $argv 4]
set performance [lindex $argv 5]

if {$core eq ""} { error "a core name is required" }
if {$period eq ""} { set period 4.0 }
if {$retiming_mode eq ""} { set retiming_mode noretime }
if {$interface_mode eq ""} { set interface_mode core }
if {$part eq ""} { set part LIFCL-40-7BG400I }
if {$performance eq ""} { set performance 7_High-Performance_1.0V }
if {$retiming_mode ni {retime noretime}} {
    error "retiming mode must be 'retime' or 'noretime'"
}
if {$interface_mode ni {core interface}} {
    error "interface mode must be 'core' or 'interface'"
}

set here [file dirname [file normalize [info script]]]
set root [file normalize $here/../..]
set safe_part [string map {- _ / _} $part]
set safe_period [string map {. p} $period]
set outdir $root/build/synth/radiant/$safe_part/$core/period_${safe_period}ns/$retiming_mode/$interface_mode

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
    default { error "unknown core '$core'" }
}

# A run is explicit and configuration-addressed, so rebuild this configuration
# from scratch rather than allowing Radiant project state to become a cache.
file delete -force $outdir
file mkdir $outdir
cd $outdir

prj_create -name ${core}_nexus \
    -dir $outdir \
    -impl impl \
    -impl_dir impl \
    -dev $part \
    -performance $performance \
    -synthesis synplify

foreach source $sources {
    prj_add_source $source
}

set sdc_path [file join $outdir core_ooc.sdc]
set sdc [open $sdc_path w]
puts $sdc "create_clock -name clk -period $period \[get_ports clk\]"
puts $sdc "set_input_delay [expr {$period * 0.2}] -clock \[get_clocks clk\] \[get_ports {stim_bus_data_in\[*\] stim_bus_ready}\]"
if {$interface_mode eq "interface"} {
    puts $sdc "set_output_delay [expr {$period * 0.2}] -clock \[get_clocks clk\] \[get_ports {debug\[*\]}\]"
} else {
    # debug is an artificial XOR reduction used only to keep core state alive.
    puts $sdc "set_false_path -to \[get_ports {debug\[*\]}\]"
}
puts $sdc "set_false_path -from \[get_ports reset_n\]"
close $sdc
prj_add_source $sdc_path

prj_set_top_module $top
prj_set_strategy_value -strategy Strategy1 \
    par_pathbased_place=On \
    par_core_number=4 \
    par_place_iterator=3 \
    par_impose_hldtiming_correction=True \
    par_prioritize_hldcorrection=True
if {$retiming_mode eq "retime"} {
    prj_set_strategy_value -strategy Strategy1 \
        {syn_pipelining_retiming=Pipelining and Retiming}
} else {
    prj_set_strategy_value -strategy Strategy1 \
        syn_pipelining_retiming=None
}

prj_save
prj_run_par -forceAll
prj_save
prj_close

puts "RADIANT_OOC_COMPLETE core=$core part=$part period_ns=$period retiming=$retiming_mode interface=$interface_mode outdir=$outdir"
exit
