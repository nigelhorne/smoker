# Runs the smoker scripts in a throwaway home directory with stub modules, so
# that tests can never install modules, smoke distributions or touch the real
# ~/.cpan.  Kept free of newer Perl features so that t/compile.t runs anywhere.
package SmokerTest;

use strict;
use warnings;

use Cwd qw(abs_path);
use File::Copy qw(copy);
use File::Path qw(mkpath);
use File::Spec;
use File::Temp;
use FindBin;

use base 'Exporter';
use vars qw(@EXPORT);
@EXPORT = qw(sandbox copy_repo start_script run_script slurp spew);

my $root = abs_path(File::Spec->catdir($FindBin::Bin, File::Spec->updir()));

sub spew {
	my($path, $text) = @_;

	open(my $fh, '>', $path) or die "$path: $!";
	print $fh $text;
	close $fh or die "$path: $!";
}

sub slurp {
	my $path = shift;
	my $text = '';

	if(open(my $fh, '<', $path)) {
		local $/;
		$text = <$fh>;
		close $fh;
	}
	return defined($text) ? $text : '';
}

# Make an isolated home directory and the environment that points at it
sub sandbox {
	my $dir = File::Temp->newdir();
	my %box = (dir => $dir);

	foreach my $name('home', 'tmp', 'bin', 'cpan', 'build') {
		$box{$name} = File::Spec->catdir("$dir", $name);
		mkpath($box{$name});
	}
	mkpath(File::Spec->catdir($box{'home'}, '.cpan', 'CPAN'));
	spew(File::Spec->catfile($box{'home'}, '.cpan', 'CPAN', 'MyConfig.pm'), <<"CONFIG");
\$CPAN::Config = {
	'test_report' => 1,
	'urllist' => ['http://cpan.invalid/'],
	'cpan_home' => '$box{'cpan'}',
	'build_dir' => '$box{'build'}',
};
1;
CONFIG

	# The scripts install missing modules with 'perl -MCPAN': never let them
	foreach my $command('perl', 'cpan') {
		my $path = File::Spec->catfile($box{'bin'}, $command);
		spew($path, "#!/bin/sh\necho \"INSTALL \$*\" >> \"\$STUB_LOG\"\nexit 1\n");
		chmod 0755, $path;
	}

	$box{'log'} = File::Spec->catfile("$dir", 'stub.log');
	$box{'out'} = File::Spec->catfile("$dir", 'out');
	$box{'env'} = {
		HOME => $box{'home'},
		TMPDIR => $box{'tmp'},
		PATH => "$box{'bin'}:/usr/bin:/bin",
		PERL5LIB => join(':', "$root/t/stubs", @INC),
		SHELL => '/bin/sh',
		STUB_LOG => $box{'log'},
	};
	return \%box;
}

# Copy the programs into the sandbox, with a testwrapper that only exits with
# the given status, or runs the given shell commands.  Those can call note_done
# to say that CPAN finished with some names; an exit status of 0 notes them all
sub copy_repo {
	my($box, $status) = @_;
	my $copy = File::Spec->catdir("$box->{'dir'}", 'repo');

	foreach my $file('bin/smoker', 'lib/Smoker/Dist.pm') {
		my($dir) = "$copy/$file" =~ m{(.+)/};
		mkpath($dir);
		copy("$root/$file", "$copy/$file") or die "$file: $!";
	}
	my $script = $status;
	if($status =~ /^\d+$/) {
		$script = (($status == 0) ? "note_done \"\$1\"\n" : '') . "exit $status";
	}
	spew("$copy/bin/testwrapper", <<'WRAPPER' . "$script\n");
#!/bin/sh
note_done() {
	echo "$1" | tr ',' '\n' | tr -d '"' >> "$TESTWRAPPER_DONE"
}
WRAPPER
	chmod 0755, "$copy/bin/testwrapper";
	$box->{'root'} = $copy;
}

# Start a program in the background, returning its process ID.  $script is in
# bin/ unless it has a directory of its own.  $switches are given to perl
sub start_script {
	my($box, $script, $args, $switches) = @_;
	my $pid = fork();

	die "fork: $!" unless(defined($pid));
	if(!$pid) {
		local %ENV = (%ENV, %{$box->{'env'}});
		delete @ENV{'PERLBREW_ROOT', 'PERL5OPT'};
		open(STDOUT, '>', $box->{'out'}) or die $!;
		open(STDERR, '>&STDOUT') or die $!;
		my $path = ($box->{'root'} || $root) . '/' . (($script =~ m{/}) ? $script : "bin/$script");
		exec($^X, @{$switches || []}, $path, @{$args || []}) or die "exec: $!";
	}
	return $pid;
}

# Run a script to completion, returning (exit status, output, stub log)
sub run_script {
	my $box = $_[0];
	my $pid = start_script(@_);

	# A script that loops must fail the test, not hang it
	local $SIG{ALRM} = sub { kill 'KILL', $pid; die "script timed out\n" };
	alarm 60;
	waitpid($pid, 0);
	alarm 0;
	return ($? >> 8, slurp($box->{'out'}), slurp($box->{'log'}));
}

1;
