#!/usr/bin/perl

use strict;
use warnings;

use Test::More;
use Time::Local qw( timelocal );

# Lets a test choose the current time. This must come before Date::Parse is loaded.
my $now;
BEGIN { *CORE::GLOBAL::time = sub () { return defined $now ? $now : CORE::time() } }

use Grepmail::DateSpec;

# Times are local, so the expected ones are computed the same way
my $jan_1_2004 = timelocal(0, 0, 0, 1, 0, 2004);
my $jan_15_2004 = timelocal(0, 0, 0, 15, 0, 2004);
my $jan_16_2004 = timelocal(0, 0, 0, 16, 0, 2004);
my $feb_1_2004 = timelocal(0, 0, 0, 1, 1, 2004);

my $spec = Grepmail::DateSpec->new('before Jan 15 2004');
is($spec->type, 'before', 'before: type');
is($spec->start, $jan_15_2004, 'before: date');
ok($spec->matches($jan_15_2004 - 1), 'before: an earlier time matches');
ok(!$spec->matches($jan_15_2004), 'before: the date itself does not');

$spec = Grepmail::DateSpec->new('since Jan 15 2004');
is($spec->type, 'after', 'since is after');
ok($spec->matches($jan_15_2004 + 1), 'after: a later time matches');
ok(!$spec->matches($jan_15_2004), 'after: the date itself does not');

$spec = Grepmail::DateSpec->new('between Feb 1 2004 and Jan 1 2004');
is($spec->type, 'between', 'between: type');
is($spec->start, $jan_1_2004, 'between: dates given backwards are swapped');
is($spec->end, $feb_1_2004, 'between: end');
ok($spec->matches($jan_1_2004), 'between: the start matches');
ok(!$spec->matches($feb_1_2004), 'between: the end does not');

$spec = Grepmail::DateSpec->new('Jan 2004');
is_deeply([$spec->type, $spec->start, $spec->end],
  ['between', $jan_1_2004, $feb_1_2004], 'a month is a span of that month');

$spec = Grepmail::DateSpec->new('Jan 15 2004');
is_deeply([$spec->start, $spec->end], [$jan_15_2004, $jan_16_2004],
  'a day is a span of that day');

# On the 31st of a month, a missing day or month taken from the current date gives a wrong or invalid date
{
  $now = timelocal(0, 0, 12, 31, 11, 2026);

  my $jan_1_2005 = timelocal(0, 0, 0, 1, 0, 2005);
  my %starts = (
    'before Jan 2004' => $jan_1_2004,
    'before Feb 2004' => $feb_1_2004,
    'before 2004' => $jan_1_2004,
    'after Feb 2004' => $feb_1_2004,
    'since 2004' => $jan_1_2004,
  );

  foreach my $specification (sort keys %starts)
  {
    my $month_or_year = eval { Grepmail::DateSpec->new($specification) };
    is($month_or_year && $month_or_year->start, $starts{$specification}, "$specification: from its start");
  }

  foreach my $specification ('between Jan 2004 and Feb 2004', 'between Feb 2004 and Jan 2004')
  {
    my $months = eval { Grepmail::DateSpec->new($specification) };
    is_deeply($months && [$months->start, $months->end], [$jan_1_2004, $feb_1_2004], $specification);
  }

  my $years = Grepmail::DateSpec->new('between 2004 and 2005');
  is_deeply([$years->start, $years->end], [$jan_1_2004, $jan_1_2005], 'between 2004 and 2005');

  $now = undef;
}

# Date::Parse 2.31 and later return the century too, which once put the year in the wrong place
my $this_year = (localtime)[5] + 1900;
$spec = Grepmail::DateSpec->new('Dec 25');
is_deeply([$spec->start, $spec->end], [timelocal(0, 0, 0, 25, 11, $this_year), timelocal(0, 0, 0, 26, 11, $this_year)],
  'a date without a year is in the current year');

$spec = Grepmail::DateSpec->new('@1281722966');
is_deeply([$spec->type, $spec->start, $spec->end],
  ['between', 1281722966, 1281722967], 'a Unix time is a span of one second');

$spec = Grepmail::DateSpec->new('');
is($spec->type, 'none', 'an empty specification');
ok(!$spec->matches($jan_1_2004), 'matches nothing');

ok(!eval { Grepmail::DateSpec->new('before armageddon'); 1 }, 'a bad date dies');
is($@, qq{"armageddon" is not a valid date\n}, 'and says which date is bad');

ok(!eval { Grepmail::DateSpec->new('xyzzy plugh'); 1 },
  'a bad specification dies');
is($@, qq{"xyzzy plugh" is an invalid date specification\n},
  'and says the specification is bad');

is(Grepmail::DateSpec::parse_date('@123'), 123, 'parse_date of a Unix time');
is(Grepmail::DateSpec::parse_date('Jan 1 2004'), $jan_1_2004, 'parse_date');
is(Grepmail::DateSpec::parse_date('armageddon'), undef,
  'parse_date of a bad date is undef');

done_testing();
