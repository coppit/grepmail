#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

# Each test is the value of GREPMAIL_OPTIONS and the command line
my %tests = (
"-H -N 3\ngrepmail . t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt"
  => ['newest_3_headers','none'],
"-N 3\ngrepmail -H . t/mailboxes/mailarc-1.txt t/mailboxes/mailarc-2.txt"
  => ['newest_3_headers','none'],
"-Y '(^From:|^TO:)'\ngrepmail Edsinger t/mailboxes/mailarc-1.txt"
  => ['header_edsinger','none'],
"   \ngrepmail -E $single_quote\$email_body =~ /mime/$single_quote t/mailboxes/mailarc-1.txt"
  => ['body_mime','none'],
"-N 0\ngrepmail Handy t/mailboxes/mailarc-1.txt"
  => ['none','n_zero'],
);

my %expected_errors = (
"-N 0\ngrepmail Handy t/mailboxes/mailarc-1.txt" => 1,
);

plan tests => scalar (keys %tests) * 2;

my $number = 0;

foreach my $test (sort keys %tests)
{
  print "Running test:\n  $test\n";

  $number++;
  TestIt($test, $tests{$test}, $expected_errors{$test}, $number);
}

# ---------------------------------------------------------------------------

sub TestIt
{
  my $test = shift;
  my ($stdout_file,$stderr_file) = @{ shift @_ };
  my $error_expected = shift;
  my $number = shift;

  my ($options, $command) = split /\n/, $test, 2;

  local $ENV{'GREPMAIL_OPTIONS'} = $options;

  my $testname = [splitdir($0)]->[-1];
  $testname =~ s#\.t##;

  my $perl = perl_with_inc();

  $command =~ s#\bgrepmail\s#$perl blib/script/grepmail -C $TEMPDIR/cache #g;

  my $test_stdout = catfile($TEMPDIR,"${testname}_${number}_$stdout_file.stdout");
  my $test_stderr = catfile($TEMPDIR,"${testname}_${number}_$stderr_file.stderr");

  system "$command 1>$test_stdout 2>$test_stderr";

  if (!$? && defined $error_expected)
  {
    ok(0,"Did not encounter an error executing the test when one was expected.\n\n");
    ok(0);
    return;
  }

  if ($? && !defined $error_expected)
  {
    ok(0, "Encountered an error executing the test when one was not expected.\n" .
      "See $test_stdout and $test_stderr.\n\n");
    ok(0);
    return;
  }

  my $real_stdout = catfile('t','results',$stdout_file);
  my $real_stderr = catfile('t','results',$stderr_file);

  Do_Diff($test_stdout,$real_stdout);
  Do_Diff($test_stderr,$real_stderr);
}
