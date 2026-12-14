#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my $CAT = perl_with_inc() . qq{ -MTest::Utils -e catbin};

my %tests = (
"$CAT t/mailboxes/mailarc-1.txt.gz | grepmail Handy"
  => ['all_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.bz2 | grepmail Handy"
  => ['all_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.lz | grepmail Handy"
  => ['all_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.xz | grepmail Handy"
  => ['all_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.gz | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"
  => ['not_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.bz2 | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"
  => ['not_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.lz | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"
  => ['not_handy','none'],
"$CAT t/mailboxes/mailarc-1.txt.xz | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"
  => ['not_handy','none'],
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

  unless (defined $Mail::Mbox::MessageParser::Config{'programs'}{'gzip'})
  {
    $skip{"$CAT t/mailboxes/mailarc-1.txt.gz | grepmail Handy"}
      = 'gzip support not enabled in Mail::Mbox::MessageParser';
    $skip{"$CAT t/mailboxes/mailarc-1.txt.gz | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"}
      = 'gzip support not enabled in Mail::Mbox::MessageParser';
  }

  unless (defined $Mail::Mbox::MessageParser::Config{'programs'}{'bzip2'})
  {
    $skip{"$CAT t/mailboxes/mailarc-1.txt.bz2 | grepmail Handy"}
      = 'bzip2 support not enabled in Mail::Mbox::MessageParser';
    $skip{"$CAT t/mailboxes/mailarc-1.txt.bz2 | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"}
      = 'bzip2 support not enabled in Mail::Mbox::MessageParser';
  }

  unless (defined $Mail::Mbox::MessageParser::Config{'programs'}{'lzip'})
  {
    $skip{"$CAT t/mailboxes/mailarc-1.txt.lz | grepmail Handy"}
      = 'lzip support not enabled in Mail::Mbox::MessageParser';
    $skip{"$CAT t/mailboxes/mailarc-1.txt.lz | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"}
      = 'lzip support not enabled in Mail::Mbox::MessageParser';
  }

  unless (defined $Mail::Mbox::MessageParser::Config{'programs'}{'xz'})
  {
    $skip{"$CAT t/mailboxes/mailarc-1.txt.xz | grepmail Handy"}
      = 'xz support not enabled in Mail::Mbox::MessageParser';
    $skip{"$CAT t/mailboxes/mailarc-1.txt.xz | grepmail -v -E $single_quote\$email =~ /Handy/$single_quote"}
      = 'xz support not enabled in Mail::Mbox::MessageParser';
  }

  return %skip;
}
