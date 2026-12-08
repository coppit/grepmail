#!/usr/bin/perl

# Test where grepmail keeps its cache when -C isn't given, that it deletes the
# cache file of versions before 5.3300, and that it warns if the cache can't
# be set up.

use strict;

use Test::More;
use lib 't';
use Test::Utils qw( :DEFAULT read_text );
use File::Path ();
use File::Spec::Functions qw( :ALL );

plan tests => 8;

my $perl = perl_with_inc();
my $grepmail = "$perl blib/script/grepmail -q Handy t/mailboxes/mailarc-1.txt";

my $home = catdir($TEMPDIR, 'home');
File::Path::mkpath($home);

my $old_cache_file = catfile($home, '.grepmail-cache');

# ---------------------------------------------------------------------------

{
  open my $old_cache, '>', $old_cache_file or die $!;
  print $old_cache "old cache\n";
  close $old_cache;

  RunGrepmail($grepmail, { 'HOME' => $home, 'XDG_CACHE_HOME' => undef });

  is($?, 0, 'grepmail ran');
  ok(!-e $old_cache_file, 'The old cache file is deleted');
  ok(CacheFiles(catdir($home, '.cache', 'grepmail')),
    'The cache is in ~/.cache/grepmail');
}

# ---------------------------------------------------------------------------

{
  my $xdg_cache_home = catdir($TEMPDIR, 'xdg_cache');

  RunGrepmail($grepmail, { 'HOME' => $home, 'XDG_CACHE_HOME' => $xdg_cache_home });

  ok(CacheFiles(catdir($xdg_cache_home, 'grepmail')),
    'The cache is in $XDG_CACHE_HOME/grepmail');

  # A relative $XDG_CACHE_HOME is ignored
  File::Path::rmtree(catdir($home, '.cache'));

  RunGrepmail($grepmail, { 'HOME' => $home, 'XDG_CACHE_HOME' => 'relative' });

  ok(CacheFiles(catdir($home, '.cache', 'grepmail')),
    'A relative $XDG_CACHE_HOME is ignored');
}

# ---------------------------------------------------------------------------

{
  # A cache file from an old version, given with -C
  my $cache_file = catfile($TEMPDIR, 'cache_file');

  open my $file, '>', $cache_file or die $!;
  close $file;

  my $stderr = catfile($TEMPDIR, 'cache_directory.stderr');

  my $command = "$perl blib/script/grepmail -C $cache_file";
  RunGrepmail("$command Handy t/mailboxes/mailarc-1.txt 2>$stderr", { 'HOME' => $home });

  is($?, 0, 'grepmail ran without a cache');

  my $errors = read_text($stderr, 1);
  like($errors, qr/Disabling cache/, 'grepmail says why it has no cache');

  RunGrepmail("$command -q Handy t/mailboxes/mailarc-1.txt 2>$stderr", { 'HOME' => $home });
  is(read_text($stderr, 1), '', '-q keeps it quiet');
}

# ---------------------------------------------------------------------------

sub RunGrepmail
{
  my $command = shift;
  my $environment = shift;

  local %ENV = %ENV;

  foreach my $variable (keys %$environment)
  {
    if (defined $environment->{$variable})
    {
      $ENV{$variable} = $environment->{$variable};
    }
    else
    {
      delete $ENV{$variable};
    }
  }

  my $stdout = catfile($TEMPDIR, 'cache_directory.stdout');

  system "$command >$stdout";
}

# ---------------------------------------------------------------------------

sub CacheFiles
{
  my $directory = shift;

  opendir my $directory_handle, $directory or return 0;
  my @files = grep { !/^\./ } readdir $directory_handle;
  closedir $directory_handle;

  return scalar @files;
}
