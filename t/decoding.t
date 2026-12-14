#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail -h -f t/charset_patterns/cafe_utf8 t/mailboxes/mailarc-decoding.txt"
  => ['decoding_quinn','none'],
"grepmail lighthouse t/mailboxes/mailarc-decoding.txt"
  => ['decoding_ray','none'],
"grepmail -U lighthouse t/mailboxes/mailarc-decoding.txt"
  => ['none','none'],
"grepmail -f t/charset_patterns/naive t/mailboxes/mailarc-decoding.txt"
  => ['decoding_sam','none'],
"grepmail -f t/charset_patterns/zhongwen t/mailboxes/mailarc-decoding.txt"
  => ['decoding_tess','none'],
"grepmail -f t/charset_patterns/euro_sign t/mailboxes/mailarc-decoding.txt"
  => ['decoding_uma','none'],
"grepmail -E ${single_quote}\$B =~ /alpha\\s+beta/${single_quote} t/mailboxes/mailarc-decoding.txt"
  => ['decoding_vic','none'],
"grepmail -E ${single_quote}\$B =~ /alphabeta/${single_quote} t/mailboxes/mailarc-decoding.txt"
  => ['none','none'],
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

