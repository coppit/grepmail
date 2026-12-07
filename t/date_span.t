#!/usr/bin/perl

# Date spans such as "Feb 2000" or "2000" must cover the whole month or year,
# leap days included, and a Unix time like "@951825600" matches that second.

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use File::Spec::Functions qw( :ALL );
use POSIX qw( strftime );
use Time::Local;

# Subject => [ss, mm, hh, day, month (0..11), year - 1900], in local time
my %emails = (
  feb28     => [0, 0, 12, 28, 1, 100],
  feb29     => [0, 0, 12, 29, 1, 100],
  mar1      => [0, 0,  0,  1, 2, 100],
  dec31     => [0, 0, 12, 31, 11, 100],
  jan1      => [0, 0, 12,  1, 0, 101],
);

my $mailbox = catfile($TEMPDIR, 'date_span.mbox');
open my $fh, '>', $mailbox or die "Can't write $mailbox: $!";
foreach my $subject (sort keys %emails)
{
  my $date = strftime('%a, %d %b %Y %H:%M:%S', @{ $emails{$subject} });
  print $fh "From nobody\@example.com Thu Jan  1 00:00:00 1970\n",
    "Date: $date\nFrom: nobody\@example.com\nSubject: $subject\n\nbody\n\n";
}
close $fh;

my $feb29 = timelocal(@{ $emails{feb29} });

my %tests = (
  'Feb 2000'               => [qw( feb28 feb29 )],
  'Mar 1 2000'             => [qw( mar1 )],
  'Feb 29 2000'            => [qw( feb29 )],
  'Dec 31 2000'            => [qw( dec31 )],
  '2000'                   => [qw( dec31 feb28 feb29 mar1 )],
  '2001'                   => [qw( jan1 )],
  "\@$feb29"               => [qw( feb29 )],
  '@' . ($feb29 + 1)       => [],
  "before \@$feb29"        => [qw( feb28 )],
  "after \@$feb29"         => [qw( dec31 jan1 mar1 )],
);

plan tests => scalar keys %tests;

my $perl = perl_with_inc();

foreach my $date (sort keys %tests)
{
  my $output = `$perl blib/script/grepmail -C $TEMPDIR/cache -d "$date" $mailbox`;
  my @subjects = sort $output =~ /^Subject: (\S+)$/mg;
  is_deeply(\@subjects, $tests{$date}, "-d \"$date\"");
}
