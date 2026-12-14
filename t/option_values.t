#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use lib 't';
use Test::Utils qw( $TEMPDIR run_grepmail write_binary );
use File::Spec::Functions qw( catfile );

# Option values are taken as they are: "--help" can be searched for, and -j's status letters aren't a regex
my $mailbox = catfile($TEMPDIR, 'option_values.txt');
write_binary($mailbox, <<'EOF_MAILBOX');
From a@example.com Mon Jan  1 00:00:00 2001
From: a@example.com
Subject: options
Status: RO

Run it with --help to see the options.

EOF_MAILBOX

my ($stdout, $stderr) = run_grepmail('-e', '--help', $mailbox);
like($stdout, qr/^Subject: options$/m, '-e --help searches for "--help"');

($stdout, $stderr) = run_grepmail('-j', 'R*', '.', $mailbox);
is_deeply([$stdout, $stderr], ['', ''], '-j with a character that is special in a regex');

done_testing();
