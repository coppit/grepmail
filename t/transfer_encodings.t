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

