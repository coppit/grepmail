#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use Grepmail::MIME;

my $message = <<'EOF';
From: =?UTF-8?Q?Jos=C3=A9?= <jose@example.com>
To: bob@example.com
Received: from a
Received: from b
 by c
Subject: =?UTF-8?Q?caf=C3?= =?UTF-8?Q?=A9?=
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="outer"

This is the preamble.
--outer

A part with no header.
--outer
Content-Type: text/plain; charset=iso-8859-1
Content-Transfer-Encoding: quoted-printable

=93caf=E9=94
--outer
Content-Type: application/pdf; name="=?UTF-8?Q?r=C3=A9sum=C3=A9.pdf?="
Content-Disposition: attachment; filename*=UTF-8''r%C3%A9sum%C3%A9.pdf
Content-Transfer-Encoding: base64

JVBERi0=
--outer
Content-Type: message/rfc822

Subject: inner
Content-Type: text/html; charset=utf-8

<p>inner caf&eacute;</p>
--outer--
This is the epilogue.
EOF

my $email = Grepmail::MIME->new($message);

is(scalar $email->header_raw('Subject'), '=?UTF-8?Q?caf=C3?= =?UTF-8?Q?=A9?=',
  'header_raw is the stored value');
is_deeply([$email->header_raw('Received')], ['from a', 'from b by c'],
  'header_raw in list context gives every field, unfolded');
is($email->header_str('Subject'), "caf\x{e9}",
  'header_str joins a character split across encoded words');
is($email->header_str('From'), "Jos\x{e9} <jose\@example.com>",
  'header_str decodes an address field');
is($email->header_str('X-Missing'), undef, 'a missing field is undef');
like($email->content_type, qr{^multipart/mixed}, 'content_type');

my @parts = $email->subparts;
is(scalar @parts, 4, 'subparts finds every part, without preamble and epilogue');
is($parts[0]->body_raw, "A part with no header.",
  'a part with no header keeps its text');
is($parts[0]->body_str, "A part with no header.",
  'a part with no header is text/plain');
is($parts[1]->charset, 'iso-8859-1', 'charset');
is($parts[1]->body, "\x93caf\xe9\x94", 'body decodes the transfer encoding');
is($parts[1]->body_str, "\x{201c}caf\x{e9}\x{201d}",
  'body_str reads ISO-8859-1 as Windows-1252');
is($parts[2]->filename, "r\x{e9}sum\x{e9}.pdf",
  'filename decodes RFC 2231 parameters');
is($parts[2]->body, '%PDF-', 'body of an attachment');
ok(!eval { $parts[2]->body_str; 1 }, 'body_str dies for a part that is not text');

my @inner = $parts[3]->subparts;
is(scalar @inner, 1, 'a message/rfc822 part has the email as its subpart');
is($inner[0]->header_str('Subject'), 'inner', 'the inner email is parsed');

my $count = 0;
$email->walk_parts(sub { $count++ });
is($count, 6, 'walk_parts visits every part');
is_deeply([$parts[0]->parts], [$parts[0]], 'parts of a single part is the part itself');

my $searchable = $email->searchable_body;
ok(defined $searchable, 'searchable_body decodes');
like($$searchable, qr/\x{201c}caf\x{e9}\x{201d}/, 'searchable_body decodes text parts');
like($$searchable, qr/inner caf\x{e9}/, 'searchable_body turns HTML into text');
like($$searchable, qr/This is the epilogue/, 'searchable_body keeps the epilogue');
like($$searchable, qr/JVBERi0=/, 'searchable_body leaves attachments alone');
like(${$email->searchable_header}, qr/^Subject: caf\x{e9}$/m,
  'searchable_header decodes encoded words');
is_deeply(Grepmail::MIME::decode_searchable_body(\$email->header_as_string, \$email->body_raw), $searchable,
  'decode_searchable_body is searchable_body without an object');
is_deeply(Grepmail::MIME::decode_searchable_header(\$email->header_as_string), $email->searchable_header,
  'decode_searchable_header is searchable_header without an object');

my $plain = Grepmail::MIME->new(\"Subject: hi\n", \"Just text.\n");
is($plain->searchable_header, undef, 'nothing to decode in a plain header');
is($plain->searchable_body, undef, 'nothing to decode in a plain body');
is($plain->body_str, "Just text.\n", 'body_str of text with no Content-Type');

my $bad = Grepmail::MIME->new("Content-Type: text/plain; charset=utf-8\n\ncaf\xc3\xa9 caf\xe9\n");
is($bad->body_str, "caf\x{c3}\x{a9} caf\x{e9}\n",
  'body_str reads invalid UTF-8 as Windows-1252 instead of dying');

my $many = "Content-Type: multipart/mixed; boundary=b\n\n" .
  join('', map { "--b\nContent-Type: text/plain\n\npart $_\n" } 1 .. 150) . "--b--\n";
is(scalar Grepmail::MIME->new($many)->subparts, 150, 'no limit on the number of parts');

is(Grepmail::MIME::decode_text("caf\xe9", 'iso-8859-1'), "caf\x{e9}", 'decode_text');
is(Grepmail::MIME::decode_text('plain', undef), 'plain', 'decode_text leaves ASCII alone');

# Windows-1252 is decoded without Encode, so check every byte against Encode
{
  require Encode;
  my $bytes = join '', map { chr } 0x20 .. 0xff;
  is(Grepmail::MIME::decode_text($bytes, 'windows-1252'), Encode::decode('cp1252', $bytes),
    'decode_text decodes Windows-1252 as Encode does');
  is(Grepmail::MIME::decode_text($bytes, undef), Encode::decode('cp1252', $bytes),
    'decode_text reads text that is not UTF-8 as Windows-1252');
}
my $utf7 = Grepmail::MIME->new(qq{Content-Type: text/plain; charset = "UTF-7"\n\nA +AOk-\n});
is(${$utf7->searchable_body}, "A \x{e9}\n", 'searchable_body decodes 7-bit UTF-7 text');
is(Grepmail::MIME::normalize_text("cafe\x{301}"), "caf\x{e9}", 'normalize_text');

done_testing();
