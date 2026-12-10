package Grepmail::DateSpec;

# The date specifications of grepmail's -d option, like "before 1/1/2004",
# "since yesterday", "between jan 1 and jan 15" or "jan 2004", and whether a
# time matches one.

use 5.008001;
use strict;
use warnings;

our $VERSION = '1.0000';

# new($specification): dies with a message if it can't be parsed. An empty
# specification matches no email.
sub new
{
  my $class = shift;
  my $specification = shift;

  my ($type, $start, $end) = _parse_specification($specification);

  return bless { type => $type, start => $start, end => $end }, $class;
}

# 'before', 'after', 'between' or 'none' (for an empty specification)
sub type { return $_[0]{'type'} }

# The Unix time the span starts at: before or after it, or from it on
sub start { return $_[0]{'start'} }

# The Unix time a "between" span ends at, which is not part of it
sub end { return $_[0]{'end'} }

# Whether a Unix time is in the span
sub matches
{
  my $self = shift;
  my $time = shift;

  return $time < $self->{'start'} if $self->{'type'} eq 'before';
  return $time > $self->{'start'} if $self->{'type'} eq 'after';
  return $time >= $self->{'start'} && $time < $self->{'end'}
    if $self->{'type'} eq 'between';

  return 0;
}

# Loads Date::Parse and Time::Local, and Date::Manip if it is installed
{
my $loaded;

sub _load_modules
{
  return if $loaded;
  $loaded = 1;

  require Date::Parse;
  require Time::Local;

  # On perl before 5.10, Date::Manip falls back to its old DM5 code and warns
  # that DM5 is deprecated. Users can't act on that, so don't show it.
  my $loaded_date_manip = do
  {
    local $SIG{__WARN__} = sub
    {
      warn @_ unless $_[0] =~ /^Date::Manip::DM5 is deprecated/;
    };
    eval {require Date::Manip};
  };

  if ($loaded_date_manip)
  {
    my ($version_number) = $Date::Manip::VERSION =~ /^(\d+\.\d+)/;
    Date::Manip::Date_Init("TodayIsMidnight=1") if ($version_number >= 5.43 && $version_number < 6);
  }

  return;
}
}

# The type of span, and its start and end
sub _parse_specification
{
  my $datestring = shift;

  _load_modules();

  return ('none', '', '') if $datestring eq '';

  my ($type, $date1, $date2);

  if ($datestring =~ /^before (.*)/i)
  {
    $type = 'before';
    $date1 = parse_date($1);
    $date2 = '';

    die "\"$1\" is not a valid date\n" unless defined $date1;
  }
  elsif ($datestring =~ /^(after|since)\s(.*)/i)
  {
    $type = 'after';

    $date1 = parse_date($2);

    die "\"$2\" is not a valid date\n" unless defined $date1;

    $date2 = '';
  }
  elsif ($datestring =~ /^between (.+) and (.+)/i)
  {
    $type = 'between';

    $date1 = parse_date($1);
    $date2 = parse_date($2);

    die "\"$1\" is not a valid date\n" unless defined $date1;
    die "\"$2\" is not a valid date\n" unless defined $date2;

    # Swap the dates if the user gave them backwards.
    ($date1, $date2) = ($date2, $date1) if $date1 > $date2;
  }
  elsif ($datestring =~ /^\s*\@(\d+)\s*$/)
  {
    # A Unix time is a span of one second
    $type = 'between';
    ($date1,$date2) = ($1, $1 + 1);
  }
  else
  {
    $type = 'between';

    ($date1,$date2) = _parse_date_span($datestring);

    die "\"$datestring\" is an invalid date specification\n"
      unless defined $date1;
  }

  return ($type, $date1, $date2);
}

sub parse_date
{
  my $date = shift;

  _load_modules();

  # Unix time, as in "date -d @1281722966"
  return $1 if $date =~ /^\s*\@(\d+)\s*$/;

  # First try to parse the date with Date::Parse;
  {
    my $parsedDate = Date::Parse::str2time($date);
    return $parsedDate if defined $parsedDate;
  }

  # Then try Date::Manip, if it is installed
  if (defined $Date::Manip::VERSION)
  {
    my $parsedDate = Date::Manip::UnixDate(Date::Manip::ParseDate($date),'%s');
    return $parsedDate if defined $parsedDate;
  }

  return undef; ## no critic (ProhibitExplicitReturnUndef)
}

sub _parse_date_span
{
  my $datestring = shift;

  # @parsed_time == ($ss,$mm,$hh,$day,$month,$year,$zone)
  my @parsed_time = _date_parse_strptime($datestring);

  @parsed_time = _date_manip_strptime($datestring)
    if !@parsed_time && defined $Date::Manip::VERSION;

  # For "jan 2004"
  if (defined $parsed_time[3] && $parsed_time[3] > 31 && !defined $parsed_time[5])
  {
    $parsed_time[5] = $parsed_time[3] - 1900;
    $parsed_time[3] = undef;
  }

  return (undef,undef)
    unless grep { defined } @parsed_time;

  # @current_time == ($ss,$mm,$hh,$day,$month,$year,$zone)
  my @current_time = ((localtime(time))[0..5],$parsed_time[-1]);

  # Starting from the largest time unit, set it to the current value as long
  # as it's undefined.
  for (my $i = -1; !defined($parsed_time[$i]); $i--)
  {
    $parsed_time[$i] = $current_time[$i];
  }

  my @date1 = @parsed_time[0..5];

  # The span is one of the smallest time unit given: a second, minute, hour,
  # day, month or year. Set the smaller units to their lowest values.
  my $unit = 0;
  $unit++ while $unit < 5 && !defined $date1[$unit];
  $date1[$_] = $_ == 3 ? 1 : 0 for 0 .. $unit - 1;

  my $date1 = Time::Local::timelocal(@date1);

  return ($date1, $date1 + (1, 60, 60*60)[$unit]) if $unit <= 2;

  # Days, months and years vary in length (leap years, daylight saving time),
  # so find the start of the next one instead of adding a fixed length.
  my @date2 = @date1;

  if ($unit == 3)
  {
    # Noon plus 24 hours is always on the next day
    @date2[3..5] = (localtime(Time::Local::timelocal(0,0,12,@date1[3..5]) + 24*60*60))[3..5];
  }
  elsif ($unit == 4)
  {
    $date2[4]++;
    ($date2[4], $date2[5]) = (0, $date2[5] + 1) if $date2[4] > 11;
  }
  else
  {
    $date2[5]++;
  }

  my $date2 = Time::Local::timelocal(@date2);

  return ($date1,$date2);
}

sub _date_parse_strptime
{
  my $datestring = shift;

  my @parsed_time = Date::Parse::strptime($datestring);

  return () unless @parsed_time;

  if (defined $parsed_time[3] && $parsed_time[3] > 31 && !defined $parsed_time[5])
  {
    $parsed_time[5] = $parsed_time[3] - 1900;
    $parsed_time[3] = undef;
  }

  # @current_time == ($ss,$mm,$hh,$day,$month,$year,$zone)
  my @current_time = ((localtime(time))[0..5],$parsed_time[-1]);
  
  # Starting from the largest time unit, set it to the current value as long
  # as it's undefined.
  for (my $i = -1; !defined($parsed_time[$i]); $i--)
  { 
    $parsed_time[$i] = $current_time[$i];
  }

  foreach my $item (@parsed_time)
  {
    next unless defined $item;
    $item =~ s/^0+//;
    $item = 0 if $item eq '';
    $item += 0 if $item =~ /^\d+$/;
  }

  return @parsed_time;
}

sub _date_manip_strptime
{
  my $datestring = shift;

  my @parsed_time = Date::Manip::UnixDate(Date::Manip::ParseDate($datestring),
    '%S','%M','%H','%d','%m','%Y','%Z');

  return () unless @parsed_time;

  {
    my $old_tz = $Date::Manip::Cnf{"TZ"};

    my $parsed_time = Date::Manip::ParseDate($datestring);

    $Date::Manip::Cnf{"TZ"} = 'CST';
    my $tz_test_1 = Date::Manip::ParseDate($datestring);

    $Date::Manip::Cnf{"TZ"} = 'EST';
    my $tz_test_2 = Date::Manip::ParseDate($datestring);

    # Different lines so that CVS doesn't insert the date
    $Date::Manip::Cnf{"TZ"} =
      $old_tz;

    if ($parsed_time eq $tz_test_1 && $parsed_time eq $tz_test_2)
    {
      $parsed_time[-1] = undef;
    }
  }

  foreach my $item (@parsed_time)
  {
    next unless defined $item;
    $item =~ s/^0+//;
    $item = 0 if $item eq '';
    $item += 0 if $item =~ /^\d+$/;
  }

  $parsed_time[4] -= 1 if defined $parsed_time[4];
  $parsed_time[5] -= 1900 if defined $parsed_time[5];

  # This is not quite correct, because we can't tell when Date::Manip sets the
  # time to 0 and when the user specifies it explicitely at 0:00:00.
  if ($parsed_time[0] == 0 && $parsed_time[1] == 0 && $parsed_time[2] == 0)
  {
    $parsed_time[0] = $parsed_time[1] = $parsed_time[2] = undef;
  }

  #Until 'Date::Manip::Date_Init("TodayIsMidnight=1");' is released
  if ($datestring eq 'today' || $datestring eq 'now' ||
     $datestring eq 'yesterday')
  {
    $parsed_time[0] = $parsed_time[1] = $parsed_time[2] = undef;
  }

  return @parsed_time;
}

1;

__END__

=head1 NAME

Grepmail::DateSpec - Parse grepmail's date specifications

=head1 SYNOPSIS

  use Grepmail::DateSpec;

  my $spec = eval { Grepmail::DateSpec->new('between jan 1 2004 and feb 1 2004') }
    or die $@;

  print "in range\n" if $spec->matches($unix_time);

=head1 DESCRIPTION

Parses the date specifications of grepmail's -d option: "before DATE",
"after DATE" or "since DATE", "between DATE and DATE", a Unix time like
"@1281722966", or a date by itself, like "jan 2004", which is a span of its
smallest unit (here a month). Dates are parsed with L<Date::Parse>, or with
L<Date::Manip> if it is installed and Date::Parse can't parse them.

=head1 METHODS

=over 4

=item new($specification)

Parses a specification, or dies with a message saying what is wrong with it.
An empty specification matches nothing.

=item type

"before", "after", "between", or "none" for an empty specification.

=item start

The Unix time that the span starts at, or that "before" and "after" are
relative to.

=item end

The Unix time that a "between" span ends at. It is not part of the span.

=item matches($unix_time)

Whether the time is in the span.

=back

=head1 FUNCTIONS

=over 4

=item parse_date($date)

The Unix time of a date, or undef if it can't be parsed.

=back

=head1 AUTHOR

David Coppit E<lt>david@coppit.orgE<gt>

=head1 LICENSE

This code is distributed under the GNU General Public License (GPL) Version
2. See the file LICENSE in the distribution for details.

=cut
