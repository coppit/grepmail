#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail Handy -d "before July 9 1998" t/mailboxes/mailarc-1.txt'
  => ['date_2','none'],
'grepmail -d "before July 15 1998" t/mailboxes/mailarc-1.txt'
  => ['date_1','none'],
'grepmail -d "after armageddon" Handy t/mailboxes/mailarc-1.txt'
  => ['none','invalid_date_1'],
'grepmail -d "before 7/15/1998" t/mailboxes/mailarc-2.txt'
  => ['date_3','none'],
'grepmail -d "" t/mailboxes/mailarc-2.txt'
  => ['none','none'],
"grepmail -E $single_quote\$email =~ /Handy/$single_quote -d \"before July 9 1998\" t/mailboxes/mailarc-1.txt"
  => ['date_2','none'],
"grepmail -d \"after armageddon\" -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','invalid_date_1'],
'grepmail -d "Aug 1998" t/mailboxes/mailarc-1.txt'
  => ['date_august','none'],
);

my %expected_errors = (
'grepmail -d "after armageddon" Handy t/mailboxes/mailarc-1.txt' 
  => 1,
"grepmail -d \"after armageddon\" -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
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

