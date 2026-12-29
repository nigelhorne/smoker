# Test stub
package Proc::Killfam;
sub import { *{caller() . '::killfam'} = \&killfam }
sub killfam { return 0 }
1;
