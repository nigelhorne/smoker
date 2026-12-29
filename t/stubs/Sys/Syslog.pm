# Test stub: keep test noise out of the real system log
package Sys::Syslog;
use strict;
use vars qw(@ISA @EXPORT);
use SmokerStub;
require Exporter;
@ISA = ('Exporter');
@EXPORT = qw(openlog syslog closelog);
sub openlog { return }
sub closelog { return }
sub syslog {
	my($priority, $format, @args) = @_;
	SmokerStub::record("syslog $priority: ", @args ? sprintf($format, @args) : $format);
}
1;
