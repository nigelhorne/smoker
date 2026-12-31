#!/usr/bin/env perl

# testwrapper's exit status decides whether smoker records a batch as tested

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use SmokerTest;

plan(skip_all => 'needs Linux with bash') unless(($^O eq 'linux') && (-x '/usr/bin/bash'));

# Run testwrapper with a perl which exits with the given status
sub wrapper {
	my($perl_status, $locked) = @_;
	my $box = sandbox();

	foreach my $command(['perl', $perl_status], ['logger', 0]) {
		spew("$box->{'bin'}/$command->[0]", "#!/bin/sh\nexit $command->[1]\n");
		chmod 0755, "$box->{'bin'}/$command->[0]";
	}
	# A lock held by this test, which is certainly alive
	spew("$box->{'tmp'}/testwrapper.pid", "$$\n") if($locked);

	return run_wrapper($box, '"A/AB/ABC/Foo-1.0.tar.gz"');
}

# Run testwrapper in the sandbox, returning its exit status
sub run_wrapper {
	my($box, $list) = @_;

	local %ENV = (%ENV, %{$box->{'env'}}, PERLBREW_PERL => 'perl-test', XDG_RUNTIME_DIR => $box->{'tmp'});
	# Outside a container testwrapper limits an unlimited machine to 256
	#	processes, which a desktop may already exceed
	system('bash', '-c', 'ulimit -m 1048576; exec bash "$@"', 'bash',
		"$FindBin::Bin/../bin/testwrapper", $list);
	return $? >> 8;
}

# An empty list tests nothing yet exits successfully, so check what perl is given
{
	my $box = sandbox();

	spew("$box->{'bin'}/perl", "#!/bin/sh\necho \"\$3\" >> \"$box->{'log'}\"\n");
	chmod 0755, "$box->{'bin'}/perl";
	run_wrapper($box, '"A/AB/ABC/Foo-1.0.tar.gz","A/AB/ABC/Bar-2.0.tar.gz"');
	like(slurp($box->{'log'}), qr/^CPAN::Shell->test\("A\/AB\/ABC\/Foo-1\.0\.tar\.gz","A\/AB\/ABC\/Bar-2\.0\.tar\.gz"\)$/m,
		'the names reach the test command');
}

# smoker's time limit must stop the tests
{
	my $box = sandbox();

	spew("$box->{'bin'}/perl", "#!/bin/sh\nsleep 20\n");
	spew("$box->{'bin'}/logger", "#!/bin/sh\nexit 0\n");
	chmod 0755, "$box->{'bin'}/perl", "$box->{'bin'}/logger";
	local $box->{'env'}{'TESTWRAPPER_TIMEOUT'} = '1s';
	my $started = time;
	is(run_wrapper($box, '"A/AB/ABC/Foo-1.0.tar.gz"'), 124, 'timed out');
	cmp_ok(time - $started, '<', 15, 'the tests were stopped');
}

is(wrapper(0, 0), 0, 'success');
isnt(wrapper(1, 0), 0, 'failure');
is(wrapper(0, 1), 75, 'already running is not success');

done_testing();
