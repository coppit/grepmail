#!/usr/bin/perl

# These tests operate on a mail archive I found on the web at
# http://el.www.media.mit.edu/groups/el/projects/handy-board/mailarc.txt
# and then broke into pieces

use strict;
use warnings 'all';

# The tests' helper modules load Mail::Mbox::MessageParser too, so use the new
# one if two are being compared (see below)
BEGIN { unshift @INC, $ARGV[1] if defined $ARGV[1] }

use lib 't';
use Test::Utils qw( :DEFAULT read_text );
use FileHandle;
use Test::ConfigureGrepmail;
use File::Copy;
use File::Path ();
use File::Spec;
use File::Spec::Functions;
use IPC::Open3;
use Symbol qw(gensym);
use Config;

BEGIN
{
  # Benchmark::Timer::Compare comes with Benchmark::Timer 0.7400. Until that is on CPAN, point PERL5LIB at a checkout
  # of it: PERL5LIB=../benchmark-timer/lib:$PERL5LIB make testspeed
  die "Need Benchmark::Timer::Compare (Benchmark::Timer 0.7400 or higher). If it isn't released yet, run\n" .
    "  PERL5LIB=<benchmark-timer checkout>/lib:\$PERL5LIB make testspeed\n"
    unless eval { require Benchmark::Timer::Compare; Benchmark::Timer::Compare->VERSION('0.7400'); 1 };
}

my $path_to_perl = $Config{perlpath};

# Normally this compares grepmail with grepmail.old. Given the lib directories
# of two versions of Mail::Mbox::MessageParser, it instead compares this
# grepmail using the old version with this grepmail using the new one:
#   make testspeed MMMP_OLD=../old-mmmp/lib MMMP_NEW=../mmmp/lib
my ($OLD_MMMP_LIB, $NEW_MMMP_LIB) = @ARGV;
die "Give the lib directories of both the old and new " .
  "Mail::Mbox::MessageParser\n"
  if defined $OLD_MMMP_LIB != defined $NEW_MMMP_LIB;
foreach my $lib (grep { defined } $OLD_MMMP_LIB, $NEW_MMMP_LIB)
{
  die "No Mail/Mbox/MessageParser.pm in $lib\n"
    unless -e catfile($lib, 'Mail', 'Mbox', 'MessageParser.pm');
}

my $MAILBOX_SIZE = 10_000_000;
my $TEMP_MAILBOX = File::Spec::Functions::catfile($TEMPDIR, 'bigmailbox.txt');
# Only small emails, with no attachments, so the time spent per email shows
my $SMALL_EMAIL_MAILBOX =
  File::Spec::Functions::catfile($TEMPDIR, 'smallemailmailbox.txt');

# Each comparison runs the versions in turn until it is clear which is faster
# and by about how much (to within 20% of the difference), or that they take
# the same time to within 1%, or until this many seconds have passed. Then it
# reports the range the difference is in.
my $MAX_TIME = 180;
# Before its trials, each version runs untimed until the runs add up to about
# a second (100 ticks of the CPU clock), which sets how many runs make a trial
# and warms the file cache. One more trial is skipped.
my $SKIP = 1;
# Let the statistics alone decide how many trials each version needs
my $MINIMUM = 1;
# Time the CPU used by grepmail rather than the wall clock, which other
# programs on the machine disturb. Perl on Windows doesn't report the CPU time
# of child processes.
my $MEASURE = $^O eq 'MSWin32' ? 'wall' : 'cpu';
# Drop the fastest and slowest 20% of the trials, so a few outliers don't
# widen the ranges and drag out the run
my $TRIM = 0.2;

# The settings of $USE_CACHING and $USE_GREP for each implementation. Each
# implementation's comparison runs with its own copies of grepmail and its own
# cache directories.
my @IMPLEMENTATIONS_TO_TEST = (
'Perl',
#'Grep',
'Cache Init',
'Cache Use',
);

my %SETTINGS =
(
  'Perl' => [0,0],
  'Grep' => [0,1],
  'Cache Init' => [1,1],
  'Cache Use' => [1,0],
);

my %TESTS = (
'SIMPLE' => "grepmail library \$TEMP_MAILBOX",
#'DATE' => "grepmail library -d \"before oct 15 1998\" \$TEMP_MAILBOX",
'COMPRESSED' => "grepmail library \$TEMP_MAILBOX",
'SMALL EMAILS' => "grepmail library \$SMALL_EMAIL_MAILBOX",
#'HEADER' => "grepmail -h library \$TEMP_MAILBOX",
#'BODY' => "grepmail -b library \$TEMP_MAILBOX",
#'BODY & HEADER' => "grepmail -bh library \$TEMP_MAILBOX",
#'PIPE' => "cat \$TEMP_MAILBOX | grepmail library",
);

my $filename = CreateInputFiles();
my $small_filename = CreateSmallEmailsFile();

open(NULL, ">", File::Spec->devnull);

# To prevent a "used only once" warning
my $foo = *NULL;

if (defined $OLD_MMMP_LIB)
{
  print "Comparing grepmail with Mail::Mbox::MessageParser from\n" .
    "  Old: $OLD_MMMP_LIB\n  New: $NEW_MMMP_LIB\n";
}

foreach my $label (sort keys %TESTS)
{
  my $new_filename = $filename;
  $new_filename .= ".gz" if $label =~ /COMPRESS/;

  my $test = $TESTS{$label};
  $test =~ s/\$TEMP_MAILBOX/$new_filename/g;
  $test =~ s/\$SMALL_EMAIL_MAILBOX/$small_filename/g;

  print "\n$label: $test\n\n";

  # Old against new, one implementation at a time
  foreach my $impl (@IMPLEMENTATIONS_TO_TEST)
  {
    my %code = map { $_ => MakeRunner($test, $_, $impl) } qw(Old New);

    RunComparison("$impl: ", \%code, 'Old');
  }

  # The implementations of the new version against each other
  print "\n";

  my %code = map { $_ => MakeRunner($test, 'New', $_) } @IMPLEMENTATIONS_TO_TEST;

  RunComparison('New: ', \%code, 'Perl');
}

close NULL;

# make clean will take care of it
#END
#{
#  RemoveInputFile($TEMP_MAILBOX);
#}

################################################################################

sub RemoveInputFile
{
  my $filename = shift;

  unlink $filename;
}

################################################################################

sub CreateInputFiles
{
  my $filename = $TEMP_MAILBOX;

  my @mailboxes;

  my @letters = 'a'..'z';

  unless(-e $filename && abs((-s $filename) - $MAILBOX_SIZE) <= $MAILBOX_SIZE*.1)
  {
    print "Making input file ($MAILBOX_SIZE bytes).\n";

    my $data = read_text('t/mailboxes/mailarc-1.txt', 1);

    open FILE, ">$filename";
    binmode FILE;

    my $number = 0;

    while (-s $filename < $MAILBOX_SIZE)
    {
      print FILE $data, "\n";

      $number++;

      # Also make an email with a 1MB attachment.
      print FILE<<"EOF";
From XXXXXXXX\@XXXXXXX.XXX.XXX.XXX Sat Apr 19 19:30:45 2003
Received: from XXXXXX.XXX.XXX.XXX (XXXXXX.XXX.XXX.XXX [##.##.#.##]) by XXX.XXXXXXXX.XXX id h3JNTvkA009295 envelope-from XXXXXXXX\@XXXXXXX.XXX.XXX.XXX for <XXXXX XXXXXX.XXX>; Sat, 19 Apr 2003 19:29:57 -0400 (EDT)8f/81N9n7q
        (envelope-from XXXXXXXX\@XXXXXXX.XXX.XXX.XXX)
Date: Sat, 19 Apr 2003 19:29:50 -0400 (EDT)
From: Xxxxxxx Xxxxxxxx <xxxxxxxx\@xxxxxx.xxx.xxx.xxx>
To: "'Xxxxx Xxxxxx'" <xxxxx\@xxxxxx.xxx>
Subject: RE: FW: Xxxxxx--xxxxxx xxxxxxxx xxxxx xxxxxxx (xxx)
Message-ID: <Pine.LNX.4.44.0304191837520.30945-$number\@xxxxxxx.xxx.xxx.xxx>
MIME-Version: 1.0
Content-Type: MULTIPART/MIXED; BOUNDARY="873612032-418625252-1050794990=:31078"

  This message is in MIME format.  The first part should be readable text,
  while the remaining parts are likely unreadable without MIME-aware tools.
  Send mail to mime\@docserver.cac.washington.edu for more info.

--873612032-418625252-1050794990=:31078
Content-Type: TEXT/PLAIN; charset=US-ASCII

I am not sure if the message below went through.  I accidentally
attached too big a file with it.  Now it's nicely zipped.

--873612032-418625252-1050794990=:31078
Content-Type: APPLICATION/x-gzip; name="testera_dft_4_mchaff.tar.gz"
Content-Transfer-Encoding: BASE64
Content-ID: <Pine.LNX.4.44.0304191929500.3$number\@xxxxxxx.xxx.xxx.xxx>
Content-Description:
Content-Disposition: attachment; filename="foo.tar.gz"

EOF

      for (1 .. 1_000_000/75) {
        print FILE @letters[rand(26)] for 1..74;
        print FILE "\n";
      }

      print FILE "--873612032-418625252-1050794990=:31078--\n\n";
    }

    close FILE;
  }

  print "Making compressed input file.\n";

  unlink "$filename.gz";

  system "gzip -c --force --best $filename > $filename.gz";

  return $filename;
}

################################################################################

sub CreateSmallEmailsFile
{
  my $filename = $SMALL_EMAIL_MAILBOX;

  unless(-e $filename && abs((-s $filename) - $MAILBOX_SIZE) <= $MAILBOX_SIZE*.1)
  {
    print "Making input file of small emails ($MAILBOX_SIZE bytes).\n";

    my $data = read_text('t/mailboxes/mailarc-1.txt', 1) . "\n";

    open FILE, ">$filename";
    binmode FILE;

    print FILE $data for 1 .. int($MAILBOX_SIZE / length($data)) + 1;

    close FILE;
  }

  return $filename;
}

################################################################################

# Compares the versions of grepmail that %$code runs, printing each comparison
# with the baseline as soon as it settles, after $title, and the times at the
# end
sub RunComparison
{
  my $title = shift;
  my $code = shift;
  my $baseline = shift;

  my $compare = Benchmark::Timer::Compare::compare($code, baseline => $baseline,
    measure => $MEASURE, trim => $TRIM, skip => $SKIP, minimum => $MINIMUM,
    max_time => $MAX_TIME, batch_size => 'auto',
    on_change => sub
    {
      my ($compare, $variant, $state) = @_;

      print '  ', $title, $compare->describe($variant), "\n"
        if $state eq 'different' || $state eq 'same' || $state eq 'inconclusive';
    });

  # The times of each version, with their ranges and number of trials
  my $chart = $compare->chart;
  $chart =~ s/^/    /mg;
  print $chart;

  return;
}

################################################################################

# Returns a code reference that runs $test once with the $old_or_new grepmail
# set up as $impl, in its own copy of grepmail and its own cache directory
sub MakeRunner
{
  my $test = shift;
  my $old_or_new = shift;
  my $impl = shift;

  my $suffix = lc($old_or_new) . '.' . lc($impl);
  $suffix =~ s/ /_/g;

  my $grepmail = catfile($TEMPDIR, "grepmail.$suffix");
  my $cache = catfile($TEMPDIR, "cache.$suffix");
  my $perl = $path_to_perl;

  # This grepmail's Grepmail::MIME, from blib/lib (grepmail.old needs none)
  $perl .= ' ' . _Quote('-I' . File::Spec->rel2abs(catdir('blib', 'lib')))
    if $old_or_new eq 'New' || defined $OLD_MMMP_LIB;

  if (defined $OLD_MMMP_LIB)
  {
    copy('grepmail', $grepmail);

    my $lib = $old_or_new eq 'Old' ? $OLD_MMMP_LIB : $NEW_MMMP_LIB;
    $perl .= ' ' . _Quote('-I' . File::Spec->rel2abs($lib));
  }
  else
  {
    copy($old_or_new eq 'Old' ? 'grepmail.old' : 'grepmail', $grepmail);
  }

  Test::ConfigureGrepmail::Set_Caching_And_Grep($grepmail, @{$SETTINGS{$impl}});

  my $command = $test;
  $command =~ s/\bgrepmail\b/$perl $grepmail -C $cache/g;

  # 'Cache Use' reads the cache that its first, untimed run makes
  File::Path::rmtree($cache);

  my $cache_to_remove = $impl eq 'Cache Init' ? $cache : undef;

  return sub { _Run($command, $cache_to_remove) };
}

################################################################################

# Runs a command once, deleting the cache directory first if one is given
sub _Run
{
  my $command = shift;
  my $cache_directory = shift;

  File::Path::rmtree($cache_directory) if defined $cache_directory;

  my $pid = open3(gensym, ">&NULL", ">&STDERR", $command);
  waitpid($pid, 0);

  return;
}

################################################################################

# Quotes a command line argument for the shell, if it needs it
sub _Quote
{
  my $argument = shift;

  return $argument if $argument =~ /^[-\w.\/:=]+$/;

  return qq{"$argument"};
}
