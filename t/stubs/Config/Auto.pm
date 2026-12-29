# Test stub: never remove build trees during a test
package Config::Auto;
sub parse { return { clean_after_test => 0 } }
1;
