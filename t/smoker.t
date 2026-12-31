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
