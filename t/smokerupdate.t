#!/usr/bin/env perl

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use SmokerTest;

plan(skip_all => 'needs a Unix-like system') if($^O eq 'MSWin32');

# Never let this program near the real network or mirror
sub update {
	my $command = shift;
	my $box = sandbox();

	$box->{'env'}{'PERL5LIB'} = "$FindBin::Bin/stubs-net:$box->{'env'}{'PERL5LIB'}";
	$box->{'env'}{'MINICPAN_COMMAND'} = $command;
	return run_script($box, 'smokerupdate');
}

my $listing = q(printf '%s\n' 'authors/id/A/AB/ABC/Foo-1.0.tar.gz ... updated' 'authors/id/A/AB/ABC/Bar-2.0.tgz ... updated' 'modules/02packages.details.txt.gz ... updated');

my($status, $output, $log) = update($listing);
is($status, 0, 'success') or diag($output);
like($log, qr/^sent A\/AB\/ABC\/Foo-1\.0\|$/m, '.tar.gz announced without its suffix');
like($log, qr/^sent A\/AB\/ABC\/Bar-2\.0\.tgz\|$/m, '.tgz announced with its suffix');
like($log, qr/syslog info: Updated 2 modules/, 'counted');

($status, $output, $log) = update("$listing; exit 3");
isnt($status, 0, 'minicpan failure is reported');
like($output, qr/minicpan failed/, 'on the terminal');
like($log, qr/syslog err: minicpan failed/, 'and in the system log');
like($log, qr/^sent A\/AB\/ABC\/Foo-1\.0\|$/m, 'what was fetched is still announced');

done_testing();
