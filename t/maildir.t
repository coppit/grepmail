#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use Test::Utils qw( read_text write_text );
use File::Spec::Functions qw( :ALL );

my %tests = (
"grepmail Handy $TEMPDIR/Maildir"
  => ['maildir_delivery_order','none'],
"grepmail -o Handy $TEMPDIR/Maildir"
  => ['maildir_date_order','none'],
"grepmail -n -B Handy $TEMPDIR/Maildir"
  => ['maildir_line_numbers','none'],
"grepmail -H -j F . $TEMPDIR/Maildir"
  => ['maildir_flagged','none'],
"grepmail -H -j A . $TEMPDIR/Maildir"
  => ['maildir_answered','none'],
"grepmail mbox $TEMPDIR/Maildir"
  => ['maildir_from_quoting','none'],
"grepmail -Rr Handy $TEMPDIR/Maildir"
  => ['maildir_recursive_count','none'],
"grepmail -l Handy $TEMPDIR/Maildir"
  => ['maildir_list','none'],
);

my %expected_errors = (
);

# File names in a Maildir have a colon before the flags, which Windows doesn't
# allow. Maildir readers there use "!" instead.
my $info_separator = $^O eq 'MSWin32' ? '!' : ':';

# Delivered in the order 1, 2, 3, but sent in the order 3, 1, 2. The third
# came in with an mbox "From " line in its body, which needs quoting.
my %messages = (
  "cur/1700000000.M1P100.example${info_separator}2,S" => <<'END',
Return-Path: <alice@example.com>
From: Alice <alice@example.com>
To: bob@example.com
Subject: First delivered
Date: Tue, 14 Nov 2023 22:00:00 +0000

Handy note number one.
END
  "cur/1700000100.M2P100.example${info_separator}2,FRS" => <<'END',
From: carol@example.com
To: bob@example.com
Subject: Second delivered
Date: Wed, 15 Nov 2023 10:00:00 +0000

Handy note number two.
END
  "new/1700000200.M3P100.example" => <<'END',
From: Dave <dave@example.com>
To: bob@example.com
Subject: Third delivered
Date: Mon, 13 Nov 2023 08:00:00 +0000

Handy note number three, about mbox files.
From the start of this line, it needs quoting.
>From here too.
END
  ".Sub/cur/1700000300.M4P100.example${info_separator}2,S" => <<'END',
From: erin@example.com
To: bob@example.com
Subject: In a subfolder
Date: Thu, 16 Nov 2023 08:00:00 +0000

Handy note in a subfolder.
END
);

foreach my $folder ('', '/.Sub')
{
  mkdir "$TEMPDIR/Maildir$folder", 0700;
  mkdir "$TEMPDIR/Maildir$folder/$_", 0700 foreach qw(cur new tmp);
}

foreach my $name (keys %messages)
{
  write_text("$TEMPDIR/Maildir/$name", $messages{$name});
}

plan tests => scalar (keys %tests) * 2;

foreach my $test (sort keys %tests) 
{
  print "Running test:\n  $test\n";

  TestIt($test, $tests{$test}, $expected_errors{$test});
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

  # Paths in the output depend on the temporary directory
  # Paths that grepmail finds use "/", even on Windows
  (my $tempdir_slashes = $TEMPDIR) =~ s#\\#/#g;
  my $output = read_text($test_stdout);
  $output =~ s/\Q$TEMPDIR\E/TEMPDIR/g;
  $output =~ s/\Q$tempdir_slashes\E/TEMPDIR/g;
  write_text($test_stdout, $output);

  my $real_stdout = catfile('t','results',$stdout_file);
  my $real_stderr = catfile('t','results',$stderr_file);

  Do_Diff($test_stdout,$real_stdout);
  Do_Diff($test_stderr,$real_stderr);
}
