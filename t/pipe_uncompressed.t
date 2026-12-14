#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my $CAT = perl_with_inc() . qq{ -MTest::Utils -e catbin};

my %tests = (
qq{$CAT t/mailboxes/mailarc-1.txt | grepmail -v Handy}
  => ['not_handy','none'],
qq{$CAT t/mailboxes/mailarc-1.txt | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote}
  => ['not_handy','none'],
);

my %expected_errors = (
);

plan tests => scalar (keys %tests) * 2;

my %skip = SetSkip(\%tests);

foreach my $test (sort keys %tests) 
{
  print "Running test:\n  $test\n";

  SKIP:
  {
    skip("$skip{$test}",2) if exists $skip{$test};

    Test_Grepmail($test, $tests{$test}, $expected_errors{$test});
  }
}

# ---------------------------------------------------------------------------

sub SetSkip
{
  my %tests = %{ shift @_ };

  my %skip;

  return %skip;
}

# ---------------------------------------------------------------------------

