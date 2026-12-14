#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -v Handy t/mailboxes/mailarc-1.txt'
  => ['not_handy','none'],
'grepmail -hbv Handy t/mailboxes/mailarc-1.txt'
  => ['not_header_body_handy','none'],
'grepmail -bv Handy t/mailboxes/mailarc-1.txt'
  => ['not_body_handy','none'],
'grepmail -hv Handy t/mailboxes/mailarc-1.txt'
  => ['not_header_handy','none'],
"grepmail -v -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['not_handy','none'],
"grepmail -v -E $single_quote\$email_header =~ /Handy/ && \$email_body =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['not_header_body_handy','none'],
"grepmail -Y $single_quote.*$single_quote -bv Handy t/mailboxes/mailarc-1.txt"
  => ['none','y_with_b'],
"grepmail -Y $single_quote.*$single_quote -v Handy t/mailboxes/mailarc-1.txt"
  => ['not_header_handy','none'],
"grepmail -v -E $single_quote\$email_body =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['not_body_handy','none'],
"grepmail -v -E $single_quote\$email_header =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['not_header_handy','none'],
);

my %expected_errors = (
"grepmail -Y $single_quote.*$single_quote -bv Handy t/mailboxes/mailarc-1.txt"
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

