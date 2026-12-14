#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -r . t/mailboxes/mailseparators.txt'
  => ['count_all','none'],
"grepmail -r -E $single_quote\$email_body =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt"
  => ['count_handy','none'],
'grepmail -br Handy t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
  => ['count_handy','none'],
'grepmail -br Handy t/mailboxes/mailarc-1-dos.txt t/mailboxes/mailarc-2.txt'
  => ['count_handy_dos','none'],
"grepmail -r ${single_quote}board\$$single_quote t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-1-dos.txt"
  => ['count_board_unix_dos','none'],
"grepmail -r ${single_quote}board\$$single_quote t/mailboxes/mailarc-1-dos.txt t/mailboxes/mailarc-1.txt"
  => ['count_board_dos_unix','none'],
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

