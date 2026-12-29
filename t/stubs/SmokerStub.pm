# Lets the stubs tell the test what the script under test did
package SmokerStub;
use strict;

sub record {
	return unless($ENV{'STUB_LOG'});
	open(LOG, ">>$ENV{'STUB_LOG'}") or die "$ENV{'STUB_LOG'}: $!";
	print LOG @_, "\n";
	close LOG;
}
1;
