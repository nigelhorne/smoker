# Test stub: an idle machine
package Sys::CpuLoad;
# Lets a test pretend that a module isn't installed
die "missing\n" if($ENV{'STUB_MISSING'});
sub load { return (0, 0, 0) }
1;
