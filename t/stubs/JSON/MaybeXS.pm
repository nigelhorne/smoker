# Test stub: JSON::PP has the same interface for what smoker uses
package JSON::MaybeXS;
use strict;
sub new { require JSON::PP; return JSON::PP->new() }
1;
