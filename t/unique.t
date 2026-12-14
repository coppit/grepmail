#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail Handy -u t/mailboxes/mailarc-1.txt'
  => ['unique_handy','none'],
"grepmail -E $single_quote\$email =~ /Handy/$single_quote -u t/mailboxes/mailarc-1.txt"
  => ['unique_handy','none'],
"grepmail -i $single_quote\$email_body =~ /imagecraft/$single_quote -u t/mailboxes/mailarc-1.txt"
  => ['unique_body_imagecraft','none'],
'grepmail -u t/mailboxes/mailarc-1.txt'
  => ['unique_all_1','none'],
'grepmail -u t/mailboxes/mailarc-3.txt'
  => ['unique_all_2','none'],
'grepmail -bi imagecraft -u t/mailboxes/mailarc-1.txt'
  => ['unique_body','none'],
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

  $skip{"grepmail -i $single_quote\$email_body =~ /imagecraft/$single_quote -u t/mailboxes/mailarc-1.txt"} =
    'unimplemented';

  return %skip;
}

# ---------------------------------------------------------------------------

