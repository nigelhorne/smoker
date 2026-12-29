# Test stub: records what would have been installed, and installs nothing
package CPAN;
use strict;
use SmokerStub;

sub CPAN::Shell::install {
	shift;
	SmokerStub::record("INSTALL with $^X: @_");
}
1;
