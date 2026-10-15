# Same board/constraints as build.tcl; distinct bitstream name preserves the
# previous synth21.fs for rollback. Run from the project root.
set source_file [open build.tcl r]
set build_source [read $source_file]
close $source_file
eval [string map {"-output_base_name synth21" "-output_base_name synth21_events"} $build_source]
