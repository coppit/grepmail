#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );
use ExtUtils::Command;

my %tests = (
"grepmail -Rq Handy $TEMPDIR/directory"
  => ['recursive','none'],
"grepmail -Rq -E $single_quote\$email =~ /Handy/$single_quote $TEMPDIR/directory"
  => ['recursive','none'],
"grepmail -Lq Handy $TEMPDIR/directory_with_links"
  => ['recursive2','none'],
"grepmail -Rq Handy $TEMPDIR/directory_with_links"
  => ['recursive','none'],
);

my %expected_errors = (
);

# Copy over the files so that there are no version control directories in our
# search directory. I could use File::Copy, but it doesn't support globbing
# and multiple-file copying. :(
{
  my @old_argv = @ARGV;
  mkdir "$TEMPDIR/directory", 0700;
  @ARGV = ('t/mailboxes/directory/*txt*', "$TEMPDIR/directory");
  cp();
  mkdir "$TEMPDIR/directory_with_links", 0700;

  # Ignore the failed links. We'll let SetSkip deal with the test cases for
  # systems that don't support it.
  eval {
    symlink("$TEMPDIR/directory", "$TEMPDIR/directory_with_links/symlink");
    mkdir "$TEMPDIR/directory_with_links/subdir", 0700;
    link("$TEMPDIR/directory/mailarc-2.txt", "$TEMPDIR/directory_with_links/subdir/link.txt");
  };
  @ARGV = @old_argv;
}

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

sub SymlinksAndLinksWork
{
  return (-e 'directory_with_links/symlink/mailarc-1.txt') && 
      (-s 'directory_with_links/symlink/mailarc-1.txt' == 64865) && 
      (-e 'directory_with_links/subdir/link.txt') &&
      (-s 'directory_with_links/subdir/link.txt' == 64865);
}

# ---------------------------------------------------------------------------

sub SetSkip
{
  my %tests = %{ shift @_ };

  my %skip;

  unless ( SymlinksAndLinksWork() ) {
    $skip{"grepmail -Lq Handy $TEMPDIR/directory_with_links"} =
      'Links or symbolic links are not supported on this platform';
    $skip{"grepmail -Rq Handy $TEMPDIR/directory_with_links"} =
      'Links or symbolic links are not supported on this platform';
  }

  return %skip;
}

# ---------------------------------------------------------------------------

