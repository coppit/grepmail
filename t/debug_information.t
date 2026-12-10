#!/usr/bin/perl

use strict;

use Test::More;
use lib 't';
use Test::Utils;
use Test::Utils qw( read_text );
use File::Spec::Functions qw( :ALL );

# -D -V prints the information that a bug report needs, then the version

plan tests => 5;

my $perl = perl_with_inc();
my $stderr = catfile($TEMPDIR, 'debug.stderr');

my $stdout = `$perl blib/script/grepmail -D -V 2>$stderr`;
is($?, 0, 'grepmail -D -V succeeds');
like($stdout, qr/^\d+\.\d+$/, 'It prints the version');

my $debug = read_text($stderr);
like($debug, qr/^DEBUG: Perl version: /m, 'It prints the Perl version');
like($debug, qr/^DEBUG:   Mail::Mbox::MessageParser: \d/m,
  'It prints module versions');
like($debug, qr/^DEBUG:   gzip: /m, 'It prints the programs it found');
