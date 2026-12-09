#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use Test::Utils qw( read_text write_text );
use File::Spec::Functions qw( :ALL );

# Checks that anonymize_mailbox hides the words of a mailbox but keeps what
# grepmail looks at: the emails and their lines, dates, duplicates, and MIME
# attachments.

my @mailboxes = map { catfile('t','mailboxes',$_) }
  qw( mailarc-1.txt mailarc-1-dos.txt mailarc-2.txt );

my $perl = perl_with_inc();
my $grepmail = "$perl blib/script/grepmail -C $TEMPDIR/cache";

# Counts the emails in a mailbox that grepmail matches with some flags
sub Count
{
  my $flags = shift;
  my $mailbox = shift;

  my $output = `$grepmail $flags $mailbox`;
  return $output =~ /: (\d+)$/ ? $1 : -1;
}

plan tests => 7 * @mailboxes + 4;

foreach my $mailbox (@mailboxes)
{
  my $anonymized = catfile($TEMPDIR, 'anonymized.txt');
  system "$perl anonymize_mailbox $mailbox > $anonymized";

  my $original_text = read_text($mailbox);
  my $anonymized_text = read_text($anonymized);

  is(($anonymized_text =~ tr/\n//), ($original_text =~ tr/\n//),
    "$mailbox: same number of lines");

  is(Count('-r .', $anonymized), Count('-r .', $mailbox),
    "$mailbox: same number of emails");

  is(Count('-r Handy', $anonymized), 0, "$mailbox: words are hidden");

  is(Count('-r -u .', $anonymized), Count('-r -u .', $mailbox),
    "$mailbox: same duplicates");

  is(Count("-r -d ${single_quote}after 7/1/1998$single_quote .", $anonymized),
    Count("-r -d ${single_quote}after 7/1/1998$single_quote .", $mailbox),
    "$mailbox: dates are kept");

  # Lines of base64 match only outside of attachments with -M
  foreach my $flags ('-r -b', '-M -r -b')
  {
    is(Count("$flags ${single_quote}^X{60}$single_quote", $anonymized),
      Count("$flags ${single_quote}^[A-Za-z0-9+/]{60}$single_quote", $mailbox),
      "$mailbox: attachments are kept ($flags)");
  }
}

# Encoded words, quoted-printable and base64 stay valid
my $email = <<'END';
From alice@example.com Mon Jan  1 00:00:00 2024
From: Alice <alice@example.com>
Subject: =?utf-8?B?SGVsbG8gV29ybGQ=?= and =?iso-8859-1?Q?caf=E9?=
Message-ID: <secret@example.com>
In-Reply-To: <secret@example.com>
Content-Type: multipart/mixed; boundary="BOUNDARY"

--BOUNDARY
Content-Type: text/plain; charset=iso-8859-1
Content-Transfer-Encoding: quoted-printable

Private caf=E9 soft=
break
--BOUNDARY
Content-Type: application/octet-stream; name="private.bin"
Content-Transfer-Encoding: base64

UHJpdmF0ZSBkYXRh
--BOUNDARY--
END

write_text(catfile($TEMPDIR, 'mime.txt'), $email);
my $anonymized = `$perl anonymize_mailbox $TEMPDIR/mime.txt`;

like($anonymized,
  qr/^Subject: =\?utf-8\?B\?XXXXXXXXXXXXXXX=\?= XXX =\?iso-8859-1\?Q\?XXX=E9\?=$/m,
  'Encoded words stay valid');
like($anonymized, qr/^XXXXXXX XXX=E9 XXXX=\nXXXXX\n--BOUNDARY\n/m,
  'Quoted-printable stays valid, and boundaries are kept');
like($anonymized, qr/name="XXXXXXX\.XXX".*\n\nXXXXXXXXXXXXXXXX\n--BOUNDARY--/s,
  'File names and base64 are anonymized');

my ($id) = $anonymized =~ /^Message-ID: (<[^>]*>)/m;
like($anonymized, qr/^In-Reply-To: \Q$id\E$/m,
  'Message IDs are replaced the same way each time');
