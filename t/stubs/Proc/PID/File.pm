# Test stub: nobody else ever holds the lock
package Proc::PID::File;
use SmokerStub;
sub new {
	my($class, %args) = @_;
	SmokerStub::record("lock name=$args{'name'} verify=$args{'verify'}");
	return bless {}, $class;
}
sub alive { return 0 }
sub touch { return }
sub release { SmokerStub::record('lock released') }
1;
