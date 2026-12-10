#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
'grepmail -o -H . t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_headers','none'],
'grepmail -o -H . < t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_headers_stdin','none'],
'grepmail -o -n -H Handy t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_line_numbers','none'],
'grepmail -o -br Handy t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
  => ['count_handy','none'],
'grepmail -N 3 -H . t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt'
  => ['newest_3_headers','none'],
'grepmail -H -N 3 . t/mailboxes/mailarc-2.txt t/mailboxes/mailarc-1.txt'
  => ['newest_3_headers','none'],
'grepmail -N 100 -H . t/mailboxes/mailarc-1.txt'
  => ['sort_by_date_headers','none'],
'grepmail -N 0 . t/mailboxes/mailarc-1.txt'
  => ['none','n_zero'],
'grepmail -N 2 -r . t/mailboxes/mailarc-1.txt'
  => ['none','n_with_r'],
);

my %expected_errors = (
'grepmail -N 0 . t/mailboxes/mailarc-1.txt' => 1,
'grepmail -N 2 -r . t/mailboxes/mailarc-1.txt' => 1,
);

plan tests => scalar (keys %tests) * 2;

my %skip = SetSkip(\%tests);

foreach my $test (sort keys %tests) 
{
  print "Running test:\n  $test\n";

  SKIP:
  {
    skip("$skip{$test}",2) if exists $skip{$test};

    TestIt($test, $tests{$test}, $expected_errors{$test});
  }
}

# ---------------------------------------------------------------------------

sub TestIt
{
  my $test = shift;
  my ($stdout_file,$stderr_file) = @{ shift @_ };
  my $error_expected = shift;

  my $testname = [splitdir($0)]->[-1];
  $testname =~ s#\.t##;

  my $perl = perl_with_inc();

  $test =~ s#\bgrepmail\s#$perl blib/script/grepmail -C $TEMPDIR/cache #g;

  my $test_stdout = catfile($TEMPDIR,"${testname}_$stdout_file.stdout");
  my $test_stderr = catfile($TEMPDIR,"${testname}_$stderr_file.stderr");

  system "$test 1>$test_stdout 2>$test_stderr";

  if (!$? && defined $error_expected)
  {
    ok(0,"Did not encounter an error executing the test when one was expected.\n\n");
    return;
  }

  if ($? && !defined $error_expected)
  {
    ok(0, "Encountered an error executing the test when one was not expected.\n" .
      "See $test_stdout and $test_stderr.\n\n");
    return;
  }

  my $real_stdout = catfile('t','results',$stdout_file);
  my $real_stderr = catfile('t','results',$stderr_file);

  # Compare STDERR first on the assumption that if STDOUT is different, STDERR
  # is too and contains something useful.
  Do_Diff($test_stdout,$real_stdout);
  Do_Diff($test_stderr,$real_stderr);
}

# ---------------------------------------------------------------------------

sub SetSkip
{
  my %tests = %{ shift @_ };

  my %skip;

  return %skip;
}

# ---------------------------------------------------------------------------

