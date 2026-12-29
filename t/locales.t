#!/usr/bin/env perl

# The scripts have no geographic behaviour, so only the system locale matters:
# check that an operating system error is reported under several of them.

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Errno qw(EADDRINUSE);
use IO::Socket::INET;
use POSIX qw(setlocale LC_ALL);
use Test::More;
use SmokerTest;

plan(skip_all => 'needs a Unix-like system') if($^O eq 'MSWin32');
plan(skip_all => 'needs autodie') unless(eval { require autodie; require IPC::System::Simple; 1 });

# Hold a port so that smokerdaemon cannot listen on it
my $busy = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => 0, Proto => 'udp')
	or plan(skip_all => "no UDP: $!");

foreach my $locale('en_US.UTF-8', 'de_DE.UTF-8', 'ja_JP.UTF-8') {
	SKIP: {
		skip("$locale is not installed", 1) unless(setlocale(LC_ALL, $locale));

		subtest $locale => sub {
			my $box = sandbox();
			$box->{'env'}{'LC_ALL'} = $locale;
			my($status, $output, $log) = run_script($box, 'smokerdaemon', ['-p', $busy->sockport()]);

			local $! = EADDRINUSE;
			my $message = "$!";

			is($status, 0, 'exit status') or diag($output);
			like($log, qr/Can't listen on port \d+: \Q$message\E/, 'OS error reported');
		};
	}
}

done_testing();
