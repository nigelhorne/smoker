#!/usr/bin/env perl

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use SmokerTest;

plan(skip_all => 'needs a Unix-like system') if($^O eq 'MSWin32');
plan(skip_all => 'needs autodie') unless(eval { require autodie; require IPC::System::Simple; 1 });

# No end-of-list line is sent, so docker is never run
my $box = sandbox();
$box->{'env'}{'PERL5LIB'} = "$FindBin::Bin/stubs-net:$box->{'env'}{'PERL5LIB'}";
$box->{'env'}{'STUB_RECEIVE'} = "100%s%n%m\n";
run_script($box, 'dockerprojects/udp-forwarder');

# The work happens in a child process which may still be running
my $tries = 0;
sleep(1) while((slurp($box->{'log'}) !~ /syslog debug/) && (++$tries < 10));

like(slurp($box->{'log'}), qr/syslog debug: 100%s%n%m/, 'logged as received, not as a format');

done_testing();
