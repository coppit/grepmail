#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"$set_env MAILDIR=t/mailboxes$command_separator grepmail Handy mailarc-1.txt"
  => ['all_handy','none'],
"$set_env MAILDIR=t/mailboxes$command_separator grepmail -d \"before July 15 1998\" mailarc-1.txt"
  => ['date_1','none'],
# With -R, a mailbox or directory found through MAILDIR (RT 151209)
"$set_env MAILDIR=t/mailboxes$command_separator grepmail -R -r Handy mailarc-1.txt"
  => ['count_handy_maildir','none'],
"$set_env MAILDIR=t/mailboxes$command_separator grepmail -R -l . directory"
  => ['list_maildir_directory','none'],
# Wildcards that the shell passed through are expanded in MAILDIR (RT 151209)
"$set_env MAILDIR=t/mailboxes$command_separator grepmail -l . \"directory/*\""
  => ['list_maildir_directory','none'],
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

