package Smoker::Dist;

# Handling of distribution names, shared by smoker and smokerdaemon.  It has to
#	compile on every Perl that smokerloop visits

use strict;
use warnings;

require Exporter;
use vars qw(@ISA @EXPORT_OK $VERSION);
@ISA = ('Exporter');
@EXPORT_OK = qw(is_safe_name latest_versions);
$VERSION = '0.01';

use CPAN::Version;

# Nothing here means anything to the shell or inside a Perl string
my $safe_name = qr{\A[A-Za-z0-9][A-Za-z0-9_.+~/-]*\z};

# Path and distribution, then version, then optional -TRIAL and suffix
my $versioned_name = qr{\A(.+?)-(v?\d[\d._]*)(?:-TRIAL\d*)?(?:\.(?:tar\.(?:gz|bz2)|tgz|zip))?\z};

sub is_safe_name {
	my $name = shift;

	return (defined($name) && ($name =~ $safe_name)) ? 1 : 0;
}

sub latest_versions {
	my $names = shift;
	my(%newest, %version_of);

	foreach my $name(@{$names}) {
		my($dist, $version) = _split_name($name);

		if((!exists($newest{$dist})) || CPAN::Version->vgt($version, $version_of{$dist})) {
			$newest{$dist} = $name;
			$version_of{$dist} = $version;
		}
	}
	my @latest = sort values %newest;

	return \@latest;
}

# Purpose: separate a distribution's name from its version
# Entry: a distribution path, with or without its suffix
# Exit: (name, version); an unrecognised name is returned whole, with version 0,
#	so that it is never mistaken for another release of something else
# Side effects: none
sub _split_name {
	my $name = shift;
	my @parts = $name =~ $versioned_name;

	return @parts ? @parts : ($name, 0);
}

1;

__END__

=encoding utf-8

=head1 NAME

Smoker::Dist - distribution names as smoker and smokerdaemon see them

=head1 SYNOPSIS

    use Smoker::Dist qw(is_safe_name latest_versions);

    my @safe = grep { is_safe_name($_) } @announced;
    my $queue = latest_versions(\@safe);

=head1 SUBROUTINES

=head2 is_safe_name

Purpose: decide whether a name from the network may be put on a shell command
line and into Perl code.

Arguments: the name.

Returns: 1 if it is safe, otherwise 0.

Side effects: none.

Usage: C<is_safe_name($name)>

=head3 EXAMPLE

    is_safe_name('A/AB/ABC/Foo-1.0.tar.gz');    # 1
    is_safe_name('A/AB/ABC/Foo$(id)-1.0');      # 0

=head3 API SPECIFICATION

=head4 input

    { name => { type => 'string', optional => 1 } }

=head4 output

    { type => 'boolean' }

=head3 MESSAGES

None.

=head3 FORMAL SPECIFICATION

    is_safe_name : STRING → 𝔹
    ∀ s : STRING • is_safe_name s ⇔ s ≠ ⟨⟩ ∧ head s ∈ alnum ∧ ran s ⊆ alnum ∪ {_, ., +, ~, /, -}

=head2 latest_versions

Purpose: keep only the newest release of each distribution, comparing versions
as CPAN does, so that 1.2.10 is newer than 1.2.9 but 0.10 is older than 0.9.

Arguments: a reference to a list of distribution paths.

Returns: a reference to a sorted list of the newest releases.  Releases by
different authors are treated as different distributions.

Side effects: none.

Usage: C<latest_versions(\@names)>

=head3 EXAMPLE

    latest_versions(['A/AB/ABC/Foo-1.2.9', 'A/AB/ABC/Foo-1.2.10']);
    # ['A/AB/ABC/Foo-1.2.10']

=head3 API SPECIFICATION

=head4 input

    { names => { type => 'arrayref' } }

=head4 output

    { type => 'arrayref' }

=head3 MESSAGES

None.

=head3 FORMAL SPECIFICATION

    latest_versions : seq NAME → seq NAME
    ∀ ns : seq NAME; r : ran(latest_versions ns) •
        r ∈ ran ns ∧ ¬(∃ n : ran ns • dist n = dist r ∧ version n > version r)

=head1 LIMITATIONS

A name whose version isn't a hyphen followed by digits, such as Foo-1.0a, is
treated as a distribution of its own, so older releases of it are not dropped.

=cut
