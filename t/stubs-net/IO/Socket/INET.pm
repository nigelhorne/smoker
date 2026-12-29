# Test stub, only for programs which would otherwise broadcast to real smokers
package IO::Socket::INET;
use strict;
use vars qw(@ISA @EXPORT);
use Socket qw(inet_ntoa INADDR_BROADCAST);
use SmokerStub;
require Exporter;
@ISA = ('Exporter');
@EXPORT = qw(inet_ntoa INADDR_BROADCAST);

# Each line of $ENV{STUB_RECEIVE} is one datagram
my @incoming = split(/^/, $ENV{'STUB_RECEIVE'} || '');

sub new { return bless {}, shift }
sub send { SmokerStub::record('sent ', join('|', split(/\n/, $_[1], -1))) }
sub recv {
	die "no more datagrams\n" unless(@incoming);
	$_[1] = shift(@incoming);
}
sub close { return 1 }
1;
