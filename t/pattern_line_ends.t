#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use lib 't';
use Test::Utils qw( $TEMPDIR run_grepmail write_binary );
use File::Spec::Functions qw( catfile );

# A "$" in a pattern matches at the end of a line, whatever the line ending, and only where it is an anchor
my $mailbox = <<'EOF_MAILBOX';
From a@example.com Mon Jan  1 00:00:00 2001
From: a@example.com
Subject: price

It costs $5 today.

From b@example.com Mon Jan  1 00:00:00 2001
From: b@example.com
Subject: numbers

The answer is
42 and done.

EOF_MAILBOX

(my $crlf_mailbox = $mailbox) =~ s/\n/\r\n/g;

my $lf_file = catfile($TEMPDIR, 'line_ends_lf.txt');
my $crlf_file = catfile($TEMPDIR, 'line_ends_crlf.txt');
write_binary($lf_file, $mailbox);
write_binary($crlf_file, $crlf_mailbox);

my @tests = (
  [['\$[0-9]'], ['price'], 'an escaped dollar is a dollar sign'],
  [['costs [$]5'], ['price'], 'a dollar in a character class is a dollar sign'],
  [['is$'], ['numbers'], 'a dollar at the end'],
  [['(zzz$|is$)'], ['numbers'], 'a dollar in each alternative'],
  [['-E', '$B =~ /zzz$/ || $B =~ /is$/'], ['numbers'], 'a dollar in each regex of -E'],
  [['-Y', '^Subject:', 'price$'], ['price'], 'a dollar with -Y'],
);

foreach my $test (@tests)
{
  my ($arguments, $subjects, $name) = @$test;

  foreach my $file ($lf_file, $crlf_file)
  {
    my ($stdout) = run_grepmail('-H', @$arguments, $file);
    my @found = $stdout =~ /^Subject: (\w+)/mg;

    is_deeply(\@found, $subjects, $name . ($file eq $crlf_file ? ', CRLF' : ''));
  }
}

done_testing();
