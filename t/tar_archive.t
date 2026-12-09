#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use Test::Utils qw( read_text write_text );
use File::Spec::Functions qw( :ALL );

unless (Module_Installed('Archive::Tar'))
{
  plan skip_all => 'Archive::Tar is needed to make the test archives';
}

require Archive::Tar;

my %tests = (
"grepmail -r Handy $TEMPDIR/maildir.tar"
  => ['tar_maildir_count','none'],
"grepmail -n -B Handy $TEMPDIR/maildir.tar"
  => ['tar_maildir_line_numbers','none'],
"grepmail -r Handy $TEMPDIR/unsafe.tar"
  => ['tar_unsafe_count', $^O eq 'MSWin32' ? 'tar_unsafe_windows' : 'tar_unsafe'],
);

my %expected_errors = (
);

# A Maildir, an mbox, and a Maildir++ subfolder whose "new" and "tmp" are
# empty, so that only the directory entries in the archive create them.
my $mbox = read_text(catfile('t','mailboxes','mailarc-2.txt'));

my $maildir_tar = Archive::Tar->new;
$maildir_tar->add_data("Maildir/$_", '', { type => Archive::Tar::Constant::DIR() })
  foreach qw( cur new tmp .Sub .Sub/cur .Sub/new .Sub/tmp );
$maildir_tar->add_data('Maildir/cur/1700000000.M1P100.example:2,S', <<'END');
From: Alice <alice@example.com>
Subject: First
Date: Tue, 14 Nov 2023 22:00:00 +0000

Handy note number one.
END
$maildir_tar->add_data('Maildir/new/1700000100.M2P100.example', <<'END');
From: carol@example.com
Subject: Second
Date: Wed, 15 Nov 2023 10:00:00 +0000

Handy note number two.
END
$maildir_tar->add_data('Maildir/.Sub/cur/1700000200.M3P100.example:2,', <<'END');
From: erin@example.com
Subject: In a subfolder
Date: Thu, 16 Nov 2023 08:00:00 +0000

Handy note in a subfolder.
END
$maildir_tar->write("$TEMPDIR/maildir.tar");

# Entries that would be written outside the extraction directory, and a link
# that would let a later entry do so. On Windows, Archive::Tar stores
# "safe/../../outside" as "../outside", which is already tested.
my $unsafe_tar = Archive::Tar->new;
$unsafe_tar->add_data('../outside', $mbox);
$unsafe_tar->add_data('safe/../../outside', $mbox) unless $^O eq 'MSWin32';
$unsafe_tar->add_data('safe/link', '',
  { type => Archive::Tar::Constant::SYMLINK(), linkname => '/' });
$unsafe_tar->add_data('safe/inbox', $mbox);
$unsafe_tar->add_data('/absolute/inbox', $mbox);
$unsafe_tar->write("$TEMPDIR/unsafe.tar");

# The archives are extracted here, which must be empty afterwards
mkdir "$TEMPDIR/extract", 0700;
$ENV{'TMPDIR'} = "$TEMPDIR/extract";

plan tests => scalar (keys %tests) * 2 + 2;

foreach my $test (sort keys %tests) 
{
  print "Running test:\n  $test\n";

  TestIt($test, $tests{$test}, $expected_errors{$test});
}

ok(!-e "$TEMPDIR/outside", 'Nothing was extracted outside the directory');

opendir my $dir_handle, "$TEMPDIR/extract";
my @left = grep { !/^\.\.?$/ } readdir $dir_handle;
closedir $dir_handle;
is_deeply(\@left, [], 'The extraction directory was deleted');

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
  foreach my $file ($test_stdout, $test_stderr)
  {
    # Paths that grepmail finds use "/", even on Windows
    (my $tempdir_slashes = $TEMPDIR) =~ s#\\#/#g;
    my $output = read_text($file);
    $output =~ s/\Q$TEMPDIR\E/TEMPDIR/g;
    $output =~ s/\Q$tempdir_slashes\E/TEMPDIR/g;
    write_text($file, $output);
  }

  my $real_stdout = catfile('t','results',$stdout_file);
  my $real_stderr = catfile('t','results',$stderr_file);

  Do_Diff($test_stdout,$real_stdout);
  Do_Diff($test_stderr,$real_stderr);
}
