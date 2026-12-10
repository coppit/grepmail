#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use File::Temp ();
use File::Spec::Functions qw( catfile );
use Grepmail::TarArchive;

# A ustar header block for an entry
sub tar_header
{
  my ($name, $size, $type) = @_;

  my $block = pack('a100 a8 a8 a8 a12 a12 A8 a1 a100 a6 a2 a32 a32 a8 a8 a155 a12',
    $name, '0000644', '0000000', '0000000', sprintf('%011o', $size),
    '00000000000', '', $type, '', 'ustar', '00', '', '', '', '', '', '');

  my $checksum = unpack('%32C*', $block);
  substr($block, 148, 8) = sprintf("%06o\0 ", $checksum);

  return $block;
}

sub tar_entry
{
  my ($name, $data, $type) = @_;

  $type = '0' unless defined $type;
  my $padding = (512 - length($data) % 512) % 512;

  return tar_header($name, length $data, $type) . $data . ("\0" x $padding);
}

sub write_file
{
  my ($file, $data) = @_;

  open my $fh, '>', $file or die "Can't write $file: $!";
  binmode $fh;
  print $fh $data;
  close $fh;
}

sub read_file
{
  my $file = shift;

  open my $fh, '<', $file or return undef;
  binmode $fh;
  local $/;
  return scalar <$fh>;
}

my $temp = File::Temp::tempdir(CLEANUP => 1);

# portable_name
is(Grepmail::TarArchive::portable_name('123.host:2,S'), '123.host!2,S',
  'portable_name turns ":" into "!"');
is(Grepmail::TarArchive::portable_name('a<b>c?.'), 'a_b_c__',
  'portable_name replaces characters Windows refuses, and a trailing dot');
is(Grepmail::TarArchive::portable_name('con.txt'), '_con.txt',
  'portable_name prefixes Windows device names');

# checksum_matches
my $header = tar_header('mbox', 0, '0');
ok(Grepmail::TarArchive::checksum_matches($header), 'a good checksum matches');
(my $damaged = $header) =~ s/^m/n/;
ok(!Grepmail::TarArchive::checksum_matches($damaged), 'a damaged block does not');
ok(!Grepmail::TarArchive::checksum_matches('short'), 'a short block does not');

# extraction_path
my $directory = File::Temp::tempdir(DIR => $temp);
is(Grepmail::TarArchive::extraction_path($directory, '../evil', quiet => 1), undef,
  'a name with ".." is refused');
is(Grepmail::TarArchive::extraction_path($directory, 'a/../../evil', quiet => 1),
  undef, 'a name with ".." in the middle is refused');
is(Grepmail::TarArchive::extraction_path($directory, '', quiet => 1), undef,
  'an empty name is refused');

my $path = Grepmail::TarArchive::extraction_path($directory, '/abs/mbox');
is($path, "$directory/abs/mbox", 'a leading "/" stays inside the directory');
ok(-d "$directory/abs", 'parent directories are created');

my $taken = Grepmail::TarArchive::extraction_path($directory, 'abs/mbox');
is($taken, "$directory/abs/mbox-2", 'a name that is taken gets a number');

my $made = Grepmail::TarArchive::extraction_path($directory, 'Maildir/new',
  directory => 1);
ok(defined $made && -d $made, 'the directory option creates the directory');

# is_tar_archive and extract
my $archive = catfile($temp, 'mail.tar');
write_file($archive,
  tar_entry('Maildir/', '', '5') .
  tar_entry('Maildir/cur/', '', '5') .
  tar_entry('Maildir/cur/1.host!2,S', "Subject: one\n\nbody\n") .
  tar_entry('link', 'target', '2') .
  tar_entry('../evil', "bad\n") .
  tar_entry('././@LongLink', ('x' x 120) . "\0", 'L') .
  tar_entry('short', "long name\n") .
  tar_entry('pax', "21 path=from-pax.txt\n", 'x') .
  tar_entry('ignored-name', "pax name\n") .
  ("\0" x 1024));

my $text = catfile($temp, 'mbox');
write_file($text, "From a\@b Mon Jan  1 00:00:00 2024\n\nhi\n" x 20);

ok(Grepmail::TarArchive::is_tar_archive($archive), 'is_tar_archive for a tar');
ok(!Grepmail::TarArchive::is_tar_archive($text), 'not for a mailbox');

my $output = File::Temp::tempdir(DIR => $temp);
my @warnings;
{
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  ok(Grepmail::TarArchive::extract($archive, $output, name => 'mail.tar'),
    'extract succeeds');
}

is(read_file("$output/Maildir/cur/1.host!2,S"), "Subject: one\n\nbody\n",
  'a regular file is extracted');
ok(-d "$output/Maildir/cur", 'directories are extracted');
ok(!-e "$output/link", 'links are skipped');
ok(!-e catfile($temp, 'evil'), 'an entry outside the directory is not written');
is(scalar(grep { /unsafe archive entry "\.\.\/evil"/ } @warnings), 1,
  'and it is warned about');
is(read_file("$output/" . ('x' x 120)), "long name\n", 'GNU long names are used');
is(read_file("$output/from-pax.txt"), "pax name\n", 'pax paths are used');

my $damaged_archive = catfile($temp, 'damaged.tar');
write_file($damaged_archive, tar_entry('one', "1\n") . ('junk' x 128));
@warnings = ();
{
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $out = File::Temp::tempdir(DIR => $temp);
  Grepmail::TarArchive::extract($damaged_archive, $out, quiet => 1);
  is(read_file("$out/one"), "1\n", 'entries before damage are extracted');
}
is(scalar @warnings, 0, 'quiet leaves out the warning about damage');

done_testing();
