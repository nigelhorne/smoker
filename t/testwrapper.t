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

# Run the real test code with a stand-in CPAN, which is interrupted by a name
# containing Stop.  Returns the exit status, what was asked for and what was
# noted as finished
sub test_names {
	my @names = @_;
	my $box = sandbox();
	my $done = "$box->{'tmp'}/done";

	spew("$box->{'bin'}/CPAN.pm", <<'CPAN');
package CPAN::Shell;
sub test {
	my(undef, $name) = @_;
	open(my $log, '>>', $ENV{'STUB_LOG'}) or die;
	print $log "test $name\n";
	$CPAN::Signal = 1 if($name =~ /Stop/);
}
sub clean {}
1;
CPAN
	spew("$box->{'bin'}/perl", "#!/bin/sh\nexec '$^X' -I'$box->{'bin'}' \"\$@\"\n");
	chmod 0755, "$box->{'bin'}/perl";
	local $box->{'env'}{'TESTWRAPPER_DONE'} = $done;
	my $status = run_wrapper($box, join(',', map { "\"$_\"" } @names));

	return ($status, [slurp($box->{'log'}) =~ /^test (.+)$/mg], [split(/\n/, slurp($done))]);
}

# An empty list tests nothing yet exits successfully, so check what is tested
{
	my @names = ('A/AB/ABC/Foo-1.0.tar.gz', 'A/AB/ABC/Bar-2.0.tar.gz');
	my($status, $asked, $done) = test_names(@names);

	is($status, 0, 'success');
	is_deeply($asked, \@names, 'each name is tested');
	is_deeply($done, \@names, 'and noted as finished');
}

{
	my @names = ('A/AB/ABC/Foo-1.0.tar.gz', 'A/AB/ABC/Stop-1.0.tar.gz', 'A/AB/ABC/Bar-2.0.tar.gz');
	my($status, $asked, $done) = test_names(@names);

	is($status, 0, 'an interrupted CPAN still succeeds');
	is_deeply($asked, [@names[0, 1]], 'nothing more is tried');
	is_deeply($done, [$names[0]], 'and only the finished one is noted');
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
