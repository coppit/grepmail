#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail ${single_quote}R&D budget${single_quote} t/mailboxes/mailarc-readable.txt"
  => ['readable_hana','none'],
"grepmail ${single_quote}an important meeting${single_quote} t/mailboxes/mailarc-readable.txt"
  => ['readable_hana','none'],
"grepmail secretscript t/mailboxes/mailarc-readable.txt"
  => ['none','none'],
"grepmail highlight t/mailboxes/mailarc-readable.txt"
  => ['none','none'],
"grepmail -U highlight t/mailboxes/mailarc-readable.txt"
  => ['readable_hana','none'],
"grepmail -f t/charset_patterns/euro5 t/mailboxes/mailarc-readable.txt"
  => ['readable_hana','none'],
"grepmail -f t/charset_patterns/naive_nbsp t/mailboxes/mailarc-readable.txt"
  => ['readable_ivan','none'],
"grepmail -f t/charset_patterns/cafe_nfd -b t/mailboxes/mailarc-readable.txt"
  => ['readable_hana_jun','none'],
"grepmail -f t/charset_patterns/cafe_utf8 -b t/mailboxes/mailarc-readable.txt"
  => ['readable_hana_jun','none'],
"grepmail -f t/charset_patterns/resume_pdf t/mailboxes/mailarc-readable.txt"
  => ['readable_kim','none'],
"grepmail ${single_quote}quarterly report.txt${single_quote} t/mailboxes/mailarc-readable.txt"
  => ['readable_kim','none'],
"grepmail -u ${single_quote}Duplicate body${single_quote} t/mailboxes/mailarc-readable.txt"
  => ['readable_lee_unique','none'],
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

