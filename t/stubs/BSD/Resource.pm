# Test stub: the tests must not really limit resources
package BSD::Resource;
use strict;
use vars qw(@ISA @EXPORT);
use SmokerStub;
require Exporter;
@ISA = ('Exporter');
@EXPORT = qw(setrlimit RLIMIT_DATA RLIMIT_RSS RLIMIT_FSIZE);
sub setrlimit {
	SmokerStub::record("setrlimit @_");
	return 1;
}
sub RLIMIT_DATA () { 2 }
sub RLIMIT_RSS () { 5 }
sub RLIMIT_FSIZE () { 1 }
1;
