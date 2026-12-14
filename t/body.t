#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -b mime t/mailboxes/mailarc-1.txt'
  => ['body_mime','none'],
'grepmail -b Handy t/mailboxes/mailarc-1.txt'
  => ['body_handy','none'],
"grepmail -Y $single_quote.*$single_quote -b Handy t/mailboxes/mailarc-1.txt"
  => ['none','y_with_b'],
'grepmail -b mime t/mailboxes/mailarc-1-dos.txt'
  => ['body_mime_dos','none'],
'grepmail -b "my$" t/mailboxes/mailarc-1.txt'
  => ['body_my','none'],
'grepmail -b "my$" t/mailboxes/mailarc-1-dos.txt'
  => ['body_my_dos','none'],
);

my %expected_errors = (
"grepmail -Y $single_quote.*$single_quote -b Handy t/mailboxes/mailarc-1.txt"
  => 1,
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

