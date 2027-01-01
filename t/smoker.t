#!/usr/bin/env perl

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Config;
use File::Spec;
use JSON::PP;
use Test::More;
use SmokerTest;

plan(skip_all => 'needs a Unix-like system') if($^O eq 'MSWin32');

my $good = 'A/AB/ABC/Good-1.0.tar.gz';

# -f skips the container and load checks, -d keeps output on the terminal
sub smoke {
	my($box, @args) = @_;
	return run_script($box, 'smoker', ['-f', '-d', @args]);
}

sub recent {
	return join('', map { "authors/id/$_\n" } @_);
}

subtest 'a normal distribution is handed to testwrapper' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	my($status, $output, $log) = smoke($box);

	is($status, 0, 'exit status') or diag($output);
	like($log, qr/^run: .*testwrapper "\\"\Q$good\E\\""/m, 'queued');
	unlike($log, qr/INSTALL/, 'nothing installed');
};

subtest 'shell metacharacters in RECENT never reach the shell' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_RECENT'} = recent($good,
		'A/AB/ABC/Evil$(id)-1.0.tar.gz',
		'A/AB/ABC/Evil`id`-1.0.tar.gz',
		'A/AB/ABC/Evil;id;-1.0.tar.gz');
	my($status, $output, $log) = smoke($box);

	is($status, 0, 'exit status') or diag($output);
	unlike($log, qr/^run: .*Evil/m, 'rejected');
	like($log, qr/^run: .*Good/m, 'good name still tested');
	like($output, qr/Ignoring unsafe distribution name/, 'reported');
};

subtest 'unsafe names from CPAN::Recent::Uploads are rejected too' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_UPLOADS'} = 'A/AB/ABC/Evil$(id)-1.0.tar.gz';
	my($status, $output, $log) = smoke($box, 60);

	is($status, 0, 'exit status') or diag($output);
	unlike($log, qr/^run: /m, 'testwrapper not run with an empty list');
	unlike($output, qr/uninitialized/, 'no warnings');
};

subtest 'options alone do not load CPAN::Recent::Uploads' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	my($status, $output, $log) = smoke($box);

	unlike($log, qr/loaded CPAN::Recent::Uploads/, 'not loaded') or diag($output);
};

# CPAN's lock file, holding the given text
sub with_lock {
	my $text = shift;
	my $box = sandbox();
	my $lock = File::Spec->catfile($box->{'cpan'}, '.lock');

	spew($lock, $text);
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	return ($box, $lock);
}

foreach my $case(['empty', ''], ['blank', "\n"], ['garbled', "junk\n"]) {
	subtest "a stale, $case->[0] CPAN lock is removed" => sub {
		my($box, $lock) = with_lock($case->[1]);
		my($status, $output, $log) = smoke($box);

		is($status, 0, 'exit status') or diag($output);
		ok(!-e $lock, 'lock removed');
		like($log, qr/^run: /m, 'smoked');
	};
}

subtest 'a CPAN lock owned by a live process is respected' => sub {
	my($box, $lock) = with_lock("$$\nhost\n");
	my($status, $output, $log) = smoke($box);

	is($status, 1, 'exit status');
	like($output, qr/CPAN shell running/, 'reported');
	ok(-e $lock, 'lock kept');
};

# The history that smoker keeps, for the perl running these tests
sub history_file {
	my $box = shift;
	return File::Spec->catfile($box->{'home'}, '.cpan_smoker.rc');
}

sub history {
	my $box = shift;
	my $text = slurp(history_file($box)) || '{}';

	return JSON::PP->new()->decode($text)->{$Config{'perlpath'}} || {};
}

# Run a batch for real against a testwrapper exiting with the given status
sub smoke_and_run {
	my($status, @args) = @_;
	my $box = sandbox();

	copy_repo($box, $status);
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	$box->{'env'}{'STUB_RUN'} = 1;
	my(undef, $output) = run_script($box, 'smoker', ['-f', @args]);
	return ($box, $output);
}

foreach my $mode(['-d'], ['-v'], [], ['-i', '-d']) {
	subtest "history is written only after success (@{$mode})" => sub {
		my($box, $output) = smoke_and_run(0, @{$mode});
		ok(history($box)->{$good}, 'success recorded') or diag($output);

		($box, $output) = smoke_and_run(1, @{$mode});
		ok(!history($box)->{$good}, 'failure not recorded') or diag($output);
	};
}

subtest 'what was tested in the last week is skipped' => sub {
	my $now = time;

	foreach my $case(['yesterday', $now - 86400, 0], ['last month', $now - 30 * 86400, 1], ['in the future', $now + 86400, 1]) {
		my($when, $then, $tested) = @{$case};
		my $box = sandbox();

		spew(history_file($box), JSON::PP->new()->encode({ $Config{'perlpath'} => { $good => $then } }));
		$box->{'env'}{'STUB_RECENT'} = recent($good);
		my($status, $output, $log) = smoke($box);

		is(($log =~ /^run: .*Good/m) ? 1 : 0, $tested, "tested $when") or diag($output);
	}
};

# $^X can be a bare "perl", which all perlbrew installations would share
subtest 'another perl\'s history does not stop this one testing' => sub {
	my $box = sandbox();

	spew(history_file($box), JSON::PP->new()->encode({ perl => { $good => time - 60 } }));
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	my($status, $output, $log) = smoke($box);

	like($log, qr/^run: .*Good/m, 'tested') or diag($output);
};

subtest 'only the newest release is tested' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_RECENT'} = recent('A/AB/ABC/Foo-1.2.9.tar.gz', 'A/AB/ABC/Foo-1.2.10.tar.gz');
	my($status, $output, $log) = smoke($box);

	like($log, qr/Foo-1\.2\.10/, 'newest') or diag($output);
	unlike($log, qr/Foo-1\.2\.9/, 'older one dropped');
};

# Twelve distributions, which make three groups
my @many = map { "A/AB/ABC/Dist$_-1.0.tar.gz" } ('A' .. 'L');

# Run smoker for real against a testwrapper made of the given shell commands.
# Each call is logged with its time limit
sub smoke_groups {
	my($box, $script, @args) = @_;

	copy_repo($box, "echo \"group \${TESTWRAPPER_TIMEOUT:-none} \$*\" >> \"\$STUB_LOG\"\n$script");
	$box->{'env'}{'STUB_RECENT'} = recent(@many);
	$box->{'env'}{'STUB_RUN'} = 1;
	unlink($box->{'log'});
	my(undef, $output, $log) = run_script($box, 'smoker', ['-f', '-d', @args]);
	return ($output, [$log =~ /^group (.+)$/mg]);
}

subtest 'testing is in groups, each recorded as it finishes' => sub {
	my $box = sandbox();
	# The group holding DistF fails
	my($output, $groups) = smoke_groups($box, 'case "$*" in *DistF-*) exit 1;; esac; note_done "$1"');

	is(scalar(@{$groups}), 3, 'three groups') or diag($output);
	is_deeply([map { scalar(() = /\.tar\.gz/g) } @{$groups}], [5, 5, 2], 'group sizes');
	like($groups->[0], qr/^none /, 'no time limit by default');
	is_deeply([sort keys %{history($box)}], [sort @many[0 .. 4, 10, 11]], 'only the good groups recorded');

	($output, $groups) = smoke_groups($box, 'note_done "$1"');
	is(scalar(@{$groups}), 1, 'only the failed group is tried again') or diag($output);
	is(scalar(keys %{history($box)}), scalar(@many), 'all recorded');
};

subtest 'a group which failed goes to the back of the queue' => sub {
	my $box = sandbox();

	smoke_groups($box, 'case "$*" in *DistA-*) exit 1;; esac; note_done "$1"');
	my $json = JSON::PP->new();
	my $saved = $json->decode(slurp(history_file($box)));
	delete $saved->{$Config{'perlpath'}};
	spew(history_file($box), $json->encode($saved));

	my($output, $groups) = smoke_groups($box, 'note_done "$1"');
	like($groups->[0], qr/^none "\S*DistB-/, 'untried first') or diag($output);
	like($groups->[-1], qr/DistA-1\.0\.tar\.gz"$/, 'only what stopped the group goes last');
};

# CPAN can stop part of the way through and still exit successfully
subtest 'only what CPAN finished with is recorded' => sub {
	foreach my $status(0, 1) {
		my $box = sandbox();
		# Finish the first two of the first group, and nothing else
		my($output, $groups) = smoke_groups($box,
			'case "$*" in *DistA-*) note_done "$(echo "$1" | cut -d, -f1-2)";; esac; ' . "exit $status");

		is_deeply([sort keys %{history($box)}], [sort @many[0, 1]], "exit status $status") or diag($output);
	}
};

subtest 'testing stops if testwrapper is already running' => sub {
	my $box = sandbox();
	my($output, $groups) = smoke_groups($box, 'exit 75');

	is(scalar(@{$groups}), 1, 'one attempt') or diag($output);
	is_deeply(history($box), {}, 'nothing recorded');
};

# smoker's process ID, from testwrapper: its parent is the shell smoker started
my $smoker_pid = '$(ps -o ppid= -p $PPID)';
my $note_two = 'note_done "$(echo "$1" | cut -d, -f1-2)"';

subtest 'what was finished is kept when smoker is killed' => sub {
	plan(skip_all => 'needs Linux ps') unless($^O eq 'linux');

	my $box = sandbox();
	smoke_groups($box, "$note_two; kill -KILL $smoker_pid");
	is_deeply(history($box), {}, 'killed before it could save');

	my($output, $groups) = smoke_groups($box, 'note_done "$1"');
	unlike("@{$groups}", qr/Dist[AB]-/, 'the finished two are not tested again') or diag($output);
	ok(history($box)->{$many[0]}, 'and are recorded');
	my @left = glob("$box->{'home'}/.cpan_smoker.done-*");
	is(scalar(@left), 0, 'notes tidied away');
};

# Solaris runs commands with IPC::Cmd, which takes over SIGALRM
subtest 'no more groups after an alarm from outside, using IPC::Cmd' => sub {
	plan(skip_all => 'needs Linux ps') unless($^O eq 'linux');

	my $box = sandbox();
	# Make smoker think that this is Solaris
	spew("$box->{'dir'}/FakeSolaris.pm", <<'FAKE');
use Config;
my %config = %Config;
untie %Config::Config;
%Config::Config = (%config, osname => 'solaris');
1;
FAKE
	local $box->{'env'}{'PERL5LIB'} = "$box->{'dir'}:$box->{'env'}{'PERL5LIB'}";
	copy_repo($box, "echo \"group \$*\" >> \"\$STUB_LOG\"\n$note_two; kill -ALRM $smoker_pid; sleep 1; exit 1");
	$box->{'env'}{'STUB_RECENT'} = recent(@many);
	my $pid = start_script($box, 'smoker', ['-f', '-d', '-v'], ['-MFakeSolaris']);
	waitpid($pid, 0);
	my($output, $log) = (slurp($box->{'out'}), slurp($box->{'log'}));

	like($output, qr/^Mode: cmd$/m, 'using IPC::Cmd') or diag($output);
	my @groups = $log =~ /^group (.+)$/mg;
	is(scalar(@groups), 1, 'no second group') or diag($output);
	is_deeply([sort keys %{history($box)}], [sort @many[0, 1]], 'finished names saved');
};

subtest '-t limits the time spent testing' => sub {
	my $box = sandbox();
	my($output, $groups) = smoke_groups($box, 'sleep 2; note_done "$1"', '-t', 3);

	is(scalar(@{$groups}), 2, 'no group started after the limit') or diag($output);
	like($groups->[0], qr/^[23]s /, 'testwrapper told how long it has');
	like($groups->[1], qr/^1s /, 'and what is left');
};

subtest '-t must be a number of seconds' => sub {
	foreach my $value('soon', '0', '5m') {
		my $box = sandbox();
		$box->{'env'}{'STUB_RECENT'} = recent($good);
		my($status, $output, $log) = smoke($box, '-t', $value);

		isnt($status, 0, "'$value' refused") or diag($output);
		unlike($log, qr/^run: /m, 'nothing run');
	}
};

subtest 'resource limits can be applied' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	my($status, $output, $log) = smoke($box);
	my @limits = $log =~ /^setrlimit (\d+ \d+ \d+)$/mg;

	cmp_ok(scalar(@limits), '>', 0, 'limits set') or diag($output);
	foreach my $limit(@limits) {
		my($resource, $soft, $hard) = split(/ /, $limit);
		cmp_ok($soft, '<=', $hard, "resource $resource: soft within hard");
	}
};

subtest 'missing modules are installed with the perl running smoker' => sub {
	my $box = sandbox();
	$box->{'env'}{'STUB_RECENT'} = recent($good);
	$box->{'env'}{'STUB_MISSING'} = 1;
	my($status, $output, $log) = smoke($box);

	like($log, qr/^INSTALL with \Q$^X\E: .*Sys::CpuLoad/m, 'right perl') or diag($output);
};

done_testing();
