#!/usr/bin/env perl

# Stopping a batch must stop everything it has started, not just the shell

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use SmokerTest;

plan(skip_all => 'needs a Unix-like system') if($^O eq 'MSWin32');

my $killgroup = "$FindBin::Bin/../bin/killgroup";

is(system($^X, $killgroup, '/bin/sh', '-c', 'exit 3') >> 8, 3, "the command's exit status is kept");

my $box = sandbox();
my $pidfile = "$box->{'tmp'}/grandchild";

# A shell which starts a shell which starts the real work, as the daemon does
my $pid = fork();
die "fork: $!" unless(defined($pid));
if(!$pid) {
	exec($^X, $killgroup, '/bin/sh', '-c', "sh -c 'sleep 30 & echo \$! > $pidfile; wait'; :");
	die "exec: $!";
}
my $tries = 0;
sleep(1) while((slurp($pidfile) !~ /\n/) && (++$tries < 20));
my($grandchild) = slurp($pidfile) =~ /(\d+)/;
ok($grandchild && kill(0, $grandchild), 'the work is running');

kill 'TERM', $pid;
waitpid($pid, 0);
is($? >> 8, 124, 'reports that it was stopped');

# It may take a moment for init to collect it
$tries = 0;
sleep(1) while($grandchild && kill(0, $grandchild) && (++$tries < 5));
ok($grandchild && !kill(0, $grandchild), 'and so was the work');
kill 'KILL', $grandchild if($grandchild);

done_testing();
