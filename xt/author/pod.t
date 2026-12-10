use strict;
use warnings;

use Test::More;

eval { require Test::Pod; Test::Pod->VERSION(1.41); 1 }
  or plan skip_all => 'Test::Pod 1.41 required for testing POD';

Test::Pod::all_pod_files_ok('grepmail', Test::Pod::all_pod_files('lib'));
