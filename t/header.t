#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -h Handy t/mailboxes/mailarc-1.txt'
  => ['header_handy','none'],
'grepmail -h "^From.*aarone" t/mailboxes/mailarc-1.txt'
  => ['header_aarone','none'],
'grepmail -hb Handy t/mailboxes/mailarc-1.txt'
  => ['header_body_handy','none'],
'grepmail -h Handy t/mailboxes/mailarc-1.txt'
  => ['header_handy','none'],
'grepmail -h Handy t/mailboxes/mailarc-1-dos.txt'
  => ['header_handy_dos','none'],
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

