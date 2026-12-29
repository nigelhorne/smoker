#!/usr/bin/env perl

# smokerloop runs smoker under every installed Perl, back to 5.6, so it must
# compile there.  Run with an old perl's prove to check that.

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use SmokerTest;

my @scripts = ('smoker', 'smokerupdate', 'dockerprojects/udp-forwarder');

# smokerdaemon needs autodie, which needs Perl 5.10.1
push @scripts, 'smokerdaemon' if(eval { require autodie; require IPC::System::Simple; 1 });

plan(tests => scalar(@scripts));

foreach my $script(@scripts) {
	my($status, $output) = run_script(sandbox(), $script, [], ['-c']);

	is($status, 0, "$script compiles under Perl $]") or diag($output);
}
