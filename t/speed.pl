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
use Benchmark;
use Benchmark::Timer;
use Time::HiRes ();
use FileHandle;
use Test::ConfigureGrepmail;
use File::Copy;
use File::Path ();
use File::Spec;
use File::Spec::Functions;
use Config;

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

BEGIN
{
  die "Need Benchmark::Timer 0.73 or higher"
    unless $Benchmark::Timer::VERSION >= 0.73;
}

my $MAILBOX_SIZE = 10_000_000;
my $TEMP_MAILBOX = File::Spec::Functions::catfile($TEMPDIR, 'bigmailbox.txt');
# Only small emails, with no attachments, so the time spent per email shows
my $SMALL_EMAIL_MAILBOX =
  File::Spec::Functions::catfile($TEMPDIR, 'smallemailmailbox.txt');

# Each version runs once untimed before its trials, to warm the file cache
# and size the batches, so only one more trial is skipped
my $SKIP = 1;
my $MINIMUM = 10;
# Each version's mean is within $ERROR% of the true mean, with $CONFIDENCE%
# confidence. 99 and 1 can tell smaller differences apart, but take about
# 7 times as long.
my $CONFIDENCE = 95;
my $ERROR = 2;
# Time the CPU used by grepmail rather than the wall clock, which other
# programs on the machine disturb. Perl on Windows doesn't report the CPU time
# of child processes.
my $MEASURE = $^O eq 'MSWin32' ? 'wall' : 'cpu';
# Drop the fastest and slowest 20% of the trials, so a few outliers don't
# inflate the error and drag out the run
my $TRIM = 0.2;
# CPU time is counted in ticks of 1/100 second or so, so each trial runs
# grepmail enough times to take about this many seconds
my $TRIAL_SECONDS = 1;

# These run in this order. 'Cache Init' must come before 'Cache Use': its
# last trial leaves the complete cache that 'Cache Use' reads.
my @IMPLEMENTATIONS_TO_TEST = (
'Perl',
'Grep',
'Cache Init',
'Cache Use',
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

foreach my $label (keys %TESTS)
{
  print "\n";

  my $new_filename = $filename;
  $new_filename .= ".gz" if $label =~ /COMPRESS/;

  my $test = $TESTS{$label};
  $test =~ s/\$TEMP_MAILBOX/$new_filename/g;
  $test =~ s/\$SMALL_EMAIL_MAILBOX/$small_filename/g;

  print "Executing speed test \"$label\":\n$test\n\n";

  my $data = CollectData($test);

  print "=========================================\n";

  DoHeadToHeadComparison($data);

  print "=========================================\n";

  DoImplementationsComparison($data);

  print "#########################################\n";
}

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

sub CollectData
{
  my $test = shift;

  print "Collecting data...\n\n";

  my %data;

  use IPC::Open3;
  use Symbol qw(gensym);
  open(NULL, ">", File::Spec->devnull);

  # To prevent a "used only once" warning
  my $foo = *NULL;

  # Old and new each get their own copy of grepmail and their own cache
  # directory, so their trials can take turns
  my (%grepmail, %perl, %cache);
  foreach my $old_or_new (qw(New Old))
  {
    my $suffix = lc $old_or_new;
    $grepmail{$old_or_new} = catfile($TEMPDIR, "grepmail.$suffix");
    $cache{$old_or_new} = catfile($TEMPDIR, "cache.$suffix");
    $perl{$old_or_new} = $path_to_perl;

    # This grepmail's Grepmail::MIME, from blib/lib (grepmail.old needs none)
    $perl{$old_or_new} .= ' ' . _Quote('-I' . File::Spec->rel2abs(catdir('blib', 'lib')))
      if $old_or_new eq 'New' || defined $OLD_MMMP_LIB;

    if (defined $OLD_MMMP_LIB)
    {
      copy('grepmail', $grepmail{$old_or_new});

      my $lib = $old_or_new eq 'Old' ? $OLD_MMMP_LIB : $NEW_MMMP_LIB;
      $perl{$old_or_new} .= ' ' . _Quote('-I' . File::Spec->rel2abs($lib));
    }
    else
    {
      copy($old_or_new eq 'Old' ? 'grepmail.old' : 'grepmail',
        $grepmail{$old_or_new});
    }

  }

  my %settings =
  (
    'Perl' => [0,0],
    'Grep' => [0,1],
    'Cache Init' => [1,1],
    'Cache Use' => [1,0],
  );

  if (defined $OLD_MMMP_LIB)
  {
    print "Comparing grepmail with Mail::Mbox::MessageParser from\n" .
      "  Old: $OLD_MMMP_LIB\n  New: $NEW_MMMP_LIB\n\n";
  }

  foreach my $impl (@IMPLEMENTATIONS_TO_TEST)
  {
    my %command;
    foreach my $old_or_new (qw(New Old))
    {
      Test::ConfigureGrepmail::Set_Caching_And_Grep($grepmail{$old_or_new},
        @{$settings{$impl}});

      $command{$old_or_new} = $test;
      $command{$old_or_new} =~
        s/\bgrepmail\b/$perl{$old_or_new} $grepmail{$old_or_new} -C $cache{$old_or_new}/g;
    }

    # Run each version once, untimed, to see how long a run takes. That also
    # warms the file cache.
    my $fastest;
    foreach my $old_or_new (qw(New Old))
    {
      my $seconds = _Run($command{$old_or_new},
        $impl eq 'Cache Init' ? $cache{$old_or_new} : undef);
      $fastest = $seconds if !defined $fastest || $seconds < $fastest;
    }

    my $batch_size = int($TRIAL_SECONDS / ($fastest || 0.01)) + 1;

    print "$impl (New and Old taking turns, $batch_size runs per trial)\n";

    my $t = new Benchmark::Timer(skip => $SKIP, minimum => $MINIMUM,
      confidence => $CONFIDENCE, error => $ERROR, measure => $MEASURE,
      trim => $TRIM, batch_size => $batch_size);

    my @labels = map { "$_ $impl" } qw(New Old);

    # Alternate the old and new trials, so that anything that changes during
    # the run (CPU speed, other load) affects both alike. Each keeps going
    # until it has enough samples for the statistics to be valid.
    while ($t->any_need_more_samples(@labels))
    {
      foreach my $old_or_new (qw(New Old))
      {
        my $label = "$old_or_new $impl";

        next unless $t->need_more_samples($label);

        print $old_or_new eq 'New' ? 'n' : 'o';

        $t->start($label);
        foreach (1 .. $batch_size)
        {
          File::Path::rmtree($cache{$old_or_new}) if $impl eq 'Cache Init';
          my $pid = open3(gensym, ">&NULL", ">&STDERR", $command{$old_or_new});
          waitpid($pid, 0);
        }
        $t->stop($label);
      }
    }

    print "\n\n";

    my %results = $t->data();

    foreach my $old_or_new (qw(New Old))
    {
      my $label = "$old_or_new $impl";

      print $t->report($label);

      # The trimmed mean, scaled to the number of trials
      my $count = scalar @{$results{$label}};
      my $sum = $t->result($label) * $count;

      # Fake a benchmark object so we can compare later using Benchmark
      my $benchmark = new Benchmark;
      die "Benchmark object doesn't look right" unless @$benchmark == 6;
      # Assign our total to the CPU entry, since that what the module compares.
      @$benchmark = ( $sum, 0, 0, $sum, 0, $count );
      $data{$label} = $benchmark;
    }

    print "\n";
  }

  close NULL;

  return \%data;
}

################################################################################

# Runs a command once, deleting the cache file first if one is given, and
# returns the time it took, measured as $MEASURE says
sub _Run
{
  my $command = shift;
  my $cache_directory = shift;

  File::Path::rmtree($cache_directory) if defined $cache_directory;

  my @before = (times, Time::HiRes::time());
  my $pid = open3(gensym, ">&NULL", ">&STDERR", $command);
  waitpid($pid, 0);
  my @after = (times, Time::HiRes::time());

  return $after[4] - $before[4] if $MEASURE eq 'wall';

  return ($after[2] + $after[3]) - ($before[2] + $before[3]);
}

################################################################################

# Quotes a command line argument for the shell, if it needs it
sub _Quote
{
  my $argument = shift;

  return $argument if $argument =~ /^[-\w.\/:=]+$/;

  return qq{"$argument"};
}

################################################################################

sub DoHeadToHeadComparison
{
  my $data = shift;

  print "HEAD TO HEAD COMPARISON\n\n";

  my @labels = grep { s/New // } keys %$data;

  my $first = 1;

  foreach my $label (@labels)
  {
    next unless exists $data->{"Old $label"} && exists $data->{"New $label"};

    print "-----------------------------------------\n"
      unless $first;

    my %head_to_head = ("Old $label" => $data->{"Old $label"},
      "New $label" => $data->{"New $label"});
    Benchmark::cmpthese(\%head_to_head);

    $first = 0;
  }
}

################################################################################

sub DoImplementationsComparison
{
  my $data = shift;

  print "IMPLEMENTATION COMPARISON\n\n";

  {
    my @old_labels = grep { /Old / } keys %$data;

    my %old;
    
    foreach my $label (@old_labels)
    {
      $old{$label} = $data->{$label};
    }

    Benchmark::cmpthese(\%old);
  }

  print "-----------------------------------------\n";

  {
    my @new_labels = grep { /New / } keys %$data;

    my %new;
    
    foreach my $label (@new_labels)
    {
      $new{$label} = $data->{$label};
    }

    Benchmark::cmpthese(\%new);
  }
}

################################################################################
