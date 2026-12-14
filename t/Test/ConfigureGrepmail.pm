package Test::ConfigureGrepmail;

use strict;
use Test::Utils qw( read_text write_text );

sub Set_Caching_And_Grep
{
  my $filename = shift;
  my $enable_caching = shift;
  my $enable_grep = shift;

  my $code = read_text($filename, 1);

  $code =~ s/^((?:our )?\$USE_CACHING) = \d+;/$1 = $enable_caching;/m;
  $code =~ s/^((?:our )?\$USE_GREP) = \d+;/$1 = $enable_grep;/m;

  write_text($filename, $code);
}

1;
