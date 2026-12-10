#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use File::Temp ();
use File::Spec::Functions qw( catdir catfile );
use Grepmail::MaildirReader;

my $maildir = File::Temp::tempdir(CLEANUP => 1);
mkdir catdir($maildir, $_) foreach qw( cur new tmp );

sub write_message
{
  my ($folder, $name, $text) = @_;

  open my $fh, '>', catfile($maildir, $folder, $name) or die "Can't write: $!";
  binmode $fh;
  print $fh $text;
  close $fh;
}

# "!" separates the flags on file systems that don't allow ":"
write_message('new', '1000000200.2.host',
  "From: Bob <bob\@example.com>\nSubject: second\n\nFrom here on.\n");
write_message('cur', '1000000100.1.host!2,RS',
  "Return-Path: <alice\@example.com>\nSubject: first\n\nHello\nthere\n");
write_message('cur', '.hidden', "Subject: hidden\n\nskipped\n");

ok(Grepmail::MaildirReader::is_maildir($maildir), 'is_maildir');
ok(!Grepmail::MaildirReader::is_maildir(catdir($maildir, 'cur')),
  'a Maildir folder is not a Maildir');
ok(Grepmail::MaildirReader::is_in_maildir(catdir($maildir, 'cur')),
  'is_in_maildir for cur');
ok(Grepmail::MaildirReader::is_in_maildir(catdir($maildir, 'tmp')),
  'is_in_maildir for tmp');
ok(!Grepmail::MaildirReader::is_in_maildir($maildir),
  'a Maildir is not in a Maildir');

my $reader = Grepmail::MaildirReader->new($maildir);

is($reader->endline, "\n", 'endline');
ok(!$reader->end_of_file, 'not at the end before reading');

my $first = $reader->read_next_email;
is($reader->line_number, 1, 'the first email starts on line 1');
like($$first, qr/\AFrom alice\@example\.com /,
  'the From line uses Return-Path, and messages come in delivery order');
like($$first, qr/^Status: RO$/m, 'S and cur become Status: RO');
like($$first, qr/^X-Status: A$/m, 'R becomes X-Status: A');
like($$first, qr/\n\n\z/, 'an email ends with a blank line');

my $second = $reader->read_next_email;
is($reader->line_number, 1 + ($$first =~ tr/\n//),
  'line numbers count the Maildir as one mbox');
like($$second, qr/\AFrom bob\@example\.com /, 'the From line uses From:');
like($$second, qr/^>From here on\.$/m, 'body From lines are quoted');
unlike($$second, qr/^Status:/m, 'a new message has no Status');

ok($reader->end_of_file, 'hidden files are skipped');

my @warnings;
{
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $missing = catdir($maildir, 'missing');
  Grepmail::MaildirReader->new($missing, quiet => 1);
  is(scalar @warnings, 0, 'quiet leaves out warnings');
  Grepmail::MaildirReader->new($missing);
  is(scalar @warnings, 2, 'it warns about folders it can\'t read');
}

done_testing();
