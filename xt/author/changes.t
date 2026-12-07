use strict;
use warnings;

use Test::More;

eval { require Test::CPAN::Changes; 1 }
  or plan skip_all => 'Test::CPAN::Changes required for this test';

Test::CPAN::Changes::changes_ok();
