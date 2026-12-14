package Grepmail::MaildirReader;

# Reads a Maildir as though it were one mbox. It has the parts of the Mail::Mbox::MessageParser interface that grepmail
# uses. Each message gets a "From " line if it lacks one, and body lines that start with "From " are quoted as in
# mboxrd, so that the output is a valid mbox.

use 5.008001;
use strict;
use warnings;

our $VERSION = '1.0000';

#-----------------------------------------------------------------------------------------------------------------------

# new($directory, quiet => 1): quiet leaves out warnings about unreadable folders and messages
sub new
{
  my $class = shift;
  my $directory = shift;
  my %options = @_;

  my @messages;

  foreach my $subdirectory ('cur', 'new')
  {
    my $path = "$directory/$subdirectory";

    opendir my $dir_handle, $path or do
    {
      warn "grepmail: Can't read $path: $!\n" unless $options{'quiet'};
      next;
    };

    foreach my $name (readdir $dir_handle)
    {
      next if $name =~ /^\./;

      my $file = "$path/$name";
      next unless -f $file;

      push @messages, {'file' => $file, 'name' => $name, 'delivery_time' => _Delivery_Time($name, $file)};
    }

    closedir $dir_handle;
  }

  @messages = sort { $a->{'delivery_time'} <=> $b->{'delivery_time'} || $a->{'name'} cmp $b->{'name'} } @messages;

  my $self = bless {
    'messages' => \@messages,
    'email_line_number' => 0,
    'next_line_number' => 1,
    'next_email' => undef,
    'quiet' => $options{'quiet'},
  }, $class;

  $self->_Load_Next_Email();

  return $self;
}

#-----------------------------------------------------------------------------------------------------------------------

# A Maildir is a directory with "cur" and "new" subdirectories, holding one message per file
sub is_maildir
{
  my $directory = shift;

  return -d "$directory/cur" && -d "$directory/new";
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether a directory is the "cur", "new" or "tmp" folder of a Maildir
sub is_in_maildir
{
  my $directory = shift;

  return 0 unless $directory =~ m#^(.*?)[/\\]*(?:^|[/\\])(cur|new|tmp)[/\\]*$#;

  my $parent = $1 eq '' ? '.' : $1;

  return is_maildir($parent);
}

#-----------------------------------------------------------------------------------------------------------------------

# The line number where the email last read starts
sub line_number { return $_[0]{'email_line_number'} }

# The line ending, which is always "\n"
sub endline { return "\n" }

#-----------------------------------------------------------------------------------------------------------------------

# Whether all the emails have been read
sub end_of_file
{
  my $self = shift;

  return !defined $self->{'next_email'};
}

#-----------------------------------------------------------------------------------------------------------------------

# A reference to the next email, as mbox text
sub read_next_email
{
  my $self = shift;

  my $email = $self->{'next_email'};

  $self->{'email_line_number'} = $self->{'next_line_number'};
  $self->{'next_line_number'} += ($$email =~ tr/\n//);

  $self->_Load_Next_Email();

  return $email;
}

#-----------------------------------------------------------------------------------------------------------------------

# Reads the next readable message into next_email, or sets it to undef when there are none left
sub _Load_Next_Email
{
  my $self = shift;

  $self->{'next_email'} = undef;

  while (my $message = shift @{$self->{'messages'}})
  {
    my $file_handle;
    unless (open $file_handle, '<', $message->{'file'})
    {
      warn "grepmail: Can't open $message->{'file'}: $!\n" unless $self->{'quiet'};
      next;
    }

    binmode $file_handle;
    local $/;
    my $email = <$file_handle>;
    close $file_handle;

    $email = '' unless defined $email;
    $email =~ s/\r\n/\n/g;

    $self->{'next_email'} = _Make_Mbox_Email(\$email, $message);
    return;
  }

  return;
}

#-----------------------------------------------------------------------------------------------------------------------

# A reference to a message as an mbox email: with a "From " line and Status headers, "From " quoted in the body, and a
# blank line at the end
sub _Make_Mbox_Email
{
  my $email = shift;
  my $message = shift;

  my $end_of_header = index($$email, "\n\n");
  $end_of_header = $end_of_header == -1 ? length($$email) : $end_of_header + 2;

  my $header = substr($$email, 0, $end_of_header);
  my $body = substr($$email, $end_of_header);

  $body =~ s/^(>*From )/>$1/mg;

  $header = _Add_Status_Headers($header, $message) unless $header =~ /^(X-)?Status:/mi;

  $header = _From_Line($header, $message->{'delivery_time'}) . $header unless $header =~ /^From /;

  my $mbox_email = $header . $body;

  # Separate it from the next email with a blank line
  $mbox_email .= "\n" unless $mbox_email =~ /\n\z/;
  $mbox_email .= "\n" unless $mbox_email =~ /\n\n\z/;

  return \$mbox_email;
}

#-----------------------------------------------------------------------------------------------------------------------

# Turns the Maildir flags at the end of the file name into the Status: and X-Status: headers that mbox readers use, so
# that -j works.
sub _Add_Status_Headers
{
  my $header = shift;
  my $message = shift;

  my $flags = $message->{'name'} =~ /[:;!]2,([A-Za-z]*)$/ ? $1 : '';

  my $status = '';
  $status .= 'R' if $flags =~ /S/;
  $status .= 'O' if $message->{'file'} =~ m#[/\\]cur[/\\][^/\\]*$#;

  my $x_status = '';
  $x_status .= 'A' if $flags =~ /R/;
  $x_status .= 'F' if $flags =~ /F/;
  $x_status .= 'D' if $flags =~ /T/;

  my $new_headers = '';
  $new_headers .= "Status: $status\n" if $status ne '';
  $new_headers .= "X-Status: $x_status\n" if $x_status ne '';

  return $header if $new_headers eq '';

  # Put them at the end of the header, before the blank line
  if ($header =~ /\n\n\z/)
  {
    substr($header, -1, 0) = $new_headers;
  }
  else
  {
    $header .= "\n" if $header ne '' && $header !~ /\n\z/;
    $header .= $new_headers;
  }

  return $header;
}

#-----------------------------------------------------------------------------------------------------------------------

# A "From " line for a message, with its sender (from Return-Path: or From:) and its delivery time
sub _From_Line
{
  my $header = shift;
  my $time = shift;

  my $sender = 'MAILER-DAEMON';

  if ($header =~ /^Return-Path:\s*<?([^\s<>]*)>?/mi && $1 ne '')
  {
    $sender = $1;
  }
  elsif ($header =~ /^From:[^\n]*?<([^\s<>]+)>/mi || $header =~ /^From:\s*([^\s<>]+@[^\s<>]+)/mi)
  {
    $sender = $1;
  }

  return "From $sender " . scalar(gmtime($time)) . "\n";
}

#-----------------------------------------------------------------------------------------------------------------------

# Maildir file names start with the delivery time in seconds. Falls back to the file's modification time.
sub _Delivery_Time
{
  my $name = shift;
  my $file = shift;

  return $1 if $name =~ /^(\d+)\./;

  return (stat $file)[9] || 0;
}

1;

__END__

=head1 NAME

Grepmail::MaildirReader - Read a Maildir as though it were one mbox

=head1 SYNOPSIS

  use Grepmail::MaildirReader;

  if (Grepmail::MaildirReader::is_maildir($directory))
  {
    my $reader = Grepmail::MaildirReader->new($directory, quiet => 1);

    until ($reader->end_of_file)
    {
      my $email = $reader->read_next_email;    # a reference
      print $$email;
    }
  }

=head1 DESCRIPTION

Reads the messages in a Maildir's "cur" and "new" folders in delivery order,
as the emails of one mbox, with the parts of the L<Mail::Mbox::MessageParser>
interface that grepmail uses. Each message gets a "From " line if it lacks
one, body lines that start with "From " are quoted as in mboxrd, and the
Maildir flags become Status and X-Status headers.

=head1 METHODS

=over 4

=item new($directory, quiet => 1)

Opens a Maildir. With quiet, unreadable folders and messages are skipped
without a warning.

=item read_next_email

A reference to the next email, as mbox text.

=item end_of_file

Whether all the emails have been read.

=item line_number

The line where the email last read starts, counting the Maildir as one mbox.

=item endline

The line ending, always "\n".

=back

=head1 FUNCTIONS

=over 4

=item is_maildir($directory)

Whether the directory is a Maildir: it has "cur" and "new" folders.

=item is_in_maildir($directory)

Whether the directory is the "cur", "new" or "tmp" folder of a Maildir.

=back

=head1 AUTHOR

David Coppit E<lt>david@coppit.orgE<gt>

=head1 LICENSE

This code is distributed under the GNU General Public License (GPL) Version
2. See the file LICENSE in the distribution for details.

=cut
