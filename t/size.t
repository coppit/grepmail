#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail Handy -s $single_quote<=2000$single_quote t/mailboxes/mailarc-1.txt"
  => ['size_handy','none'],
"grepmail -E $single_quote\$email =~ /Handy/$single_quote -s $single_quote<=2000$single_quote t/mailboxes/mailarc-1.txt"
  => ['size_handy','none'],
'grepmail -s 1300-1500 t/mailboxes/mailarc-1.txt'
  => ['all_luikeith','none'],
"grepmail -s $single_quote>3000$single_quote t/mailboxes/mailarc-1.txt"
  => ['size_2','none'],
'grepmail -s 1211 t/mailboxes/mailarc-1.txt'
  => ['size_3','none'],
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

