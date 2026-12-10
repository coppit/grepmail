# grepmail

[![CI](https://github.com/coppit/grepmail/actions/workflows/ci.yml/badge.svg)](https://github.com/coppit/grepmail/actions/workflows/ci.yml)

Search mbox files and Maildir folders for mail matching a regular expression.

grepmail searches mailboxes in mbox format (one file holding many emails,
each starting with a "From " line) or Maildir format (a folder holding one
email per file) for a given regular expression, and prints the emails that
match it as an mbox. Piped input is allowed, and date and size restrictions
are supported, as are searches using logical operators. grepmail also reads
mbox files compressed with gzip, bzip2, lzip and xz, and tar archives of mbox
files and Maildirs.

    # Emails that mention grepmail, in any capitalization
    grepmail -i grepmail ~/mail/inbox

    # Emails from coppit.org that mention grepmail, using -E for a complex
    # query. Escape the "@" with a backslash.
    grepmail -E '$email_header =~ /^From: .*\@coppit.org/ && $email =~ /grepmail/i' ~/mail/inbox

    # Emails sent after a date, in a compressed mbox file
    grepmail -d "after 7/15/1998" ~/mail/archive.gz

    # Emails about invoices in a Maildir, in the order they were sent
    grepmail -o invoice ~/Maildir

    # Emails from Alice in an archived Maildir
    grepmail -h '^From:.*alice' mail-2019.tar.gz

See `perldoc grepmail` for all the options.

## Dependencies

To use grepmail, you need perl 5.8.1 or newer and these modules:

- Mail::Mbox::MessageParser
- Date::Parse
- HTML::Parser, to search HTML parts as the text a browser shows

These modules are optional:

- Date::Manip lets you use complex date specifications with -d, such as
  "1st Monday in July"
- Digest::MD5 makes grepmail use less memory when you look for unique
  emails (-u) and your emails don't have a Message-Id header. Without it,
  grepmail uses the whole header as the message id.

To read compressed mbox files, the gzip, bzip2, lzip or xz program must be
in your PATH. See Mail::Mbox::MessageParser for how to point it at other
programs.

## Installation

The easiest way to install is with a CPAN client:

    cpanm grepmail

To install by hand, change to the directory where you unpacked this
distribution and run:

    perl Makefile.PL
    make
    make test
    make install

To install without root access, use local::lib or `cpanm -l <directory>`, or
pass `INSTALL_BASE` to Makefile.PL:

    perl Makefile.PL INSTALL_BASE=$HOME/perl5

Then add `$HOME/perl5/bin` to your `PATH` and `$HOME/perl5/lib/perl5` to the
`PERL5LIB` environment variable.

## Configuration

Set the MAILDIR environment variable so that grepmail knows where to look
for mailboxes that it can't find directly. It also looks in ~/mail, ~/Mail
and ~/Mailbox.

If you often use the same set of flags, you may want to alias "grepmail" to
"grepmail -flags" in your shell.

## Documentation

Run `perldoc grepmail`, or read it on
[MetaCPAN](https://metacpan.org/pod/grepmail). After installation on Unix
systems, you can also run `man grepmail`.

## Reporting bugs

Please report bugs and feature requests at
<https://github.com/coppit/grepmail/issues>.

Please include the output of running grepmail with the -D flag. If the bug
happens with a particular mailbox, trim the mailbox to the smallest set of
emails that still shows the problem. Then use the `anonymize_mailbox`
program that comes with grepmail to remove sensitive information, and
attach the mailbox to the report.

If "make test" fails, run `make test TEST_VERBOSE=1` and include its
output. If the first date_manip test fails, Date::Manip may not support
your time zone yet.

## Copyright

Copyright (c) 1998-2026 David Coppit. All rights reserved, save those granted
by the license. See the file LICENSE for licensing terms.

## Author

David Coppit <david@coppit.org>
