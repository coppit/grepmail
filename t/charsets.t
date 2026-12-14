#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail -f t/charset_patterns/cafe_utf8 t/mailboxes/mailarc-charsets.txt"
  => ['charset_anna','none'],
"grepmail -f t/charset_patterns/cafe_latin1 t/mailboxes/mailarc-charsets.txt"
  => ['charset_anna','none'],
"grepmail -i -f t/charset_patterns/cafe_utf8 -b t/mailboxes/mailarc-charsets.txt"
  => ['charset_anna','none'],
"grepmail -U -f t/charset_patterns/cafe_utf8 t/mailboxes/mailarc-charsets.txt"
  => ['none','none'],
"grepmail -f t/charset_patterns/naive t/mailboxes/mailarc-charsets.txt"
  => ['charset_ben','none'],
"grepmail -h -f t/charset_patterns/resume t/mailboxes/mailarc-charsets.txt"
  => ['charset_ben','none'],
"grepmail -f t/charset_patterns/nihon t/mailboxes/mailarc-charsets.txt"
  => ['charset_chie','none'],
"grepmail -h -f t/charset_patterns/kaigi t/mailboxes/mailarc-charsets.txt"
  => ['charset_chie','none'],
"grepmail -f t/charset_patterns/gruesse t/mailboxes/mailarc-charsets.txt"
  => ['charset_dirk','none'],
"grepmail -f t/charset_patterns/euro t/mailboxes/mailarc-charsets.txt"
  => ['charset_eve','none'],
"grepmail -i -f t/charset_patterns/privet_upper t/mailboxes/mailarc-charsets.txt"
  => ['charset_fyodor','none'],
"grepmail -f t/charset_patterns/privet_upper t/mailboxes/mailarc-charsets.txt"
  => ['none','none'],
"grepmail cafe t/mailboxes/mailarc-charsets.txt"
  => ['charset_gus','none'],
"grepmail -E ${single_quote}\$B =~ /caf\\x{e9}/${single_quote} t/mailboxes/mailarc-charsets.txt"
  => ['charset_anna','none'],
"grepmail -i -E ${single_quote}\$E =~ /\\x{41f}\\x{420}\\x{418}/${single_quote} t/mailboxes/mailarc-charsets.txt"
  => ['charset_fyodor','none'],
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

