use strict;
use warnings;

use File::Spec;
use FindBin qw($Bin);
use Test::More;

eval { require Test::Perl::Critic; 1 }
  or plan skip_all => 'Test::Perl::Critic required for this test';

my $rc_file = File::Spec->catfile($Bin, 'perlcriticrc');
Test::Perl::Critic->import(-r $rc_file ? (-profile => $rc_file) : ());

Test::Perl::Critic::all_critic_ok('grepmail', 'lib');
