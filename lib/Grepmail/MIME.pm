package Grepmail::MIME;

use 5.008001;
use strict;
use warnings;

use Carp;

our $VERSION = '1.0000';

# The decoding grepmail does to search what people read, as an object with methods named like Email::MIME's. Parts are
# found lazily, and nothing is copied or decoded until a method needs it, so searching a large mailbox stays fast.

#-----------------------------------------------------------------------------------------------------------------------

# new($message), new(\$message), or new(\$header, \$body[, $endline])
sub new
{
  my $class = shift;

  my ($header, $body, $endline);

  if (@_ == 1)
  {
    my $message = ref $_[0] ? $_[0] : \$_[0];

    my ($header_text, $body_text) = $$message =~ /^(.*?\r?\n)\r?\n(.*)\z/s ? ($1, $2) : ($$message, '');

    ($header, $body) = (\$header_text, \$body_text);
  }
  else
  {
    ($header, $body, $endline) = @_;
    $header = \$header unless ref $header;
    $body = \$body unless ref $body;
  }

  return bless {'header' => $header, 'body' => $body, 'endline' => $endline}, $class;
}

#-----------------------------------------------------------------------------------------------------------------------

# A header field's value as stored, unfolded: the first one, or all of them in list context
sub header_raw
{
  my $self = shift;
  my $name = shift;

  return _header_field(${$self->{'header'}}, $name) unless wantarray;

  my @values;
  my $header = ${$self->{'header'}};

  while ($header =~ /^\Q$name\E:[ \t]*([^\r\n]*(?:\r?\n[ \t][^\r\n]*)*)/mgi)
  {
    (my $value = $1) =~ tr/\r\n//d;
    push @values, $value;
  }

  return @values;
}

#-----------------------------------------------------------------------------------------------------------------------

# A header field's value with its encoded words, RFC 2231 parameters and 8-bit text decoded into characters
sub header_str
{
  my $self = shift;
  my $name = shift;

  my @values = map { _decode_header_text($_) } $self->header_raw($name);

  return wantarray ? @values : $values[0];
}

#-----------------------------------------------------------------------------------------------------------------------

# The header as stored
sub header_as_string { return ${$_[0]{'header'}} }

# The Content-Type field as stored
sub content_type { return scalar $_[0]->header_raw('Content-Type') }

# The Content-Type parameter, decoded
sub charset { return $_[0]->_content_type_parameter('Content-Type', 'charset') }

#-----------------------------------------------------------------------------------------------------------------------

# The attachment's name, decoded: Content-Disposition's filename, or else Content-Type's name
sub filename
{
  my $self = shift;

  my $name = $self->_content_type_parameter('Content-Disposition', 'filename');
  $name = $self->_content_type_parameter('Content-Type', 'name') unless defined $name;

  return $name;
}

#-----------------------------------------------------------------------------------------------------------------------

# A parameter of a Content-Type or Content-Disposition field, decoded, or undef if the field doesn't have it
sub _content_type_parameter
{
  my $self = shift;
  my $field = shift;
  my $parameter = shift;

  my $value = $self->header_str($field);
  return undef unless defined $value;    ## no critic (ProhibitExplicitReturnUndef)

  return defined $1 ? $1 : $2 if $value =~ /(?:^|;)\s*\Q$parameter\E\s*=\s*(?:"([^"]*)"|([^;\s]+))/i;

  return undef;    ## no critic (ProhibitExplicitReturnUndef)
}

#-----------------------------------------------------------------------------------------------------------------------

# The body as stored
sub body_raw { return ${$_[0]{'body'}} }

#-----------------------------------------------------------------------------------------------------------------------

# The body with its transfer encoding decoded, as bytes
sub body
{
  my $self = shift;

  my $encoding = $self->header_raw('Content-Transfer-Encoding');
  return ${$self->{'body'}} unless defined $encoding;

  require MIME::Base64;
  require MIME::QuotedPrint;

  return MIME::Base64::decode_base64(${$self->{'body'}}) if $encoding =~ /^\s*"?base64/i;
  return MIME::QuotedPrint::decode_qp(${$self->{'body'}}) if $encoding =~ /^\s*"?quoted-printable/i;

  return ${$self->{'body'}};
}

#-----------------------------------------------------------------------------------------------------------------------

# A text part's body as characters, decoded from its charset. Text without a charset, or in one Perl doesn't know, is
# read as UTF-8 if it is valid UTF-8, and otherwise as Windows-1252. Unlike Email::MIME's, it doesn't die on bad bytes.
# It does die for a part that isn't text.
sub body_str
{
  my $self = shift;

  my $content_type = $self->content_type;
  croak "can't get body as a string for " . $content_type
    unless _is_text_type(defined $content_type ? $content_type : '');

  return normalize_text(decode_text($self->body, $self->charset));
}

#-----------------------------------------------------------------------------------------------------------------------

# The parts of a multipart, without its preamble and epilogue, or the email in a message/rfc822 part. Other parts have
# none.
sub subparts
{
  my $self = shift;

  $self->{'parts'} = [$self->_find_parts] unless $self->{'parts'};

  return @{$self->{'parts'}};
}

#-----------------------------------------------------------------------------------------------------------------------

# The subparts, or the part itself if it has none
sub parts
{
  my $self = shift;

  my @parts = $self->subparts;

  return @parts ? @parts : ($self);
}

#-----------------------------------------------------------------------------------------------------------------------

# Calls the code for this part and each part inside it, depth first
sub walk_parts
{
  my $self = shift;
  my $code = shift;

  $code->($self);
  $_->walk_parts($code) foreach $self->subparts;

  return;
}

#-----------------------------------------------------------------------------------------------------------------------

# The subparts of a multipart part or of an attached message, as objects of this class
sub _find_parts
{
  my $self = shift;

  my $content_type = $self->content_type;
  return () unless defined $content_type;

  return (ref($self)->new($self->{'body'})) if $content_type =~ m#^\s*"?message/rfc822#i;

  return ()
    unless $content_type =~ m#^\s*"?multipart/#i && $content_type =~ /\bboundary\s*=\s*(?:"([^"]*)"|([^;\s]+))/i;

  my $boundary = defined $1 ? $1 : $2;
  my $marker = "--$boundary";
  my $body = $self->{'body'};

  my @parts;
  my $position = _find_boundary($body, $marker, 0);

  while ($position != -1)
  {
    my $line_end = index($$body, "\n", $position);
    last if $line_end == -1;
    last if substr($$body, $position + length $marker, 2) eq '--';

    my $next = _find_boundary($body, $marker, $line_end);
    my $end = $next == -1 ? length $$body : $next;

    # The line ending before the next boundary belongs to the boundary
    my $part = substr($$body, $line_end + 1, $end - $line_end - 1);
    $part =~ s/\r?\n\z//;

    # A part with no header starts with its blank line
    push @parts, $part =~ /^\r?\n(.*)\z/s ? ref($self)->new(\'', \"$1", $self->_endline) : ref($self)->new(\$part);

    $position = $next;
  }

  return @parts;
}

#-----------------------------------------------------------------------------------------------------------------------

# For searching: the header with its encoded words, RFC 2231 parameters and 8-bit text decoded, or undef if nothing
# needed decoding. A reference.
sub searchable_header
{
  my $self = shift;

  return _searchable_header($self->{'header'});
}

#-----------------------------------------------------------------------------------------------------------------------

# Like searchable_header, without making an object. Faster when it is called for every email.
sub decode_searchable_header
{
  my $header = shift;

  return _searchable_header($header);
}

#-----------------------------------------------------------------------------------------------------------------------

# For searching: the body with each text part decoded from its transfer encoding and charset, HTML turned into the text
# a browser shows, and part headers decoded, keeping the boundaries and the parts that aren't text. Or undef if nothing
# needed decoding. A reference.
sub searchable_body
{
  my $self = shift;

  return _searchable_body($self->{'header'}, $self->{'body'}, $self->_endline);
}

#-----------------------------------------------------------------------------------------------------------------------

# Like searchable_body, without making an object. Faster when it is called for every email.
sub decode_searchable_body
{
  my $header = shift;
  my $body = shift;
  my $endline = shift;

  $endline = $$header =~ /\r\n/ ? "\r\n" : "\n" unless defined $endline;

  return _searchable_body($header, $body, $endline);
}

#-----------------------------------------------------------------------------------------------------------------------

# The HTML parts whose turning into text decode_searchable_body_lazily put off, while it runs: for each, the placeholder
# put where its text goes, the HTML, the part's body as it is stored, and the line ending.
our $DEFER_HTML = 0;
our @DEFERRED_HTML;

# The placeholders are made of ASCII characters, so that they don't change how the rest of the body matches, and differ
# for each email. One that occurs elsewhere in the body is found when the HTML is put in, and the body is decoded again.
my $PLACEHOLDER_COUNT = 0;

# Like decode_searchable_body, but turning HTML into text, the slow part of decoding, is put off for the HTML parts that
# have a plain-text alternative before them. Returns the decoded body (or undef, as decode_searchable_body does) and the
# number of characters at its start that are already the same as in decode_searchable_body's. When that isn't the whole
# of it, finish_decoded_body turns the HTML into text, giving what decode_searchable_body returns.
sub decode_searchable_body_lazily
{
  my $header = shift;
  my $body = shift;
  my $endline = shift;

  $endline = $$header =~ /\r\n/ ? "\r\n" : "\n" unless defined $endline;

  local $DEFER_HTML = 1;
  local @DEFERRED_HTML = ();

  my $decoded = _searchable_body($header, $body, $endline);

  return ($decoded, defined $decoded ? length $$decoded : length $$body, undef) unless @DEFERRED_HTML;

  my $first = index($$decoded, $DEFERRED_HTML[0][0]);

  return ($decoded, $first, [$header, $body, $endline, [@DEFERRED_HTML]]);
}

#-----------------------------------------------------------------------------------------------------------------------

# Turns the HTML that decode_searchable_body_lazily put off into text. Takes the decoded body and the third value it
# returned, and returns what decode_searchable_body would have.
sub finish_decoded_body
{
  my $decoded = shift;
  my ($header, $body, $endline, $deferred) = @{shift @_};

  my $result = $$decoded;

  foreach my $html_part (@$deferred)
  {
    my ($placeholder, $html, $raw_body, $part_endline) = @$html_part;

    my $position = index($result, $placeholder);

    return decode_searchable_body($header, $body, $endline)
      if $position == -1 || index($result, $placeholder, $position + 1) != -1;

    my $text = _html_part_text($html, \$raw_body, $part_endline);

    substr($result, $position, length $placeholder) = $$text;
  }

  return \$result;
}

#-----------------------------------------------------------------------------------------------------------------------

# The line ending: the one given to new, or else the header's
sub _endline
{
  my $self = shift;

  $self->{'endline'} = ${$self->{'header'}} =~ /\r\n/ ? "\r\n" : "\n" unless defined $self->{'endline'};

  return $self->{'endline'};
}

#-----------------------------------------------------------------------------------------------------------------------
# Decoding

# A header field's value, unfolded, or undef if the header doesn't have it. The pattern for each field name is compiled
# once.
{
  my %field_patterns;

  sub _header_field
  {
    my $name = $_[1];

    my $field_pattern = $field_patterns{$name} ||= qr/^\Q$name\E:[ \t]*([^\r\n]*(?:\r?\n[ \t][^\r\n]*)*)/mi;

    # $_[0] rather than a copy of the header, which this is called for often
    return undef unless $_[0] =~ $field_pattern;    ## no critic (ProhibitExplicitReturnUndef)

    # Unfold the lines
    my $value = $1;
    $value =~ tr/\r\n//d;

    return $value;
  }
}

#-----------------------------------------------------------------------------------------------------------------------

# Charsets whose 7-bit text still needs decoding. (ISO-2022 charsets are found by their escapes.)
#
# This is checked in two steps because it runs on every email header and multipart body. The exact regex is
# case-insensitive and starts with \b, so perl can't scan ahead for a fixed string, which made searching mailboxes of
# small emails about 25% slower. A first step that rarely matches rules out most text, and only text that it matches
# gets the exact check. Which first step is fastest depends on the text: headers have few "=", so looking for the
# charset value after its "=" is fastest there, but bodies can have dozens, from quoted-printable text, so for them it
# is faster to look for "charset" without the \b.
my $SEVEN_BIT_CHARSET = qr{\bcharset\s*=\s*"?(?:unicode-1-1-)?(?:utf-?7|hz)\b}i;
my $SEVEN_BIT_CHARSET_IN_HEADER = qr{=\s*"?(?:unicode-1-1-)?(?:utf-?7|hz)\b}i;
my $SEVEN_BIT_CHARSET_IN_BODY = qr{charset\s*=\s*"?(?:unicode-1-1-)?(?:utf-?7|hz)\b}i;

#-----------------------------------------------------------------------------------------------------------------------

# Whether a header, passed by reference, names a charset whose 7-bit text still needs decoding
sub _header_has_seven_bit_charset
{
  my $header = shift;

  return $$header =~ $SEVEN_BIT_CHARSET_IN_HEADER && $$header =~ $SEVEN_BIT_CHARSET;
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether a body, passed by reference, names a charset whose 7-bit text still needs decoding
sub _body_has_seven_bit_charset
{
  my $body = shift;

  return $$body =~ $SEVEN_BIT_CHARSET_IN_BODY && $$body =~ $SEVEN_BIT_CHARSET;
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether text, passed by reference, has 8-bit bytes or the escapes that start the shifts of the 7-bit ISO-2022
# charsets. This runs on every email body, so it uses the fastest way perl has to look for them: a regular expression
# for "not ASCII" checks many bytes at a time, and index() finds one byte with memchr. Both are several times faster
# than tr/\x80-\xff\e//, which looks at each byte.
sub _has_8bit_or_escape
{
  my $text = shift;

  return $$text =~ /[^\x00-\x7f]/ || index($$text, "\e") != -1;
}

#-----------------------------------------------------------------------------------------------------------------------

# The email body with each text part's base64 or quoted-printable transfer encoding decoded and its text converted from
# its charset to characters, keeping the MIME boundaries and part headers. Returns undef when there is nothing to
# decode.
sub _searchable_body
{
  my $email_header = shift;
  my $email_body = shift;
  my $endline = shift;

  # Bodies of ASCII plain text that isn't transfer-encoded, and whose parts' headers have no encoded words or RFC 2231
  # parameters, are searched as they are. (ESC starts the shifts of the 7-bit ISO-2022 charsets.)
  my $wanted = qr{^Content-(?:Transfer-Encoding:[ \t]*"?(?:base64|quoted-printable)|Type:[ \t]*"?text/html)}mi;

  unless ($$email_header =~ $wanted || _header_has_seven_bit_charset($email_header))
  {
    my $content_type = _header_field($$email_header, 'Content-Type');
    $content_type = '' unless defined $content_type;

    # Only a multipart or message body has part headers to look at. Their bodies are scanned for 8-bit text last,
    # since a body with attachments can be large, and the other checks usually find what would make it worth decoding
    # first.
    if ($content_type =~ m#^\s*"?(?:multipart|message)/#i)
    {
      return undef    ## no critic (ProhibitExplicitReturnUndef)
        unless $$email_body =~ $wanted ||
        _body_has_seven_bit_charset($email_body) ||
        index($$email_body, '=?') != -1 && $$email_body =~ /=\?[^?\s]+\?[BbQq]\?/ ||
        index($$email_body, '*') != -1 && $$email_body =~ /\w\*(?:\d+\*?)?=/ ||
        _has_8bit_or_escape($email_body);
    }
    else
    {
      # Only text is decoded. Other attachments would just be binary data.
      return undef    ## no critic (ProhibitExplicitReturnUndef)
        unless _is_text_type($content_type) && _has_8bit_or_escape($email_body);
    }
  }

  require MIME::Base64;
  require MIME::QuotedPrint;

  my $changed = 0;
  my $body = _decode_body($email_header, $email_body, $endline, \$changed);

  return undef unless $changed;    ## no critic (ProhibitExplicitReturnUndef)

  return $body;
}

#-----------------------------------------------------------------------------------------------------------------------

# Decodes a body according to its header. The header and body are passed by reference, so that big bodies aren't copied,
# and a reference to the decoded body is returned: the one passed in if nothing was decoded. Sets $$changed when
# anything was decoded. The header's Content-Type can be passed too (undef if it has none), when the caller has it.
sub _decode_body
{
  my $header = shift;
  my $body = shift;
  my $endline = shift;
  my $changed = shift;

  my $content_type = @_ ? shift : _header_field($$header, 'Content-Type');
  $content_type = '' unless defined $content_type;
  my $defer_html = shift;

  if ($content_type =~ m#^\s*multipart/#i && $content_type =~ /\bboundary\s*=\s*(?:"([^"]*)"|([^;\s]+))/i)
  {
    my $boundary = defined $1 ? $1 : $2;

    my $is_alternative = $content_type =~ m#^\s*multipart/alternative#i;

    return _decode_multipart($body, $boundary, $endline, $changed, $is_alternative);
  }

  if ($content_type =~ m#^\s*message/rfc822#i)
  {
    my $decoded = _decode_part($body, 0, length $$body, $endline, $changed);

    return defined $decoded ? \$decoded : $body;
  }

  # Only text is decoded. Other attachments would just be binary data.
  return $body unless _is_text_type($content_type);

  my $encoding = _header_field($$header, 'Content-Transfer-Encoding');
  $encoding = '' unless defined $encoding;

  my $decoded;

  if ($encoding =~ /^\s*"?base64/i)
  {
    $decoded = MIME::Base64::decode_base64($$body);
  }
  elsif ($encoding =~ /^\s*"?quoted-printable/i)
  {
    $decoded = MIME::QuotedPrint::decode_qp($$body);
  }
  else
  {
    $decoded = $$body;
  }

  my $charset;
  $charset = defined $1 ? $1 : $2 if $content_type =~ /\bcharset\s*=\s*(?:"([^"]*)"|([^;\s]+))/i;

  $decoded = decode_text($decoded, $charset);

  if ($content_type =~ m#^\s*text/html#i)
  {
    if ($defer_html)
    {
      my $placeholder = "\0<grepmail deferred HTML " . ++$PLACEHOLDER_COUNT . " $$ " . int(rand 1e9) . ">\0";
      push @DEFERRED_HTML, [$placeholder, $decoded, $$body, $endline];
      $$changed = 1;
      return \$placeholder;
    }

    return _html_part_text($decoded, $body, $endline, $changed);
  }

  $decoded = normalize_text($decoded);

  # Text decoded from a charset is returned even if it looks the same, since its characters can match differently than
  # bytes (on perl 5.8, for -i)
  return $body if $decoded eq $$body && !utf8::is_utf8($decoded);

  $$changed = 1;

  # Keep the line ending before the next boundary
  $decoded .= $endline if $$body =~ /\n\z/ && $decoded !~ /\n\z/;

  return \$decoded;
}

#-----------------------------------------------------------------------------------------------------------------------

# The searchable text of an HTML part, given its HTML (decoded from its charset) and its body as it is stored. Like
# _decode_body, returns the body passed in if nothing changed, and otherwise sets $$changed.
sub _html_part_text
{
  my $html = shift;
  my $body = shift;
  my $endline = shift;
  my $changed = shift;

  my $decoded = normalize_text(_html_to_text($html, $endline));

  return $body if $decoded eq $$body && !utf8::is_utf8($decoded);

  $$changed = 1 if $changed;

  # Keep the line ending before the next boundary
  $decoded .= $endline if $$body =~ /\n\z/ && $decoded !~ /\n\z/;

  return \$decoded;
}

#-----------------------------------------------------------------------------------------------------------------------

# Converts text in a charset into characters. Text with no charset, an ASCII one or one Perl doesn't know is taken as
# UTF-8 if it is valid UTF-8, and otherwise as Windows-1252, which ISO-8859-1 is also read as. ASCII text is returned as
# it is. Encode is loaded only for other charsets, since loading it takes longer than searching a small mailbox.
sub decode_text
{
  my $text = shift;
  my $charset = shift;

  $charset = '' unless defined $charset;
  $charset =~ s/^\s+|\s+$//g;

  return $text unless $text =~ /[^\x00-\x7f]/ || $charset =~ /2022|utf-?7|^hz/i && $text =~ /[\e~+]/;

  # Text that was decoded already, such as a pattern
  return $text if utf8::is_utf8($text);

  my $encoding;

  if ($charset =~ /^(?:iso[-_]?8859-1|latin-?1|windows-1252|cp1252|us-ascii|ascii)$/i)
  {
    $encoding = undef;
  }
  elsif ($charset ne '')
  {
    require Encode;
    $encoding = _find_encoding($charset);
  }

  return _utf8_or_cp1252($text, $charset) if !defined $encoding || $encoding->name =~ /^utf-?8/i;

  return Encode::decode($encoding->name, $text);
}

# Encode::find_encoding, remembered for each charset name
{
  my %encodings;

  sub _find_encoding
  {
    my $charset = lc shift;

    unless (exists $encodings{$charset})
    {
      # Encode takes HZ-GB-2312 for GB2312. Mail labeled GB2312 is often GBK, its superset, as browsers assume.
      my $name =
        $charset =~ /^hz\b/ ? 'hz'
        : $charset =~ /^(?:gb[-_]?2312|euc-cn|x-euc-cn|csgb2312|gb_2312-80)$/ ? 'cp936'
        : $charset;

      $encodings{$charset} = Encode::find_encoding($name);
    }

    return $encodings{$charset};
  }
}

#-----------------------------------------------------------------------------------------------------------------------

# UTF-8 if the text is valid UTF-8, and otherwise Windows-1252. Text labeled ISO-8859-1 or Windows-1252 is read as
# Windows-1252, as mail programs do.
sub _utf8_or_cp1252
{
  my $text = shift;
  my $charset = shift;

  # utf8::decode is much faster than Encode, and leaves invalid UTF-8 alone
  unless ($charset =~ /8859-1|latin|1252/i)
  {
    my $copy = $text;
    return $copy if utf8::decode($copy);
  }

  return _decode_cp1252($text);
}

#-----------------------------------------------------------------------------------------------------------------------

# Windows-1252 text as characters, as Encode::decode('cp1252', $text) gives them. Its bytes are the same characters as
# in ISO-8859-1, except for 0x80 to 0x9F, which are mostly punctuation. The five bytes it leaves undefined become the
# replacement character.
sub _decode_cp1252
{
  my $text = shift;

  utf8::upgrade($text);

  $text =~ tr/\x80-\x9f/\x{20ac}\x{fffd}\x{201a}\x{0192}\x{201e}\x{2026}\x{2020}\x{2021}\x{02c6}\x{2030}\x{0160}\x{2039}\x{0152}\x{fffd}\x{017d}\x{fffd}\x{fffd}\x{2018}\x{2019}\x{201c}\x{201d}\x{2022}\x{2013}\x{2014}\x{02dc}\x{2122}\x{0161}\x{203a}\x{0153}\x{fffd}\x{017e}\x{0178}/;

  return $text;
}

#-----------------------------------------------------------------------------------------------------------------------

# Where the next line that starts with the boundary marker begins, at or after $position, or -1. A regular expression
# finds a literal much faster than index() does with a needle that isn't a constant.
sub _find_boundary
{
  my $text = shift;
  my $marker = shift;
  my $position = shift;

  pos($$text) = $position;

  return -1 unless $$text =~ /^\Q$marker\E/mg;

  my $found = pos($$text) - length $marker;
  pos($$text) = undef;

  return $found;
}

#-----------------------------------------------------------------------------------------------------------------------

# Decodes the parts of a multipart body, passed by reference, in one pass. Returns a reference to the decoded body, or
# the reference passed in if no part needed decoding. Each part's header is looked at once, and the bodies of only the
# parts that need decoding are copied, so big attachments aren't.
sub _decode_multipart
{
  my $body = shift;
  my $boundary = shift;
  my $endline = shift;
  my $changed = shift;
  my $is_alternative = shift;

  # A boundary line, or the closing one, which ends the parts
  my $boundary_line = qr/^--\Q$boundary\E(--)?[ \t]*(?:\r?\n|$)/m;

  # The decoded parts, each with the start and end of the text it replaces
  my @decoded;

  my $in_parts = 0;
  my $start = 0;
  my $parts_seen = 0;

  pos($$body) = 0;

  while (1)
  {
    my $found = $$body =~ /$boundary_line/g;

    # Saved before decoding the part runs other matches
    my ($end, $next_start, $closing) = $found ? ($-[0], $+[0], defined $1) : (length $$body);

    if ($in_parts)
    {
      # An HTML alternative is put off only if a plain-text one comes before it
      my $defer_html = $DEFER_HTML && $is_alternative && $parts_seen++;

      my $part = _decode_part($body, $start, $end, $endline, $changed, $defer_html);
      push @decoded, [$start, $end, $part] if defined $part;
    }

    last unless $found;

    $in_parts = !$closing;
    $start = $next_start;
  }

  pos($$body) = undef;

  return $body unless @decoded;

  my $result = '';
  my $position = 0;

  foreach my $part (@decoded)
  {
    $result .= substr($$body, $position, $part->[0] - $position) . $part->[2];
    $position = $part->[1];
  }

  $result .= substr($$body, $position);

  return \$result;
}

#-----------------------------------------------------------------------------------------------------------------------

# Decodes a part of an email, the text from $start to $end: a header, a blank line, and a body. Returns the decoded part,
# or undef if nothing in it needed decoding. Its header is parsed once, and its body is copied only if it might need
# decoding: if it is a multipart, a message or HTML, or text that is transfer-encoded, in a 7-bit charset that needs
# decoding, or has 8-bit characters (or the escapes of ISO-2022 charsets).
sub _decode_part
{
  my $text = shift;
  my $start = shift;
  my $end = shift;
  my $endline = shift;
  my $changed = shift;
  my $defer_html = shift;

  # The header ends at a blank line, "\n\n" or "\n\r\n". Look for the latter only before the former, so as not to search
  # a whole attachment.
  my $end_of_header = index($$text, "\n\n", $start);
  my $search_end = $end_of_header == -1 || $end_of_header >= $end ? $end : $end_of_header;
  my $crlf_end_of_header = index(substr($$text, $start, $search_end - $start), "\n\r\n");
  $end_of_header = $start + $crlf_end_of_header if $crlf_end_of_header != -1;

  my $separator = $crlf_end_of_header != -1 ? "\r\n" : "\n";
  my $body_start = $end_of_header + 1 + length $separator;

  # A part without a blank line is left as it is
  return undef if $end_of_header == -1 || $body_start > $end;    ## no critic (ProhibitExplicitReturnUndef)

  my $header = substr($$text, $start, $end_of_header + 1 - $start);

  # The part's header is searched decoded, but parsed as it is
  my $decoded_header = _searchable_header(\$header);

  my $content_type = _header_field($header, 'Content-Type');

  my $body_might_change = 1;
  my $type = defined $content_type ? $content_type : 'text/plain';
  my $body;

  if ($type !~ m#^\s*"?(?:multipart|message|text/html)#i)
  {
    if (!_is_text_type($type))
    {
      $body_might_change = 0;
    }
    else
    {
      my $encoding = _header_field($header, 'Content-Transfer-Encoding');

      unless (defined $encoding && $encoding =~ /base64|quoted-printable/i || _header_has_seven_bit_charset(\$type))
      {
        $body = substr($$text, $body_start, $end - $body_start);
        $body_might_change = _has_8bit_or_escape(\$body);
      }
    }
  }

  return undef unless defined $decoded_header || $body_might_change;    ## no critic (ProhibitExplicitReturnUndef)

  $body = substr($$text, $body_start, $end - $body_start) unless defined $body;
  my $decoded_body = \$body;
  $decoded_body = _decode_body(\$header, \$body, $endline, $changed, $content_type, $defer_html) if $body_might_change;

  return undef    ## no critic (ProhibitExplicitReturnUndef)
    unless defined $decoded_header || $decoded_body != \$body;

  $$changed = 1 if defined $decoded_header;

  return (defined $decoded_header ? $$decoded_header : $header) . $separator . $$decoded_body;
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether a Content-Type is text. One that can't be parsed is text/plain, as RFC 2045 says, and so is a missing one.
sub _is_text_type
{
  my $content_type = shift;

  return 1 if $content_type =~ m#^\s*"?text/#i;

  return $content_type !~ m#^\s*"?[!\#\$%&'*+.^`|~\w-]+/[!\#\$%&'*+.^`|~\w-]+#;
}

#-----------------------------------------------------------------------------------------------------------------------

# Puts text into Unicode normalization form C, so that an accented letter written as a letter and a combining accent
# matches the same letter written as one character. Only text with combining marks needs it.
sub normalize_text
{
  my $text = shift;

  return $text unless utf8::is_utf8($text) && $text =~ /\p{M}/;

  require Unicode::Normalize;

  return Unicode::Normalize::NFC($text);
}

#-----------------------------------------------------------------------------------------------------------------------

# The HTML elements that start a new line
my %HTML_BLOCK_TAGS =
  map { $_ => 1 } qw(br p div tr li ul ol dl dt dd table h1 h2 h3 h4 h5 h6 blockquote pre hr title body html);

# The HTML::Parser, which is made once, and the text and line ending of the part it is parsing
my ($HTML_PARSER, $HTML_TEXT, $HTML_ENDLINE);

#-----------------------------------------------------------------------------------------------------------------------

# The text a browser would show for an HTML part: without comments, scripts, styles and tags, with entities decoded and
# white space collapsed. Block elements start new lines. HTML::Parser does the parsing, and HTML::Entities decodes the
# entities.
sub _html_to_text
{
  my $html = shift;
  $HTML_ENDLINE = shift;

  unless ($HTML_PARSER)
  {
    # Loaded the first time, since most emails have no HTML
    require HTML::Parser;
    HTML::Parser->VERSION('3.84');
    require HTML::Entities;

    $HTML_PARSER = HTML::Parser->new(
      'api_version' => 3,
      'start_h' => [\&_html_tag, 'tagname'],
      'end_h' => [\&_html_tag, 'tagname'],
      'text_h' => [\&_html_text, 'text'],
    );
    # Of the head, only the title would give text. Leaving out just these elements also works when an email doesn't
    # close its head.
    $HTML_PARSER->ignore_elements(qw(script style title));
  }

  $HTML_TEXT = '';
  $HTML_PARSER->parse($html);
  $HTML_PARSER->eof;

  my $text = $HTML_TEXT;
  $HTML_TEXT = undef;

  $text =~ s/[ \t]*\Q$HTML_ENDLINE\E[ \t]*/$HTML_ENDLINE/g;
  $text =~ s/(?:\Q$HTML_ENDLINE\E){3,}/$HTML_ENDLINE$HTML_ENDLINE/g;

  return $text;
}

#-----------------------------------------------------------------------------------------------------------------------

# HTML::Parser's handler for start and end tags
sub _html_tag
{
  $HTML_TEXT .= $HTML_ENDLINE if $HTML_BLOCK_TAGS{$_[0]};

  return;
}

#-----------------------------------------------------------------------------------------------------------------------

# HTML::Parser's handler for text
sub _html_text
{
  my $text = shift;

  # White space in HTML is shown as one space, and so are the spaces that entities like &nbsp; stand for
  $text =~ s/\s+/ /g;
  HTML::Entities::decode_entities($text);
  $text =~ tr/\x{a0}\x{2002}\x{2003}\x{2009}/    /;
  $text =~ tr/\x{200c}\x{200d}//d;

  $HTML_TEXT .= $text;

  return;
}

#-----------------------------------------------------------------------------------------------------------------------

# The header with its MIME encoded words, like "=?UTF-8?Q?caf=C3=A9?=", and any 8-bit text in it decoded into
# characters, or undef if it has neither.
sub _searchable_header
{
  my $email_header = shift;

  return undef unless $$email_header =~ /[^\x00-\x7f]/ ||    ## no critic (ProhibitExplicitReturnUndef)
    index($$email_header, '=?') != -1 && $$email_header =~ /=\?[^?\s]+\?[BbQq]\?/ ||
    index($$email_header, '*') != -1 && $$email_header =~ /\w\*(?:\d+\*?)?=/;

  my $header = _decode_header_text($$email_header);

  return \$header if $header ne $$email_header || utf8::is_utf8($header);

  return undef;    ## no critic (ProhibitExplicitReturnUndef)
}

#-----------------------------------------------------------------------------------------------------------------------

# Header text with its encoded words, RFC 2231 parameters and 8-bit text decoded into characters
sub _decode_header_text
{
  my $text = shift;

  require MIME::Base64;

  # 8-bit text in a header has no charset label
  $text = decode_text($text, undef);

  $text = _decode_rfc2231_parameters($text);

  # Whitespace between adjacent encoded words is not part of the text
  1 while $text =~ s/(=\?[^?\s]+\?[BbQq]\?[^?\s]*\?=)\s+(?==\?[^?\s]+\?[BbQq]\?)/$1/g;

  $text =~ s/((?:=\?[^?\s]+\?[BbQq]\?[^?\s]*\?=)+)/_decode_encoded_words($1)/ge;

  return normalize_text($text);
}

#-----------------------------------------------------------------------------------------------------------------------

# Decodes RFC 2231 parameters, like filename*=UTF-8''caf%C3%A9 or name*0*=...; name*1*=..., into name="value".
sub _decode_rfc2231_parameters
{
  my $header = shift;

  return $header unless $header =~ /\w\*(?:\d+\*?)?=/;

  # Continuations of a parameter, joined: name*0*=a; name*1*=b
  $header =~ s{([\w-]+)\*0(\*?)=("[^"]*"|[^;\s]*)((?:\s*;\s*\1\*[1-9]\d*\*?=(?:"[^"]*"|[^;\s]*))+)}
    {_join_rfc2231_continuations($1, $2, $3, $4)}ge;

  $header =~ s{([\w-]+)\*=([^';\s]*)'[^';\s]*'([^;\s]*)}
    {"$1=\"" . _decode_rfc2231_value($2, $3) . '"'}ge;

  return $header;
}

#-----------------------------------------------------------------------------------------------------------------------

# Joins the pieces of an RFC 2231 parameter value split into continuations (name*0, name*1, ...), and decodes it.
# Returns the parameter as name="value".
sub _join_rfc2231_continuations
{
  my ($name, $encoded, $first, $rest) = @_;

  my @pieces = ([$encoded, $first]);

  while ($rest =~ /\Q$name\E\*\d+(\*?)=("[^"]*"|[^;\s]*)/g)
  {
    push @pieces, [$1, $2];
  }

  my $charset = '';
  my $bytes = '';

  foreach my $piece (@pieces)
  {
    my ($is_encoded, $value) = @$piece;
    $value =~ s/^"(.*)"$/$1/;

    if ($is_encoded)
    {
      $charset = $1 if $value =~ s/^([^']*)'[^']*'//;
      $value =~ s/%([0-9A-Fa-f]{2})/chr(hex($1))/ge;
    }

    $bytes .= $value;
  }

  return "$name=\"" . decode_text($bytes, $charset) . '"';
}

#-----------------------------------------------------------------------------------------------------------------------

# Decodes an RFC 2231 parameter value: %XX bytes in the given charset
sub _decode_rfc2231_value
{
  my $charset = shift;
  my $value = shift;

  $value =~ s/%([0-9A-Fa-f]{2})/chr(hex($1))/ge;

  return decode_text($value, $charset);
}

#-----------------------------------------------------------------------------------------------------------------------

# Decodes a run of adjacent encoded words. The bytes of words in the same charset are joined before they are decoded,
# since mail programs split a character's bytes across two words, though RFC 2047 says not to.
sub _decode_encoded_words
{
  my $words = shift;

  my $decoded = '';
  my $charset;
  my $bytes = '';

  while ($words =~ /=\?([^?\s]+)\?([BbQq])\?([^?\s]*)\?=/g)
  {
    my ($word_charset, $encoding, $text) = ($1, $2, $3);

    # RFC 2231 allows a language after the charset: "UTF-8*en"
    $word_charset =~ s/\*.*//;

    if (defined $charset && lc $word_charset ne lc $charset)
    {
      $decoded .= decode_text($bytes, $charset);
      $bytes = '';
    }

    $charset = $word_charset;

    if (lc $encoding eq 'b')
    {
      $bytes .= MIME::Base64::decode_base64($text);
    }
    else
    {
      $text =~ tr/_/ /;
      $text =~ s/=([0-9A-Fa-f]{2})/chr(hex($1))/ge;
      $bytes .= $text;
    }
  }

  return $decoded . decode_text($bytes, $charset);
}

#-----------------------------------------------------------------------------------------------------------------------


1;

__END__

=head1 NAME

Grepmail::MIME - Decode emails so grepmail can search what people read

=head1 SYNOPSIS

  use Grepmail::MIME;

  my $email = Grepmail::MIME->new($message);
  # or, without copying: Grepmail::MIME->new(\$header, \$body, "\n")

  print $email->header_str('Subject');

  foreach my $part ($email->parts)
  {
    print $part->body_str if $part->content_type =~ m#^text/#i;
  }

  # What grepmail searches
  my $header = $email->searchable_header || \$email->header_as_string;
  my $body = $email->searchable_body || \$email->body_raw;

=head1 DESCRIPTION

This is the decoding grepmail does to search the text people read. Its
methods are named like L<Email::MIME>'s, but it is built for searching: it
copies and decodes nothing until a method needs it, and it never dies on a
badly formed email. Compared with Email::MIME, it also keeps the text of
parts that have no header, decodes raw UTF-8 and other 8-bit text in
headers, reads ISO-8859-1 and unlabeled text as Windows-1252 when it isn't
UTF-8, and has no limit on the number or nesting of parts.

=head1 METHODS

=over 4

=item new($message), new(\$message), new(\$header, \$body, [$endline])

Makes an object for an email or a MIME part. Given references, the text is
not copied.

=item header_raw($name)

The field's value as stored, unfolded. In list context, the values of all
the fields with that name.

=item header_str($name)

The field's value with encoded words, RFC 2231 parameters and 8-bit text
decoded into characters.

=item header_as_string

The header as stored.

=item content_type

The Content-Type field as stored.

=item charset

The decoded charset parameter of Content-Type.

=item filename

The decoded filename parameter of Content-Disposition, or else the name
parameter of Content-Type.

=item body_raw

The body as stored.

=item body

The body with its base64 or quoted-printable transfer encoding decoded, as
bytes.

=item body_str

A text part's body as characters, decoded from its charset and put into
Unicode normalization form C. Text without a charset, or in one Perl doesn't
know, is read as UTF-8 if it is valid UTF-8, and otherwise as Windows-1252,
as is ISO-8859-1 text. Dies if the part isn't text.

=item subparts

The parts of a multipart email or part, or the email in a message/rfc822
part. Others have none.

=item parts

The subparts, or the part itself if it has none.

=item walk_parts($code)

Calls the code with this part and then each part inside it, depth first.

=item searchable_header

A reference to the header with its encoded words, RFC 2231 parameters and
8-bit text decoded, or undef if there was nothing to decode.

=item searchable_body

A reference to the body with each text part decoded from its transfer
encoding and charset, HTML parts turned into the text a browser shows, part
headers decoded, and everything put into Unicode normalization form C,
keeping the boundaries and the parts that aren't text. Undef if there was
nothing to decode.

=back

=head1 FUNCTIONS

=over 4

=item decode_text($bytes, $charset)

Decodes text from a charset into characters, with the same rules as
body_str. ASCII text is returned as it is.

=item normalize_text($text)

Puts text into Unicode normalization form C.

=item decode_searchable_header(\$header)

=item decode_searchable_body(\$header, \$body, [$endline])

The same as the searchable_header and searchable_body methods, without
making an object, which is faster when they are called for every email.

=back

=head1 AUTHOR

David Coppit E<lt>david@coppit.orgE<gt>

=head1 LICENSE

This code is distributed under the GNU General Public License (GPL) Version
2. See the file LICENSE in the distribution for details.

=cut
