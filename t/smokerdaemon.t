#!/usr/bin/env perl

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use IO::Socket::INET;
use Test::More;
use SmokerTest;

plan(skip_all => 'needs a Unix-like system') if($^O eq 'MSWin32');
plan(skip_all => 'needs autodie') unless(eval { require autodie; require IPC::System::Simple; 1 });

# Ask the system for an unused UDP port
my $probe = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => 0, Proto => 'udp')
	or plan(skip_all => "no UDP: $!");
my $port = $probe->sockport();
close $probe;

my $box = sandbox();
$box->{'env'}{'STUB_EXIT_AFTER'} = 2;	# The start-up smoker, then our batch
my $with = 'perl-5.42.0,perl-5.40.0-thread';
my $pid = start_script($box, 'smokerdaemon', ['-p', $port, '-w', $with]);

# Datagrams sent before the daemon is listening are lost
my $tries = 0;
sleep(1) while((slurp($box->{'log'}) !~ /Waiting to be told/) && (++$tries < 30));

my $sender = IO::Socket::INET->new(PeerAddr => '127.0.0.1', PeerPort => $port, Proto => 'udp')
	or die "socket: $!";
foreach my $line('A/AB/ABC/Good-1.0', 'A/AB/ABC/Foo-1.2.9', 'A/AB/ABC/Foo-1.2.10', 'A/AB/ABC/Zip-2.0.tgz', 'A/AB/ABC/Evil$(id)-1.0', 'A/AB/ABC/Evil`id`-2.0', '') {
	$sender->send("$line\n");
}

local $SIG{ALRM} = sub { kill 'KILL', $pid; die "smokerdaemon hung\n" };
alarm 60;
waitpid($pid, 0);
alarm 0;

my $log = slurp($box->{'log'});

like($log, qr/\\"A\/AB\/ABC\/Good-1\.0\.tar\.gz\\"/, 'good name queued')
	or diag(slurp($box->{'out'}), $log);
unlike($log, qr/^exec .*Evil/m, 'shell metacharacters never reach the script');
like($log, qr/syslog warning: Ignoring unsafe distribution name/, 'reported');

like($log, qr/^run: perlbrew exec --with \Q$with\E \S+smoker$/m, '-w limits the start-up smoker');
like($log, qr/^exec perlbrew exec --with \Q$with\E \S+testwrapper /m, 'and each batch');
like($log, qr/^run: exec '\Q$^X\E' '\S+killgroup' /m, 'which can be stopped as a whole');

# Started from cron, PERLBREW_ROOT is unset and PATH must gain perlbrew's bin
my($path) = $log =~ /^PATH: (.+)$/m;
my @path = split(/:/, $path);
is($path[-1], "$box->{'home'}/perl5/perlbrew/bin", 'perlbrew added to PATH');
is($path[-2], '/bin', 'previous last entry left intact');

like($log, qr/Foo-1\.2\.10\.tar\.gz/, 'newest release queued');
unlike($log, qr/Foo-1\.2\.9/, 'older release dropped');
like($log, qr/Zip-2\.0\.tgz\\"/, 'other suffix kept');
unlike($log, qr/tgz\.tar\.gz/, 'and not added to');

like($log, qr/^lock name=cpan-test verify=smoker$/m, "smoker's lock is shared");
like($log, qr/> \S+smokerdaemon-smoke\.out 2> \S+smokerdaemon-smoke\.err/, "daemon's own log is left alone");

my @limits = $log =~ /^setrlimit (\d+ \d+ \d+)$/mg;
is(scalar(@limits), 3, 'three limits set');
foreach my $limit(@limits) {
	my($resource, $soft, $hard) = split(/ /, $limit);
	cmp_ok($soft, '<=', $hard, "resource $resource: soft within hard");
}

# Stopping an idle daemon must not delete a lock which smoker may hold
$box = sandbox();
$pid = start_script($box, 'smokerdaemon', ['-p', $port]);
$tries = 0;
sleep(1) while((slurp($box->{'log'}) !~ /Waiting to be told/) && (++$tries < 30));
kill 'TERM', $pid;
alarm 60;
waitpid($pid, 0);
alarm 0;
is($? >> 8, 1, 'stopped by the signal handler');
unlike(slurp($box->{'log'}), qr/lock released/, 'lock not released by the handler');

$box = sandbox();
$box->{'env'}{'STUB_EXIT_AFTER'} = 1;
run_script($box, 'smokerdaemon', ['-p', $port]);
like(slurp($box->{'log'}), qr/^run: perlbrew exec \S+smoker$/m, 'every perl without -w');

foreach my $bad('', 'perl-5.42.0;id', 'perl-5.42.0 perl-5.40.0', 'perl-5.42.0,', '$(id)') {
	$box = sandbox();
	$box->{'env'}{'STUB_EXIT_AFTER'} = 1;
	my($status, $output, $log) = run_script($box, 'smokerdaemon', ['-p', $port, '-w', $bad]);
	isnt($status, 0, "-w '$bad' refused") or diag($output);
	unlike($log, qr/^run: /m, 'nothing run');
}

$box = sandbox();
$box->{'env'}{'STUB_MISSING'} = 1;
my($status, $output, $installs) = run_script($box, 'smokerdaemon');
like($installs, qr/^INSTALL with \Q$^X\E: Sys::CpuLoad/m, 'installs with its own perl') or diag($output);

done_testing();
