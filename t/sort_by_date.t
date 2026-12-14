#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -o -H . t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_headers','none'],
'grepmail -o -H . < t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_headers_stdin','none'],
'grepmail -o -n -H Handy t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_line_numbers','none'],
'grepmail -o -br Handy t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
  => ['count_handy','none'],
'grepmail -N 3 -H . t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
  => ['newest_3_headers','none'],
'grepmail -H -N 3 . t/mailboxes/mailarc-2.txt t/mailboxes/mailarc-1.txt'
  => ['newest_3_headers','none'],
'grepmail -N 100 -H . t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_headers','none'],
'grepmail -N 0 . t/mailboxes/mailarc-1.txt'
  => ['none','n_zero'],
'grepmail -N 2 -r . t/mailboxes/mailarc-1.txt'
  => ['none','n_with_r'],
);

my %expected_errors = (
'grepmail -N 0 . t/mailboxes/mailarc-1.txt' => 1,
'grepmail -N 2 -r . t/mailboxes/mailarc-1.txt' => 1,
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

