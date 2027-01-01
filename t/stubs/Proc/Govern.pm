# Test stub: records what would have been run instead of running it
package Proc::Govern;
use strict;
use SmokerStub;
my $calls = 0;

sub govern_process {
	my %args = @_;
	my $command = $args{'command'}[2];

	SmokerStub::record("PATH: $ENV{'PATH'}");
	SmokerStub::record("run: $command");
	# A batch is run through killgroup, with the script as its last argument
	my $script = ($command =~ /killgroup' .*?(\S+)$/) ? $1 : $command;
	if((-f $script) && open(SCRIPT, "<$script")) {
		SmokerStub::record(join('', <SCRIPT>));
		close SCRIPT;
	}
	# Lets a test see what the command's success or failure leads to
	system(@{$args{'command'}}) if($ENV{'STUB_RUN'});
	# Lets a test stop the daemon, which otherwise never returns
	exit(0) if($ENV{'STUB_EXIT_AFTER'} && (++$calls >= $ENV{'STUB_EXIT_AFTER'}));
	return 0;
}
1;
