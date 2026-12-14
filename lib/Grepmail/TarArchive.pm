package Grepmail::TarArchive;

# Reads tar archives, perhaps compressed, without holding a whole member in memory. Archive::Tar reads each member into
# memory whole, which mailboxes are too big for.

use 5.008001;
use strict;
use warnings;

use Mail::Mbox::MessageParser 1.5300;

our $VERSION = '1.0000';

# Opens a file for reading its contents, decompressing it if it is compressed. Returns the file handle, or undef.
sub _open_decompressed
{
  my $file_name = shift;

  # These belong to Mail::Mbox::MessageParser, which grepmail goes with
  my $file_type = Mail::Mbox::MessageParser::_GET_FILE_TYPE(\$file_name);

  my ($file_handle, $error) = Mail::Mbox::MessageParser::_OPEN_FILE_HANDLE($file_name, $file_type);

  return $file_handle;
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether a tar header block's checksum is right. The checksum is the sum of the block's bytes, counting the checksum
# field as spaces.
sub checksum_matches
{
  my $block = shift;

  return 0 unless length $block == 512;

  my $field = substr($block, 148, 8);
  return 0 unless $field =~ /^\s*([0-7]+)/;
  my $checksum = oct $1;

  my $copy = $block;
  substr($copy, 148, 8) = ' ' x 8;

  return unpack('%32C*', $copy) == $checksum;
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether a file, perhaps compressed, is a tar archive. A compressed file is only checked if its name looks like an
# archive's, such as mail.tar.gz or mail.tgz, to save starting a decompressor for every compressed mailbox.
sub is_tar_archive
{
  my $file_name = shift;

  return 0 unless -f $file_name;

  my $file_type = Mail::Mbox::MessageParser::_GET_FILE_TYPE(\$file_name);

  return 0
    if Mail::Mbox::MessageParser::_IS_COMPRESSED_TYPE($file_type) && $file_name !~ /\.(tar\.[^.\/\\]+|t[gbxl]z2?)$/i;

  my $file_handle = _open_decompressed($file_name);
  return 0 unless defined $file_handle;

  my $read = read($file_handle, my $block, 512);
  close $file_handle;

  return defined $read && $read == 512 && checksum_matches($block);
}

#-----------------------------------------------------------------------------------------------------------------------

# Reads a tar archive, perhaps compressed, and writes its regular files under a directory, one buffer at a time. Links,
# devices and other special files are skipped. Returns false if the archive can't be read. Options: name, the archive's
# name for warnings, and quiet, to leave warnings out.
sub extract
{
  my $archive = shift;
  my $directory = shift;
  my %options = @_;

  my $display_name = defined $options{'name'} ? $options{'name'} : $archive;
  my $quiet = $options{'quiet'};

  my $file_handle = _open_decompressed($archive);

  unless (defined $file_handle)
  {
    warn "grepmail: Can't read archive \"$display_name\", skipping\n" unless $quiet;
    return 0;
  }

  my ($long_name, $pax_name);

  while (1)
  {
    my $block = _read_exactly($file_handle, 512);

    # Two blocks of zeros, or the end of the data, end the archive
    last if length $block < 512 || $block eq "\0" x 512;

    unless (checksum_matches($block))
    {
      warn "grepmail: Archive \"$display_name\" is damaged, stopping at the damage\n" unless $quiet;
      last;
    }

    my ($name, $type, $prefix, $size) = _header_fields($block);

    my $padding = (512 - $size % 512) % 512;

    # A GNU long name, or pax extended header, for the next entry
    if ($type eq 'L' || $type eq 'x')
    {
      my $data = _read_exactly($file_handle, $size);
      _read_exactly($file_handle, $padding);

      if ($type eq 'L')
      {
        ($long_name = $data) =~ s/\0.*//s;
      }
      else
      {
        while ($data =~ /^\d+ ([^=\n]+)=([^\n]*)\n/mg)
        {
          $pax_name = $2 if $1 eq 'path';
        }
      }

      next;
    }

    $name = "$prefix/$name" if $prefix ne '';
    $name = $pax_name if defined $pax_name;
    $name = $long_name if defined $long_name;
    undef $long_name;
    undef $pax_name;

    my $output;

    # Directories, so that a Maildir's empty "new" and "tmp" are there too
    if ($type eq '5')
    {
      extraction_path($directory, $name, 'directory' => 1, 'quiet' => $quiet);
    }
    # Regular files
    elsif ($type eq '0' || $type eq "\0" || $type eq '7')
    {
      my $path = extraction_path($directory, $name, 'quiet' => $quiet);

      if (defined $path)
      {
        unless (open $output, '>', $path)
        {
          warn "grepmail: Can't extract \"$name\" from \"" . $display_name . "\": $!\n" unless $quiet;
          undef $output;
        }
      }

      binmode $output if defined $output;
    }

    _copy_member($file_handle, $output, $size, $padding);

    close $output if defined $output;
  }

  close $file_handle;

  return 1;
}

#-----------------------------------------------------------------------------------------------------------------------

# Reads $length bytes from the file handle, or fewer at the end of the data
sub _read_exactly
{
  my $file_handle = shift;
  my $length = shift;

  my $data = '';

  while (length $data < $length)
  {
    my $read = read($file_handle, $data, $length - length $data, length $data);
    last unless $read;
  }

  return $data;
}

#-----------------------------------------------------------------------------------------------------------------------

# The name, type, ustar name prefix and size in a tar header block
sub _header_fields
{
  my $block = shift;

  my $name = unpack('Z100', $block);
  my $type = substr($block, 156, 1);
  my $prefix = substr($block, 257, 5) eq 'ustar' ? unpack('Z155', substr($block, 345, 155)) : '';

  # Sizes over 8 GB are in base 256, with the high bit set
  my $size;
  if (ord(substr($block, 124, 1)) >= 0x80)
  {
    $size = 0;
    $size = $size * 256 + ord($_) foreach split //, substr($block, 125, 11);
  }
  else
  {
    ($size) = substr($block, 124, 12) =~ /([0-7]+)/;
    $size = defined $size ? oct $size : 0;
  }

  return ($name, $type, $prefix, $size);
}

#-----------------------------------------------------------------------------------------------------------------------

# Reads a member's data and padding from the archive, writing the data to $output if it is defined, 64 KB at a time
sub _copy_member
{
  my $file_handle = shift;
  my $output = shift;
  my $size = shift;
  my $padding = shift;

  my $remaining = $size + $padding;
  my $data_left = $size;

  while ($remaining > 0)
  {
    my $length = $remaining < 65536 ? $remaining : 65536;
    my $data = _read_exactly($file_handle, $length);
    last if $data eq '';

    print $output substr($data, 0, $data_left) if defined $output && $data_left > 0;

    $data_left -= length $data;
    $data_left = 0 if $data_left < 0;
    $remaining -= length $data;
  }

  return;
}

#-----------------------------------------------------------------------------------------------------------------------

# Returns where under the extraction directory to write an archive entry, or undef to skip it. With the directory
# option, the entry is a directory, which is created. Names that would leave the directory are refused. Names that this
# file system can't hold, such as a Maildir name with a ":" on Windows or on a FAT drive, are made portable: ":" becomes
# "!", which Maildir readers accept in its place, and other troublesome characters become "_". A name that is already
# taken gets a number added.
sub extraction_path
{
  my $directory = shift;
  my $name = shift;
  my %options = @_;

  my $is_directory = $options{'directory'};

  my @parts = grep { $_ ne '' && $_ ne '.' } split m#/+#, $name;

  if (!@parts || grep { $_ eq '..' } @parts)
  {
    warn "grepmail: Skipping unsafe archive entry \"$name\"\n" unless $options{'quiet'};
    return undef;    ## no critic (ProhibitExplicitReturnUndef)
  }

  my $file = $is_directory ? undef : pop @parts;
  my $path = $directory;

  foreach my $part (@parts)
  {
    my $next = "$path/" . ($^O eq 'MSWin32' ? portable_name($part) : $part);

    unless (-d $next || mkdir $next)
    {
      $next = "$path/" . portable_name($part);

      unless (-d $next || mkdir $next)
      {
        warn "grepmail: Can't extract \"$name\": $!\n" unless $options{'quiet'};
        return undef;    ## no critic (ProhibitExplicitReturnUndef)
      }
    }

    $path = $next;
  }

  return $path if $is_directory;

  # On Windows, a name such as "con" is a device, so names are always made portable there. Elsewhere the name is tried
  # first.
  my @candidates = ($^O eq 'MSWin32' ? () : ($file), portable_name($file));

  foreach my $candidate (@candidates)
  {
    my $unique = $candidate;
    my $number = 1;

    while (-e "$path/$unique")
    {
      $number++;
      ($unique = $candidate) =~ s/^([^:;!]*)/$1-$number/;
    }

    # Check that the file system takes the name
    if (open my $test, '>', "$path/$unique")
    {
      close $test;
      return "$path/$unique";
    }
  }

  warn "grepmail: Can't extract \"$name\": $!\n" unless $options{'quiet'};
  return undef;    ## no critic (ProhibitExplicitReturnUndef)
}

#-----------------------------------------------------------------------------------------------------------------------

# The name with what Windows or FAT can't hold replaced
sub portable_name
{
  my $name = shift;

  $name =~ s/:/!/g;
  $name =~ s/[<>"\\|?*\x00-\x1f]/_/g;
  $name =~ s/[. ]$/_/;
  $name = "_$name" if $name =~ /^(con|prn|aux|nul|com\d|lpt\d)(\.|$)/i;

  return $name;
}

1;

__END__

=head1 NAME

Grepmail::TarArchive - Extract tar archives of mailboxes safely

=head1 SYNOPSIS

  use Grepmail::TarArchive;
  use File::Temp;

  if (Grepmail::TarArchive::is_tar_archive($file))
  {
    my $directory = File::Temp->newdir;
    Grepmail::TarArchive::extract($file, "$directory", quiet => 1);
  }

=head1 DESCRIPTION

Extracts the regular files and directories of a tar archive, which can be
compressed with any compression L<Mail::Mbox::MessageParser> reads. It
streams each member to disk, so a large mailbox is never held in memory. It
reads ustar, GNU long names, pax paths and base-256 sizes. Names that would
leave the extraction directory are refused, and names the file system can't
hold, such as Maildir names with ":" on Windows, are made portable.

=head1 FUNCTIONS

=over 4

=item is_tar_archive($file)

Whether the file is a tar archive. A compressed file is only checked if its
name looks like an archive's, such as mail.tar.gz or mail.tgz.

=item extract($archive, $directory, name => $name, quiet => 1)

Extracts the archive under the directory. Links, devices and other special
files are skipped. The name is used in warnings, and quiet leaves warnings
out. Returns false if the archive can't be read.

=item extraction_path($directory, $name, directory => 1, quiet => 1)

Where under the directory to write an archive entry, or undef to skip it.
With the directory option, the entry is a directory, which is created.
Missing parent directories are created, and a name that is already taken gets
a number added.

=item portable_name($name)

The name with ":" made "!", which Maildir readers accept in its place, other
characters that Windows doesn't allow made "_", and Windows device names
like "con" prefixed with "_".

=item checksum_matches($block)

Whether a 512-byte tar header block's checksum is right.

=back

=head1 AUTHOR

David Coppit E<lt>david@coppit.orgE<gt>

=head1 LICENSE

This code is distributed under the GNU General Public License (GPL) Version
2. See the file LICENSE in the distribution for details.

=cut
