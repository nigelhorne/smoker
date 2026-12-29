#!/usr/bin/env perl

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/../lib";
use Test::More;
use Smoker::Dist qw(is_safe_name latest_versions);

ok(is_safe_name('A/AB/ABC-X/Foo-Bar_Baz-v1.2.3+x~y.tar.gz'), 'ordinary name');
foreach my $name(undef, '', '-rf', 'a b', 'a$b', 'a`b', 'a;b', 'a"b', "a'b", 'a\\b', 'a|b', 'a&b', "a\nb", "a\n", 'a@b') {
	ok(!is_safe_name($name), 'unsafe: ' . (defined($name) ? $name : 'undef'));
}

# Each pair is (older, newer) by CPAN's rules
foreach my $pair(['1.2.9', '1.2.10'], ['v1.9.0', 'v1.10.0'], ['9.0', '10.0'], ['0.10', '0.9'], ['1.0', '1.0_01']) {
	my @names = map { "A/AB/ABC/Foo-$_.tar.gz" } @{$pair};

	foreach my $order([@names], [reverse @names]) {
		is_deeply(latest_versions($order), [$names[1]], "$pair->[1] beats $pair->[0]");
	}
}

is_deeply(latest_versions([]), [], 'empty list');
is_deeply(latest_versions(['A/AB/ABC/Foo-2-Bar-1.0', 'A/AB/ABC/Foo-3.0', 'X/XY/XYZ/Foo-1.0']),
	['A/AB/ABC/Foo-2-Bar-1.0', 'A/AB/ABC/Foo-3.0', 'X/XY/XYZ/Foo-1.0'],
	'different distributions and authors are kept apart');
is_deeply(latest_versions(['A/AB/ABC/odd.tar.gz', 'A/AB/ABC/odder']),
	['A/AB/ABC/odd.tar.gz', 'A/AB/ABC/odder'], 'names with no version are kept');

done_testing();
