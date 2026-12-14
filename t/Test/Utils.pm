package Test::Utils;

use strict;
use Exporter;
use Test::More;
use FileHandle;
use File::Spec::Functions qw( :ALL );
use File::Temp;
use Config;

use vars qw( @EXPORT @EXPORT_OK @ISA );
use Mail::Mbox::MessageParser;

@ISA = qw( Exporter );
@EXPORT = qw( Do_Diff Module_Installed $TEMPDIR
  No_such_file_or_directory $single_quote $command_separator
  $set_env perl_with_inc catbin Test_Grepmail
);

@EXPORT_OK = qw( read_binary write_binary read_text write_text run_grepmail );

use vars qw( $TEMPDIR $single_quote $command_separator $set_env );

$TEMPDIR = File::Temp::tempdir();

if ($^O eq 'MSWin32')
{
  $set_env = 'set';
  $single_quote = '"';
  $command_separator = '&';
}
else
{
  $set_env = '';
  $single_quote = "'";
  $command_separator = '';
}

# ---------------------------------------------------------------------------

sub Do_Diff
{
  my $filename = shift;
  my $output_filename = shift;

  local $Test::Builder::Level = 2;

  my @data1 = read_text($filename, 1);
  my @data2 = read_text($output_filename, 1);

  # Ignore warnings from the modules grepmail uses, such as the ones that
  # Date::Manip before 6.97 gave on perl 5.41.4 and later (RT 155901). Only
  # grepmail's own warnings should fail a test.
  s/^.* at \S+\.pm line \d+\.\n//mg foreach @data1;

  is_deeply(\@data1,\@data2,"$filename compared to $output_filename");
}

# ---------------------------------------------------------------------------

sub Module_Installed
{
  my $module_name = shift;

  $module_name =~ s#::#/#g;
  $module_name .= '.pm';

  foreach my $inc (@INC)
  {
    return 1 if -e catfile($inc,$module_name);
  }

  return 0;
}

# ---------------------------------------------------------------------------

sub No_such_file_or_directory
{
  my $filename = 0;

  $filename++ while -e $filename;

  local $!;

  my $foo = new FileHandle;
  $foo->open($filename);

  die q{Couldn't determine local text for "No such file or directory"}
    if $! eq '';

  return $!;
}

# ---------------------------------------------------------------------------

sub perl_with_inc
{
  my $path_to_perl = $Config{perlpath};

  my @standard_inc = split /###/, `"$path_to_perl" -e '\$" = "###";print "\@INC"'`;
  my @extra_inc;
  foreach my $inc (@INC)
  {
    push @extra_inc, "$single_quote$inc$single_quote" unless grep { /^$inc$/ } @standard_inc;
  }

  if (@extra_inc)
  {
    local $" = ' -I';
    return qq{"$path_to_perl" -I@extra_inc};
  }
  else
  {
    return qq{"$path_to_perl"};
  }
}

# ---------------------------------------------------------------------------

# Unfortunately ExtUtils::Command::cat() doesn't do binmode
sub catbin
{
  local $/ = \4096;
  binmode STDOUT;

  foreach my $arg (@ARGV) {
    open IN, $arg or die "Can't open $arg: $!";
    binmode IN;

    print while <IN>;
  }
}

# ---------------------------------------------------------------------------

sub read_binary
{
  my $filename = shift;

  open my $fh, '<', $filename or die "Can't open $filename: $!";
  binmode $fh;
  local $/;
  my $data = <$fh>;
  close $fh;

  return defined $data ? $data : '';
}

# ---------------------------------------------------------------------------

sub write_binary
{
  my ($filename, $data) = @_;

  open my $fh, '>', $filename or die "Can't write $filename: $!";
  binmode $fh;
  print $fh $data;
  close $fh or die "Can't write $filename: $!";
}

# ---------------------------------------------------------------------------

# Read a whole file. If $normalize_crlf is true, Windows line endings become
# "\n".
sub read_text
{
  my ($filename, $normalize_crlf) = @_;

  my $text = read_binary($filename);
  $text =~ s/\r\n/\n/g if $normalize_crlf;

  return $text;
}

# ---------------------------------------------------------------------------

sub write_text
{
  my ($filename, $text) = @_;

  write_binary($filename, $text);
}

# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------

# Runs a "grepmail ..." command line with blib/script/grepmail, and compares
# its standard output and standard error with the files of the given names in
# t/results. A defined $error_expected means the command should fail.
sub Test_Grepmail
{
  my $test = shift;
  my ($stdout_file,$stderr_file) = @{ shift @_ };
  my $error_expected = shift;

  my $testname = [splitdir($0)]->[-1];
  $testname =~ s#\.t##;

  my $perl = perl_with_inc();

  $test =~ s#\bgrepmail\s#$perl blib/script/grepmail -C $TEMPDIR/cache #g;

  my $test_stdout = catfile($TEMPDIR,"${testname}_$stdout_file.stdout");
  my $test_stderr = catfile($TEMPDIR,"${testname}_$stderr_file.stderr");

  system "$test 1>$test_stdout 2>$test_stderr";

  if (!$? && defined $error_expected)
  {
    ok(0,"Did not encounter an error executing the test when one was expected.\n\n");
    return;
  }

  if ($? && !defined $error_expected)
  {
    ok(0, "Encountered an error executing the test when one was not expected.\n" .
      "See $test_stdout and $test_stderr.\n\n");
    return;
  }

  my $real_stdout = catfile('t','results',$stdout_file);
  my $real_stderr = catfile('t','results',$stderr_file);

  # Compare STDERR first on the assumption that if STDOUT is different, STDERR
  # is too and contains something useful.
  Do_Diff($test_stderr,$real_stderr);
  Do_Diff($test_stdout,$real_stdout);
}

# ---------------------------------------------------------------------------

# Runs blib/script/grepmail with the given arguments, which aren't passed
# through a shell. Returns its standard output, its standard error and its
# exit code.
sub run_grepmail
{
  my @arguments = @_;

  my $stderr_file = catfile($TEMPDIR, 'run_grepmail.stderr');

  open my $old_stderr, '>&', \*STDERR or die "Can't save STDERR: $!";
  open STDERR, '>', $stderr_file or die "Can't write $stderr_file: $!";

  my $stdout;
  if (open my $output, '-|', $Config{perlpath}, (map { "-I$_" } grep { !ref } @INC),
    catfile('blib', 'script', 'grepmail'), '-C', catdir($TEMPDIR, 'cache'), @arguments)
  {
    binmode $output;
    local $/;
    $stdout = <$output>;
    $stdout = '' unless defined $stdout;
    close $output;
  }

  my $exit_code = $? >> 8;

  open STDERR, '>&', $old_stderr or die "Can't restore STDERR: $!";

  return ($stdout, scalar read_binary($stderr_file), $exit_code);
}

1;
