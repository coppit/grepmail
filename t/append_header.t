#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -m Handy t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
    => ['append_header','none'],
"grepmail -m -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt"
  => ['append_header','none'],
'grepmail -mn Handy t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
  => ['number_append_header','none'],
"grepmail -mn -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt"
  => ['number_append_header','none'],
'grepmail -m Handy t/mailboxes/mailarc-1-dos.txt'
    => ['append_header_dos','none'],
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

