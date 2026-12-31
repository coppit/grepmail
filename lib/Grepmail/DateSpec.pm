package Grepmail::DateSpec;

# The date specifications of grepmail's -d option, like "before 1/1/2004", "since yesterday", "between jan 1 and jan 15"
# or "jan 2004", and whether a time matches one.

use 5.008001;
use strict;
use warnings;

our $VERSION = '1.0000';

#-----------------------------------------------------------------------------------------------------------------------

# new($specification): dies with a message if it can't be parsed. An empty specification matches no email.
sub new
{
  my $class = shift;
  my $specification = shift;

  my ($type, $start, $end) = _parse_specification($specification);

  return bless {'type' => $type, 'start' => $start, 'end' => $end}, $class;
}

#-----------------------------------------------------------------------------------------------------------------------

# 'before', 'after', 'between' or 'none' (for an empty specification)
sub type { return $_[0]{'type'} }

# The Unix time the span starts at: before or after it, or from it on
sub start { return $_[0]{'start'} }

# The Unix time a "between" span ends at, which is not part of it
sub end { return $_[0]{'end'} }

#-----------------------------------------------------------------------------------------------------------------------

# Whether a Unix time is in the span
sub matches
{
  my $self = shift;
  my $time = shift;

  return $time < $self->{'start'} if $self->{'type'} eq 'before';
  return $time > $self->{'start'} if $self->{'type'} eq 'after';
  return $time >= $self->{'start'} && $time < $self->{'end'} if $self->{'type'} eq 'between';

  return 0;
}

#-----------------------------------------------------------------------------------------------------------------------

# Loads Date::Parse and Time::Local, and Date::Manip if it is installed
{
  my $loaded;

  sub _load_modules
  {
    return if $loaded;
    $loaded = 1;

    require Date::Parse;
    require Time::Local;

    # On perl before 5.10, Date::Manip falls back to its old DM5 code and warns that DM5 is deprecated. Users can't act
    # on that, so don't show it.
    my $loaded_date_manip = do
    {
      local $SIG{'__WARN__'} = sub
      {
        warn @_ unless $_[0] =~ /^Date::Manip::DM5 is deprecated/;
      };
      eval { require Date::Manip };
    };

    if ($loaded_date_manip)
    {
      my ($version_number) = $Date::Manip::VERSION =~ /^(\d+\.\d+)/;
      Date::Manip::Date_Init('TodayIsMidnight=1') if $version_number >= 5.43 && $version_number < 6;
    }

    return;
  }
}

#-----------------------------------------------------------------------------------------------------------------------

# The type of span, and its start and end
sub _parse_specification
{
  my $date_string = shift;

  _load_modules();

  return ('none', '', '') if $date_string eq '';

  if ($date_string =~ /^before (.*)/i)
  {
    my $date = parse_date($1);
    die "\"$1\" is not a valid date\n" unless defined $date;

    return ('before', $date, '');
  }

  if ($date_string =~ /^(after|since)\s(.*)/i)
  {
    my $date = parse_date($2);
    die "\"$2\" is not a valid date\n" unless defined $date;

    return ('after', $date, '');
  }

  if ($date_string =~ /^between (.+) and (.+)/i)
  {
    my $date1 = parse_date($1);
    my $date2 = parse_date($2);

    die "\"$1\" is not a valid date\n" unless defined $date1;
    die "\"$2\" is not a valid date\n" unless defined $date2;

    # The dates can be given in either order
    return ('between', $date1 > $date2 ? ($date2, $date1) : ($date1, $date2));
  }

  # A Unix time is a span of one second
  return ('between', $1, $1 + 1) if $date_string =~ /^\s*\@(\d+)\s*$/;

  my ($date1, $date2) = _parse_date_span($date_string);
  die "\"$date_string\" is an invalid date specification\n" unless defined $date1;

  return ('between', $date1, $date2);
}

#-----------------------------------------------------------------------------------------------------------------------

# The Unix time of a date, or undef if it can't be parsed. A month or a year is the time it starts.
sub parse_date
{
  my $date = shift;

  _load_modules();

  # Unix time, as in "date -d @1281722966"
  return $1 if $date =~ /^\s*\@(\d+)\s*$/;

  # str2time would take the missing day and month from the current date
  return (_parse_date_span($date))[0] if _is_month_or_year($date);

  my $parsed_date = Date::Parse::str2time($date);
  return $parsed_date if defined $parsed_date;

  # Then try Date::Manip, if it is installed
  if (defined $Date::Manip::VERSION)
  {
    $parsed_date = Date::Manip::UnixDate(Date::Manip::ParseDate($date), '%s');
    return $parsed_date if defined $parsed_date;
  }

  return undef;    ## no critic (ProhibitExplicitReturnUndef)
}

#-----------------------------------------------------------------------------------------------------------------------

# Whether a date is only a month and year, like "jan 2004", or only a year
sub _is_month_or_year
{
  my $date_string = shift;

  my @parsed_time = _date_parse_strptime($date_string);

  return @parsed_time && !grep { defined } @parsed_time[0 .. 3];
}

#-----------------------------------------------------------------------------------------------------------------------

# The start and end of the span that a date by itself stands for, like "jan 2004", or (undef, undef) if it can't be
# parsed
sub _parse_date_span
{
  my $date_string = shift;

  # @parsed_time == ($ss,$mm,$hh,$day,$month,$year,$zone)
  my @parsed_time = _date_parse_strptime($date_string);

  @parsed_time = _date_manip_strptime($date_string) if !@parsed_time && defined $Date::Manip::VERSION;

  # For "jan 2004"
  if (defined $parsed_time[3] && $parsed_time[3] > 31 && !defined $parsed_time[5])
  {
    $parsed_time[5] = $parsed_time[3] - 1900;
    $parsed_time[3] = undef;
  }

  return (undef, undef) unless grep { defined } @parsed_time;

  _fill_in_current_time(\@parsed_time);

  my @date1 = @parsed_time[0 .. 5];

  # The span is one of the smallest time unit given: a second, minute, hour, day, month or year. Set the smaller units
  # to their lowest values.
  my $unit = 0;
  $unit++ while $unit < 5 && !defined $date1[$unit];
  $date1[$_] = $_ == 3 ? 1 : 0 for 0 .. $unit - 1;

  my $date1 = Time::Local::timelocal(@date1);

  return ($date1, $date1 + (1, 60, 60 * 60)[$unit]) if $unit <= 2;

  # Days, months and years vary in length (leap years, daylight saving time), so find the start of the next one instead
  # of adding a fixed length.
  my @date2 = @date1;

  if ($unit == 3)
  {
    # Noon plus 24 hours is always on the next day
    @date2[3 .. 5] = (localtime(Time::Local::timelocal(0, 0, 12, @date1[3 .. 5]) + 24 * 60 * 60))[3 .. 5];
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

  return ($date1, $date2);
}

#-----------------------------------------------------------------------------------------------------------------------

# A date's seconds, minutes, hours, day, month, year and time zone, parsed by Date::Parse. The parts that weren't given
# are undef, except that the larger units are filled in with the current time's. Returns an empty list if the date
# can't be parsed.
sub _date_parse_strptime
{
  my $date_string = shift;

  # Date::Parse 2.31 and later add the century after the time zone
  my @parsed_time = (Date::Parse::strptime($date_string))[0 .. 6];

  return () unless @parsed_time;

  if (defined $parsed_time[3] && $parsed_time[3] > 31 && !defined $parsed_time[5])
  {
    $parsed_time[5] = $parsed_time[3] - 1900;
    $parsed_time[3] = undef;
  }

  _fill_in_current_time(\@parsed_time);

  foreach my $item (@parsed_time)
  {
    next unless defined $item;
    $item =~ s/^0+//;
    $item = 0 if $item eq '';
    $item += 0 if $item =~ /^\d+$/;
  }

  return @parsed_time;
}

#-----------------------------------------------------------------------------------------------------------------------

# Fills in the year, and then the smaller time units, from the current time, until one that was given. "jan 1" is in
# the current year. The time zone is left alone.
sub _fill_in_current_time
{
  my $parsed_time = shift;

  my @current_time = localtime(time);

  for (my $i = 5; $i >= 0 && !defined $parsed_time->[$i]; $i--)
  {
    $parsed_time->[$i] = $current_time[$i];
  }

  return;
}

#-----------------------------------------------------------------------------------------------------------------------

# Like _date_parse_strptime, but parsed by Date::Manip
sub _date_manip_strptime
{
  my $date_string = shift;

  my @parsed_time =
    Date::Manip::UnixDate(Date::Manip::ParseDate($date_string), '%S', '%M', '%H', '%d', '%m', '%Y', '%Z');

  return () unless @parsed_time;

  {
    my $old_tz = $Date::Manip::Cnf{'TZ'};

    my $parsed_time = Date::Manip::ParseDate($date_string);

    $Date::Manip::Cnf{'TZ'} = 'CST';
    my $tz_test_1 = Date::Manip::ParseDate($date_string);

    $Date::Manip::Cnf{'TZ'} = 'EST';
    my $tz_test_2 = Date::Manip::ParseDate($date_string);

    $Date::Manip::Cnf{'TZ'} = $old_tz;

    # The date has no time zone if changing the default time zone doesn't change it
    $parsed_time[-1] = undef if $parsed_time eq $tz_test_1 && $parsed_time eq $tz_test_2;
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

  # This is not quite correct, because we can't tell when Date::Manip sets the time to 0 and when the user specifies it
  # explicitly at 0:00:00.
  if ($parsed_time[0] == 0 && $parsed_time[1] == 0 && $parsed_time[2] == 0)
  {
    $parsed_time[0] = $parsed_time[1] = $parsed_time[2] = undef;
  }

  # Until 'Date::Manip::Date_Init("TodayIsMidnight=1");' is released
  if ($date_string eq 'today' || $date_string eq 'now' || $date_string eq 'yesterday')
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

The Unix time of a date, or undef if it can't be parsed. A month or a year,
like "jan 2004" or "2004", is the time it starts.

=back

=head1 AUTHOR

David Coppit E<lt>david@coppit.orgE<gt>

=head1 LICENSE

This code is distributed under the GNU General Public License (GPL) Version
2. See the file LICENSE in the distribution for details.

=cut
