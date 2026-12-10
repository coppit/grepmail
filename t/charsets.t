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

