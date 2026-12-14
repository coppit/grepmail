#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use lib 't';
use Test::Utils qw( $TEMPDIR run_grepmail write_binary );
use File::Spec::Functions qw( catfile );

# -M ignores matches in non-text attachments, whatever the boundary looks like and wherever the match is
sub mailbox_with_boundary
{
  my $boundary_parameter = shift;
  my $boundary = shift;

  return <<"EOF_MAILBOX";
From a\@example.com Mon Jan  1 00:00:00 2001
From: a\@example.com
Subject: attachments
Content-Type: multipart/mixed; $boundary_parameter

--$boundary
Content-Type: text/plain

The text part.
--$boundary
Content-Type: application/octet-stream

binaryword at the start of the attachment
and middleword inside it
--$boundary--

EOF_MAILBOX
}

my %boundary_parameters = (
  'a quoted boundary' => 'boundary="XyZ"',
  'an unquoted boundary followed by a parameter' => 'boundary=XyZ; charset=us-ascii',
  'an unquoted boundary followed by a space' => 'boundary=XyZ ',
);

foreach my $description (sort keys %boundary_parameters)
{
  my $mailbox = catfile($TEMPDIR, 'binary_attachments.txt');
  write_binary($mailbox, mailbox_with_boundary($boundary_parameters{$description}, 'XyZ'));

  my ($stdout, $stderr) = run_grepmail('-M', 'binaryword', $mailbox);
  is($stdout, '', "-M skips a match in a binary attachment with $description");

  ($stdout, $stderr) = run_grepmail('-M', 'middleword', $mailbox);
  is($stdout, '', "-M skips a match inside a binary attachment with $description");

  ($stdout, $stderr) = run_grepmail('-M', 'text part', $mailbox);
  like($stdout, qr/^Subject: attachments$/m, "-M finds a match in a text attachment with $description");
}

done_testing();
