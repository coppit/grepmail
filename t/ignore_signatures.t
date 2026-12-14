#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -ibS Free t/mailboxes/mailarc-1.txt'
  => ['ignore_signatures','none'],
"grepmail -S ${single_quote}So I got Unix$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','none'],
"grepmail -X $single_quote={75,}$single_quote -S ${single_quote}61 2 9844 5381$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','none'],
"grepmail -iS -E $single_quote\$email_body =~ /Free/$single_quote t/mailboxes/mailarc-1.txt"
  => ['ignore_signatures','none'],
"grepmail -S -E $single_quote\$email =~ /So I got Unix/$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','none'],
"grepmail -X $single_quote={75,}$single_quote -S -E $single_quote\$email =~ /61 2 9844 5381/$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','none'],
'grepmail -ibS Free t/mailboxes/mailarc-1-dos.txt'
  => ['ignore_signatures_dos','none'],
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

