#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail ${single_quote}an example to show${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['decoded_qp','none'],
"grepmail pineapple t/mailboxes/mailarc-encoded.txt"
  => ['decoded_base64','none'],
"grepmail -h ${single_quote}Quarterly reportdraft${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail -Y ${single_quote}^Subject:${single_quote} ${single_quote}Quarterly report${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail -b ${single_quote}Quarterly report${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['none','none'],
"grepmail Friday t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail -M Friday t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail watermelon t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail ${single_quote}hidden binary${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['none','none'],
"grepmail ZHJhZnQ t/mailboxes/mailarc-encoded.txt"
  => ['none','none'],
"grepmail -U ZHJhZnQ t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail -U pineapple t/mailboxes/mailarc-encoded.txt"
  => ['none','none'],
"grepmail -U -E ${single_quote}\$email =~ /an example to show/${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['none','none'],
"grepmail -v pineapple t/mailboxes/mailarc-encoded.txt"
  => ['decoded_not_pineapple','none'],
"grepmail -E ${single_quote}\$B =~ /pineapple/${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['decoded_base64','none'],
"grepmail -E ${single_quote}\$H =~ /Quarterly report/ && \$E =~ /watermelon/${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['decoded_multipart','none'],
"grepmail -E ${single_quote}\$email =~ /an example to show/${single_quote} t/mailboxes/mailarc-encoded.txt"
  => ['decoded_qp','none'],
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

