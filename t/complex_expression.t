#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail -E $single_quote\$email_body =~ /mime/$single_quote t/mailboxes/mailarc-1.txt"
  => ['body_mime','none'],
"grepmail -E $single_quote\$email_header =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['header_handy','none'],
"grepmail -E $single_quote\$email_header =~ /^From.*aarone/$single_quote t/mailboxes/mailarc-1.txt"
  => ['header_aarone','none'],
"grepmail -E $single_quote\$email_header =~ /Handy/ && \$email_body =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['header_body_handy','none'],
"grepmail -E $single_quote\$email_body =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['body_handy','none'],
"grepmail -E $single_quote\$email_header =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['header_handy','none'],
"grepmail -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy','none'],
"grepmail -E $single_quote\$email =~ /Handy/ && \$email =~ /imagecraft/i$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy_imagecraft','none'],
"grepmail -E $single_quote\$email =~ /Handy/ && \$email_header =~ /Blank/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy_blank','none'],
"grepmail -E $single_quote\$email =~ /Handy/ || \$email =~ /buffer/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy_buffer','none'],
"grepmail -i -E $single_quote\$email_header =~ /^FROM.*AARONE/$single_quote t/mailboxes/mailarc-1.txt"
  => ['header_aarone','none'],
"grepmail -w -E $single_quote\$email =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['word_handy','none'],
"grepmail -M -E $single_quote\$email =~ /LyogTW90b3Jz/$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','none'],
"grepmail -e Handy -f t/patterns t/mailboxes/mailarc-1.txt"
  => ['none','e_with_f'],
"grepmail -E $single_quote\$H =~ /Handy/ && \$B =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['header_body_handy','none'],
"grepmail -E $single_quote\$E =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy','none'],
"grepmail -E $single_quote\$email =~ /Handy/ or \$email =~ /buffer/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy_buffer','none'],
"grepmail -A List::Util=max,min -E ${single_quote}max(0,1) && \$E =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy','none'],
"grepmail -A ${single_quote}List::Util=max Scalar::Util$single_quote -E ${single_quote}max(0,1) && \$E =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['all_handy','none'],
"grepmail -A ${single_quote}Bad;Module$single_quote -E $single_quote\$E =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => ['none','a_invalid_module'],
"grepmail -A List::Util Handy t/mailboxes/mailarc-1.txt"
  => ['none','a_without_e'],
);

my %expected_errors = (
"grepmail -e Handy -f t/patterns t/mailboxes/mailarc-1.txt"
  => 1,
"grepmail -A ${single_quote}Bad;Module$single_quote -E $single_quote\$E =~ /Handy/$single_quote t/mailboxes/mailarc-1.txt"
  => 1,
"grepmail -A List::Util Handy t/mailboxes/mailarc-1.txt"
  => 1,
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
  Do_Diff($test_stderr,$real_stderr);
  Do_Diff($test_stdout,$real_stdout);
}

# ---------------------------------------------------------------------------

sub SetSkip
{
  my %tests = %{ shift @_ };

  my %skip;

  return %skip;
}

# ---------------------------------------------------------------------------

