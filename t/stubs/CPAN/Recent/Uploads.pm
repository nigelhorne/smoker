# Test stub: returns the names in $ENV{STUB_UPLOADS}, one per line
package CPAN::Recent::Uploads;
use strict;
use SmokerStub;
SmokerStub::record('loaded CPAN::Recent::Uploads');
sub recent { return split(/\n/, $ENV{'STUB_UPLOADS'} || '') }
1;
